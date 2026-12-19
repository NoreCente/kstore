package main

import (
	"bytes"
	"context"
	"fmt"
	"io/fs"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"time"
)

var (
	reBadArch = regexp.MustCompile(`(?i)(arm64|aarch64|armhf|armv7|armel|[-_.]arm[-_.]|i[36]86|ia32|ppc64|s390x|riscv|mips|loong)`)
	reOtherOS = regexp.MustCompile(`(?i)(darwin|macos|mac[-_]?os|osx|\.dmg$|apple|freebsd|openbsd|android|\.apk$|ios[-_.])`)
	reWin     = regexp.MustCompile(`(?i)(win(dows)?(32|64)?[-_.]|[-_.]win(32|64)?\b|\.exe$|\.msi$)`)
	reNoise   = regexp.MustCompile(`(?i)(\.(sha\d*|sig|asc|pem|sbom|blockmap|zsync|txt|json|ya?ml|md5|sum|b3)$|source|[-_.]src[-_.]|debug|symbols|dbgsym)`)
	reX64     = regexp.MustCompile(`(?i)x86[-_]?64|amd64|x64|linux64`)
	reDebBad  = regexp.MustCompile(`(?i)(arm|aarch64|armhf|armv7|i[36]86|ia32|\.zsync$|\.sha|\.sig$)`)
	reGHURL   = regexp.MustCompile(`^(?:https?://)?(?:www\.)?github\.com/([^/\s]+)/([^/\s#?]+)`)
	reGHValid = regexp.MustCompile(`^[\w.-]+/[\w.-]+$`)
	reRPMName = regexp.MustCompile(`^(.+?)-(\d[\w.+~]*)-([\w.]+?)\.(x86_64|noarch|amd64)\.rpm$`)
)

type kindDef struct {
	kind string
	re   *regexp.Regexp
	prio int
}

var kindDefs = []kindDef{
	{"pacman", regexp.MustCompile(`(?i)\.pkg\.tar\.(zst|xz|gz)$`), 0},
	{"appimage", regexp.MustCompile(`(?i)\.appimage$`), 1},
	{"flatpak", regexp.MustCompile(`(?i)\.flatpak(ref)?$`), 2},
	{"deb", regexp.MustCompile(`(?i)\.deb$`), 3},
	{"rpm", regexp.MustCompile(`(?i)\.rpm$`), 4},
	{"archive", regexp.MustCompile(`(?i)(\.tar\.(gz|xz|zst|bz2)|\.tgz|\.zip|\.7z)$`), 5},
	{"exe", regexp.MustCompile(`(?i)\.(exe|msi)$`), 7},
}

var kindLabels = map[string]string{
	"pacman": "Pakiet Arch", "appimage": "AppImage", "flatpak": "Flatpak",
	"deb": "Pakiet .deb", "rpm": "Pakiet .rpm", "archive": "Archiwum (Linux)",
	"winzip": "Archiwum (Windows)", "exe": "Program Windows",
}

func classifyFile(name string) (string, int, bool) {
	n := strings.ToLower(name)
	if reNoise.MatchString(n) || reBadArch.MatchString(n) {
		return "", 0, false
	}
	for _, kd := range kindDefs {
		if kd.re.MatchString(n) {
			if kd.kind == "exe" {
				return kd.kind, kd.prio, true
			}
			if reOtherOS.MatchString(n) {
				return "", 0, false
			}
			if kd.kind == "archive" && reWin.MatchString(n) && !strings.Contains(n, "linux") {
				return "winzip", 8, true
			}
			return kd.kind, kd.prio, true
		}
	}
	return "", 0, false
}

func normalizeRepo(repo string) string {
	repo = strings.Trim(strings.TrimSpace(repo), "/")
	if m := reGHURL.FindStringSubmatch(repo); m != nil {
		repo = m[1] + "/" + strings.TrimSuffix(m[2], ".git")
	}
	return repo
}

type releaseAsset struct {
	Tag  string
	Name string
	URL  string
	Size int64
}

func ghReleaseAsset(repo, kind string) (releaseAsset, error) {
	ext := ".appimage"
	if kind == "deb" {
		ext = ".deb"
	}
	repo = normalizeRepo(repo)
	var rels []struct {
		Draft   bool   `json:"draft"`
		TagName string `json:"tag_name"`
		Name    string `json:"name"`
		Assets  []struct {
			Name               string `json:"name"`
			URL                string `json:"url"`
			BrowserDownloadURL string `json:"browser_download_url"`
			Size               int64  `json:"size"`
		} `json:"assets"`
	}
	u := fmt.Sprintf("https://api.github.com/repos/%s/releases?per_page=10", repo)
	if err := httpJSON(u, nil, map[string]string{"Accept": "application/vnd.github+json"}, 25*time.Second, &rels); err != nil {
		return releaseAsset{}, err
	}
	for _, rel := range rels {
		if rel.Draft {
			continue
		}
		type cand struct {
			name, url string
			size      int64
			x64       int
		}
		var cands []cand
		for _, a := range rel.Assets {
			nl := strings.ToLower(a.Name)
			if strings.HasSuffix(nl, ext) && !reDebBad.MatchString(a.Name) {
				dl := a.URL
				if dl == "" {
					dl = a.BrowserDownloadURL
				}
				x64 := 1
				if reX64.MatchString(a.Name) {
					x64 = 0
				}
				cands = append(cands, cand{a.Name, dl, a.Size, x64})
			}
		}
		if len(cands) == 0 {
			continue
		}
		sort.SliceStable(cands, func(i, j int) bool { return cands[i].x64 < cands[j].x64 })
		tag := rel.TagName
		if tag == "" {
			tag = rel.Name
		}
		return releaseAsset{Tag: tag, Name: cands[0].name, URL: cands[0].url, Size: cands[0].size}, nil
	}
	if kind == "deb" {
		return releaseAsset{}, fmt.Errorf("Brak pliku .deb w wydaniach na GitHubie")
	}
	return releaseAsset{}, fmt.Errorf("Brak pliku AppImage w wydaniach na GitHubie – spróbuj „Zainstaluj z .deb”")
}

func ghAssets(repo string) (map[string]any, error) {
	repo = normalizeRepo(repo)
	if !reGHValid.MatchString(repo) {
		return nil, fmt.Errorf("Podaj repozytorium jako właściciel/nazwa albo link do GitHuba")
	}
	var rels []struct {
		Draft       bool   `json:"draft"`
		Prerelease  bool   `json:"prerelease"`
		TagName     string `json:"tag_name"`
		Name        string `json:"name"`
		PublishedAt string `json:"published_at"`
		Body        string `json:"body"`
		Assets      []struct {
			Name               string `json:"name"`
			URL                string `json:"url"`
			BrowserDownloadURL string `json:"browser_download_url"`
			Size               int64  `json:"size"`
			DownloadCount      int    `json:"download_count"`
		} `json:"assets"`
	}
	u := fmt.Sprintf("https://api.github.com/repos/%s/releases?per_page=8", repo)
	if err := httpJSON(u, nil, map[string]string{"Accept": "application/vnd.github+json"}, 25*time.Second, &rels); err != nil {
		return nil, err
	}
	for _, rel := range rels {
		if rel.Draft {
			continue
		}
		type assetRow struct {
			m    map[string]any
			prio int
			x64  int
			dl   int
		}
		var assets []assetRow
		for _, a := range rel.Assets {
			kind, prio, ok := classifyFile(a.Name)
			if !ok {
				continue
			}
			x64 := 1
			if reX64.MatchString(a.Name) {
				x64 = 0
			}
			dlURL := a.URL
			if dlURL == "" {
				dlURL = a.BrowserDownloadURL
			}
			lbl := kindLabels[kind]
			if lbl == "" {
				lbl = kind
			}
			assets = append(assets, assetRow{
				m: map[string]any{
					"name": a.Name, "url": dlURL, "size": a.Size,
					"kind": kind, "label": lbl, "prio": prio, "x64": x64,
					"downloads": a.DownloadCount,
				},
				prio: prio, x64: x64, dl: a.DownloadCount,
			})
		}
		if len(assets) == 0 {
			continue
		}
		sort.SliceStable(assets, func(i, j int) bool {
			if assets[i].prio != assets[j].prio {
				return assets[i].prio < assets[j].prio
			}
			if assets[i].x64 != assets[j].x64 {
				return assets[i].x64 < assets[j].x64
			}
			return assets[i].dl > assets[j].dl
		})
		list := make([]map[string]any, len(assets))
		for i, a := range assets {
			list[i] = a.m
		}
		body := stripHTML(rel.Body)
		if len([]rune(body)) > 3000 {
			body = string([]rune(body)[:3000])
		}
		return map[string]any{
			"repo": repo, "tag": rel.TagName, "title": rel.Name,
			"prerelease": rel.Prerelease, "published": rel.PublishedAt,
			"assets": list, "body": body,
		}, nil
	}
	return nil, fmt.Errorf("W wydaniach tego repozytorium nie ma plików dla Linuksa ani Windows")
}

func cmdGhAssets(repo string) (map[string]any, error) {
	info, err := ghAssets(repo)
	if err != nil {
		return nil, err
	}
	rName := strFromMap(info, "repo")
	var r struct {
		Name            string `json:"name"`
		Description     string `json:"description"`
		StargazersCount int    `json:"stargazers_count"`
		HTMLURL         string `json:"html_url"`
		Owner           struct {
			AvatarURL string `json:"avatar_url"`
		} `json:"owner"`
	}
	if err := httpJSON("https://api.github.com/repos/"+rName, nil, nil, 15*time.Second, &r); err == nil {
		info["name"] = r.Name
		info["description"] = r.Description
		info["stars"] = r.StargazersCount
		if r.Owner.AvatarURL != "" {
			info["avatar"] = r.Owner.AvatarURL + "&s=128"
		}
		info["homepage"] = r.HTMLURL
	} else {
		parts := strings.Split(rName, "/")
		info["name"] = parts[len(parts)-1]
	}
	return info, nil
}

func extractFromAppImage(path string) map[string]string {
	res := map[string]string{}
	tmp, err := os.MkdirTemp("", "kstore-ai-")
	if err != nil {
		return res
	}
	defer os.RemoveAll(tmp)
	for _, pat := range []string{"*.desktop", ".DirIcon", "*.png", "*.svg"} {
		ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
		c := exec.CommandContext(ctx, path, "--appimage-extract", pat)
		c.Dir = tmp
		_ = c.Run()
		cancel()
	}
	root := filepath.Join(tmp, "squashfs-root")
	entries, err := os.ReadDir(root)
	if err != nil {
		return res
	}
	for _, e := range entries {
		full := filepath.Join(root, e.Name())
		if strings.HasSuffix(e.Name(), ".desktop") && isFile(full) {
			if b, err := os.ReadFile(full); err == nil {
				for _, line := range strings.Split(string(b), "\n") {
					if strings.HasPrefix(line, "#") {
						continue
					}
					if i := strings.IndexByte(line, '='); i > 0 {
						k, v := strings.TrimSpace(line[:i]), strings.TrimSpace(line[i+1:])
						if (k == "Name" || k == "Comment" || k == "Categories" || k == "Icon") && res[k] == "" {
							res[k] = v
						}
					}
				}
			}
		}
	}
	rootReal, _ := filepath.EvalSymlinks(root)
	icon := ""
	if di, err := filepath.EvalSymlinks(filepath.Join(root, ".DirIcon")); err == nil && isFile(di) && strings.HasPrefix(di, rootReal) {
		icon = di
	}
	if icon == "" {
		nm := res["Icon"]
		for _, e := range entries {
			if nm != "" && strings.HasPrefix(e.Name(), nm) && (strings.HasSuffix(e.Name(), ".png") || strings.HasSuffix(e.Name(), ".svg")) {
				icon = filepath.Join(root, e.Name())
				break
			}
		}
	}
	if icon != "" {
		_ = os.MkdirAll(iconDir, 0o755)
		ext := ".svg"
		if f, err := os.Open(icon); err == nil {
			head := make([]byte, 8)
			_, _ = f.Read(head)
			f.Close()
			if bytes.HasPrefix(head, []byte("\x89PNG")) {
				ext = ".png"
			}
		}
		dst := filepath.Join(iconDir, slug(filepath.Base(path))+ext)
		if copyFile(icon, dst) == nil {
			res["IconFile"] = dst
		}
	}
	return res
}

func fetchIconFile(iconURL, key string) string {
	if iconURL == "" {
		return ""
	}
	data, err := httpBytes(iconURL, nil, nil, 20*time.Second)
	if err != nil || len(data) == 0 {
		return ""
	}
	_ = os.MkdirAll(iconDir, 0o755)
	p := filepath.Join(iconDir, slug(key)+".png")
	if os.WriteFile(p, data, 0o644) == nil {
		return p
	}
	return ""
}

func appimageInstall(name string, update bool) error {
	feed, err := appImageFeed(false)
	if err != nil {
		return err
	}
	var it *feedEntry
	for i := range feed {
		if feed[i].Name == name {
			it = &feed[i]
			break
		}
	}
	if it == nil {
		for i := range feed {
			if strings.EqualFold(feed[i].Name, name) {
				it = &feed[i]
				break
			}
		}
	}
	if it == nil {
		return fmt.Errorf("Nie ma takiej aplikacji w katalogu AppImageHub")
	}
	name = it.Name
	if it.GH == "" {
		dl := it.DL
		if dl == "" {
			dl = "brak linku"
		}
		return fmt.Errorf("Ta aplikacja nie ma wydań na GitHubie – pobierz ją ze strony: %s", dl)
	}
	say(fmt.Sprintf("Szukam najnowszego wydania %s…", it.GH))
	ra, err := ghReleaseAsset(it.GH, "appimage")
	if err != nil {
		return err
	}
	if old := dbLoad()[name]; update && old != nil && strFromMap(old, "tag") == ra.Tag {
		say("Już najnowsza wersja: " + ra.Tag)
		outResult(map[string]any{"ok": true, "tag": ra.Tag})
		return nil
	}
	_ = os.MkdirAll(appsDir, 0o755)
	dest := filepath.Join(appsDir, slug(name)+".AppImage")
	say(fmt.Sprintf("Pobieram %s (%.1f MB)…", ra.Name, float64(ra.Size)/1048576))
	if err := Download(context.Background(), ra.URL, dest, ra.Size); err != nil {
		return err
	}
	_ = os.Chmod(dest, 0o755)
	icon := ""
	if it.Icon != "" {
		ext := filepath.Ext(it.Icon)
		if ext == "" {
			ext = ".png"
		}
		if data, derr := httpBytes(appImageDBURL+url.PathEscape(it.Icon), nil, nil, 20*time.Second); derr == nil && len(data) > 0 {
			_ = os.MkdirAll(iconDir, 0o755)
			icon = filepath.Join(iconDir, slug(name)+ext)
			if os.WriteFile(icon, data, 0o644) != nil {
				icon = ""
			}
		}
	}
	var meta map[string]string
	if icon == "" {
		say("Wyciągam ikonę z AppImage…")
		meta = extractFromAppImage(dest)
		icon = meta["IconFile"]
	}
	cats := it.Cat
	if len(cats) == 0 && meta != nil {
		cats = strings.Split(meta["Categories"], ";")
	}
	icForDesk := icon
	if icForDesk == "" {
		icForDesk = "application-x-executable"
	}
	summ := strings.SplitN(it.Desc, "\n", 2)[0]
	if len([]rune(summ)) > 200 {
		summ = string([]rune(summ)[:200])
	}
	desk := writeDesktop(name, name, summ, dest, icForDesk, cats)
	_ = dbUpdate(func(db map[string]map[string]any) {
		db[name] = map[string]any{
			"file": dest, "tag": ra.Tag, "repo": it.GH, "icon": icon, "desktop": desk,
			"summary": summ, "installed": time.Now().Unix(),
		}
	})
	say(fmt.Sprintf("Zainstalowano %s %s w ~/Applications", name, ra.Tag))
	outResult(map[string]any{"ok": true, "tag": ra.Tag})
	return nil
}

func githubInstall(repo string, update bool) error {
	repo = normalizeRepo(repo)
	say(fmt.Sprintf("Szukam najnowszego wydania %s…", repo))
	ra, err := ghReleaseAsset(repo, "appimage")
	if err != nil {
		return err
	}
	key := "github:" + repo
	if old := dbLoad()[key]; update && old != nil && strFromMap(old, "tag") == ra.Tag {
		say("Już najnowsza wersja: " + ra.Tag)
		outResult(map[string]any{"ok": true, "tag": ra.Tag})
		return nil
	}
	var info struct {
		Name        string `json:"name"`
		Description string `json:"description"`
		Owner       struct {
			AvatarURL string `json:"avatar_url"`
		} `json:"owner"`
	}
	_ = httpJSON("https://api.github.com/repos/"+repo, nil, nil, 15*time.Second, &info)
	parts := strings.Split(repo, "/")
	name := info.Name
	if name == "" {
		name = parts[len(parts)-1]
	}
	_ = os.MkdirAll(appsDir, 0o755)
	dest := filepath.Join(appsDir, slug(name)+".AppImage")
	say(fmt.Sprintf("Pobieram %s (%.1f MB)…", ra.Name, float64(ra.Size)/1048576))
	if err := Download(context.Background(), ra.URL, dest, ra.Size); err != nil {
		return err
	}
	_ = os.Chmod(dest, 0o755)
	say("Wyciągam nazwę i ikonę z AppImage…")
	meta := extractFromAppImage(dest)
	icon := meta["IconFile"]
	if icon == "" && info.Owner.AvatarURL != "" {
		icon = fetchIconFile(info.Owner.AvatarURL+"&s=128", key)
	}
	disp := meta["Name"]
	if disp == "" {
		disp = name
	}
	summ := meta["Comment"]
	if summ == "" {
		summ = info.Description
	}
	if len([]rune(summ)) > 200 {
		summ = string([]rune(summ)[:200])
	}
	icDesk := icon
	if icDesk == "" {
		icDesk = "application-x-executable"
	}
	desk := writeDesktop(key, disp, summ, dest, icDesk, strings.Split(meta["Categories"], ";"))
	_ = dbUpdate(func(db map[string]map[string]any) {
		db[key] = map[string]any{
			"file": dest, "tag": ra.Tag, "repo": repo, "icon": icon, "desktop": desk,
			"summary": summ, "installed": time.Now().Unix(), "name": disp, "source": "github",
		}
	})
	say(fmt.Sprintf("Zainstalowano %s %s w ~/Applications", disp, ra.Tag))
	outResult(map[string]any{"ok": true, "tag": ra.Tag})
	return nil
}

func ghInstallAny(repo, assetName string, update bool) error {
	say(fmt.Sprintf("Sprawdzam wydania %s…", repo))
	info, err := cmdGhAssets(repo)
	if err != nil {
		return err
	}
	repo = strFromMap(info, "repo")
	tag := strFromMap(info, "tag")
	key := "github:" + repo
	old := dbLoad()[key]
	if update && old != nil && strFromMap(old, "tag") == tag {
		say("Już najnowsza wersja: " + tag)
		return nil
	}
	assets, _ := info["assets"].([]map[string]any)
	if len(assets) == 0 {
		return fmt.Errorf("Brak instalowalnych plików w wydaniu")
	}
	var chosen map[string]any
	if assetName != "" {
		for _, a := range assets {
			if strFromMap(a, "name") == assetName {
				chosen = a
				break
			}
		}
	}
	if chosen == nil && old != nil && strFromMap(old, "asset_kind") != "" {
		ak := strFromMap(old, "asset_kind")
		for _, a := range assets {
			if strFromMap(a, "kind") == ak {
				chosen = a
				break
			}
		}
	}
	if chosen == nil {
		chosen = assets[0]
	}
	cName := strFromMap(chosen, "name")
	cKind := strFromMap(chosen, "kind")
	cLabel := strFromMap(chosen, "label")
	cSize := int64(numFromMap(chosen, "size"))
	cURL := strFromMap(chosen, "url")
	say(fmt.Sprintf("Wybrany plik: %s (%s, %.1f MB)", cName, cLabel, float64(cSize)/1048576))
	if cKind == "appimage" {
		if err := githubInstall(repo, update); err != nil {
			return err
		}
		_ = dbUpdate(func(db map[string]map[string]any) {
			if e := db[key]; e != nil {
				e["asset_kind"] = "appimage"
			}
		})
		return nil
	}
	_ = os.MkdirAll(dlDir, 0o755)
	dest := filepath.Join(dlDir, slug(cName))
	if err := Download(context.Background(), cURL, dest, cSize); err != nil {
		return err
	}
	meta := map[string]any{
		"key": key, "repo": repo, "tag": tag,
		"name": strFromMap(info, "name"), "summary": strFromMap(info, "description"),
		"avatar": strFromMap(info, "avatar"), "asset_kind": cKind,
	}
	return installFile(dest, cKind, meta)
}

func appimageAddLocal(path string) error {
	abs, err := filepath.Abs(path)
	if err != nil || !isFile(abs) {
		return fmt.Errorf("Nie ma takiego pliku")
	}
	_ = os.MkdirAll(appsDir, 0o755)
	dest := abs
	if filepath.Dir(abs) != appsDir {
		dest = filepath.Join(appsDir, filepath.Base(abs))
		if err := os.Rename(abs, dest); err != nil {
			if err := copyFile(abs, dest); err != nil {
				return err
			}
			_ = os.Remove(abs)
		}
	}
	_ = os.Chmod(dest, 0o755)
	say("Wyciągam nazwę i ikonę…")
	meta := extractFromAppImage(dest)
	base := regexp.MustCompile(`(?i)[-_.](x86_64|amd64|x64|linux).*$`).ReplaceAllString(strings.TrimSuffix(filepath.Base(dest), filepath.Ext(dest)), "")
	name := meta["Name"]
	if name == "" {
		name = base
	}
	icDesk := meta["IconFile"]
	if icDesk == "" {
		icDesk = "application-x-executable"
	}
	desk := writeDesktop(name, name, meta["Comment"], dest, icDesk, strings.Split(meta["Categories"], ";"))
	_ = dbUpdate(func(db map[string]map[string]any) {
		db[name] = map[string]any{
			"file": dest, "tag": "", "repo": "", "icon": meta["IconFile"], "desktop": desk,
			"summary": meta["Comment"], "installed": time.Now().Unix(), "local": true,
		}
	})
	say(fmt.Sprintf("Dodano %s do menu aplikacji", name))
	outResult(map[string]any{"ok": true})
	return nil
}

func appimageRemove(name string) error {
	var e map[string]any
	err := dbUpdate(func(db map[string]map[string]any) {
		if cur, ok := db[name]; ok {
			e = cur
			delete(db, name)
		}
	})
	if err != nil {
		return err
	}
	if e == nil {
		return fmt.Errorf("Ta aplikacja nie jest zainstalowana")
	}
	for _, k := range []string{"file", "desktop", "icon"} {
		p := strFromMap(e, k)
		if p != "" && isFile(p) && (strings.HasPrefix(p, appsDir) || strings.HasPrefix(p, desktopDir) || strings.HasPrefix(p, iconDir)) {
			_ = os.Remove(p)
		}
	}
	_, _, _ = runCmd(15*time.Second, nil, "update-desktop-database", desktopDir)
	say("Usunięto " + name)
	outResult(map[string]any{"ok": true})
	return nil
}

func ghDeb(repo string) error {
	ra, err := ghReleaseAsset(repo, "deb")
	if err != nil {
		return err
	}
	d := filepath.Join(cacheDir, "deb")
	_ = os.MkdirAll(d, 0o755)
	dest := filepath.Join(d, slug(ra.Name))
	say(fmt.Sprintf("Pobieram %s (%.1f MB)…", ra.Name, float64(ra.Size)/1048576))
	if err := Download(context.Background(), ra.URL, dest, ra.Size); err != nil {
		return err
	}
	say("DEBFILE " + dest)
	return nil
}

func debControl(path string) map[string]string {
	res := map[string]string{}
	ctx1, c1 := context.WithTimeout(context.Background(), 60*time.Second)
	defer c1()
	cmd1 := exec.CommandContext(ctx1, "bsdtar", "-xOf", path, "control.tar.*")
	tarBytes, err := cmd1.Output()
	if err != nil || len(tarBytes) == 0 {
		return res
	}
	ctx2, c2 := context.WithTimeout(context.Background(), 30*time.Second)
	defer c2()
	cmd2 := exec.CommandContext(ctx2, "bsdtar", "-xOf", "-", "./control")
	cmd2.Stdin = bytes.NewReader(tarBytes)
	out, err := cmd2.Output()
	if err != nil {
		return res
	}
	last := ""
	for _, line := range strings.Split(string(out), "\n") {
		if len(line) > 0 && (line[0] == ' ' || line[0] == '\t') && last != "" {
			continue
		}
		if i := strings.IndexByte(line, ':'); i >= 0 {
			last = strings.TrimSpace(line[:i])
			res[last] = strings.TrimSpace(line[i+1:])
		}
	}
	return res
}

var debMap = map[string]string{
	"libc6": "glibc", "libgcc-s1": "gcc-libs", "libgcc1": "gcc-libs", "libstdc++6": "gcc-libs",
	"libasound2": "alsa-lib", "libasound2t64": "alsa-lib", "libatk-bridge2.0-0": "at-spi2-core",
	"libatk1.0-0": "at-spi2-core", "libatspi2.0-0": "at-spi2-core", "libcairo2": "cairo", "libcups2": "libcups",
	"libdbus-1-3": "dbus", "libexpat1": "expat", "libgbm1": "mesa", "libgl1": "libglvnd", "libegl1": "libglvnd",
	"libgdk-pixbuf-2.0-0": "gdk-pixbuf2", "libgdk-pixbuf2.0-0": "gdk-pixbuf2", "libglib2.0-0": "glib2",
	"libglib2.0-bin": "glib2", "libgtk-3-0": "gtk3", "libgtk-4-1": "gtk4", "libgtk2.0-0": "gtk2",
	"libnotify4": "libnotify", "libnspr4": "nspr", "libnss3": "nss", "libpango-1.0-0": "pango",
	"libpangocairo-1.0-0": "pango", "libssl3": "openssl", "libssl1.1": "openssl-1.1", "libudev1": "systemd-libs",
	"libusb-1.0-0": "libusb", "libx11-6": "libx11", "libx11-xcb1": "libx11", "libxcb1": "libxcb",
	"libxcb-dri3-0": "libxcb", "libxcomposite1": "libxcomposite", "libxdamage1": "libxdamage", "libxext6": "libxext",
	"libxfixes3": "libxfixes", "libxkbcommon0": "libxkbcommon", "libxrandr2": "libxrandr", "libxss1": "libxss",
	"libxtst6": "libxtst", "libxi6": "libxi", "libxrender1": "libxrender", "libxcursor1": "libxcursor",
	"libxinerama1": "libxinerama", "libdrm2": "libdrm", "libsecret-1-0": "libsecret", "libuuid1": "util-linux-libs",
	"libappindicator3-1": "libappindicator-gtk3", "libayatana-appindicator3-1": "libayatana-appindicator",
	"libwebkit2gtk-4.1-0": "webkit2gtk-4.1", "libwebkit2gtk-4.0-37": "webkit2gtk", "libjavascriptcoregtk-4.1-0": "webkit2gtk-4.1",
	"libsoup-3.0-0": "libsoup3", "libsoup2.4-1": "libsoup", "libpulse0": "libpulse", "libvulkan1": "vulkan-icd-loader",
	"mesa-vulkan-drivers": "vulkan-icd-loader", "vulkan-icd": "vulkan-icd-loader", "libfontconfig1": "fontconfig",
	"libfreetype6": "freetype2", "zlib1g": "zlib", "libpng16-16": "libpng", "libjpeg8": "libjpeg-turbo",
	"libjpeg62-turbo": "libjpeg-turbo", "libcurl4": "curl", "libcurl3-gnutls": "curl", "libsqlite3-0": "sqlite",
	"libkrb5-3": "krb5", "libgssapi-krb5-2": "krb5", "libtss2-esys-3.0.2-0": "tpm2-tss", "libtss2-mu0": "tpm2-tss",
	"libtss2-tcti-device0": "tpm2-tss", "libqt5core5a": "qt5-base", "libqt5gui5": "qt5-base", "libqt5widgets5": "qt5-base",
	"libqt6core6": "qt6-base", "libqt6gui6": "qt6-base", "libqt6widgets6": "qt6-base", "libsdl2-2.0-0": "sdl2",
	"libopenal1": "openal", "libgstreamer1.0-0": "gstreamer", "libgstreamer-plugins-base1.0-0": "gst-plugins-base-libs",
	"libpipewire-0.3-0": "libpipewire", "libwayland-client0": "wayland", "libwayland-server0": "wayland",
	"libpci3": "pciutils", "libnuma1": "numactl", "libcap2": "libcap", "libsystemd0": "systemd-libs",
	"libavahi-client3": "avahi", "libavahi-common3": "avahi", "libxshmfence1": "libxshmfence", "libxkbfile1": "libxkbfile",
	"libayatana-ido3-0.4-0": "libayatana-ido", "libdbusmenu-glib4": "libdbusmenu-glib", "libdbusmenu-gtk3-4": "libdbusmenu-gtk3",
	"libqt6network6": "qt6-base", "libqt6svg6": "qt6-svg", "libqt6qml6": "qt6-declarative", "libqt6quick6": "qt6-declarative",
	"libqt6multimedia6": "qt6-multimedia", "libicu74": "icu", "libicu76": "icu", "libxml2": "libxml2", "libxslt1.1": "libxslt",
	"libfuse2": "fuse2", "libfuse2t64": "fuse2", "libcurl4t64": "curl", "libglib2.0-0t64": "glib2", "libgtk-3-0t64": "gtk3",
	"libpng16-16t64": "libpng", "libssl3t64": "openssl", "libtiff6": "libtiff", "libwebp7": "libwebp",
	"libvpx9": "libvpx", "libopus0": "opus", "libvorbis0a": "libvorbis", "libflac12t64": "flac",
	"libgcrypt20": "libgcrypt", "libgpg-error0": "libgpg-error", "liblzma5": "xz", "xz-utils": "xz",
	"libbz2-1.0": "bzip2", "libffi8": "libffi", "libpcre2-8-0": "pcre2", "libevent-2.1-7": "libevent",
	"libnghttp2-14": "libnghttp2", "libharfbuzz0b": "harfbuzz", "libepoxy0": "libepoxy",
	"python3": "python", "default-jre": "jre-openjdk", "libgnome-keyring0": "libgnome-keyring",
}

func shellQuoteSingle(s string) string {
	return "'" + strings.ReplaceAll(s, "'", "'\\''") + "'"
}

func debBuild(path string) error {
	ctl := debControl(path)
	reName := regexp.MustCompile(`[^a-z0-9@._+-]`)
	reVer := regexp.MustCompile(`[^A-Za-z0-9._+]`)
	reEpoch := regexp.MustCompile(`^\d+:`)
	reDepStrip := regexp.MustCompile(`\(.*?\)|:any|\[.*?\]`)

	name := strings.Trim(reName.ReplaceAllString(strings.ToLower(ctl["Package"]), "-"), "-")
	if name == "" {
		return fmt.Errorf("To nie wygląda na prawidłowy plik .deb")
	}
	ver := ctl["Version"]
	if ver == "" {
		ver = "1"
	}
	ver = reVer.ReplaceAllString(reEpoch.ReplaceAllString(ver, ""), "_")
	if ver == "" {
		ver = "1"
	}
	archRaw := ctl["Architecture"]
	if archRaw == "" {
		archRaw = "amd64"
	}
	arch := map[string]string{"amd64": "x86_64", "all": "any"}[archRaw]
	if arch == "" {
		return fmt.Errorf("Ten pakiet jest na inną architekturę: %s", archRaw)
	}
	say(fmt.Sprintf("Pakiet %s %s – tłumaczę zależności…", name, ver))
	say("PROGRESS 0.05")
	var deps, missing []string
	seenDep := map[string]bool{}
	depRaw := ctl["Depends"] + "," + ctl["Pre-Depends"]
	for _, group := range strings.Split(depRaw, ",") {
		var alts []string
		for _, a := range strings.Split(group, "|") {
			cl := strings.TrimSpace(reDepStrip.ReplaceAllString(a, ""))
			if cl != "" {
				alts = append(alts, cl)
			}
		}
		if len(alts) == 0 {
			continue
		}
		got := ""
		for _, a := range alts {
			if mapped, ok := debMap[a]; ok {
				got = mapped
				break
			}
			if rc, _, _ := runCmd(10*time.Second, nil, "pacman", "-Si", a); rc == 0 {
				got = a
				break
			}
		}
		if got != "" && !seenDep[got] {
			rc1, _, _ := runCmd(10*time.Second, nil, "pacman", "-Si", got)
			rc2, _, _ := runCmd(10*time.Second, nil, "pacman", "-Q", got)
			if rc1 == 0 || rc2 == 0 {
				seenDep[got] = true
				deps = append(deps, got)
				continue
			}
		}
		if got == "" {
			missing = append(missing, alts[0])
		}
	}
	if len(deps) > 0 {
		say("Zależności Arch: " + strings.Join(deps, ", "))
	} else {
		say("Zależności Arch: brak")
	}
	if len(missing) > 0 {
		say("Pominięte (brak odpowiednika w Arch): " + strings.Join(missing, ", "))
	}
	bdir := filepath.Join(cacheDir, "debbuild", name)
	_ = os.RemoveAll(bdir)
	if err := os.MkdirAll(bdir, 0o755); err != nil {
		return err
	}
	abs, _ := filepath.Abs(path)
	if err := os.Symlink(abs, filepath.Join(bdir, "package.deb")); err != nil {
		return err
	}
	desc := strings.SplitN(ctl["Description"], "\n", 2)[0]
	if desc == "" {
		desc = name
	}
	if len([]rune(desc)) > 200 {
		desc = string([]rune(desc)[:200])
	}
	qdeps := make([]string, len(deps))
	for i, d := range deps {
		qdeps[i] = shellQuoteSingle(d)
	}
	pkgbuild := fmt.Sprintf(`# Wygenerowane przez KStore z pliku %s
pkgname=%s
pkgver=%s
pkgrel=1
pkgdesc=%s
arch=(%s)
url=%s
license=('custom')
depends=(%s)
options=('!strip' '!debug' 'emptydirs')
source=('package.deb')
noextract=('package.deb')
sha256sums=('SKIP')

package() {
    cd "$srcdir"
    bsdtar -xOf package.deb 'data.tar.*' | bsdtar -xpf - -C "$pkgdir"
    chmod 755 "$pkgdir"
}
`, filepath.Base(path), name, ver, shellQuoteSingle(desc+" (z pakietu .deb)"), arch, shellQuoteSingle(ctl["Homepage"]), strings.Join(qdeps, " "))
	if err := os.WriteFile(filepath.Join(bdir, "PKGBUILD"), []byte(pkgbuild), 0o644); err != nil {
		return err
	}
	say("Buduję pakiet Arch (rozpakowanie, bez kompresji)…")
	say("PROGRESS 0.2")
	env := append(ensureEnv(os.Environ()), "PKGEXT=.pkg.tar", "PKGDEST="+bdir, "SRCDEST="+bdir, "BUILDDIR="+bdir)
	if rc := runStream(env, bdir, "makepkg", "-f", "--nodeps", "--noconfirm", "--skipinteg"); rc != 0 {
		return fmt.Errorf("makepkg nie zbudował pakietu")
	}
	ents, _ := os.ReadDir(bdir)
	for _, e := range ents {
		if strings.HasPrefix(e.Name(), name+"-") && strings.Contains(e.Name(), ".pkg.tar") {
			say("PROGRESS 0.75")
			say("PKGFILE " + filepath.Join(bdir, e.Name()))
			return nil
		}
	}
	return fmt.Errorf("Brak zbudowanego pakietu")
}

func rpmBuild(path string) (string, error) {
	fn := filepath.Base(path)
	m := reRPMName.FindStringSubmatch(fn)
	reName := regexp.MustCompile(`[^a-z0-9@._+-]`)
	reVer := regexp.MustCompile(`[^A-Za-z0-9._+]`)
	rawName, rawVer := strings.TrimSuffix(fn, filepath.Ext(fn)), "1"
	if m != nil {
		rawName, rawVer = m[1], m[2]
	}
	name := reName.ReplaceAllString(strings.ToLower(rawName), "-")
	ver := reVer.ReplaceAllString(rawVer, "_")
	bdir := filepath.Join(cacheDir, "rpmbuild", name)
	_ = os.RemoveAll(bdir)
	_ = os.MkdirAll(bdir, 0o755)
	_ = os.Symlink(path, filepath.Join(bdir, "package.rpm"))
	pkgbuild := fmt.Sprintf(`pkgname=%s
pkgver=%s
pkgrel=1
pkgdesc='%s (z pakietu .rpm)'
arch=(x86_64)
license=('custom')
options=('!strip' '!debug' 'emptydirs')
source=('package.rpm')
noextract=('package.rpm')
sha256sums=('SKIP')
package() {
    bsdtar -xpf "$srcdir/package.rpm" -C "$pkgdir"
    chmod 755 "$pkgdir"
}
`, name, ver, name)
	if err := os.WriteFile(filepath.Join(bdir, "PKGBUILD"), []byte(pkgbuild), 0o644); err != nil {
		return "", err
	}
	say(fmt.Sprintf("Buduję pakiet Arch z %s…", fn))
	say("PROGRESS 0.3")
	env := append(ensureEnv(os.Environ()), "PKGEXT=.pkg.tar", "PKGDEST="+bdir, "SRCDEST="+bdir, "BUILDDIR="+bdir)
	if rc := runStream(env, bdir, "makepkg", "-f", "--nodeps", "--noconfirm", "--skipinteg"); rc != 0 {
		return "", fmt.Errorf("makepkg nie zbudował pakietu")
	}
	ents, _ := os.ReadDir(bdir)
	for _, e := range ents {
		if strings.Contains(e.Name(), ".pkg.tar") {
			return filepath.Join(bdir, e.Name()), nil
		}
	}
	return "", fmt.Errorf("Brak zbudowanego pakietu")
}

func isELF(p string) bool {
	f, err := os.Open(p)
	if err != nil {
		return false
	}
	defer f.Close()
	buf := make([]byte, 4)
	n, _ := f.Read(buf)
	return n == 4 && bytes.Equal(buf, []byte{0x7f, 'E', 'L', 'F'})
}

func extractArchive(path, dest string) error {
	_ = os.RemoveAll(dest)
	if err := os.MkdirAll(dest, 0o755); err != nil {
		return err
	}
	say("Rozpakowuję archiwum…")
	if rc, _, _ := runCmd(600*time.Second, nil, "bsdtar", "-xf", path, "-C", dest); rc != 0 {
		return fmt.Errorf("Nie udało się rozpakować archiwum")
	}
	ents, _ := os.ReadDir(dest)
	if len(ents) == 1 && ents[0].IsDir() {
		inner := filepath.Join(dest, ents[0].Name())
		sub, _ := os.ReadDir(inner)
		for _, x := range sub {
			_ = os.Rename(filepath.Join(inner, x.Name()), filepath.Join(dest, x.Name()))
		}
		_ = os.Remove(inner)
	}
	return nil
}

func bestFile(root, hint string, test func(path, name string) bool) string {
	h := normKey(hint)
	type cand struct {
		path  string
		match int
		depth int
		size  int64
	}
	skipDirs := map[string]bool{"lib": true, "lib64": true, "locales": true, "resources": true, "swiftshader": true, "share": true}
	var cands []cand
	_ = filepath.WalkDir(root, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return nil
		}
		if d.IsDir() {
			if p != root && skipDirs[strings.ToLower(d.Name())] {
				return filepath.SkipDir
			}
			return nil
		}
		if test(p, d.Name()) {
			stem := d.Name()
			if i := strings.LastIndexByte(stem, '.'); i > 0 {
				stem = stem[:i]
			}
			n := normKey(stem)
			match := 2
			if n == h {
				match = 0
			} else if h != "" && (strings.Contains(n, h) || strings.Contains(h, n)) {
				match = 1
			}
			var sz int64
			if fi, serr := d.Info(); serr == nil {
				sz = fi.Size()
			}
			cands = append(cands, cand{p, match, strings.Count(p, "/"), sz})
		}
		return nil
	})
	if len(cands) == 0 {
		return ""
	}
	sort.Slice(cands, func(i, j int) bool {
		if cands[i].match != cands[j].match {
			return cands[i].match < cands[j].match
		}
		if cands[i].depth != cands[j].depth {
			return cands[i].depth < cands[j].depth
		}
		return cands[i].size > cands[j].size
	})
	return cands[0].path
}

func findIconInDir(root, hint string) string {
	return bestFile(root, hint, func(p, fn string) bool {
		fl := strings.ToLower(fn)
		if !strings.HasSuffix(fl, ".png") && !strings.HasSuffix(fl, ".svg") {
			return false
		}
		st, err := os.Stat(p)
		return err == nil && st.Size() > 1500
	})
}

func portableInstall(path string, meta map[string]any) error {
	name := strFromMap(meta, "name")
	if name == "" {
		re := regexp.MustCompile(`(?i)[-_.](linux|x86_64|amd64|x64).*$`)
		name = strings.SplitN(re.ReplaceAllString(filepath.Base(path), ""), ".", 2)[0]
	}
	key := strFromMap(meta, "key")
	if key == "" {
		key = "portable:" + slug(name)
	}
	dest := filepath.Join(appsDir, slug(name))
	if err := extractArchive(path, dest); err != nil {
		return err
	}
	ai := bestFile(dest, name, func(_, fn string) bool { return strings.HasSuffix(strings.ToLower(fn), ".appimage") })
	exe := ai
	if exe == "" {
		exe = bestFile(dest, name, func(p, fn string) bool {
			return isELF(p) && !strings.HasSuffix(fn, ".so") && !strings.Contains(fn, ".so.")
		})
	}
	if exe == "" {
		_ = os.RemoveAll(dest)
		return fmt.Errorf("W archiwum nie ma programu dla Linuksa")
	}
	if st, err := os.Stat(exe); err == nil {
		_ = os.Chmod(exe, st.Mode()|0o755)
	}
	icon := findIconInDir(dest, name)
	if icon == "" {
		icon = fetchIconFile(strFromMap(meta, "avatar"), key)
	}
	if icon == "" {
		icon = "application-x-executable"
	}
	_ = os.MkdirAll(desktopDir, 0o755)
	desk := filepath.Join(desktopDir, "kstore-"+slug(key)+".desktop")
	runner := ""
	if ai != "" {
		runner = fmt.Sprintf(`"%s" `, filepath.Join(exeDir, "run-appimage.sh"))
	}
	summ := strFromMap(meta, "summary")
	var sb strings.Builder
	fmt.Fprintf(&sb, "[Desktop Entry]\nType=Application\nName=%s\n", desktopEscape(name))
	if summ != "" {
		fmt.Fprintf(&sb, "Comment=%s\n", desktopEscape(summ))
	}
	fmt.Fprintf(&sb, "Exec=%s\"%s\" %%U\nPath=%s\nIcon=%s\nCategories=Utility;\nTerminal=false\nX-KStore=true\n",
		runner, exe, filepath.Dir(exe), icon)
	_ = os.WriteFile(desk, []byte(sb.String()), 0o644)
	_, _, _ = runCmd(15*time.Second, nil, "update-desktop-database", desktopDir)
	icStored := ""
	if strings.HasPrefix(icon, "/") {
		icStored = icon
	}
	src := "file"
	if strFromMap(meta, "repo") != "" {
		src = "github"
	}
	_ = dbUpdate(func(db map[string]map[string]any) {
		db[key] = map[string]any{
			"type": "portable", "dir": dest, "file": exe, "desktop": desk, "icon": icStored,
			"name": name, "summary": summ, "tag": strFromMap(meta, "tag"),
			"repo": strFromMap(meta, "repo"), "asset_kind": "archive", "source": src,
			"installed": time.Now().Unix(),
		}
	})
	say(fmt.Sprintf("Zainstalowano %s w %s", name, strings.Replace(dest, homeDir, "~", 1)))
	return nil
}

func wineInstall(path string, meta map[string]any, kind string) error {
	if !hasBin("wine") {
		return fmt.Errorf("Wine nie jest zainstalowany (Ustawienia → Porządki i Wine)")
	}
	st := settingsLoad()
	shared := boolFromMap(st, "wineSharedPrefix")
	reStem := regexp.MustCompile(`(?i)([-_ ]?(setup|installer|install|x64|x86_64|win(64|32)?|portable)\b.*$)|(\.(exe|msi|zip|7z))$`)
	stem := strings.TrimSpace(reStem.ReplaceAllString(filepath.Base(path), ""))
	if stem == "" {
		stem = filepath.Base(path)
	}
	name := strFromMap(meta, "name")
	if name == "" {
		name = stem
	}
	key := strFromMap(meta, "key")
	if key == "" {
		key = "wine:" + slug(name)
	}
	preName := slug(name)
	if shared {
		preName = "wspolny"
	}
	prefix := filepath.Join(wineDir, preName)
	env := append(ensureEnv(os.Environ()), "WINEPREFIX="+prefix, "WINEDEBUG=-all")
	_ = os.MkdirAll(prefix, 0o755)
	say("Przygotowuję prefiks Wine (pierwszy raz trwa chwilę)…")
	say("PROGRESS 0.1")
	_ = runStream(env, "", "wineboot", "-u")
	dpi := int(numFromMap(st, "wineDpi"))
	if dpi <= 0 {
		dpi = 96
	}
	_, _, _ = runCmd(30*time.Second, env, "wine", "reg", "add", `HKCU\Control Panel\Desktop`, "/v", "LogPixels", "/t", "REG_DWORD", "/d", fmt.Sprintf("%d", dpi), "/f")
	wdesk := filepath.Join(desktopDir, "wine")
	collectDesks := func() map[string]bool {
		m := map[string]bool{}
		_ = filepath.WalkDir(wdesk, func(p string, d fs.DirEntry, err error) error {
			if err == nil && !d.IsDir() && strings.HasSuffix(p, ".desktop") {
				m[p] = true
			}
			return nil
		})
		return m
	}
	before := collectDesks()
	mainExe := ""
	if kind == "winzip" {
		dest := filepath.Join(prefix, "drive_c", "KStore", slug(name))
		if err := extractArchive(path, dest); err != nil {
			return err
		}
		reSkip := regexp.MustCompile(`(?i)(unins|crash|update|helper|setup)`)
		mainExe = bestFile(dest, name, func(_, fn string) bool {
			return strings.HasSuffix(strings.ToLower(fn), ".exe") && !reSkip.MatchString(fn)
		})
		if mainExe == "" {
			return fmt.Errorf("W archiwum nie ma pliku .exe")
		}
	} else {
		say("Uruchamiam instalator – dokończ instalację w jego oknie…")
		say("PROGRESS 0.3")
		if strings.HasSuffix(strings.ToLower(path), ".msi") {
			_ = runStream(env, filepath.Dir(path), "wine", "msiexec", "/i", path)
		} else {
			_ = runStream(env, filepath.Dir(path), "wine", path)
		}
		_, _, _ = runCmd(3600*time.Second, env, "wineserver", "-w")
	}
	say("PROGRESS 0.85")
	after := collectDesks()
	reJunk := regexp.MustCompile(`(?i)(uninstall|odinstaluj|readme|help)`)
	var desktops []string
	for p := range after {
		if !before[p] && !reJunk.MatchString(filepath.Base(p)) {
			desktops = append(desktops, p)
		}
	}
	sort.Strings(desktops)
	if len(desktops) == 0 {
		if mainExe == "" {
			storeDir := filepath.Join(prefix, "drive_c", "KStore")
			_ = os.MkdirAll(storeDir, 0o755)
			mainExe = filepath.Join(storeDir, filepath.Base(path))
			if !strings.HasSuffix(strings.ToLower(path), ".msi") {
				_ = copyFile(path, mainExe)
			}
		}
		_ = os.MkdirAll(desktopDir, 0o755)
		desk := filepath.Join(desktopDir, "kstore-"+slug(key)+".desktop")
		ic := fetchIconFile(strFromMap(meta, "avatar"), key)
		if ic == "" {
			ic = "wine"
		}
		content := fmt.Sprintf("[Desktop Entry]\nType=Application\nName=%s\nComment=Program Windows (Wine)\nExec=env WINEPREFIX=\"%s\" WINEDEBUG=-all wine \"%s\"\nPath=%s\nIcon=%s\nCategories=Wine;\nTerminal=false\nX-KStore=true\n",
			desktopEscape(name), prefix, mainExe, filepath.Dir(mainExe), ic)
		_ = os.WriteFile(desk, []byte(content), 0o644)
		desktops = []string{desk}
	}
	_, _, _ = runCmd(15*time.Second, nil, "update-desktop-database", desktopDir)
	disp := name
	if b, err := os.ReadFile(desktops[0]); err == nil {
		for _, line := range strings.Split(string(b), "\n") {
			if strings.HasPrefix(line, "Name=") {
				disp = strings.TrimSpace(line[5:])
				break
			}
		}
	}
	summ := strFromMap(meta, "summary")
	if summ == "" {
		summ = "Program Windows (Wine)"
	}
	src := "file"
	if strFromMap(meta, "repo") != "" {
		src = "github"
	}
	_ = dbUpdate(func(db map[string]map[string]any) {
		db[key] = map[string]any{
			"type": "wine", "prefix": prefix, "desktops": desktops, "desktop": desktops[0],
			"name": disp, "file": mainExe, "summary": summ, "tag": strFromMap(meta, "tag"),
			"repo": strFromMap(meta, "repo"), "asset_kind": kind, "source": src,
			"shared": shared, "installed": time.Now().Unix(),
		}
	})
	say(fmt.Sprintf("Zainstalowano %s (Wine)", disp))
	return nil
}

func installFile(path, kind string, meta map[string]any) error {
	abs, err := filepath.Abs(path)
	if err != nil || !isFile(abs) {
		return fmt.Errorf("Nie ma takiego pliku")
	}
	if meta == nil {
		meta = map[string]any{}
	}
	if kind == "" {
		if k, _, ok := classifyFile(filepath.Base(abs)); ok {
			kind = k
		} else if f, oerr := os.Open(abs); oerr == nil {
			head := make([]byte, 4)
			_, _ = f.Read(head)
			f.Close()
			if bytes.HasPrefix(head, []byte("MZ")) {
				kind = "exe"
			}
		}
	}
	if kind == "" {
		return fmt.Errorf("Nieznany format pliku")
	}
	lbl := kindLabels[kind]
	if lbl == "" {
		lbl = kind
	}
	say("Rodzaj pliku: " + lbl)
	d := detectDistro()
	switch kind {
	case "appimage":
		if err := appimageAddLocal(abs); err != nil {
			return err
		}
	case "deb":
		if d.NativePM == "apt" {
			say("Instaluję pakiet DEB przez APT (okno hasła KStore)…")
			argv, env := elevateCmd([]string{"apt-get", "install", "-y", abs})
			if rc := runStream(env, "", argv[0], argv[1:]...); rc != 0 {
				return fmt.Errorf("apt-get nie zainstalował pakietu .deb")
			}
		} else if d.NativePM == "arch" {
			if rc := runStream(ensureEnv(os.Environ()), "", "sh", filepath.Join(exeDir, "deb-install.sh"), abs); rc != 0 {
				return fmt.Errorf("Instalacja .deb nie powiodła się")
			}
		} else {
			return fmt.Errorf("Pakiety .deb są obsługiwane natywnie na Ubuntu/Debian oraz konwertowane na Arch Linux")
		}
	case "rpm":
		switch d.NativePM {
		case "dnf":
			say("Instaluję pakiet RPM przez DNF (okno hasła KStore)…")
			argv, env := elevateCmd([]string{dnfBin(), "install", "-y", abs})
			if rc := runStream(env, "", argv[0], argv[1:]...); rc != 0 {
				return fmt.Errorf("dnf nie zainstalował pakietu .rpm")
			}
		case "zypper":
			say("Instaluję pakiet RPM przez Zypper (okno hasła KStore)…")
			argv, env := elevateCmd([]string{"zypper", "--non-interactive", "install", abs})
			if rc := runStream(env, "", argv[0], argv[1:]...); rc != 0 {
				return fmt.Errorf("zypper nie zainstalował pakietu .rpm")
			}
		case "arch":
			pkg, err := rpmBuild(abs)
			if err != nil {
				return err
			}
			say("Instaluję pakiet (okno hasła KStore)…")
			say("PROGRESS 0.8")
			argv, env := elevateCmd([]string{"pacman", "-U", "--noconfirm", pkg})
			if rc := runStream(env, "", argv[0], argv[1:]...); rc != 0 {
				return fmt.Errorf("pacman nie zainstalował pakietu")
			}
			_ = os.RemoveAll(filepath.Dir(pkg))
		default:
			return fmt.Errorf("Pakiety .rpm są obsługiwane natywnie na Fedora/openSUSE oraz konwertowane na Arch Linux")
		}
	case "pacman":
		if d.NativePM != "arch" {
			return fmt.Errorf("Pakiety .pkg.tar.zst wymagają Arch Linux (pacman)")
		}
		if err := lockPacmanCheck(); err != nil {
			return err
		}
		say("Instaluję pakiet Arch (okno hasła KStore)…")
		argv, env := elevateCmd([]string{"pacman", "-U", "--noconfirm", abs})
		if rc := runStream(env, "", argv[0], argv[1:]...); rc != 0 {
			return fmt.Errorf("pacman nie zainstalował pakietu")
		}
	case "flatpak":
		if !hasBin("flatpak") {
			return fmt.Errorf("Flatpak nie jest zainstalowany")
		}
		_, _, _ = runCmd(30*time.Second, ensureEnv(os.Environ()), "flatpak", "remote-add", "--user", "--if-not-exists", "flathub", "https://dl.flathub.org/repo/flathub.flatpakrepo")
		flag := "--bundle"
		if strings.HasSuffix(strings.ToLower(abs), ".flatpakref") {
			flag = "--from"
		}
		if rc := runStream(ensureEnv(os.Environ()), "", "flatpak", "install", "--user", "-y", flag, abs); rc != 0 {
			return fmt.Errorf("flatpak nie zainstalował pliku")
		}
	case "archive":
		if err := portableInstall(abs, meta); err != nil {
			return err
		}
	case "exe", "winzip":
		if err := wineInstall(abs, meta, kind); err != nil {
			return err
		}
	default:
		return fmt.Errorf("Nieobsługiwany format")
	}
	if key := strFromMap(meta, "key"); key != "" && (kind == "deb" || kind == "rpm" || kind == "pacman" || kind == "flatpak") {
		_ = dbUpdate(func(db map[string]map[string]any) {
			e := db[key]
			if e == nil {
				e = map[string]any{}
			}
			e["tag"] = strFromMap(meta, "tag")
			e["repo"] = strFromMap(meta, "repo")
			e["name"] = strFromMap(meta, "name")
			e["summary"] = strFromMap(meta, "summary")
			e["source"] = "github"
			e["asset_kind"] = kind
			e["managed"] = kind
			e["installed"] = time.Now().Unix()
			db[key] = e
		})
	}
	say("PROGRESS 1")
	say("Gotowe")
	return nil
}

func genericRemove(key string) error {
	e := dbLoad()[key]
	if e == nil {
		return appimageRemove(key)
	}
	managed := strFromMap(e, "managed")
	if managed == "deb" || managed == "rpm" || managed == "pacman" {
		return fmt.Errorf("Ten program jest pakietem systemowym – usuń go z listy %s w Bibliotece", detectDistro().NativeLabel)
	}
	switch strFromMap(e, "type") {
	case "wine":
		for _, d := range sliceStr(e, "desktops") {
			if isFile(d) {
				_ = os.Remove(d)
			}
		}
		pre := strFromMap(e, "prefix")
		if pre != "" && strings.HasPrefix(pre, wineDir) && !boolFromMap(e, "shared") {
			_ = os.RemoveAll(pre)
		}
		_ = dbUpdate(func(db map[string]map[string]any) { delete(db, key) })
		_, _, _ = runCmd(15*time.Second, nil, "update-desktop-database", desktopDir)
		nm := strFromMap(e, "name")
		if nm == "" {
			nm = key
		}
		say("Usunięto " + nm)
		return nil
	case "portable":
		d := strFromMap(e, "dir")
		if strings.HasPrefix(d, appsDir+"/") {
			_ = os.RemoveAll(d)
		}
		for _, k := range []string{"desktop", "icon"} {
			p := strFromMap(e, k)
			if p != "" && isFile(p) && (strings.HasPrefix(p, desktopDir) || strings.HasPrefix(p, iconDir)) {
				_ = os.Remove(p)
			}
		}
		_ = dbUpdate(func(db map[string]map[string]any) { delete(db, key) })
		_, _, _ = runCmd(15*time.Second, nil, "update-desktop-database", desktopDir)
		nm := strFromMap(e, "name")
		if nm == "" {
			nm = key
		}
		say("Usunięto " + nm)
		return nil
	}
	return appimageRemove(key)
}

func localAppImagesWithDB(db map[string]map[string]any) []map[string]any {
	known := map[string]bool{}
	for _, e := range db {
		if f := strFromMap(e, "file"); f != "" {
			known[f] = true
		}
	}
	dirs := []string{appsDir, filepath.Join(homeDir, "Downloads"), filepath.Join(homeDir, "Pobrane")}
	res := []map[string]any{}
	for _, d := range dirs {
		ents, err := os.ReadDir(d)
		if err != nil {
			continue
		}
		for _, ent := range ents {
			if !strings.HasSuffix(strings.ToLower(ent.Name()), ".appimage") {
				continue
			}
			p := filepath.Join(d, ent.Name())
			if known[p] || !isFile(p) {
				continue
			}
			st, _ := os.Stat(p)
			it := newItem("appimage-local", p, strings.TrimSuffix(ent.Name(), filepath.Ext(ent.Name())),
				strings.Replace(d, homeDir, "~", 1), "", "", "application-x-executable", false)
			if st != nil {
				it["size"] = st.Size()
			}
			res = append(res, it)
		}
	}
	return res
}

func localDebs() []map[string]any {
	inst := installedPackagesMap()
	res := []map[string]any{}
	reStrip := regexp.MustCompile(`(?i)[_-]\d.*$`)
	reArch := regexp.MustCompile(`(?i)[-_.](x86_64|amd64|x64|linux)$`)
	for _, d := range []string{filepath.Join(homeDir, "Downloads"), filepath.Join(homeDir, "Pobrane")} {
		ents, err := os.ReadDir(d)
		if err != nil {
			continue
		}
		for _, ent := range ents {
			if !strings.HasSuffix(strings.ToLower(ent.Name()), ".deb") {
				continue
			}
			p := filepath.Join(d, ent.Name())
			if !isFile(p) {
				continue
			}
			ctl := debControl(p)
			pkg := strings.ToLower(ctl["Package"])
			if pkg != "" && inst[pkg] != "" {
				continue
			}
			nm := pkg
			if nm == "" {
				nm = reStrip.ReplaceAllString(reArch.ReplaceAllString(strings.TrimSuffix(ent.Name(), filepath.Ext(ent.Name())), ""), "")
			}
			if nm == "" {
				nm = ent.Name()
			}
			summ := strings.SplitN(ctl["Description"], "\n", 2)[0]
			if summ == "" {
				summ = strings.Replace(d, homeDir, "~", 1) + "/" + ent.Name()
			}
			if len([]rune(summ)) > 150 {
				summ = string([]rune(summ)[:150])
			}
			st, _ := os.Stat(p)
			it := newItem("deb", p, nm, summ, ctl["Version"], "", "application-x-deb", false)
			if pkg != "" {
				it["iconName"] = pkg
			}
			if st != nil {
				it["size"] = st.Size()
			}
			it["file"] = strings.Replace(d, homeDir, "~", 1) + "/" + ent.Name()
			res = append(res, it)
		}
	}
	return res
}

func localFiles() []map[string]any {
	known := map[string]bool{}
	for _, e := range dbLoad() {
		if f := strFromMap(e, "file"); f != "" {
			known[f] = true
		}
	}
	inst := installedPackagesMap()
	seen := map[string]bool{}
	type fileRow struct {
		m     map[string]any
		mtime int64
	}
	var rows []fileRow
	reExt := regexp.MustCompile(`(?i)\.(pkg\.tar\.\w+|tar\.\w+|appimage|flatpakref|flatpak|deb|rpm|zip|7z|tgz|exe|msi)$`)
	for _, d := range []string{
		filepath.Join(homeDir, "Downloads"), filepath.Join(homeDir, "Pobrane"),
		filepath.Join(homeDir, "Pulpit"), filepath.Join(homeDir, "Desktop"),
	} {
		ents, err := os.ReadDir(d)
		if err != nil {
			continue
		}
		for _, ent := range ents {
			p := filepath.Join(d, ent.Name())
			if seen[p] || known[p] || !isFile(p) {
				continue
			}
			kind, _, ok := classifyFile(ent.Name())
			if !ok {
				nl := strings.ToLower(ent.Name())
				if strings.HasSuffix(nl, ".exe") || strings.HasSuffix(nl, ".msi") {
					kind = "exe"
				} else {
					continue
				}
			}
			nm := ent.Name()
			summ := strings.Replace(d, homeDir, "~", 1) + "/" + ent.Name()
			if kind == "deb" {
				ctl := debControl(p)
				pkg := strings.ToLower(ctl["Package"])
				if pkg != "" && inst[pkg] != "" {
					continue
				}
				if pkg != "" {
					nm = pkg
				}
				if desc := strings.SplitN(ctl["Description"], "\n", 2)[0]; desc != "" {
					if len([]rune(desc)) > 150 {
						desc = string([]rune(desc)[:150])
					}
					summ = desc
				}
			}
			seen[p] = true
			st, _ := os.Stat(p)
			var sz, mt int64
			if st != nil {
				sz, mt = st.Size(), st.ModTime().Unix()
			}
			icName := "application-x-executable"
			switch kind {
			case "exe", "winzip":
				icName = "wine"
			case "deb":
				icName = "application-x-deb"
			}
			it := newItem("file", p, reExt.ReplaceAllString(nm, ""), summ, "", "", icName, false)
			it["kind"] = kind
			lbl := kindLabels[kind]
			if lbl == "" {
				lbl = kind
			}
			it["kindLabel"] = lbl
			it["size"] = sz
			it["mtime"] = mt
			rows = append(rows, fileRow{it, mt})
		}
	}
	sort.Slice(rows, func(i, j int) bool { return rows[i].mtime > rows[j].mtime })
	res := make([]map[string]any, len(rows))
	for i, r := range rows {
		res[i] = r.m
	}
	return res
}

func pickFile() (map[string]any, error) {
	pat := "*.exe *.msi *.deb *.rpm *.AppImage *.appimage *.flatpak *.flatpakref *.pkg.tar.zst *.pkg.tar.xz *.tar.gz *.tar.xz *.zip *.7z"
	start := filepath.Join(homeDir, "Pobrane") + "/"
	if !isDir(start) {
		start = homeDir + "/"
	}
	var code int
	var out string
	if hasBin("zenity") {
		code, out, _ = runCmd(3600*time.Second, ensureEnv(os.Environ()), "zenity", "--file-selection",
			"--title=Wybierz plik do zainstalowania", "--filename="+start,
			"--file-filter=Programy i pakiety | "+pat, "--file-filter=Wszystkie pliki | *")
	} else if hasBin("kdialog") {
		code, out, _ = runCmd(3600*time.Second, ensureEnv(os.Environ()), "kdialog", "--getopenfilename", start, pat)
	} else {
		return nil, fmt.Errorf("Brak zenity/kdialog")
	}
	p := strings.TrimSpace(out)
	if code == 0 && p != "" {
		return map[string]any{"path": p}, nil
	}
	return map[string]any{"path": ""}, nil
}
