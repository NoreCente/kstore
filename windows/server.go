package main

import (
	"crypto/subtle"
	"embed"
	"encoding/json"
	"io/fs"
	"net/http"
	"runtime"
	"strings"
	"sync/atomic"
	"time"
)

//go:embed ui/*
var uiFS embed.FS

type Server struct {
	token    string
	tasks    *TaskManager
	lastBeat atomic.Int64
	quitCh   chan struct{}
}

func newServer(token string, tasks *TaskManager, quitCh chan struct{}) *Server {
	s := &Server{
		token:  token,
		tasks:  tasks,
		quitCh: quitCh,
	}
	s.lastBeat.Store(time.Now().Unix())
	return s
}

func (s *Server) handler() http.Handler {
	sub, _ := fs.Sub(uiFS, "ui")
	fileSrv := http.FileServer(http.FS(sub))

	mux := http.NewServeMux()
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/" {
			if tok := r.URL.Query().Get("t"); tok != "" && subtle.ConstantTimeCompare([]byte(tok), []byte(s.token)) == 1 {
				http.SetCookie(w, &http.Cookie{
					Name:     "kstore_token",
					Value:    s.token,
					Path:     "/",
					HttpOnly: true,
					SameSite: http.SameSiteStrictMode,
				})
				http.Redirect(w, r, "/", http.StatusFound)
				return
			}
			w.Header().Set("Cache-Control", "no-store")
		}
		fileSrv.ServeHTTP(w, r)
	})

	api := func(pattern string, fn func(http.ResponseWriter, *http.Request)) {
		mux.HandleFunc(pattern, func(w http.ResponseWriter, r *http.Request) {
			if !s.authorized(r) {
				writeJSON(w, http.StatusForbidden, map[string]any{"ok": false, "error": "brak autoryzacji sesji"})
				return
			}
			w.Header().Set("Cache-Control", "no-store")
			fn(w, r)
		})
	}

	api("/api/heartbeat", func(w http.ResponseWriter, r *http.Request) {
		s.lastBeat.Store(time.Now().Unix())
		writeJSON(w, http.StatusOK, map[string]any{"ok": true})
	})

	api("/api/status", func(w http.ResponseWriter, r *http.Request) {
		mgrs := detectManagers(r.Context())
		writeJSON(w, http.StatusOK, map[string]any{
			"version":   appVersion,
			"platform":  runtime.GOOS,
			"arch":      runtime.GOARCH,
			"goVersion": runtime.Version(),
			"native":    osSupportsNativeInstall(),
			"autostart": getAutostart(),
			"managers":  mgrs,
			"dataDir":   appDataDir(),
			"configDir": configDataDir(),
		})
	})

	api("/api/catalog", func(w http.ResponseWriter, r *http.Request) {
		inst := map[string]AppItem{}
		if r.URL.Query().Get("installed") == "1" {
			all, _ := installedAll(r.Context())
			for _, list := range all {
				for _, it := range list {
					inst[strings.ToLower(it.ID)] = it
				}
			}
		}
		writeJSON(w, http.StatusOK, map[string]any{
			"items":       curatedWithInstalled(inst),
			"collections": buildCollections(inst),
			"updatedAt":   time.Now().Unix(),
		})
	})

	api("/api/search", func(w http.ResponseWriter, r *http.Request) {
		src := r.URL.Query().Get("source")
		if src == "" {
			src = "winget"
		}
		q := r.URL.Query().Get("q")
		items, errStr := searchManagers(r.Context(), src, q)
		writeJSON(w, http.StatusOK, map[string]any{
			"source": src,
			"query":  q,
			"items":  items,
			"error":  errStr,
		})
	})

	api("/api/installed", func(w http.ResponseWriter, r *http.Request) {
		all, errs := installedAll(r.Context())
		writeJSON(w, http.StatusOK, map[string]any{
			"groups":    all,
			"errors":    errs,
			"updatedAt": time.Now().Unix(),
		})
	})

	api("/api/updates", func(w http.ResponseWriter, r *http.Request) {
		all, errs := updatesAll(r.Context())
		total := 0
		for _, list := range all {
			total += len(list)
		}
		writeJSON(w, http.StatusOK, map[string]any{
			"groups":    all,
			"errors":    errs,
			"total":     total,
			"updatedAt": time.Now().Unix(),
		})
	})

	api("/api/details", func(w http.ResponseWriter, r *http.Request) {
		src := r.URL.Query().Get("source")
		id := r.URL.Query().Get("id")
		writeJSON(w, http.StatusOK, packageDetails(r.Context(), src, id))
	})

	api("/api/github/assets", func(w http.ResponseWriter, r *http.Request) {
		repo := r.URL.Query().Get("repo")
		info, err := githubAssets(r.Context(), repo)
		if err != nil {
			writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": err.Error()})
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"ok": true, "info": info})
	})

	api("/api/files", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]any{
			"items": scanLocalInstallers(),
		})
	})

	api("/api/files/pick", func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"ok": false})
			return
		}
		p, err := pickLocalFile()
		if err != nil {
			writeJSON(w, http.StatusOK, map[string]any{"ok": false, "error": err.Error()})
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"ok": p != "", "path": p})
	})

	api("/api/tasks", func(w http.ResponseWriter, r *http.Request) {
		switch r.Method {
		case http.MethodGet:
			writeJSON(w, http.StatusOK, map[string]any{"tasks": s.tasks.List()})
		case http.MethodPost:
			var req struct {
				Source   string `json:"source"`
				Action   string `json:"action"`
				ID       string `json:"id"`
				Name     string `json:"name"`
				Asset    string `json:"asset"`
			}
			if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
				writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "nieprawidłowy JSON"})
				return
			}
			label := req.Name
			if label == "" {
				label = req.ID
			}
			t := s.tasks.Enqueue(Task{
				Label:    actionTitle(req.Action) + ": " + label,
				Action:   req.Action,
				Source:   req.Source,
				TargetID: req.ID,
				Asset:    req.Asset,
			})
			writeJSON(w, http.StatusOK, map[string]any{"ok": true, "task": t})
		default:
			writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"ok": false})
		}
	})

	api("/api/tasks/cancel", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ID string `json:"id"`
		}
		_ = json.NewDecoder(r.Body).Decode(&req)
		writeJSON(w, http.StatusOK, map[string]any{"ok": s.tasks.Cancel(req.ID)})
	})

	api("/api/tasks/retry", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ID string `json:"id"`
		}
		_ = json.NewDecoder(r.Body).Decode(&req)
		t, ok := s.tasks.Retry(req.ID)
		writeJSON(w, http.StatusOK, map[string]any{"ok": ok, "task": t})
	})

	api("/api/tasks/clear", func(w http.ResponseWriter, r *http.Request) {
		s.tasks.ClearFinished()
		writeJSON(w, http.StatusOK, map[string]any{"ok": true})
	})

	api("/api/cleanup", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]any{
			"entries":   getCleanupInfo(),
			"updatedAt": time.Now().Unix(),
		})
	})

	api("/api/settings", func(w http.ResponseWriter, r *http.Request) {
		switch r.Method {
		case http.MethodGet:
			writeJSON(w, http.StatusOK, loadSettings())
		case http.MethodPost:
			var st Settings
			if err := json.NewDecoder(r.Body).Decode(&st); err != nil {
				writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": err.Error()})
				return
			}
			if err := saveSettings(st); err != nil {
				writeJSON(w, http.StatusInternalServerError, map[string]any{"ok": false, "error": err.Error()})
				return
			}
			writeJSON(w, http.StatusOK, map[string]any{"ok": true, "settings": st})
		default:
			writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"ok": false})
		}
	})

	api("/api/autostart", func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"ok": false})
			return
		}
		var req struct {
			Enabled bool `json:"enabled"`
		}
		_ = json.NewDecoder(r.Body).Decode(&req)
		if err := setAutostart(req.Enabled); err != nil {
			writeJSON(w, http.StatusOK, map[string]any{"ok": false, "error": err.Error()})
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"ok": true, "enabled": getAutostart()})
	})

	api("/api/backup/export", func(w http.ResponseWriter, r *http.Request) {
		bk := buildBackup(r.Context())
		w.Header().Set("Content-Disposition", `attachment; filename="kstore-windows-backup.json"`)
		writeJSON(w, http.StatusOK, bk)
	})

	api("/api/backup/inspect", func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"ok": false})
			return
		}
		var bk BackupData
		if err := json.NewDecoder(r.Body).Decode(&bk); err != nil {
			writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "nieprawidłowy plik JSON"})
			return
		}
		missing := diffBackupMissing(r.Context(), bk)
		writeJSON(w, http.StatusOK, map[string]any{
			"ok":       true,
			"created":  bk.Created,
			"missing":  missing,
			"total":    len(bk.Winget) + len(bk.Scoop) + len(bk.Choco),
			"settings": bk.Settings,
		})
	})

	api("/api/self-check", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, checkSelfUpdate(r.Context()))
	})

	api("/api/open-url", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			URL string `json:"url"`
		}
		_ = json.NewDecoder(r.Body).Decode(&req)
		if err := openExternalURL(req.URL); err != nil {
			writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": err.Error()})
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"ok": true})
	})

	api("/api/open-downloads", func(w http.ResponseWriter, r *http.Request) {
		_ = openFolder(appDataDir())
		writeJSON(w, http.StatusOK, map[string]any{"ok": true})
	})

	api("/api/quit", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]any{"ok": true})
		go func() {
			time.Sleep(150 * time.Millisecond)
			select {
			case s.quitCh <- struct{}{}:
			default:
			}
		}()
	})

	return mux
}

func (s *Server) authorized(r *http.Request) bool {
	if origin := r.Header.Get("Origin"); origin != "" {
		if !strings.HasPrefix(origin, "http://127.0.0.1:") && !strings.HasPrefix(origin, "http://localhost:") {
			return false
		}
	}
	if tok := r.Header.Get("X-KStore-Token"); tok != "" {
		return subtle.ConstantTimeCompare([]byte(tok), []byte(s.token)) == 1
	}
	if c, err := r.Cookie("kstore_token"); err == nil {
		return subtle.ConstantTimeCompare([]byte(c.Value), []byte(s.token)) == 1
	}
	if tok := r.URL.Query().Get("t"); tok != "" {
		return subtle.ConstantTimeCompare([]byte(tok), []byte(s.token)) == 1
	}
	return false
}

func actionTitle(action string) string {
	switch action {
	case "install":
		return "Instalacja"
	case "remove":
		return "Usuwanie"
	case "update":
		return "Aktualizacja"
	case "updateall":
		return "Aktualizacja zbiorcza"
	case "asset":
		return "Pobieranie i instalacja"
	case "cleanup":
		return "Czyszczenie"
	case "selfupdate":
		return "Aktualizacja KStore"
	default:
		return action
	}
}

func writeJSON(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(code)
	enc := json.NewEncoder(w)
	enc.SetEscapeHTML(false)
	_ = enc.Encode(v)
}
