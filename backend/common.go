package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
)

const (
	kstoreVersion = "7.3.1"
	feedURL       = "https://appimage.github.io/feed.json"
	appImageDBURL = "https://appimage.github.io/database/"
	listLimit     = 60
)

var (
	homeDir      = mustHome()
	exeDir       = mustExeDir()
	configHome   = envOr("XDG_CONFIG_HOME", filepath.Join(homeDir, ".config"))
	cacheHome    = envOr("XDG_CACHE_HOME", filepath.Join(homeDir, ".cache"))
	dataHome     = envOr("XDG_DATA_HOME", filepath.Join(homeDir, ".local/share"))
	cacheDir     = filepath.Join(cacheHome, "kstore")
	appsDir      = filepath.Join(homeDir, "Applications")
	dbPath       = filepath.Join(appsDir, ".kstore.json")
	dbLockPath   = filepath.Join(cacheDir, "apps-db.lock")
	desktopDir   = filepath.Join(dataHome, "applications")
	iconDir      = filepath.Join(dataHome, "icons", "kstore")
	wineDir      = filepath.Join(dataHome, "kstore", "wine")
	dlDir        = filepath.Join(cacheDir, "downloads")
	settingsPath = filepath.Join(configHome, "kstore", "settings.json")
	backupDir    = filepath.Join(configHome, "kstore")
	selfRepo     = envOr("KSTORE_REPO", "RedPands2221/kstore")
	tasksPath    = filepath.Join(cacheDir, "tasks.json")
	tasksLock    = filepath.Join(cacheDir, "tasks.lock")
	workerLock   = filepath.Join(cacheDir, "worker.lock")

	reSlug     = regexp.MustCompile(`[^A-Za-z0-9._-]+`)
	reHTMLTag  = regexp.MustCompile(`<[^>]+>`)
	reHTMLLi   = regexp.MustCompile(`(?i)<li>\s*`)
	reHTMLBlk  = regexp.MustCompile(`(?i)</(p|li|ul|ol|br|div)>`)
	reMultiNL  = regexp.MustCompile(`\n{3,}`)
	reDigits   = regexp.MustCompile(`\d+`)
	reNonAlnum = regexp.MustCompile(`[^a-z0-9]`)
)

func mustHome() string {
	if h, err := os.UserHomeDir(); err == nil && h != "" {
		return h
	}
	return os.Getenv("HOME")
}

func mustExeDir() string {
	if p, err := os.Executable(); err == nil {
		if r, err := filepath.EvalSymlinks(p); err == nil {
			p = r
		}
		return filepath.Dir(p)
	}
	return "."
}

func envOr(k, def string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return def
}

func initEnv() {
	migrateLegacyPaths()
	_ = os.MkdirAll(cacheDir, 0o755)
}

func migrateLegacyPaths() {
	type pair struct {
		src, dst string
		dir      bool
	}
	pairs := []pair{
		{filepath.Join(configHome, "appstore", "settings.json"), settingsPath, false},
		{filepath.Join(appsDir, ".appstore.json"), dbPath, false},
		{filepath.Join(dataHome, "icons", "appstore"), iconDir, true},
		{filepath.Join(dataHome, "appstore", "wine"), wineDir, true},
	}
	for _, p := range pairs {
		if !exists(p.src) || exists(p.dst) {
			continue
		}
		_ = os.MkdirAll(filepath.Dir(p.dst), 0o755)
		if p.dir {
			_ = copyDir(p.src, p.dst)
		} else {
			_ = copyFile(p.src, p.dst)
		}
	}
}

func exists(p string) bool {
	_, err := os.Stat(p)
	return err == nil
}

func isFile(p string) bool {
	st, err := os.Stat(p)
	return err == nil && st.Mode().IsRegular()
}

func isDir(p string) bool {
	st, err := os.Stat(p)
	return err == nil && st.IsDir()
}

func copyFile(src, dst string) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	if err := os.MkdirAll(filepath.Dir(dst), 0o755); err != nil {
		return err
	}
	out, err := os.Create(dst)
	if err != nil {
		return err
	}
	defer out.Close()
	if _, err := io.Copy(out, in); err != nil {
		return err
	}
	if st, err := os.Stat(src); err == nil {
		_ = os.Chmod(dst, st.Mode().Perm())
	}
	return out.Close()
}

func copyDir(src, dst string) error {
	return filepath.WalkDir(src, func(path string, d os.DirEntry, err error) error {
		if err != nil {
			return nil
		}
		rel, err := filepath.Rel(src, path)
		if err != nil {
			return nil
		}
		target := filepath.Join(dst, rel)
		if d.IsDir() {
			return os.MkdirAll(target, 0o755)
		}
		if d.Type().IsRegular() {
			return copyFile(path, target)
		}
		return nil
	})
}

func outJSON(v any) {
	enc := json.NewEncoder(os.Stdout)
	enc.SetEscapeHTML(false)
	_ = enc.Encode(v)
}

func outResult(v any) {
	b, _ := json.Marshal(v)
	say("RESULT " + string(b))
}

func stepMsg(msg string) {
	fmt.Fprintf(os.Stderr, "STEP %s\n", msg)
}

func envWithLC(base []string) []string {
	out := make([]string, 0, len(base)+1)
	replaced := false
	for _, kv := range base {
		if strings.HasPrefix(kv, "LC_ALL=") {
			out = append(out, "LC_ALL=C")
			replaced = true
		} else {
			out = append(out, kv)
		}
	}
	if !replaced {
		out = append(out, "LC_ALL=C")
	}
	return ensureEnv(out)
}

func runCmd(timeout time.Duration, env []string, name string, args ...string) (int, string, string) {
	ctx := context.Background()
	var cancel context.CancelFunc
	if timeout > 0 {
		ctx, cancel = context.WithTimeout(ctx, timeout)
		defer cancel()
	}
	c := exec.CommandContext(ctx, name, args...)
	if env == nil {
		c.Env = envWithLC(os.Environ())
	} else {
		c.Env = env
	}
	var stdout, stderr bytes.Buffer
	c.Stdout = &stdout
	c.Stderr = &stderr
	err := c.Run()
	if err == nil {
		return 0, stdout.String(), stderr.String()
	}
	if errors.Is(ctx.Err(), context.DeadlineExceeded) {
		return 124, stdout.String(), "przekroczono limit czasu"
	}
	var ee *exec.ExitError
	if errors.As(err, &ee) {
		return ee.ExitCode(), stdout.String(), stderr.String()
	}
	return 127, stdout.String(), err.Error()
}

func runStream(env []string, cwd string, name string, args ...string) int {
	c := exec.Command(name, args...)
	if env != nil {
		c.Env = env
	} else {
		c.Env = ensureEnv(os.Environ())
	}
	if cwd != "" {
		c.Dir = cwd
	}
	c.Stdout = os.Stdout
	c.Stderr = os.Stdout
	if err := c.Run(); err != nil {
		var ee *exec.ExitError
		if errors.As(err, &ee) {
			return ee.ExitCode()
		}
		return 1
	}
	return 0
}

func httpBytes(url string, body any, headers map[string]string, timeout time.Duration) ([]byte, error) {
	if timeout <= 0 {
		timeout = 20 * time.Second
	}
	var payload []byte
	method := http.MethodGet
	if body != nil {
		method = http.MethodPost
		var err error
		if b, ok := body.([]byte); ok {
			payload = b
		} else {
			payload, err = json.Marshal(body)
			if err != nil {
				return nil, err
			}
		}
	}
	var lastErr error
	for attempt := 0; attempt < 3; attempt++ {
		if attempt > 0 {
			time.Sleep(time.Duration(1500*attempt) * time.Millisecond)
		}
		ctx, cancel := context.WithTimeout(context.Background(), timeout)
		var rd io.Reader
		if payload != nil {
			rd = bytes.NewReader(payload)
		}
		req, err := http.NewRequestWithContext(ctx, method, url, rd)
		if err != nil {
			cancel()
			return nil, err
		}
		req.Header.Set("User-Agent", userAgent)
		if body != nil {
			req.Header.Set("Content-Type", "application/json")
		}
		for k, v := range headers {
			req.Header.Set(k, v)
		}
		resp, err := httpClient.Do(req)
		if err != nil {
			cancel()
			lastErr = err
			continue
		}
		data, rerr := io.ReadAll(resp.Body)
		resp.Body.Close()
		cancel()
		if resp.StatusCode >= 400 {
			lastErr = httpErr{resp.StatusCode}
			if resp.StatusCode < 500 && resp.StatusCode != 429 {
				return nil, lastErr
			}
			continue
		}
		if rerr != nil {
			lastErr = rerr
			continue
		}
		return data, nil
	}
	return nil, lastErr
}

func httpJSON(url string, body any, headers map[string]string, timeout time.Duration, out any) error {
	b, err := httpBytes(url, body, headers, timeout)
	if err != nil {
		return err
	}
	return json.Unmarshal(b, out)
}

func cachedLoad[T any](name string, maxAge time.Duration, force bool, fn func() (T, error)) (T, error) {
	var zero T
	path := filepath.Join(cacheDir, name)
	if !force {
		if st, err := os.Stat(path); err == nil && time.Since(st.ModTime()) < maxAge {
			if b, rerr := os.ReadFile(path); rerr == nil {
				var v T
				if json.Unmarshal(b, &v) == nil {
					return v, nil
				}
			}
		}
	}
	v, err := fn()
	if err != nil {
		if b, rerr := os.ReadFile(path); rerr == nil {
			var stale T
			if json.Unmarshal(b, &stale) == nil {
				return stale, nil
			}
		}
		return zero, err
	}
	if b, merr := json.Marshal(v); merr == nil {
		tmp := path + ".tmp"
		if os.WriteFile(tmp, b, 0o644) == nil {
			_ = os.Rename(tmp, path)
		}
	}
	return v, nil
}

func hasBin(name string) bool {
	_, err := exec.LookPath(name)
	return err == nil
}

func aurHelper() string {
	for _, h := range []string{"yay", "paru"} {
		if p, err := exec.LookPath(h); err == nil {
			return p
		}
	}
	return ""
}

func aurHelperFlags(helperName string) []string {
	common := []string{"--noconfirm", "--sudo", "sudo", "--sudoflags", "-A", "--removemake", "--cleanafter"}
	if helperName == "paru" {
		return append([]string{"--skipreview"}, common...)
	}
	return append([]string{"--answerclean", "None", "--answerdiff", "None", "--answeredit", "None", "--answerupgrade", "None"}, common...)
}

func elevateCmd(argv []string) ([]string, []string) {
	askpass := filepath.Join(exeDir, "askpass.sh")
	env := ensureEnv(os.Environ())
	if sudoBin, err := exec.LookPath("sudo"); err == nil {
		if st, serr := os.Stat(askpass); serr == nil && st.Mode()&0o111 != 0 {
			return append([]string{sudoBin, "-A"}, argv...), append(env, "SUDO_ASKPASS="+askpass)
		}
	}
	return append([]string{"pkexec"}, argv...), env
}

func newItem(source, id, name, summary, version, icon, iconName string, installed bool) map[string]any {
	return map[string]any{
		"source":    source,
		"id":        id,
		"name":      name,
		"summary":   summary,
		"version":   version,
		"icon":      icon,
		"iconName":  iconName,
		"installed": installed,
	}
}

func rankMaps(items []map[string]any, query string, keyFn func(map[string]any) string) []map[string]any {
	q := strings.ToLower(query)
	score := func(m map[string]any) int {
		n := strings.ToLower(keyFn(m))
		switch {
		case n == q:
			return 0
		case strings.HasPrefix(n, q):
			return 1
		case strings.Contains(n, q):
			return 2
		default:
			return 3
		}
	}
	out := make([]map[string]any, len(items))
	copy(out, items)
	sort.SliceStable(out, func(i, j int) bool {
		return score(out[i]) < score(out[j])
	})
	return out
}

func slug(s string) string {
	r := strings.Trim(reSlug.ReplaceAllString(s, "-"), "-")
	if r == "" {
		return "app"
	}
	return r
}

func normKey(s string) string {
	return reNonAlnum.ReplaceAllString(strings.ToLower(s), "")
}

func desktopEscape(s string) string {
	return strings.TrimSpace(strings.ReplaceAll(strings.ReplaceAll(s, "\r", " "), "\n", " "))
}

func stripHTML(s string) string {
	if s == "" {
		return ""
	}
	s = reHTMLLi.ReplaceAllString(s, "• ")
	s = reHTMLBlk.ReplaceAllString(s, "\n")
	s = reHTMLTag.ReplaceAllString(s, "")
	s = reMultiNL.ReplaceAllString(s, "\n\n")
	lines := strings.Split(s, "\n")
	for i := range lines {
		lines[i] = strings.TrimSpace(lines[i])
	}
	s = strings.Join(lines, "\n")
	repl := strings.NewReplacer("&amp;", "&", "&lt;", "<", "&gt;", ">", "&quot;", `"`, "&#39;", "'", "&nbsp;", " ")
	return strings.TrimSpace(repl.Replace(s))
}

func versionTuple(v string) [4]int {
	var t [4]int
	ms := reDigits.FindAllString(v, 4)
	for i, m := range ms {
		t[i], _ = strconv.Atoi(m)
	}
	return t
}

func versionNewer(candidate, current string) bool {
	a, b := versionTuple(candidate), versionTuple(current)
	for i := 0; i < 4; i++ {
		if a[i] != b[i] {
			return a[i] > b[i]
		}
	}
	return false
}

func parsePacmanInfo(text string) []map[string]string {
	var pkgs []map[string]string
	cur := map[string]string{}
	last := ""
	for _, line := range strings.Split(text, "\n") {
		if strings.TrimSpace(line) == "" {
			if len(cur) > 0 {
				pkgs = append(pkgs, cur)
				cur = map[string]string{}
			}
			last = ""
			continue
		}
		if strings.HasPrefix(line, " ") && last != "" {
			cur[last] += " " + strings.TrimSpace(line)
			continue
		}
		if i := strings.IndexByte(line, ':'); i >= 0 {
			last = strings.TrimSpace(line[:i])
			cur[last] = strings.TrimSpace(line[i+1:])
		}
	}
	if len(cur) > 0 {
		pkgs = append(pkgs, cur)
	}
	return pkgs
}

func pacmanInstalled() map[string]string {
	_, o, _ := runCmd(30*time.Second, nil, "pacman", "-Q")
	res := make(map[string]string, 1500)
	for _, line := range strings.Split(o, "\n") {
		f := strings.Fields(line)
		if len(f) >= 2 {
			res[f[0]] = f[1]
		}
	}
	return res
}

func pacmanForeign() map[string]bool {
	_, o, _ := runCmd(20*time.Second, nil, "pacman", "-Qmq")
	res := map[string]bool{}
	for _, f := range strings.Fields(o) {
		res[f] = true
	}
	return res
}

type flatpakEntry struct {
	Name         string
	Version      string
	Installation string
}

func flatpakInstalled() map[string]flatpakEntry {
	res := map[string]flatpakEntry{}
	if !hasBin("flatpak") {
		return res
	}
	_, o, _ := runCmd(30*time.Second, nil, "flatpak", "list", "--app", "--columns=application,name,version,installation")
	for _, line := range strings.Split(o, "\n") {
		p := strings.Split(line, "\t")
		if len(p) >= 4 && p[0] != "" {
			res[p[0]] = flatpakEntry{Name: p[1], Version: p[2], Installation: p[3]}
		}
	}
	return res
}

func dbLoad() map[string]map[string]any {
	out := map[string]map[string]any{}
	b, err := os.ReadFile(dbPath)
	if err != nil {
		return out
	}
	_ = json.Unmarshal(b, &out)
	return out
}

func dbSave(db map[string]map[string]any) error {
	_ = os.MkdirAll(appsDir, 0o755)
	b, err := json.MarshalIndent(db, "", " ")
	if err != nil {
		return err
	}
	tmp := dbPath + ".tmp"
	if err := os.WriteFile(tmp, b, 0o644); err != nil {
		return err
	}
	return os.Rename(tmp, dbPath)
}

func dbUpdate(fn func(map[string]map[string]any)) error {
	var err error
	withLock(dbLockPath, func() {
		db := dbLoad()
		fn(db)
		err = dbSave(db)
	})
	return err
}

func settingsLoad() map[string]any {
	res := map[string]any{}
	if b, err := os.ReadFile(settingsPath); err == nil {
		_ = json.Unmarshal(b, &res)
	}
	return res
}

func writeDesktop(key, name, comment, execPath, icon string, categories []string) string {
	_ = os.MkdirAll(desktopDir, 0o755)
	path := filepath.Join(desktopDir, "appimage-"+slug(key)+".desktop")
	runner := filepath.Join(exeDir, "run-appimage.sh")
	var cats []string
	for _, c := range categories {
		if strings.TrimSpace(c) != "" {
			cats = append(cats, strings.TrimSpace(c))
		}
	}
	catStr := "Utility;"
	if len(cats) > 0 {
		catStr = strings.Join(cats, ";") + ";"
	}
	var sb strings.Builder
	sb.WriteString("[Desktop Entry]\nType=Application\n")
	sb.WriteString("Name=" + desktopEscape(name) + "\n")
	if comment != "" {
		c := desktopEscape(comment)
		if len([]rune(c)) > 200 {
			c = string([]rune(c)[:200])
		}
		sb.WriteString("Comment=" + c + "\n")
	}
	fmt.Fprintf(&sb, "Exec=\"%s\" \"%s\" %%U\n", runner, execPath)
	sb.WriteString("Icon=" + icon + "\n")
	sb.WriteString("Categories=" + catStr + "\n")
	sb.WriteString("Terminal=false\nX-KStore=true\n")
	_ = os.WriteFile(path, []byte(sb.String()), 0o644)
	_, _, _ = runCmd(15*time.Second, nil, "update-desktop-database", desktopDir)
	return path
}

func terminalCommand(binary string) []string {
	var cands []string
	if env := strings.TrimSpace(os.Getenv("TERMINAL")); env != "" {
		cands = append(cands, env)
	}
	cands = append(cands, "kitty", "alacritty", "foot", "wezterm", "konsole", "gnome-terminal", "xfce4-terminal", "xterm")
	for _, term := range cands {
		p, err := exec.LookPath(term)
		if err != nil {
			continue
		}
		switch filepath.Base(p) {
		case "kitty":
			return []string{p, "--hold", binary}
		case "konsole":
			return []string{p, "--hold", "-e", binary}
		case "alacritty":
			return []string{p, "-e", "sh", "-c", `"$1"; printf "\nNaciśnij Enter…"; read -r _`, "sh", binary}
		case "foot":
			return []string{p, "-H", binary}
		case "wezterm":
			return []string{p, "start", "--always-new-process", "--", "sh", "-c", `"$1"; printf "\nNaciśnij Enter…"; read -r _`, "sh", binary}
		case "gnome-terminal":
			return []string{p, "--", "sh", "-c", `"$1"; printf "\nNaciśnij Enter…"; read -r _`, "sh", binary}
		case "xfce4-terminal":
			return []string{p, "--hold", "-x", binary}
		case "xterm":
			return []string{p, "-hold", "-e", binary}
		default:
			return []string{p, "-e", binary}
		}
	}
	return nil
}

func strFromMap(m map[string]any, k string) string {
	if v, ok := m[k]; ok && v != nil {
		if s, ok := v.(string); ok {
			return s
		}
	}
	return ""
}

func boolFromMap(m map[string]any, k string) bool {
	if v, ok := m[k]; ok && v != nil {
		if b, ok := v.(bool); ok {
			return b
		}
	}
	return false
}

func numFromMap(m map[string]any, k string) float64 {
	if v, ok := m[k]; ok && v != nil {
		switch n := v.(type) {
		case float64:
			return n
		case int:
			return float64(n)
		case int64:
			return float64(n)
		}
	}
	return 0
}

func sliceStr(m map[string]any, k string) []string {
	var out []string
	raw, ok := m[k].([]any)
	if !ok {
		if ss, ok2 := m[k].([]string); ok2 {
			return ss
		}
		return out
	}
	for _, x := range raw {
		if s, ok := x.(string); ok {
			out = append(out, s)
		}
	}
	return out
}

func parseFlags(args []string) (force bool, rest []string) {
	for _, a := range args {
		if a == "--refresh" || a == "--force" {
			force = true
		} else {
			rest = append(rest, a)
		}
	}
	return force, rest
}

func lockPacmanCheck() error {
	if exists("/var/lib/pacman/db.lck") {
		return fmt.Errorf("Inny program używa teraz pacmana – spróbuj za chwilę")
	}
	return nil
}

// withTempFileLock is kept small for per-subsystem locks (e.g. icon cache, arch checkupdates).
var _ = syscall.LOCK_EX
var _ = sync.Mutex{}
