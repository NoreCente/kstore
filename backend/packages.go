package main

import (
	"fmt"
	"net/url"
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

var reUpdateLine = regexp.MustCompile(`^(\S+) (\S+) -> (\S+)`)

func cmdStatus() map[string]any {
	d := detectDistro()
	var (
		hasFlatpak  bool
		hasFlathub  bool
		hasWine     bool
		hasFuse2    bool
		hasSudo     bool
		hasAskpass  bool
		hasGio      bool
		hasDjxl     bool
		hasMatugen  bool
		hasZenity   bool
		hasKdialog  bool
		hasWlCopy   bool
		hasQs       bool
		helperPath  string
		repoCfg     bool
		pacmanLock  bool
	)
	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		hasFlatpak = hasBin("flatpak")
		if hasFlatpak {
			_, o, _ := runCmd(15*time.Second, nil, "flatpak", "remotes", "--columns=name")
			for _, f := range strings.Fields(o) {
				if f == "flathub" {
					hasFlathub = true
					break
				}
			}
		}
	}()
	go func() {
		defer wg.Done()
		if d.NativePM == "arch" {
			if b, err := os.ReadFile("/etc/pacman.conf"); err == nil {
				repoCfg = strings.Contains(string(b), "\n[kstore]") || strings.HasPrefix(string(b), "[kstore]")
			}
		}
	}()
	if d.SupportsAUR {
		helperPath = aurHelper()
	}
	hasWine = hasBin("wine")
	hasFuse2 = exists("/usr/lib/libfuse.so.2") || exists("/usr/lib64/libfuse.so.2") || exists("/lib/x86_64-linux-gnu/libfuse.so.2")
	hasSudo = hasBin("sudo")
	askpass := filepath.Join(exeDir, "askpass.sh")
	if st, err := os.Stat(askpass); err == nil && st.Mode()&0o111 != 0 {
		hasAskpass = true
	}
	hasGio = hasBin("gio")
	hasDjxl = hasBin("djxl")
	hasMatugen = hasBin("matugen")
	hasZenity = hasBin("zenity")
	hasKdialog = hasBin("kdialog")
	hasWlCopy = hasBin("wl-copy")
	hasQs = hasBin("qs") || hasBin("quickshell")
	if d.NativePM == "arch" {
		pacmanLock = exists("/var/lib/pacman/db.lck")
	}
	wg.Wait()

	aurName := ""
	if helperPath != "" {
		aurName = filepath.Base(helperPath)
	}
	return map[string]any{
		"distro":         d,
		"flatpak":        hasFlatpak,
		"flathub":        hasFlathub,
		"yay":            helperPath != "",
		"aurHelper":      aurName,
		"wine":           hasWine,
		"fuse2":          hasFuse2,
		"pacmanLocked":   pacmanLock,
		"goBackend":      true,
		"backendVersion": kstoreVersion,
		"hasSudo":        hasSudo,
		"hasAskpass":     hasAskpass,
		"hasGio":         hasGio,
		"hasDjxl":        hasDjxl,
		"hasMatugen":     hasMatugen,
		"hasZenity":      hasZenity,
		"hasKdialog":     hasKdialog,
		"hasWlCopy":      hasWlCopy,
		"hasQuickshell":  hasQs,
		"repoConfigured": repoCfg,
		"checkedAt":      time.Now().Unix(),
	}
}

func desktopAppOwners() map[string]bool {
	owners := map[string]bool{}
	files, _ := filepath.Glob("/usr/share/applications/*.desktop")
	if len(files) == 0 {
		return owners
	}
	args := append([]string{"-Qo", "-q"}, files...)
	_, o, _ := runCmd(30*time.Second, nil, "pacman", args...)
	for _, pkg := range strings.Fields(o) {
		owners[pkg] = true
	}
	return owners
}

func cmdInstalled() map[string]any {
	d := detectDistro()
	var (
		foreign  map[string]bool
		explicit map[string]bool
		deskApps map[string]bool
		qiOut    string
		natItems []map[string]any
		natDeps  []map[string]any
		fpInst   map[string]flatpakEntry
		db       map[string]map[string]any
		locAI    []map[string]any
		locDebs  []map[string]any
		locF     []map[string]any
	)
	var wg sync.WaitGroup
	if d.NativePM == "arch" {
		wg.Add(8)
		go func() { defer wg.Done(); foreign = pacmanForeign() }()
		go func() {
			defer wg.Done()
			explicit = map[string]bool{}
			_, o, _ := runCmd(20*time.Second, nil, "pacman", "-Qeq")
			for _, p := range strings.Fields(o) {
				explicit[p] = true
			}
		}()
		go func() { defer wg.Done(); deskApps = desktopAppOwners() }()
		go func() { defer wg.Done(); _, qiOut, _ = runCmd(40*time.Second, nil, "pacman", "-Qi") }()
		go func() { defer wg.Done(); fpInst = flatpakInstalled() }()
		go func() { defer wg.Done(); db = dbLoad() }()
		go func() { defer wg.Done(); locDebs = localDebs() }()
		go func() { defer wg.Done(); locF = localFiles() }()
	} else {
		wg.Add(5)
		go func() { defer wg.Done(); natItems, natDeps = nativeInstalledItems(d) }()
		go func() { defer wg.Done(); fpInst = flatpakInstalled() }()
		go func() { defer wg.Done(); db = dbLoad() }()
		go func() { defer wg.Done(); locDebs = localDebs() }()
		go func() { defer wg.Done(); locF = localFiles() }()
	}
	wg.Wait()

	locAI = localAppImagesWithDB(db)

	res := make([]map[string]any, 0, 420)
	deps := make([]map[string]any, 0, 800)
	if d.NativePM == "arch" {
		for _, p := range parsePacmanInfo(qiOut) {
			n := p["Name"]
			if n == "" {
				continue
			}
			src := "arch"
			if foreign[n] {
				src = "aur"
			}
			isExp := explicit[n]
			isDesk := deskApps[n]
			it := newItem(src, n, n, p["Description"], p["Version"], "", n, true)
			it["size"] = p["Installed Size"]
			it["explicit"] = isExp
			it["desktopApp"] = isDesk
			if isExp || isDesk {
				if !isExp {
					it["asDep"] = true
				}
				res = append(res, it)
			} else {
				it["asDep"] = true
				deps = append(deps, it)
			}
		}
	} else {
		res = append(res, natItems...)
		deps = append(deps, natDeps...)
	}
	for appID, f := range fpInst {
		it := newItem("flatpak", appID, f.Name, "", f.Version, "", appID, true)
		it["installation"] = f.Installation
		res = append(res, it)
	}
	for name, e := range db {
		icon := ""
		if ic := strFromMap(e, "icon"); ic != "" {
			icon = "file://" + ic
		}
		if strings.HasPrefix(name, "github:") {
			id := name[7:]
			nm := strFromMap(e, "name")
			if nm == "" {
				nm = id
			}
			it := newItem("github", id, nm, strFromMap(e, "summary"), strFromMap(e, "tag"), icon, "application-x-executable", true)
			ak := strFromMap(e, "asset_kind")
			if ak == "" {
				ak = "appimage"
			}
			it["kind"] = ak
			res = append(res, it)
			continue
		}
		tp := strFromMap(e, "type")
		if tp == "wine" || tp == "portable" {
			nm := strFromMap(e, "name")
			if nm == "" {
				nm = name
			}
			icName := "application-x-executable"
			if tp == "wine" {
				icName = "wine"
			}
			res = append(res, newItem(tp, name, nm, strFromMap(e, "summary"), strFromMap(e, "tag"), icon, icName, true))
			continue
		}
		it := newItem("appimage", name, name, strFromMap(e, "summary"), strFromMap(e, "tag"), icon, "application-x-executable", true)
		it["local"] = boolFromMap(e, "local")
		res = append(res, it)
	}
	return map[string]any{
		"items":     res,
		"deps":      deps,
		"local":     locAI,
		"debs":      locDebs,
		"files":     locF,
		"updatedAt": time.Now().Unix(),
	}
}

func archUpdates() ([]map[string]any, string) {
	if !hasBin("fakeroot") {
		return []map[string]any{}, "brak fakeroot (base-devel)"
	}
	dbdir := filepath.Join(os.TempDir(), fmt.Sprintf("kstore-db-%d", os.Getuid()))
	_ = os.MkdirAll(filepath.Join(dbdir, "sync"), 0o755)
	local := filepath.Join(dbdir, "local")
	if fi, err := os.Lstat(local); err != nil || fi.Mode()&os.ModeSymlink == 0 {
		_ = os.RemoveAll(local)
		_ = os.Symlink("/var/lib/pacman/local", local)
	}
	lockPath := filepath.Join(dbdir, "kstore.lock")
	var code int
	var stderr string
	withLock(lockPath, func() {
		_ = os.Remove(filepath.Join(dbdir, "db.lck"))
		code, _, stderr = runCmd(180*time.Second, nil, "fakeroot", "--", "pacman", "-Sy", "--disable-sandbox", "--dbpath", dbdir, "--logfile", "/dev/null")
	})
	if code != 0 {
		s := strings.TrimSpace(stderr)
		if len(s) > 300 {
			s = s[len(s)-300:]
		}
		return []map[string]any{}, s
	}
	_, o, _ := runCmd(30*time.Second, nil, "pacman", "-Qu", "--dbpath", dbdir)
	res := []map[string]any{}
	for _, line := range strings.Split(o, "\n") {
		if strings.Contains(line, "[ignored]") {
			continue
		}
		if m := reUpdateLine.FindStringSubmatch(line); m != nil {
			it := newItem("arch", m[1], m[1], "", m[3], "", m[1], true)
			it["oldVersion"] = m[2]
			res = append(res, it)
		}
	}
	return res, ""
}

func aurUpdates() ([]map[string]any, error) {
	foreignMap := pacmanForeign()
	if len(foreignMap) == 0 {
		return []map[string]any{}, nil
	}
	foreign := make([]string, 0, len(foreignMap))
	for k := range foreignMap {
		foreign = append(foreign, k)
	}
	sort.Strings(foreign)
	inst := pacmanInstalled()
	res := []map[string]any{}
	for i := 0; i < len(foreign); i += 100 {
		end := min(i+100, len(foreign))
		params := make([]string, 0, end-i)
		for _, n := range foreign[i:end] {
			params = append(params, "arg[]="+url.QueryEscape(n))
		}
		var d struct {
			Results []struct {
				Name        string `json:"Name"`
				Version     string `json:"Version"`
				Description string `json:"Description"`
			} `json:"results"`
		}
		if err := httpJSON("https://aur.archlinux.org/rpc/v5/info?"+strings.Join(params, "&"), nil, nil, 25*time.Second, &d); err != nil {
			return nil, err
		}
		for _, r := range d.Results {
			old := inst[r.Name]
			if r.Version == "" || r.Version == old {
				continue
			}
			_, o, _ := runCmd(5*time.Second, nil, "vercmp", r.Version, old)
			if cmp, err := strconv.Atoi(strings.TrimSpace(o)); err == nil && cmp > 0 {
				it := newItem("aur", r.Name, r.Name, r.Description, r.Version, "", r.Name, true)
				it["oldVersion"] = old
				res = append(res, it)
			}
		}
	}
	return res, nil
}

func flatpakUpdates() ([]map[string]any, error) {
	if !hasBin("flatpak") {
		return []map[string]any{}, nil
	}
	inst := flatpakInstalled()
	_, o, _ := runCmd(120*time.Second, nil, "flatpak", "remote-ls", "--updates", "--app", "--columns=application,version")
	res := []map[string]any{}
	for _, line := range strings.Split(o, "\n") {
		p := strings.Split(line, "\t")
		if len(p) == 0 || strings.TrimSpace(p[0]) == "" {
			continue
		}
		id := p[0]
		ver := ""
		if len(p) > 1 {
			ver = p[1]
		}
		f := inst[id]
		nm := f.Name
		if nm == "" {
			nm = id
		}
		it := newItem("flatpak", id, nm, "", ver, "", id, true)
		it["oldVersion"] = f.Version
		res = append(res, it)
	}
	return res, nil
}

func appImageUpdates(gh bool) []map[string]any {
	res := []map[string]any{}
	for name, e := range dbLoad() {
		repo := strFromMap(e, "repo")
		if repo == "" || strings.HasPrefix(name, "github:") != gh {
			continue
		}
		tag := ""
		ak := strFromMap(e, "asset_kind")
		if ak != "" && ak != "appimage" {
			if info, err := ghAssets(repo); err == nil {
				tag = strFromMap(info, "tag")
			}
		} else {
			if a, err := ghReleaseAsset(repo, "appimage"); err == nil {
				tag = a.Tag
			}
		}
		oldTag := strFromMap(e, "tag")
		if tag == "" || tag == oldTag {
			continue
		}
		src := "appimage"
		id := name
		if gh {
			src = "github"
			id = name[7:]
		}
		nm := strFromMap(e, "name")
		if nm == "" {
			nm = name
		}
		ic := ""
		if p := strFromMap(e, "icon"); p != "" {
			ic = "file://" + p
		}
		it := newItem(src, id, nm, strFromMap(e, "summary"), tag, ic, "", true)
		it["oldVersion"] = oldTag
		res = append(res, it)
	}
	return res
}

func cmdUpdates(source string, _ bool) map[string]any {
	d := detectDistro()
	switch source {
	case "arch":
		if d.NativePM != "arch" {
			items, errStr := nativeUpdates(d)
			return map[string]any{"items": items, "error": errStr, "updatedAt": time.Now().Unix()}
		}
		items, errStr := archUpdates()
		return map[string]any{"items": items, "error": errStr, "updatedAt": time.Now().Unix()}
	case "aur":
		if !d.SupportsAUR {
			return map[string]any{"items": []map[string]any{}, "error": "", "updatedAt": time.Now().Unix()}
		}
		items, err := aurUpdates()
		errStr := ""
		if err != nil {
			errStr = err.Error()
			items = []map[string]any{}
		}
		return map[string]any{"items": items, "error": errStr, "updatedAt": time.Now().Unix()}
	case "flatpak":
		items, err := flatpakUpdates()
		errStr := ""
		if err != nil {
			errStr = err.Error()
			items = []map[string]any{}
		}
		return map[string]any{"items": items, "error": errStr, "updatedAt": time.Now().Unix()}
	case "appimage":
		return map[string]any{"items": appImageUpdates(false), "error": "", "updatedAt": time.Now().Unix()}
	case "github":
		return map[string]any{"items": appImageUpdates(true), "error": "", "updatedAt": time.Now().Unix()}
	default:
		return map[string]any{"items": []map[string]any{}, "error": "nieznane źródło: " + source}
	}
}

func cmdUpdatesAll(force bool) map[string]any {
	d := detectDistro()
	sources := []string{"arch", "flatpak", "appimage", "github"}
	if d.SupportsAUR {
		sources = []string{"arch", "aur", "flatpak", "appimage", "github"}
	}
	out := map[string]any{}
	errs := map[string]string{}
	var mu sync.Mutex
	var wg sync.WaitGroup
	for _, s := range sources {
		wg.Add(1)
		go func(src string) {
			defer wg.Done()
			r := cmdUpdates(src, force)
			mu.Lock()
			out[src] = r["items"]
			if es, _ := r["error"].(string); es != "" {
				errs[src] = es
			}
			mu.Unlock()
		}(s)
	}
	wg.Wait()
	return map[string]any{"updates": out, "errors": errs, "updatedAt": time.Now().Unix()}
}

func cmdDetails(source, id string) map[string]any {
	fields := [][]string{}
	shots := []string{}
	d := map[string]any{
		"source": source, "id": id, "description": "",
		"screenshots": shots, "homepage": "", "fields": fields,
	}
	addField := func(k, v string) {
		if strings.TrimSpace(v) != "" && v != "None" {
			fields = append(fields, []string{k, v})
		}
	}
	switch source {
	case "arch", "aur":
		if dist := detectDistro(); source == "arch" && dist.NativePM != "arch" {
			return nativeDetails(dist, id)
		}
		code, o, _ := runCmd(20*time.Second, nil, "pacman", "-Qi", id)
		local := code == 0
		if source == "arch" || local {
			if !local {
				_, o, _ = runCmd(20*time.Second, nil, "pacman", "-Si", id)
			}
			infos := parsePacmanInfo(o)
			if len(infos) > 0 {
				info := infos[0]
				d["description"] = info["Description"]
				d["homepage"] = info["URL"]
				for _, kv := range [][2]string{
					{"Version", "Wersja"}, {"Repository", "Repozytorium"}, {"Licenses", "Licencja"},
					{"Installed Size", "Rozmiar po instalacji"}, {"Download Size", "Do pobrania"},
					{"Depends On", "Zależności"}, {"Install Date", "Data instalacji"},
				} {
					addField(kv[1], info[kv[0]])
				}
			}
		}
		if source == "aur" {
			var res struct {
				Results []struct {
					Description string `json:"Description"`
					URL         string `json:"URL"`
					Version     string `json:"Version"`
					NumVotes    int    `json:"NumVotes"`
					Maintainer  string `json:"Maintainer"`
					OutOfDate   *int64 `json:"OutOfDate"`
				} `json:"results"`
			}
			if err := httpJSON("https://aur.archlinux.org/rpc/v5/info?arg[]="+url.PathEscape(id), nil, nil, 15*time.Second, &res); err == nil && len(res.Results) > 0 {
				r := res.Results[0]
				if strFromMap(d, "description") == "" {
					d["description"] = r.Description
				}
				if strFromMap(d, "homepage") == "" {
					d["homepage"] = r.URL
				}
				maint := r.Maintainer
				if maint == "" {
					maint = "brak (osierocony)"
				}
				addField("Wersja w AUR", r.Version)
				addField("Głosy", strconv.Itoa(r.NumVotes))
				addField("Opiekun", maint)
				addField("Strona AUR", "https://aur.archlinux.org/packages/"+id)
				if r.OutOfDate != nil && *r.OutOfDate > 0 {
					addField("Uwaga", "oznaczony jako nieaktualny")
				}
			}
		}
	case "flatpak":
		var a struct {
			Name             string `json:"name"`
			Summary          string `json:"summary"`
			Description      string `json:"description"`
			Icon             string `json:"icon"`
			DeveloperName    string `json:"developer_name"`
			ProjectLicense   string `json:"project_license"`
			URLs             struct {
				Homepage string `json:"homepage"`
			} `json:"urls"`
			Releases []struct {
				Version string `json:"version"`
			} `json:"releases"`
			Screenshots []struct {
				Sizes []struct {
					Width any    `json:"width"`
					Src   string `json:"src"`
				} `json:"sizes"`
			} `json:"screenshots"`
		}
		if err := httpJSON("https://flathub.org/api/v2/appstream/"+url.PathEscape(id), nil, nil, 20*time.Second, &a); err != nil {
			d["description"] = "Nie udało się pobrać opisu: " + err.Error()
		} else {
			d["description"] = stripHTML(a.Description)
			d["name"] = a.Name
			d["summary"] = a.Summary
			d["icon"] = a.Icon
			d["homepage"] = a.URLs.Homepage
			for _, sc := range a.Screenshots {
				bestW, bestSrc, fb := 0, "", ""
				for _, z := range sc.Sizes {
					w := 0
					switch v := z.Width.(type) {
					case float64:
						w = int(v)
					case string:
						fmt.Sscan(v, &w)
					}
					if fb == "" || w > bestW {
						fb = z.Src
					}
					if w >= 600 && (bestSrc == "" || w < bestW) {
						bestW, bestSrc = w, z.Src
					}
				}
				if bestSrc != "" {
					shots = append(shots, bestSrc)
				} else if fb != "" {
					shots = append(shots, fb)
				}
			}
			ver := ""
			if len(a.Releases) > 0 {
				ver = a.Releases[0].Version
			}
			addField("Wersja", ver)
			addField("Twórca", a.DeveloperName)
			addField("Licencja", a.ProjectLicense)
			addField("Strona Flathub", "https://flathub.org/apps/"+id)
		}
	case "github":
		var r struct {
			Name            string `json:"name"`
			Description     string `json:"description"`
			StargazersCount int    `json:"stargazers_count"`
			Language        string `json:"language"`
			Homepage        string `json:"homepage"`
			HTMLURL         string `json:"html_url"`
			License         struct {
				SPDXID string `json:"spdx_id"`
			} `json:"license"`
			Owner struct {
				AvatarURL string `json:"avatar_url"`
			} `json:"owner"`
		}
		if err := httpJSON("https://api.github.com/repos/"+id, nil, nil, 20*time.Second, &r); err != nil {
			d["description"] = "Nie udało się pobrać informacji: " + err.Error()
		} else {
			d["name"] = r.Name
			d["summary"] = r.Description
			if r.Owner.AvatarURL != "" {
				d["icon"] = r.Owner.AvatarURL + "&s=128"
			}
			hp := r.Homepage
			if hp == "" {
				hp = r.HTMLURL
			}
			d["homepage"] = hp
			addField("Gwiazdki", formatIntSpaces(r.StargazersCount))
			addField("Licencja", r.License.SPDXID)
			addField("Repozytorium", r.HTMLURL)
			addField("Język", r.Language)
			var rel struct {
				TagName string `json:"tag_name"`
				Body    string `json:"body"`
				Assets  []struct {
					Name string `json:"name"`
				} `json:"assets"`
			}
			if err := httpJSON("https://api.github.com/repos/"+id+"/releases/latest", nil, nil, 15*time.Second, &rel); err == nil {
				body := stripHTML(rel.Body)
				if len([]rune(body)) > 2500 {
					body = string([]rune(body)[:2500])
				}
				d["description"] = r.Description + "\n\nNajnowsze wydanie " + rel.TagName + ":\n" + body
				var ai []string
				for _, a := range rel.Assets {
					if strings.HasSuffix(strings.ToLower(a.Name), ".appimage") {
						ai = append(ai, a.Name)
					}
				}
				if len(ai) > 0 {
					addField("Pliki AppImage", strings.Join(ai, ", "))
				} else {
					addField("Pliki AppImage", "brak w najnowszym wydaniu")
				}
			} else {
				d["description"] = r.Description
			}
		}
		if e := dbLoad()["github:"+id]; e != nil {
			tag := strFromMap(e, "tag")
			if tag == "" {
				tag = "?"
			}
			addField("Zainstalowana wersja", tag)
			addField("Plik", strings.Replace(strFromMap(e, "file"), homeDir, "~", 1))
		}
	case "appimage":
		if feed, err := appImageFeed(false); err == nil {
			for _, it := range feed {
				if it.Name == id {
					d["description"] = it.Desc
					for i, s := range it.Shots {
						if i >= 4 {
							break
						}
						shots = append(shots, appImageDBURL+s)
					}
					if it.GH != "" {
						d["homepage"] = "https://github.com/" + it.GH
					} else {
						d["homepage"] = it.DL
					}
					addField("Licencja", it.Lic)
					addField("Autorzy", strings.Join(it.Authors, ", "))
					addField("Kategorie", strings.Join(it.Cat, ", "))
					if it.GH != "" {
						addField("Pobieranie", "automatyczne (GitHub)")
					} else {
						addField("Pobieranie", "ręczne – ze strony projektu")
					}
					break
				}
			}
		}
		if e := dbLoad()[id]; e != nil {
			if strFromMap(d, "description") == "" {
				d["description"] = strFromMap(e, "summary")
			}
			tag := strFromMap(e, "tag")
			if tag == "" {
				tag = "?"
			}
			addField("Zainstalowana wersja", tag)
			addField("Plik", strings.Replace(strFromMap(e, "file"), homeDir, "~", 1))
		}
	}
	d["screenshots"] = shots
	d["fields"] = fields
	return d
}

func formatIntSpaces(n int) string {
	s := strconv.Itoa(n)
	if len(s) <= 3 {
		return s
	}
	var out []byte
	for i := 0; i < len(s); i++ {
		if i > 0 && (len(s)-i)%3 == 0 {
			out = append(out, ' ')
		}
		out = append(out, s[i])
	}
	return string(out)
}

func spawnDetached(name string, args ...string) error {
	c := exec.Command(name, args...)
	c.Env = ensureEnv(os.Environ())
	c.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	if err := c.Start(); err != nil {
		return err
	}
	_ = c.Process.Release()
	return nil
}

func cmdLaunch(source, id string) map[string]any {
	switch source {
	case "flatpak":
		if err := spawnDetached("flatpak", "run", id); err != nil {
			return map[string]any{"ok": false, "error": err.Error()}
		}
		return map[string]any{"ok": true}
	case "wine", "portable":
		e := dbLoad()[id]
		if desk := strFromMap(e, "desktop"); desk != "" && hasBin("gio") {
			if err := spawnDetached("gio", "launch", desk); err == nil {
				return map[string]any{"ok": true}
			}
		}
	case "github":
		e := dbLoad()["github:"+id]
		desk := strFromMap(e, "desktop")
		if desk != "" && (strings.Contains(desk, "kstore-") || strings.Contains(desk, "appstore-")) && hasBin("gio") {
			if err := spawnDetached("gio", "launch", desk); err == nil {
				return map[string]any{"ok": true}
			}
		}
		if f := strFromMap(e, "file"); f != "" {
			if err := spawnDetached(filepath.Join(exeDir, "run-appimage.sh"), f); err != nil {
				return map[string]any{"ok": false, "error": err.Error()}
			}
			return map[string]any{"ok": true}
		}
		return map[string]any{"ok": false, "error": "Brak pliku"}
	case "appimage":
		e := dbLoad()[id]
		if f := strFromMap(e, "file"); f != "" {
			if err := spawnDetached(filepath.Join(exeDir, "run-appimage.sh"), f); err != nil {
				return map[string]any{"ok": false, "error": err.Error()}
			}
			return map[string]any{"ok": true}
		}
		return map[string]any{"ok": false, "error": "Brak pliku"}
	}
	if dist := detectDistro(); dist.NativePM != "arch" {
		return nativeLaunch(dist, id)
	}
	_, o, _ := runCmd(20*time.Second, nil, "pacman", "-Qlq", id)
	reDesk := regexp.MustCompile(`^/usr/share/applications/[^/]+\.desktop$`)
	var firstBin string
	for _, l := range strings.Split(o, "\n") {
		if reDesk.MatchString(l) {
			did := strings.TrimSuffix(filepath.Base(l), ".desktop")
			if err := spawnDetached("gtk-launch", did); err != nil {
				return map[string]any{"ok": false, "error": err.Error()}
			}
			return map[string]any{"ok": true}
		}
		if firstBin == "" && strings.HasPrefix(l, "/usr/bin/") && !strings.HasSuffix(l, "/") {
			firstBin = l
		}
	}
	if firstBin != "" {
		tcmd := terminalCommand(firstBin)
		if len(tcmd) == 0 {
			return map[string]any{"ok": false, "error": "Nie znaleziono emulatora terminala (ustaw $TERMINAL)"}
		}
		if err := spawnDetached(tcmd[0], tcmd[1:]...); err != nil {
			return map[string]any{"ok": false, "error": err.Error()}
		}
		return map[string]any{"ok": true}
	}
	return map[string]any{"ok": false, "error": "Ten pakiet nie ma programu do uruchomienia"}
}

func cmdLaunchable(source, id string) bool {
	switch source {
	case "flatpak", "appimage", "github", "wine", "portable":
		return true
	}
	if dist := detectDistro(); dist.NativePM != "arch" {
		desk, bin := nativeFindDesktopOrBin(dist, id)
		return desk != "" || bin != ""
	}
	_, o, _ := runCmd(15*time.Second, nil, "pacman", "-Qlq", id)
	reDesk := regexp.MustCompile(`^/usr/share/applications/[^/]+\.desktop$`)
	for _, l := range strings.Split(o, "\n") {
		if reDesk.MatchString(l) || (strings.HasPrefix(l, "/usr/bin/") && !strings.HasSuffix(l, "/")) {
			return true
		}
	}
	return false
}

func cmdFlatpakInstall(id string) error {
	fp := ""
	if hasBin("flatpak") {
		fp = "flatpak"
	} else if exists("/usr/bin/flatpak") {
		fp = "/usr/bin/flatpak"
	}
	if fp == "" {
		return fmt.Errorf("Flatpak nie jest zainstalowany (zainstaluj: %s)", nativeInstallHint(detectDistro(), "flatpak"))
	}
	_, _, _ = runCmd(30*time.Second, ensureEnv(os.Environ()), fp, "remote-add", "--user", "--if-not-exists", "flathub", "https://dl.flathub.org/repo/flathub.flatpakrepo")
	rc := runStream(ensureEnv(os.Environ()), "", fp, "install", "--user", "-y", "flathub", id)
	if rc != 0 {
		return fmt.Errorf("flatpak zakończył się kodem %d", rc)
	}
	return nil
}

func cmdYay(args []string) error {
	if err := lockPacmanCheck(); err != nil {
		return err
	}
	helper := aurHelper()
	if helper == "" {
		return fmt.Errorf("Brak yay/paru – zainstaluj AUR helper, aby korzystać z AUR")
	}
	full := append(append([]string{}, args...), aurHelperFlags(filepath.Base(helper))...)
	env := append(ensureEnv(os.Environ()), "SUDO_ASKPASS="+filepath.Join(exeDir, "askpass.sh"))
	rc := runStream(env, "", helper, full...)
	if rc != 0 {
		return fmt.Errorf("%s zakończył się kodem %d", filepath.Base(helper), rc)
	}
	return nil
}

func cmdPacman(args []string) error {
	if err := lockPacmanCheck(); err != nil {
		return err
	}
	argv, env := elevateCmd(append([]string{"pacman"}, args...))
	rc := runStream(env, "", argv[0], argv[1:]...)
	if rc != 0 {
		return fmt.Errorf("pacman zakończył się kodem %d", rc)
	}
	return nil
}
