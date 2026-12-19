package main

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"sort"
	"strings"
	"syscall"
	"time"
)

func schemeName() string {
	b, err := os.ReadFile(filepath.Join(homeDir, ".config/illogical-impulse/config.json"))
	if err != nil {
		return "scheme-tonal-spot"
	}
	var d struct {
		Appearance struct {
			Palette struct {
				Type string `json:"type"`
			} `json:"palette"`
		} `json:"appearance"`
	}
	if json.Unmarshal(b, &d) == nil && d.Appearance.Palette.Type != "" && d.Appearance.Palette.Type != "auto" {
		return d.Appearance.Palette.Type
	}
	return "scheme-tonal-spot"
}

func cmdTheme(mode, color string) (map[string]any, error) {
	reHex := regexp.MustCompile(`^#?[0-9a-fA-F]{6}$`)
	if color == "wallpaper" {
		color = ""
		if b, err := os.ReadFile(filepath.Join(homeDir, ".local/state/quickshell/user/generated/color.txt")); err == nil {
			color = strings.TrimSpace(string(b))
		}
		if !reHex.MatchString(color) {
			if b, err := os.ReadFile(filepath.Join(homeDir, ".local/state/quickshell/user/generated/colors.json")); err == nil {
				var d struct {
					Primary string `json:"primary"`
				}
				if json.Unmarshal(b, &d) == nil && reHex.MatchString(d.Primary) {
					color = d.Primary
				}
			}
		}
		if !reHex.MatchString(color) {
			color = "#4f7cff"
		}
	}
	if !strings.HasPrefix(color, "#") {
		color = "#" + color
	}
	if !hasBin("matugen") {
		return map[string]any{}, nil
	}
	rc, o, _ := runCmd(15*time.Second, ensureEnv(os.Environ()), "matugen", "color", "hex", color, "-m", mode, "-t", schemeName(), "--json", "hex", "--dry-run")
	if rc != 0 {
		return map[string]any{}, nil
	}
	var parsed struct {
		Colors map[string]map[string]struct {
			Color string `json:"color"`
		} `json:"colors"`
	}
	if err := json.Unmarshal([]byte(o), &parsed); err != nil {
		return map[string]any{}, nil
	}
	out := map[string]any{}
	for k, v := range parsed.Colors {
		if entry, ok := v[mode]; ok && entry.Color != "" {
			out[k] = entry.Color
		} else if def, ok := v["default"]; ok && def.Color != "" {
			out[k] = def.Color
		}
	}
	return out, nil
}

func cmdBackupExport(path string, withSettings bool) (map[string]any, error) {
	d := detectDistro()
	var archPkgs, aurPkgs []string
	if d.NativePM == "arch" {
		foreign := pacmanForeign()
		_, o, _ := runCmd(25*time.Second, nil, "pacman", "-Qqe")
		for _, p := range strings.Fields(o) {
			if foreign[p] {
				aurPkgs = append(aurPkgs, p)
			} else {
				archPkgs = append(archPkgs, p)
			}
		}
	} else {
		for p := range nativeInstalledMap(d.NativePM) {
			archPkgs = append(archPkgs, p)
		}
	}
	sort.Strings(archPkgs)
	sort.Strings(aurPkgs)
	fpMap := flatpakInstalled()
	fpPkgs := make([]string, 0, len(fpMap))
	for k := range fpMap {
		fpPkgs = append(fpPkgs, k)
	}
	sort.Strings(fpPkgs)
	db := dbLoad()
	localPkgs := make([]string, 0, len(db))
	for k := range db {
		localPkgs = append(localPkgs, k)
	}
	sort.Strings(localPkgs)
	data := map[string]any{
		"app":      "KStore",
		"version":  kstoreVersion,
		"nativePM": d.NativePM,
		"created":  time.Now().Format("2006-01-02 15:04:05"),
		"arch":     archPkgs,
		"aur":      aurPkgs,
		"flatpak":  fpPkgs,
		"local":    localPkgs,
	}
	if withSettings {
		data["settings"] = settingsLoad()
	}
	if path == "" {
		_ = os.MkdirAll(backupDir, 0o755)
		path = filepath.Join(backupDir, fmt.Sprintf("backup-%s.json", time.Now().Format("20060102-150405")))
	} else if strings.HasPrefix(path, "~/") {
		path = filepath.Join(homeDir, path[2:])
	}
	abs, _ := filepath.Abs(path)
	_ = os.MkdirAll(filepath.Dir(abs), 0o755)
	b, err := json.MarshalIndent(data, "", "  ")
	if err != nil {
		return nil, err
	}
	if err := os.WriteFile(abs, b, 0o644); err != nil {
		return nil, err
	}
	return map[string]any{
		"ok":           true,
		"path":         abs,
		"withSettings": withSettings,
		"counts": map[string]int{
			"arch": len(archPkgs), "aur": len(aurPkgs), "flatpak": len(fpPkgs), "local": len(localPkgs),
		},
	}, nil
}

func cmdBackupImport(path string) (map[string]any, error) {
	if path == "" {
		if hasBin("zenity") {
			rc, o, _ := runCmd(300*time.Second, ensureEnv(os.Environ()), "zenity", "--file-selection",
				"--title=KStore – wczytaj kopię zapasową", "--file-filter=Kopia JSON | *.json")
			if rc == 0 {
				path = strings.TrimSpace(o)
			}
		} else if hasBin("kdialog") {
			rc, o, _ := runCmd(300*time.Second, ensureEnv(os.Environ()), "kdialog", "--getopenfilename", backupDir, "*.json")
			if rc == 0 {
				path = strings.TrimSpace(o)
			}
		} else if ents, err := os.ReadDir(backupDir); err == nil {
			var cands []string
			for _, e := range ents {
				if strings.HasPrefix(e.Name(), "backup-") && strings.HasSuffix(e.Name(), ".json") {
					cands = append(cands, e.Name())
				}
			}
			sort.Strings(cands)
			if len(cands) > 0 {
				path = filepath.Join(backupDir, cands[len(cands)-1])
			}
		}
	}
	if path == "" || !isFile(path) {
		return map[string]any{"ok": false, "error": "Nie wybrano pliku kopii zapasowej"}, nil
	}
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var data struct {
		Created  string         `json:"created"`
		Arch     []string       `json:"arch"`
		AUR      []string       `json:"aur"`
		Flatpak  []string       `json:"flatpak"`
		Settings map[string]any `json:"settings"`
	}
	if err := json.Unmarshal(b, &data); err != nil {
		return nil, err
	}
	d := detectDistro()
	instP := installedPackagesMap()
	instF := flatpakInstalled()
	missing := []map[string]any{}
	for _, p := range data.Arch {
		if instP[p] == "" {
			missing = append(missing, newItem("arch", p, p, "Z kopii zapasowej ("+d.NativeShort+")", "", "", p, false))
		}
	}
	if d.SupportsAUR {
		for _, p := range data.AUR {
			if instP[p] == "" {
				missing = append(missing, newItem("aur", p, p, "Z kopii zapasowej (AUR)", "", "", p, false))
			}
		}
	}
	for _, p := range data.Flatpak {
		if _, ok := instF[p]; !ok {
			parts := strings.Split(p, ".")
			missing = append(missing, newItem("flatpak", p, parts[len(parts)-1], "Z kopii zapasowej (Flatpak)", "", "", p, false))
		}
	}
	return map[string]any{
		"ok":          true,
		"path":        path,
		"created":     data.Created,
		"missing":     missing,
		"hasSettings": len(data.Settings) > 0,
		"settings":    data.Settings,
		"total":       len(data.Arch) + len(data.AUR) + len(data.Flatpak),
	}, nil
}

func cmdSelfCheck(current, repo string) map[string]any {
	if repo == "" {
		repo = selfRepo
	}
	if current == "" {
		current = kstoreVersion
	}
	arch := map[string]string{"amd64": "x86_64", "arm64": "aarch64"}[runtime.GOARCH]
	if arch == "" {
		arch = runtime.GOARCH
	}
	var data struct {
		TagName     string `json:"tag_name"`
		Body        string `json:"body"`
		PublishedAt string `json:"published_at"`
		HTMLURL     string `json:"html_url"`
		Assets      []struct {
			Name               string `json:"name"`
			BrowserDownloadURL string `json:"browser_download_url"`
		} `json:"assets"`
	}
	u := fmt.Sprintf("https://api.github.com/repos/%s/releases/latest", repo)
	if err := httpJSON(u, nil, map[string]string{"Accept": "application/vnd.github+json"}, 15*time.Second, &data); err != nil {
		return map[string]any{
			"ok": false, "current": current, "latest": current, "hasUpdate": false,
			"error": err.Error(), "repo": repo,
		}
	}
	tag := strings.TrimSpace(data.TagName)
	latest := strings.TrimLeft(tag, "vV")
	if latest == "" {
		latest = current
	}
	pkgURL, pkgName, shaURL := "", "", ""
	tarURL, tarName, tarShaURL := "", "", ""
	suffix := fmt.Sprintf("-%s.pkg.tar.zst", arch)
	shaSuffix := suffix + ".sha256"
	tarSuffix := fmt.Sprintf("-linux-%s.tar.gz", arch)
	tarShaSuffix := tarSuffix + ".sha256"
	for _, a := range data.Assets {
		switch {
		case strings.HasPrefix(a.Name, "kstore-") && strings.HasSuffix(a.Name, suffix):
			pkgURL, pkgName = a.BrowserDownloadURL, a.Name
		case strings.HasPrefix(a.Name, "kstore-") && strings.HasSuffix(a.Name, shaSuffix):
			shaURL = a.BrowserDownloadURL
		case strings.HasPrefix(a.Name, "kstore-") && strings.HasSuffix(a.Name, tarSuffix):
			tarURL, tarName = a.BrowserDownloadURL, a.Name
		case strings.HasPrefix(a.Name, "kstore-") && strings.HasSuffix(a.Name, tarShaSuffix):
			tarShaURL = a.BrowserDownloadURL
		}
	}
	notes := strings.TrimSpace(data.Body)
	if len([]rune(notes)) > 1200 {
		notes = string([]rune(notes)[:1200])
	}
	pub := data.PublishedAt
	if len(pub) > 10 {
		pub = pub[:10]
	}
	htmlURL := data.HTMLURL
	if htmlURL == "" {
		htmlURL = fmt.Sprintf("https://github.com/%s/releases", repo)
	}
	return map[string]any{
		"ok": true, "current": current, "latest": latest, "tag": tag,
		"hasUpdate": versionNewer(latest, current), "notes": notes,
		"publishedAt": pub, "htmlUrl": htmlURL, "pkgUrl": pkgURL,
		"pkgName": pkgName, "shaUrl": shaURL,
		"tarUrl": tarURL, "tarName": tarName, "tarShaUrl": tarShaURL,
		"arch": arch, "repo": repo,
	}
}

func cmdSelfUpdate() error {
	d := detectDistro()
	if d.NativePM != "arch" {
		say("Sprawdzam najnowsze wydanie KStore…")
		info := cmdSelfCheck(kstoreVersion, selfRepo)
		if !boolFromMap(info, "ok") {
			return fmt.Errorf("Nie udało się sprawdzić aktualizacji: %s", strFromMap(info, "error"))
		}
		if !boolFromMap(info, "hasUpdate") {
			say("PROGRESS 1")
			say(fmt.Sprintf("Masz już najnowszą wersję KStore (%s)", strFromMap(info, "current")))
			return nil
		}
		return fmt.Errorf("Na %s zaktualizuj KStore poleceniem: curl -fsSL https://raw.githubusercontent.com/%s/main/install.sh | sh", d.PrettyName, selfRepo)
	}
	if err := lockPacmanCheck(); err != nil {
		return err
	}
	say("Sprawdzam najnowsze wydanie KStore…")
	say("PROGRESS 0.05")
	info := cmdSelfCheck(kstoreVersion, selfRepo)
	if !boolFromMap(info, "ok") {
		return fmt.Errorf("Nie udało się sprawdzić aktualizacji: %s", strFromMap(info, "error"))
	}
	if !boolFromMap(info, "hasUpdate") {
		say("PROGRESS 1")
		say(fmt.Sprintf("Masz już najnowszą wersję KStore (%s)", strFromMap(info, "current")))
		return nil
	}
	pkgURL := strFromMap(info, "pkgUrl")
	pkgName := strFromMap(info, "pkgName")
	if pkgURL == "" {
		return fmt.Errorf("Brak gotowego pakietu dla architektury %s – użyj install.sh --source", strFromMap(info, "arch"))
	}
	tmp, err := os.MkdirTemp("", "kstore-selfupd-")
	if err != nil {
		return err
	}
	defer os.RemoveAll(tmp)
	pkgPath := filepath.Join(tmp, pkgName)
	say(fmt.Sprintf("Pobieram %s…", pkgName))
	if err := Download(context.Background(), pkgURL, pkgPath, 0); err != nil {
		return err
	}
	if shaURL := strFromMap(info, "shaUrl"); shaURL != "" {
		say("Weryfikuję sumę kontrolną SHA-256…")
		sb, err := httpBytes(shaURL, nil, nil, 20*time.Second)
		if err != nil {
			return fmt.Errorf("Nie udało się pobrać pliku .sha256: %w", err)
		}
		fields := strings.Fields(string(sb))
		if len(fields) > 0 {
			expected := strings.ToLower(fields[0])
			f, err := os.Open(pkgPath)
			if err != nil {
				return err
			}
			h := sha256.New()
			_, err = io.Copy(h, f)
			f.Close()
			if err != nil {
				return err
			}
			actual := hex.EncodeToString(h.Sum(nil))
			if actual != expected {
				return fmt.Errorf("Błąd weryfikacji SHA-256 (%s != %s) – przerwano aktualizację", actual[:12], expected[:12])
			}
			say("Suma SHA-256 poprawna")
		}
	}
	say(fmt.Sprintf("Instaluję KStore %s (okno hasła KStore)…", strFromMap(info, "latest")))
	say("PROGRESS 0.85")
	argv, env := elevateCmd([]string{"pacman", "-U", "--noconfirm", pkgPath})
	if rc := runStream(env, "", argv[0], argv[1:]...); rc != 0 {
		return fmt.Errorf("Nie udało się zainstalować aktualizacji KStore")
	}
	say("PROGRESS 1")
	say(fmt.Sprintf("Zaktualizowano KStore do wersji %s – uruchom ponownie sklep", strFromMap(info, "latest")))
	return nil
}

// ---------- Go replacement for iconfile.py ----------

func cmdIcons(names []string) {
	if len(names) == 0 {
		return
	}
	var dataDirs []string
	seenDir := map[string]bool{}
	addDir := func(d string) {
		if d != "" && !seenDir[d] {
			seenDir[d] = true
			dataDirs = append(dataDirs, d)
		}
	}
	for _, p := range strings.Split(os.Getenv("XDG_DATA_DIRS"), ":") {
		addDir(p)
	}
	addDir("/usr/local/share")
	addDir("/usr/share")

	var roots []string
	seenRoot := map[string]bool{}
	addRoot := func(p string) {
		if isDir(p) && !seenRoot[p] {
			seenRoot[p] = true
			roots = append(roots, p)
		}
	}
	addRoot(filepath.Join(homeDir, ".local/share/icons"))
	addRoot(filepath.Join(homeDir, ".icons"))
	for _, d := range dataDirs {
		addRoot(filepath.Join(d, "icons"))
	}

	theme := os.Getenv("ICON_THEME")
	for _, cfg := range []string{
		filepath.Join(homeDir, ".config/gtk-3.0/settings.ini"),
		filepath.Join(homeDir, ".config/gtk-4.0/settings.ini"),
	} {
		if theme != "" {
			break
		}
		if b, err := os.ReadFile(cfg); err == nil {
			for _, line := range strings.Split(string(b), "\n") {
				t := strings.TrimSpace(line)
				if strings.HasPrefix(t, "gtk-icon-theme-name=") {
					theme = strings.TrimSpace(strings.TrimPrefix(t, "gtk-icon-theme-name="))
					break
				}
			}
		}
	}
	var themes []string
	seenT := map[string]bool{}
	addT := func(t string) {
		if t != "" && !seenT[t] {
			seenT[t] = true
			themes = append(themes, t)
		}
	}
	addT(theme)
	for _, t := range []string{"hicolor", "Papirus", "Papirus-Dark", "breeze", "breeze-dark", "Adwaita"} {
		addT(t)
	}
	sizes := []string{"48x48", "64x64", "32x32", "128x128", "256x256", "96x96", "scalable", "512x512", "24x24", "22x22", "16x16"}
	categories := []string{"apps", "applications", "categories", "mimetypes", "places", "devices", "status", "legacy"}

	var sig strings.Builder
	sig.WriteString(theme)
	sig.WriteByte('\n')
	sig.WriteString(strings.Join(roots, ":"))
	for _, r := range roots {
		if st, err := os.Stat(r); err == nil {
			fmt.Fprintf(&sig, "\n%s:%d", r, st.ModTime().UnixNano())
		}
		for _, t := range themes {
			tp := filepath.Join(r, t)
			if st, err := os.Stat(tp); err == nil {
				fmt.Fprintf(&sig, "\n%s:%d", tp, st.ModTime().UnixNano())
				for _, s := range sizes {
					sp := filepath.Join(tp, s)
					if st2, err2 := os.Stat(sp); err2 == nil {
						fmt.Fprintf(&sig, "\n%s:%d", sp, st2.ModTime().UnixNano())
					}
				}
			}
		}
	}
	sum := sha256.Sum256([]byte(sig.String()))
	sigKey := hex.EncodeToString(sum[:])

	cacheFile := filepath.Join(cacheDir, "icon-files-v1.json")
	lockFile := filepath.Join(cacheDir, "icon-files.lock")

	direct := func(raw string) string {
		if strings.HasPrefix(raw, "/") {
			if isFile(raw) {
				return raw
			}
			return ""
		}
		name, own := raw, ""
		if i := strings.IndexByte(raw, '|'); i >= 0 {
			name, own = raw[:i], raw[i+1:]
		}
		name = strings.TrimSuffix(strings.TrimSuffix(name, ".png"), ".svg")
		for _, ext := range []string{"png", "svg", "xpm"} {
			if own != "" && isDir(own) {
				for _, p := range []string{
					filepath.Join(own, name+"."+ext),
					filepath.Join(own, "hicolor/48x48/apps", name+"."+ext),
				} {
					if isFile(p) {
						return p
					}
				}
			}
			for _, r := range roots {
				for _, t := range themes {
					for _, s := range sizes {
						short := strings.SplitN(s, "x", 2)[0]
						for _, c := range categories {
							p1 := filepath.Join(r, t, s, c, name+"."+ext)
							if isFile(p1) {
								return p1
							}
							p2 := filepath.Join(r, t, c, short, name+"."+ext)
							if isFile(p2) {
								return p2
							}
						}
					}
				}
			}
			for _, d := range dataDirs {
				p := filepath.Join(d, "pixmaps", name+"."+ext)
				if isFile(p) {
					return p
				}
			}
		}
		return ""
	}

	found := map[string]string{}
	withLock(lockFile, func() {
		var disk struct {
			Key   string            `json:"key"`
			Files map[string]string `json:"files"`
		}
		if b, err := os.ReadFile(cacheFile); err == nil && json.Unmarshal(b, &disk) == nil && disk.Key == sigKey && disk.Files != nil {
			found = disk.Files
		}
		var missing []string
		seenName := map[string]bool{}
		for _, n := range names {
			if seenName[n] {
				continue
			}
			seenName[n] = true
			if _, ok := found[n]; !ok {
				f := direct(n)
				found[n] = f
				if f == "" && !strings.HasPrefix(n, "/") {
					missing = append(missing, n)
				}
			}
		}
		if len(missing) > 0 {
			wanted := map[string][]string{}
			var extraRoots []string
			for _, n := range missing {
				base := n
				if i := strings.IndexByte(n, '|'); i >= 0 {
					base = n[:i]
					extraRoots = append(extraRoots, n[i+1:])
				}
				base = strings.TrimSuffix(strings.TrimSuffix(base, ".png"), ".svg")
				for _, ext := range []string{"png", "svg", "xpm"} {
					wanted[base+"."+ext] = append(wanted[base+"."+ext], n)
				}
			}
			walkRoots := append(extraRoots, roots...)
			remaining := len(missing)
			for _, r := range walkRoots {
				if remaining <= 0 {
					break
				}
				seenInode := map[[2]uint64]bool{}
				_ = filepath.WalkDir(r, func(p string, d fs.DirEntry, err error) error {
					if err != nil {
						return nil
					}
					if d.IsDir() {
						if st, serr := os.Stat(p); serr == nil {
							if stat, ok := st.Sys().(*syscall.Stat_t); ok {
								k := [2]uint64{uint64(stat.Dev), uint64(stat.Ino)}
								if seenInode[k] {
									return filepath.SkipDir
								}
								seenInode[k] = true
							}
						}
						rel, rerr := filepath.Rel(r, p)
						if rerr == nil && rel != "." && strings.Count(rel, "/") >= 4 {
							return filepath.SkipDir
						}
						return nil
					}
					if list, ok := wanted[d.Name()]; ok {
						for _, n := range list {
							if found[n] == "" {
								found[n] = p
								remaining--
							}
						}
					}
					return nil
				})
			}
		}
		if b, err := json.Marshal(map[string]any{"key": sigKey, "files": found}); err == nil {
			tmp := cacheFile + ".tmp"
			if os.WriteFile(tmp, b, 0o644) == nil {
				_ = os.Rename(tmp, cacheFile)
			}
		}
	})
	for _, n := range names {
		fmt.Printf("%s\t%s\n", n, found[n])
	}
}

// ---------- Cache & Diagnostics for Settings 7.3 ----------

func cmdCacheStats() map[string]any {
	type entry struct {
		Name    string `json:"name"`
		Scope   string `json:"scope"`
		Size    int64  `json:"size"`
		ModTime int64  `json:"modTime"`
	}
	var items []entry
	var total int64
	ents, _ := os.ReadDir(cacheDir)
	for _, e := range ents {
		fn := e.Name()
		full := filepath.Join(cacheDir, fn)
		var sz int64
		var mt int64
		if st, err := os.Stat(full); err == nil {
			mt = st.ModTime().Unix()
			if st.IsDir() {
				sz, _ = dirSize(full)
			} else {
				sz = st.Size()
			}
		}
		total += sz
		scope := "inne"
		switch {
		case strings.HasPrefix(fn, "cat-") || fn == "arch-appstream" || fn == "featured.json" || fn == "arch-popularity.json" || strings.HasPrefix(fn, "flathub-") || strings.HasPrefix(fn, "appimage-feed"):
			scope = "catalog"
		case strings.HasPrefix(fn, "games-"):
			scope = "games"
		case strings.HasPrefix(fn, "icon-"):
			scope = "icons"
		case fn == "downloads" || fn == "deb" || fn == "debbuild" || fn == "rpmbuild":
			scope = "downloads"
		case strings.HasPrefix(fn, "tasks"):
			scope = "tasks"
		}
		items = append(items, entry{Name: fn, Scope: scope, Size: sz, ModTime: mt})
	}
	sort.Slice(items, func(i, j int) bool { return items[i].Size > items[j].Size })
	return map[string]any{"dir": cacheDir, "total": total, "entries": items}
}

func cmdClearCache(scope string) map[string]any {
	switch scope {
	case "all":
		clearStoreCacheFiles("store")
	case "catalog", "games", "icons", "downloads":
		clearStoreCacheFiles(scope)
	case "tasks":
		_, _ = cmdClear()
	default:
		return map[string]any{"ok": false, "error": "nieznany zakres: " + scope}
	}
	return map[string]any{"ok": true, "scope": scope}
}

func toolVersion(bin string, args ...string) string {
	if !hasBin(bin) {
		return ""
	}
	rc, o, e := runCmd(5*time.Second, nil, bin, args...)
	txt := strings.TrimSpace(o)
	if txt == "" {
		txt = strings.TrimSpace(e)
	}
	if rc == 127 || txt == "" {
		return "zainstalowany"
	}
	if i := strings.Index(txt, "Pacman v"); i >= 0 {
		return strings.SplitN(strings.TrimSpace(txt[i:]), "\n", 2)[0]
	}
	return strings.SplitN(txt, "\n", 2)[0]
}

func cmdDiagnostics() map[string]any {
	d := detectDistro()
	st := cmdStatus()
	pmTool := map[string]any{"name": d.NativeLabel, "ok": d.NativePM != "none", "version": ""}
	switch d.NativePM {
	case "arch":
		pmTool["version"] = toolVersion("pacman", "--version")
	case "apt":
		pmTool["version"] = toolVersion("apt-get", "--version")
	case "dnf":
		pmTool["version"] = toolVersion(dnfBin(), "--version")
	case "zypper":
		pmTool["version"] = toolVersion("zypper", "--version")
	case "nix":
		if hasBin("nix") {
			pmTool["version"] = toolVersion("nix", "--version")
		} else {
			pmTool["version"] = toolVersion("nix-env", "--version")
		}
	case "portage":
		pmTool["version"] = toolVersion("emerge", "--version")
	case "xbps":
		pmTool["version"] = toolVersion("xbps-query", "--version")
	case "apk":
		pmTool["version"] = toolVersion("apk", "--version")
	case "eopkg":
		pmTool["version"] = toolVersion("eopkg", "--version")
	}
	tools := []map[string]any{
		{"name": "Quickshell", "ok": boolFromMap(st, "hasQuickshell"), "version": toolVersion("qs", "--version")},
		pmTool,
	}
	if d.SupportsAUR {
		tools = append(tools, map[string]any{"name": "AUR helper", "ok": boolFromMap(st, "yay"), "version": strFromMap(st, "aurHelper")})
	}
	tools = append(tools,
		map[string]any{"name": "Flatpak", "ok": boolFromMap(st, "flatpak"), "version": toolVersion("flatpak", "--version")},
		map[string]any{"name": "Wine", "ok": boolFromMap(st, "wine"), "version": toolVersion("wine", "--version")},
		map[string]any{"name": "sudo + askpass.sh", "ok": boolFromMap(st, "hasSudo") && boolFromMap(st, "hasAskpass"), "version": filepath.Join(exeDir, "askpass.sh")},
		map[string]any{"name": "matugen", "ok": boolFromMap(st, "hasMatugen"), "version": toolVersion("matugen", "--version")},
		map[string]any{"name": "djxl (ikony Arch)", "ok": boolFromMap(st, "hasDjxl"), "version": toolVersion("djxl", "--version")},
		map[string]any{"name": "gio (Kosz/uruchamianie)", "ok": boolFromMap(st, "hasGio"), "version": toolVersion("gio", "version")},
		map[string]any{"name": "zenity / kdialog", "ok": boolFromMap(st, "hasZenity") || boolFromMap(st, "hasKdialog"), "version": ""},
		map[string]any{"name": "wl-copy", "ok": boolFromMap(st, "hasWlCopy"), "version": ""},
		map[string]any{"name": "fuse2", "ok": boolFromMap(st, "fuse2"), "version": ""},
	)
	return map[string]any{
		"version":    kstoreVersion,
		"backend":    "go",
		"goVersion":  runtime.Version(),
		"arch":       runtime.GOARCH,
		"os":         runtime.GOOS,
		"distro":     d,
		"exeDir":     exeDir,
		"cacheDir":   cacheDir,
		"settings":   settingsPath,
		"repo":       selfRepo,
		"repoConfig": boolFromMap(st, "repoConfigured"),
		"pacmanLock": boolFromMap(st, "pacmanLocked"),
		"tools":      tools,
		"checkedAt":  time.Now().Unix(),
	}
}
