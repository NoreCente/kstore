package main

import (
	"context"
	"encoding/json"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"sort"
	"strconv"
	"strings"
	"time"
)

type Settings struct {
	Mode             string   `json:"mode"`   // auto | dark | light
	Preset           string   `json:"preset"` // default | violet | emerald | amber | rose | nord | graphite
	Accent           string   `json:"accent"`
	BgStyle          string   `json:"bgStyle"`  // glass | tonal | solid
	TabStyle         string   `json:"tabStyle"` // pill | underline | soft
	WindowGradient   bool     `json:"windowGradient"`
	SidebarCollapsed bool     `json:"sidebarCollapsed"`
	Favorites        []string `json:"favorites"`
	Notifications    bool     `json:"notifications"`
	AutoCheck        bool     `json:"autoCheck"`
	ConfirmDelete    bool     `json:"confirmDelete"`
}

func defaultSettings() Settings {
	return Settings{
		Mode:             "dark",
		Preset:           "default",
		Accent:           "#8bb2ff",
		BgStyle:          "glass",
		TabStyle:         "pill",
		WindowGradient:   true,
		SidebarCollapsed: false,
		Favorites:        []string{},
		Notifications:    true,
		AutoCheck:        true,
		ConfirmDelete:    true,
	}
}

func settingsFile() string {
	return filepath.Join(configDataDir(), "settings.json")
}

func loadSettings() Settings {
	st := defaultSettings()
	b, err := os.ReadFile(settingsFile())
	if err == nil {
		_ = json.Unmarshal(b, &st)
	}
	if st.Mode == "" {
		st.Mode = "dark"
	}
	if st.Preset == "" {
		st.Preset = "default"
	}
	if st.Accent == "" {
		st.Accent = "#8bb2ff"
	}
	if st.BgStyle == "" {
		st.BgStyle = "glass"
	}
	if st.TabStyle == "" {
		st.TabStyle = "pill"
	}
	if st.Favorites == nil {
		st.Favorites = []string{}
	}
	return st
}

func saveSettings(st Settings) error {
	p := settingsFile()
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		return err
	}
	b, err := json.MarshalIndent(st, "", "  ")
	if err != nil {
		return err
	}
	return os.WriteFile(p, b, 0o644)
}

// ---------- Cleanup ----------

type CleanupEntry struct {
	Key         string `json:"key"`
	Title       string `json:"title"`
	Description string `json:"description"`
	Bytes       int64  `json:"bytes"`
	Files       int    `json:"files"`
	Destructive bool   `json:"destructive"`
	Available   bool   `json:"available"`
}

func dirSize(root string) (int64, int) {
	if root == "" || !dirExists(root) {
		return 0, 0
	}
	var sz int64
	var cnt int
	_ = filepath.WalkDir(root, func(_ string, d fs.DirEntry, err error) error {
		if err != nil || d.IsDir() {
			return nil
		}
		if info, ierr := d.Info(); ierr == nil && info.Mode().IsRegular() {
			sz += info.Size()
			cnt++
		}
		return nil
	})
	return sz, cnt
}

func getCleanupInfo() []CleanupEntry {
	var entries []CleanupEntry

	// KStore downloads cache
	dlDir := filepath.Join(appDataDir(), "downloads")
	dlSz, dlCnt := dirSize(dlDir)
	entries = append(entries, CleanupEntry{
		Key:         "downloads",
		Title:       "Pobrane instalatory KStore",
		Description: dlDir,
		Bytes:       dlSz,
		Files:       dlCnt,
		Destructive: false,
		Available:   true,
	})

	// Windows %TEMP%
	var tempSz int64
	var tempCnt int
	for _, d := range tempDirs() {
		s, c := dirSize(d)
		tempSz += s
		tempCnt += c
	}
	entries = append(entries, CleanupEntry{
		Key:         "temp",
		Title:       "Pliki tymczasowe (%TEMP%)",
		Description: "Pomija aktualnie używane pliki przez działające programy",
		Bytes:       tempSz,
		Files:       tempCnt,
		Destructive: false,
		Available:   len(tempDirs()) > 0,
	})

	// Winget cache
	var wgSz int64
	var wgCnt int
	for _, d := range wingetCacheDirs() {
		s, c := dirSize(d)
		wgSz += s
		wgCnt += c
	}
	entries = append(entries, CleanupEntry{
		Key:         "winget-cache",
		Title:       "Pamięć podręczna winget",
		Description: "Zapisane instalatory i metadane winget",
		Bytes:       wgSz,
		Files:       wgCnt,
		Destructive: false,
		Available:   hasBin("winget") || wgSz > 0,
	})

	// Scoop cache
	scDir := scoopCacheDir()
	scSz, scCnt := dirSize(scDir)
	entries = append(entries, CleanupEntry{
		Key:         "scoop-cache",
		Title:       "Pamięć podręczna Scoop",
		Description: "Pobrane archiwa instalacji Scoop",
		Bytes:       scSz,
		Files:       scCnt,
		Destructive: false,
		Available:   hasBin("scoop") || scSz > 0,
	})

	// Choco cache
	chDir := chocoCacheDir()
	chSz, chCnt := dirSize(chDir)
	entries = append(entries, CleanupEntry{
		Key:         "choco-cache",
		Title:       "Pamięć podręczna Chocolatey",
		Description: "Tymczasowe pakiety Chocolatey w %TEMP%",
		Bytes:       chSz,
		Files:       chCnt,
		Destructive: false,
		Available:   hasBin("choco") || chSz > 0,
	})

	// Recycle Bin
	rbSz, rbCnt := recycleBinInfo()
	entries = append(entries, CleanupEntry{
		Key:         "recycle-bin",
		Title:       "Kosz Windows",
		Description: "Trwale usuwa zawartość Kosza systemowego",
		Bytes:       rbSz,
		Files:       rbCnt,
		Destructive: true,
		Available:   osSupportsNativeInstall(),
	})

	return entries
}

func runCleanupAction(key string, onLine func(string)) error {
	cleanDir := func(dir string) {
		ents, err := os.ReadDir(dir)
		if err != nil {
			return
		}
		for _, e := range ents {
			_ = os.RemoveAll(filepath.Join(dir, e.Name()))
		}
	}
	switch key {
	case "downloads":
		cleanDir(filepath.Join(appDataDir(), "downloads"))
		onLine("Wyczyszczono pobrane instalatory KStore")
		return nil
	case "temp":
		if !osSupportsNativeInstall() {
			return fmt.Errorf("czyszczenie %%TEMP%% działa wyłącznie na Windows")
		}
		for _, d := range tempDirs() {
			cleanDir(d)
		}
		onLine("Wyczyszczono wolne pliki w %TEMP%")
		return nil
	case "winget-cache":
		for _, d := range wingetCacheDirs() {
			cleanDir(d)
		}
		onLine("Wyczyszczono pamięć podręczną winget")
		return nil
	case "scoop-cache":
		if hasBin("scoop") {
			rc := runStreamCmd(context.Background(), onLine, "scoop", "cache", "rm", "*")
			if rc != 0 {
				return fmt.Errorf("scoop cache rm zakończył się kodem %d", rc)
			}
			return nil
		}
		cleanDir(scoopCacheDir())
		onLine("Wyczyszczono pamięć podręczną Scoop")
		return nil
	case "choco-cache":
		cleanDir(chocoCacheDir())
		onLine("Wyczyszczono pamięć podręczną Chocolatey")
		return nil
	case "recycle-bin":
		if err := clearRecycleBin(); err != nil {
			return err
		}
		onLine("Opróżniono Kosz Windows")
		return nil
	default:
		return fmt.Errorf("nieznane zadanie czyszczenia: %s", key)
	}
}

// ---------- Local Files ----------

func scanLocalInstallers() []AppItem {
	re := regexp.MustCompile(`(?i)\.(exe|msi|msix|msixbundle|appx|zip)$`)
	seen := map[string]bool{}
	var out []AppItem
	for _, d := range userDownloadsDirs() {
		ents, err := os.ReadDir(d)
		if err != nil {
			continue
		}
		for _, e := range ents {
			if e.IsDir() || !re.MatchString(e.Name()) {
				continue
			}
			full := filepath.Join(d, e.Name())
			if seen[full] {
				continue
			}
			seen[full] = true
			info, _ := e.Info()
			var sz int64
			if info != nil {
				sz = info.Size()
			}
			kind := strings.TrimPrefix(strings.ToLower(filepath.Ext(e.Name())), ".")
			out = append(out, AppItem{
				Source:  "file",
				ID:      full,
				Name:    e.Name(),
				Summary: d,
				Kind:    kind,
				Path:    full,
				Size:    sz,
			})
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].Name < out[j].Name })
	if out == nil {
		return []AppItem{}
	}
	return out
}

func installLocalFile(path string, onLine func(string)) error {
	if !fileExists(path) {
		return fmt.Errorf("plik nie istnieje: %s", path)
	}
	kind := strings.TrimPrefix(strings.ToLower(filepath.Ext(path)), ".")
	if kind == "zip" {
		onLine("Otwieram folder z archiwum ZIP…")
		return openFolder(filepath.Dir(path))
	}
	onLine("Uruchamiam instalator " + filepath.Base(path) + "…")
	return launchLocalInstaller(path, kind)
}

// ---------- Backup ----------

type BackupData struct {
	App      string   `json:"app"`
	Platform string   `json:"platform"`
	Version  string   `json:"version"`
	Created  string   `json:"created"`
	Winget   []string `json:"winget"`
	Scoop    []string `json:"scoop"`
	Choco    []string `json:"choco"`
	Settings Settings `json:"settings"`
}

func buildBackup(ctx context.Context) BackupData {
	inst, _ := installedAll(ctx)
	ids := func(items []AppItem) []string {
		res := make([]string, 0, len(items))
		for _, it := range items {
			res = append(res, it.ID)
		}
		sort.Strings(res)
		return res
	}
	return BackupData{
		App:      "KStore Windows",
		Platform: "windows",
		Version:  appVersion,
		Created:  time.Now().Format("2006-01-02 15:04:05"),
		Winget:   ids(inst["winget"]),
		Scoop:    ids(inst["scoop"]),
		Choco:    ids(inst["choco"]),
		Settings: loadSettings(),
	}
}

func diffBackupMissing(ctx context.Context, bk BackupData) []AppItem {
	inst, _ := installedAll(ctx)
	has := map[string]bool{}
	for src, list := range inst {
		for _, it := range list {
			has[src+":"+strings.ToLower(it.ID)] = true
		}
	}
	missing := []AppItem{}
	add := func(src string, ids []string) {
		for _, id := range ids {
			if validPkgID(id) && !has[src+":"+strings.ToLower(id)] {
				missing = append(missing, AppItem{
					Source:  src,
					ID:      id,
					Name:    id,
					Summary: "Z kopii zapasowej (" + src + ")",
					Command: managerCommandHint(src, id),
				})
			}
		}
	}
	add("winget", bk.Winget)
	add("scoop", bk.Scoop)
	add("choco", bk.Choco)
	return missing
}

// ---------- Self-check & Self-update (looks for windows-v* release tags) ----------

var reDigits = regexp.MustCompile(`\d+`)

func versionNewer(candidate, current string) bool {
	tuple := func(v string) [3]int {
		var t [3]int
		ms := reDigits.FindAllString(v, 3)
		for i, m := range ms {
			t[i], _ = strconv.Atoi(m)
		}
		return t
	}
	a, b := tuple(candidate), tuple(current)
	for i := 0; i < 3; i++ {
		if a[i] != b[i] {
			return a[i] > b[i]
		}
	}
	return false
}

type ghReleaseInfo struct {
	TagName     string    `json:"tag_name"`
	Body        string    `json:"body"`
	HTMLURL     string    `json:"html_url"`
	PublishedAt string    `json:"published_at"`
	Assets      []GHAsset `json:"assets"`
}

func pickLatestWindowsRelease(releases []ghReleaseInfo, arch string) (tag, latest, exeURL, exeName, shaURL, notes, htmlURL string, ok bool) {
	wantExe := fmt.Sprintf("kstore-windows-%s.exe", arch)
	wantSha := wantExe + ".sha256"
	bestVer := ""
	for _, r := range releases {
		if !strings.HasPrefix(r.TagName, "windows-v") {
			continue
		}
		ver := strings.TrimPrefix(r.TagName, "windows-v")
		eURL, eName, sURL := "", "", ""
		for _, a := range r.Assets {
			if strings.EqualFold(a.Name, wantExe) {
				eURL, eName = a.BrowserDownloadURL, a.Name
			} else if strings.EqualFold(a.Name, wantSha) {
				sURL = a.BrowserDownloadURL
			}
		}
		if eURL == "" {
			continue
		}
		if bestVer == "" || versionNewer(ver, bestVer) {
			bestVer = ver
			tag = r.TagName
			latest = ver
			exeURL = eURL
			exeName = eName
			shaURL = sURL
			notes = truncateRunes(r.Body, 800)
			htmlURL = r.HTMLURL
			ok = true
		}
	}
	return
}

func checkSelfUpdate(ctx context.Context) map[string]any {
	var releases []ghReleaseInfo
	u := fmt.Sprintf("https://api.github.com/repos/%s/releases?per_page=20", selfRepo)
	if err := httpJSON(ctx, u, map[string]string{"Accept": "application/vnd.github+json"}, 15*time.Second, &releases); err != nil {
		return map[string]any{
			"ok":        false,
			"current":   appVersion,
			"latest":    appVersion,
			"hasUpdate": false,
			"error":     err.Error(),
		}
	}
	tag, latest, exeURL, exeName, shaURL, notes, htmlURL, ok := pickLatestWindowsRelease(releases, runtime.GOARCH)
	if !ok {
		return map[string]any{
			"ok":        true,
			"current":   appVersion,
			"latest":    appVersion,
			"hasUpdate": false,
			"notes":     "Brak nowszego wydania Windows w GitHub Releases",
		}
	}
	return map[string]any{
		"ok":        true,
		"current":   appVersion,
		"latest":    latest,
		"tag":       tag,
		"hasUpdate": versionNewer(latest, appVersion),
		"exeUrl":    exeURL,
		"exeName":   exeName,
		"shaUrl":    shaURL,
		"notes":     notes,
		"htmlUrl":   htmlURL,
	}
}

func runSelfUpdate(ctx context.Context, onLine func(string), onProg func(float64, string)) error {
	if !osSupportsNativeInstall() {
		return fmt.Errorf("auto-aktualizacja binarna działa wyłącznie na Windows")
	}
	onLine("Sprawdzam wydania KStore Windows…")
	info := checkSelfUpdate(ctx)
	if has, _ := info["hasUpdate"].(bool); !has {
		onLine("Masz już najnowszą wersję (" + appVersion + ")")
		return nil
	}
	exeURL := strOf(info, "exeUrl")
	shaURL := strOf(info, "shaUrl")
	self, err := os.Executable()
	if err != nil {
		return err
	}
	tmpNew := self + ".new"
	onLine("Pobieram " + strOf(info, "exeName") + "…")
	if err := downloadFile(ctx, exeURL, tmpNew, onProg); err != nil {
		return err
	}
	if shaURL != "" {
		onLine("Weryfikuję sumę SHA-256…")
		sb, err := httpBytes(ctx, shaURL, nil, 15*time.Second)
		if err != nil {
			_ = os.Remove(tmpNew)
			return fmt.Errorf("błąd pobierania pliku .sha256: %w", err)
		}
		fields := strings.Fields(string(sb))
		if len(fields) > 0 {
			expected := strings.ToLower(fields[0])
			actual, err := fileSHA256(tmpNew)
			if err != nil || actual != expected {
				_ = os.Remove(tmpNew)
				return fmt.Errorf("niezgodna suma SHA-256 pliku aktualizacji")
			}
		}
	}
	old := self + ".old"
	_ = os.Remove(old)
	if err := os.Rename(self, old); err != nil {
		_ = os.Remove(tmpNew)
		return fmt.Errorf("nie udało się podmienić pliku wykonywalnego: %w", err)
	}
	if err := os.Rename(tmpNew, self); err != nil {
		_ = os.Rename(old, self)
		return err
	}
	onLine("Zaktualizowano do " + strOf(info, "latest") + ". Uruchom ponownie KStore.")
	return nil
}

func cleanupOldSelfBinary() {
	if self, err := os.Executable(); err == nil {
		_ = os.Remove(self + ".old")
	}
}
