package main

import (
	"bufio"
	"bytes"
	"context"
	"fmt"
	"io"
	"os/exec"
	"regexp"
	"sort"
	"strings"
	"sync"
	"time"
)

type AppItem struct {
	Source     string   `json:"source"`
	ID         string   `json:"id"`
	Name       string   `json:"name"`
	Summary    string   `json:"summary"`
	Version    string   `json:"version"`
	OldVersion string   `json:"oldVersion,omitempty"`
	Cats       []string `json:"cats,omitempty"`
	Developer  string   `json:"developer,omitempty"`
	URL        string   `json:"url,omitempty"`
	Installed  bool     `json:"installed"`
	Stars      int      `json:"stars,omitempty"`
	Command    string   `json:"command,omitempty"`
	Kind       string   `json:"kind,omitempty"`
	Path       string   `json:"path,omitempty"`
	Size       int64    `json:"size,omitempty"`
}

var reSafePkgID = regexp.MustCompile(`^[A-Za-z0-9._+\-/]+$`)
var reAnsi = regexp.MustCompile(`\x1b\[[0-9;?]*[A-Za-z]|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)`)
var rePct = regexp.MustCompile(`(\d{1,3})\s*%`)

func validPkgID(id string) bool {
	return id != "" && len(id) <= 160 && !strings.HasPrefix(id, "-") && reSafePkgID.MatchString(id)
}

func hasBin(name string) bool {
	_, err := exec.LookPath(name)
	return err == nil
}

func runQuiet(ctx context.Context, timeout time.Duration, name string, args ...string) (int, string, string) {
	if timeout <= 0 {
		timeout = 30 * time.Second
	}
	cctx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()
	cmd := exec.CommandContext(cctx, name, args...)
	hideCmdWindow(cmd)
	var outBuf, errBuf bytes.Buffer
	cmd.Stdout = &outBuf
	cmd.Stderr = &errBuf
	err := cmd.Run()
	if err == nil {
		return 0, outBuf.String(), errBuf.String()
	}
	if ee, ok := err.(*exec.ExitError); ok {
		return ee.ExitCode(), outBuf.String(), errBuf.String()
	}
	return 127, outBuf.String(), err.Error()
}

func runStreamCmd(ctx context.Context, onLine func(string), name string, args ...string) int {
	cmd := exec.CommandContext(ctx, name, args...)
	hideCmdWindow(cmd)
	pr, pw := io.Pipe()
	cmd.Stdout = pw
	cmd.Stderr = pw
	if err := cmd.Start(); err != nil {
		onLine("BŁĄD: " + err.Error())
		return 127
	}
	done := make(chan struct{})
	go func() {
		defer close(done)
		sc := bufio.NewScanner(pr)
		sc.Buffer(make([]byte, 32<<10), 512<<10)
		sc.Split(func(data []byte, atEOF bool) (int, []byte, error) {
			for i, b := range data {
				if b == '\n' || b == '\r' {
					return i + 1, data[:i], nil
				}
			}
			if atEOF && len(data) > 0 {
				return len(data), data, nil
			}
			return 0, nil, nil
		})
		for sc.Scan() {
			clean := strings.TrimSpace(reAnsi.ReplaceAllString(sc.Text(), ""))
			if clean != "" {
				onLine(clean)
			}
		}
	}()
	err := cmd.Wait()
	_ = pw.Close()
	<-done
	if err == nil {
		return 0
	}
	if ee, ok := err.(*exec.ExitError); ok {
		return ee.ExitCode()
	}
	return 1
}

type ManagerStatus struct {
	Winget        bool   `json:"winget"`
	WingetVersion string `json:"wingetVersion,omitempty"`
	Scoop         bool   `json:"scoop"`
	ScoopVersion  string `json:"scoopVersion,omitempty"`
	Choco         bool   `json:"choco"`
	ChocoVersion  string `json:"chocoVersion,omitempty"`
	Admin         bool   `json:"admin"`
	OS            any    `json:"os"`
}

func detectManagers(ctx context.Context) ManagerStatus {
	st := ManagerStatus{
		Admin: isAdmin(),
		OS:    winPlatformInfo(),
	}
	var wg sync.WaitGroup
	if hasBin("winget") {
		st.Winget = true
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, o, _ := runQuiet(ctx, 8*time.Second, "winget", "--version")
			st.WingetVersion = firstLine(o)
		}()
	}
	if hasBin("scoop") {
		st.Scoop = true
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, o, _ := runQuiet(ctx, 8*time.Second, "scoop", "--version")
			st.ScoopVersion = firstLine(o)
		}()
	}
	if hasBin("choco") {
		st.Choco = true
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, o, _ := runQuiet(ctx, 8*time.Second, "choco", "--version")
			st.ChocoVersion = firstLine(o)
		}()
	}
	wg.Wait()
	return st
}

func firstLine(s string) string {
	for _, ln := range strings.Split(s, "\n") {
		ln = strings.TrimSpace(ln)
		if ln != "" {
			return ln
		}
	}
	return ""
}

// ---------- Parsers (pure functions for unit tests) ----------

// parseWingetTable parsuje tabele `winget search`, `winget list` i `winget upgrade`.
func parseWingetTable(output string, mode string) []AppItem {
	lines := strings.Split(output, "\n")
	sepIdx := -1
	for i, raw := range lines {
		t := strings.TrimSpace(raw)
		if len(t) >= 10 && strings.Trim(t, "-") == "" && i > 0 {
			sepIdx = i
			break
		}
	}
	if sepIdx <= 0 {
		return []AppItem{}
	}
	header := lines[sepIdx-1]
	colPos := func(names ...string) int {
		lh := strings.ToLower(header)
		for _, n := range names {
			if idx := strings.Index(lh, strings.ToLower(n)); idx >= 0 {
				return idx
			}
		}
		return -1
	}

	type col struct {
		key string
		pos int
	}
	var cols []col
	add := func(k string, names ...string) {
		if p := colPos(names...); p >= 0 {
			cols = append(cols, col{k, p})
		}
	}
	add("name", "Name", "Nazwa")
	add("id", "Id", "Identyfikator")
	add("version", "Version", "Wersja")
	add("available", "Available", "Dostępne")
	add("match", "Match", "Dopasowanie")
	add("source", "Source", "Źródło")
	if len(cols) < 2 {
		return []AppItem{}
	}
	sort.Slice(cols, func(i, j int) bool { return cols[i].pos < cols[j].pos })

	sliceCol := func(line string, idx int) string {
		r := []rune(line)
		start := cols[idx].pos
		if start >= len(r) {
			return ""
		}
		end := len(r)
		if idx+1 < len(cols) && cols[idx+1].pos < end {
			end = cols[idx+1].pos
		}
		return strings.TrimSpace(string(r[start:end]))
	}

	// Align column offsets using rune index rather than byte index.
	for i := range cols {
		bytePrefix := header[:cols[i].pos]
		cols[i].pos = len([]rune(bytePrefix))
	}

	out := []AppItem{}
	for _, raw := range lines[sepIdx+1:] {
		ln := strings.TrimRight(raw, "\r")
		t := strings.TrimSpace(ln)
		if t == "" || strings.HasPrefix(t, "<") || strings.Contains(t, "upgrades available") || strings.Contains(t, "dostępne uaktualnienia") || strings.HasPrefix(t, "The following packages") {
			continue
		}
		fields := map[string]string{}
		for i, c := range cols {
			fields[c.key] = sliceCol(ln, i)
		}
		id := fields["id"]
		name := fields["name"]
		if id == "" || strings.Contains(id, " ") {
			continue
		}
		if name == "" {
			name = id
		}
		it := AppItem{
			Source:  "winget",
			ID:      id,
			Name:    name,
			Version: fields["version"],
			Command: "winget install --id " + id + " -e",
		}
		switch mode {
		case "installed":
			it.Installed = true
			if fields["available"] != "" {
				it.OldVersion = fields["version"]
				it.Version = fields["available"]
			}
		case "updates":
			if fields["available"] == "" {
				continue
			}
			it.Installed = true
			it.OldVersion = fields["version"]
			it.Version = fields["available"]
		default:
			if m := fields["match"]; m != "" {
				it.Summary = m
			}
		}
		out = append(out, it)
	}
	return out
}

func parseScoopList(output string) []AppItem {
	out := []AppItem{}
	for _, raw := range strings.Split(output, "\n") {
		ln := strings.TrimSpace(raw)
		if ln == "" || strings.HasPrefix(ln, "Installed apps") || strings.HasPrefix(ln, "Name") || strings.HasPrefix(ln, "----") {
			continue
		}
		f := strings.Fields(ln)
		if len(f) < 2 || !validPkgID(f[0]) {
			continue
		}
		bucket := ""
		if len(f) >= 3 && !strings.HasPrefix(f[2], "[") {
			bucket = f[2]
		}
		it := AppItem{
			Source:    "scoop",
			ID:        f[0],
			Name:      f[0],
			Version:   f[1],
			Developer: bucket,
			Installed: true,
			Command:   "scoop install " + f[0],
		}
		out = append(out, it)
	}
	return out
}

func parseScoopSearch(output string) []AppItem {
	out := []AppItem{}
	re := regexp.MustCompile(`^([A-Za-z0-9._-]+)\s+\(([^)]+)\)`)
	for _, raw := range strings.Split(output, "\n") {
		ln := strings.TrimSpace(raw)
		if m := re.FindStringSubmatch(ln); m != nil {
			out = append(out, AppItem{
				Source:  "scoop",
				ID:      m[1],
				Name:    m[1],
				Version: m[2],
				Command: "scoop install " + m[1],
			})
		}
	}
	return out
}

func parseScoopStatus(output string) []AppItem {
	out := []AppItem{}
	lines := strings.Split(output, "\n")
	sep := false
	for _, raw := range lines {
		ln := strings.TrimSpace(raw)
		if strings.HasPrefix(ln, "----") {
			sep = true
			continue
		}
		if !sep || ln == "" {
			continue
		}
		f := strings.Fields(ln)
		if len(f) >= 3 && validPkgID(f[0]) {
			out = append(out, AppItem{
				Source:     "scoop",
				ID:         f[0],
				Name:       f[0],
				OldVersion: f[1],
				Version:    f[2],
				Installed:  true,
				Command:    "scoop update " + f[0],
			})
		}
	}
	return out
}

func parseChocoPipes(output string, mode string) []AppItem {
	out := []AppItem{}
	for _, raw := range strings.Split(output, "\n") {
		ln := strings.TrimSpace(raw)
		if ln == "" || !strings.Contains(ln, "|") {
			continue
		}
		p := strings.Split(ln, "|")
		id := strings.TrimSpace(p[0])
		if !validPkgID(id) {
			continue
		}
		it := AppItem{
			Source:  "choco",
			ID:      id,
			Name:    id,
			Command: "choco install " + id + " -y",
		}
		switch mode {
		case "updates":
			if len(p) >= 3 {
				it.OldVersion = strings.TrimSpace(p[1])
				it.Version = strings.TrimSpace(p[2])
				it.Installed = true
			} else {
				continue
			}
		case "installed":
			it.Installed = true
			if len(p) >= 2 {
				it.Version = strings.TrimSpace(p[1])
			}
		default:
			if len(p) >= 2 {
				it.Version = strings.TrimSpace(p[1])
			}
		}
		out = append(out, it)
	}
	return out
}

func parseWingetShow(id, output string) map[string]any {
	fields := [][]string{}
	desc := ""
	hp := ""
	name := id
	for _, raw := range strings.Split(output, "\n") {
		if strings.HasPrefix(raw, "Found ") {
			n := strings.TrimPrefix(raw, "Found ")
			if i := strings.Index(n, " ["); i > 0 {
				name = strings.TrimSpace(n[:i])
			}
			continue
		}
		if i := strings.IndexByte(raw, ':'); i > 0 && !strings.HasPrefix(raw, "  ") {
			k := strings.TrimSpace(raw[:i])
			v := strings.TrimSpace(raw[i+1:])
			if v == "" {
				continue
			}
			switch k {
			case "Version", "Wersja":
				fields = append(fields, []string{"Wersja", v})
			case "Publisher", "Wydawca":
				fields = append(fields, []string{"Wydawca", v})
			case "License", "Licencja":
				fields = append(fields, []string{"Licencja", v})
			case "Description", "Opis":
				desc = v
			case "Homepage", "Strona główna", "Publisher Url":
				if hp == "" {
					hp = v
				}
			case "Installer Type":
				fields = append(fields, []string{"Typ instalatora", v})
			}
		}
	}
	return map[string]any{
		"source":   "winget",
		"id":       id,
		"name":     name,
		"summary":  desc,
		"homepage": hp,
		"fields":   fields,
		"command":  "winget install --id " + id + " -e",
	}
}

// ---------- High-level operations ----------

func searchManagers(ctx context.Context, source, query string) ([]AppItem, string) {
	q := strings.TrimSpace(query)
	if q == "" {
		return []AppItem{}, ""
	}
	switch source {
	case "winget":
		if !hasBin("winget") {
			return []AppItem{}, "winget nie jest zainstalowany"
		}
		rc, o, e := runQuiet(ctx, 35*time.Second, "winget", "search", "--query", q, "--count", "40", "--accept-source-agreements")
		items := parseWingetTable(o, "search")
		if rc != 0 && len(items) == 0 {
			return items, strings.TrimSpace(e)
		}
		return items, ""
	case "scoop":
		if !hasBin("scoop") {
			return []AppItem{}, "Scoop nie jest zainstalowany"
		}
		_, o, _ := runQuiet(ctx, 30*time.Second, "scoop", "search", q)
		return parseScoopSearch(o), ""
	case "choco":
		if !hasBin("choco") {
			return []AppItem{}, "Chocolatey nie jest zainstalowany"
		}
		_, o, _ := runQuiet(ctx, 35*time.Second, "choco", "search", q, "--limit-output", "--page-size=40")
		return parseChocoPipes(o, "search"), ""
	case "github":
		items, err := searchGitHubWindows(ctx, q)
		if err != nil {
			return []AppItem{}, err.Error()
		}
		return items, ""
	default:
		return []AppItem{}, "nieznane źródło"
	}
}

func installedAll(ctx context.Context) (map[string][]AppItem, map[string]string) {
	out := map[string][]AppItem{
		"winget": {},
		"scoop":  {},
		"choco":  {},
	}
	errs := map[string]string{}
	var mu sync.Mutex
	var wg sync.WaitGroup
	if hasBin("winget") {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, o, _ := runQuiet(ctx, 40*time.Second, "winget", "list", "--accept-source-agreements")
			items := parseWingetTable(o, "installed")
			mu.Lock()
			out["winget"] = items
			mu.Unlock()
		}()
	}
	if hasBin("scoop") {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, o, _ := runQuiet(ctx, 25*time.Second, "scoop", "list")
			items := parseScoopList(o)
			mu.Lock()
			out["scoop"] = items
			mu.Unlock()
		}()
	}
	if hasBin("choco") {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, o, _ := runQuiet(ctx, 30*time.Second, "choco", "list", "--local-only", "--limit-output")
			items := parseChocoPipes(o, "installed")
			mu.Lock()
			out["choco"] = items
			mu.Unlock()
		}()
	}
	wg.Wait()
	return out, errs
}

func updatesAll(ctx context.Context) (map[string][]AppItem, map[string]string) {
	out := map[string][]AppItem{
		"winget": {},
		"scoop":  {},
		"choco":  {},
	}
	errs := map[string]string{}
	var mu sync.Mutex
	var wg sync.WaitGroup
	if hasBin("winget") {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, o, _ := runQuiet(ctx, 50*time.Second, "winget", "upgrade", "--accept-source-agreements")
			items := parseWingetTable(o, "updates")
			mu.Lock()
			out["winget"] = items
			mu.Unlock()
		}()
	}
	if hasBin("scoop") {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, o, _ := runQuiet(ctx, 35*time.Second, "scoop", "status")
			items := parseScoopStatus(o)
			mu.Lock()
			out["scoop"] = items
			mu.Unlock()
		}()
	}
	if hasBin("choco") {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, o, _ := runQuiet(ctx, 40*time.Second, "choco", "outdated", "-r")
			items := parseChocoPipes(o, "updates")
			mu.Lock()
			out["choco"] = items
			mu.Unlock()
		}()
	}
	wg.Wait()
	return out, errs
}

func packageDetails(ctx context.Context, source, id string) map[string]any {
	if source == "winget" && hasBin("winget") && validPkgID(id) {
		_, o, _ := runQuiet(ctx, 20*time.Second, "winget", "show", "--id", id, "-e", "--accept-source-agreements")
		d := parseWingetShow(id, o)
		if cur := lookupCurated(id); cur != nil {
			if strOf(d, "summary") == "" {
				d["summary"] = cur.Summary
			}
			if strOf(d, "name") == id {
				d["name"] = cur.Name
			}
		}
		return d
	}
	if source == "github" {
		return githubDetails(ctx, id)
	}
	if cur := lookupCurated(id); cur != nil {
		return map[string]any{
			"source":  cur.Source,
			"id":      cur.ID,
			"name":    cur.Name,
			"summary": cur.Summary,
			"fields":  [][]string{{"Wydawca", cur.Developer}, {"Źródło", cur.Source}},
			"command": cur.Command,
		}
	}
	return map[string]any{
		"source":  source,
		"id":      id,
		"name":    id,
		"summary": "",
		"fields":  [][]string{{"Źródło", source}, {"ID", id}},
		"command": managerCommandHint(source, id),
	}
}

func managerCommandHint(source, id string) string {
	switch source {
	case "winget":
		return "winget install --id " + id + " -e"
	case "scoop":
		return "scoop install " + id
	case "choco":
		return "choco install " + id + " -y"
	default:
		return id
	}
}

func runManagerAction(ctx context.Context, source, action, id string, onLine func(string)) error {
	if !osSupportsNativeInstall() && source != "github" {
		return fmt.Errorf("operacja %s/%s wymaga systemu Windows (aktualny podgląd działa poza Windows)", source, action)
	}
	if action != "updateall" && !validPkgID(id) {
		return fmt.Errorf("nieprawidłowy identyfikator pakietu: %s", id)
	}
	var bin string
	var args []string
	switch source + "/" + action {
	case "winget/install":
		bin, args = "winget", []string{"install", "--id", id, "-e", "--silent", "--accept-package-agreements", "--accept-source-agreements"}
	case "winget/remove":
		bin, args = "winget", []string{"uninstall", "--id", id, "-e", "--silent", "--accept-source-agreements"}
	case "winget/update":
		bin, args = "winget", []string{"upgrade", "--id", id, "-e", "--silent", "--accept-package-agreements", "--accept-source-agreements"}
	case "winget/updateall":
		bin, args = "winget", []string{"upgrade", "--all", "--silent", "--accept-package-agreements", "--accept-source-agreements"}
	case "scoop/install":
		bin, args = "scoop", []string{"install", id}
	case "scoop/remove":
		bin, args = "scoop", []string{"uninstall", id}
	case "scoop/update":
		bin, args = "scoop", []string{"update", id}
	case "scoop/updateall":
		bin, args = "scoop", []string{"update", "*"}
	case "choco/install":
		bin, args = "choco", []string{"install", id, "-y"}
	case "choco/remove":
		bin, args = "choco", []string{"uninstall", id, "-y"}
	case "choco/update":
		bin, args = "choco", []string{"upgrade", id, "-y"}
	case "choco/updateall":
		bin, args = "choco", []string{"upgrade", "all", "-y"}
	default:
		return fmt.Errorf("nieobsługiwana operacja: %s/%s", source, action)
	}
	if !hasBin(bin) {
		return fmt.Errorf("brak narzędzia %s w systemie", bin)
	}
	rc := runStreamCmd(ctx, onLine, bin, args...)
	if rc != 0 {
		return fmt.Errorf("%s zakończył się kodem %d", bin, rc)
	}
	return nil
}

func strOf(m map[string]any, k string) string {
	if s, ok := m[k].(string); ok {
		return s
	}
	return ""
}
