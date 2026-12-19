package main

import (
	"fmt"
	"net/url"
	"regexp"
	"sort"
	"strings"
	"sync"
	"time"
)

var rePacmanSs = regexp.MustCompile(`^(\S+)/(\S+) (\S+)`)

func searchArch(q string) ([]map[string]any, error) {
	_, o, _ := runCmd(25*time.Second, nil, "pacman", "-Ss", "--", q)
	inst := pacmanInstalled()
	lines := strings.Split(o, "\n")
	var res []map[string]any
	for i := 0; i < len(lines); {
		if m := rePacmanSs.FindStringSubmatch(lines[i]); m != nil {
			desc := ""
			if i+1 < len(lines) && strings.HasPrefix(lines[i+1], " ") {
				desc = strings.TrimSpace(lines[i+1])
			}
			repo, name, ver := m[1], m[2], m[3]
			_, installed := inst[name]
			it := newItem("arch", name, name, desc, ver, "", name, installed)
			it["repo"] = repo
			res = append(res, it)
			i += 2
		} else {
			i++
		}
	}
	ranked := rankMaps(res, q, func(m map[string]any) string { return strFromMap(m, "name") })
	if len(ranked) > listLimit {
		ranked = ranked[:listLimit]
	}
	return ranked, nil
}

func searchAUR(q string) ([]map[string]any, error) {
	if len([]rune(q)) < 2 {
		return []map[string]any{}, nil
	}
	var d struct {
		Results []struct {
			Name        string  `json:"Name"`
			Description string  `json:"Description"`
			Version     string  `json:"Version"`
			Popularity  float64 `json:"Popularity"`
			NumVotes    int     `json:"NumVotes"`
			OutOfDate   *int64  `json:"OutOfDate"`
		} `json:"results"`
	}
	u := "https://aur.archlinux.org/rpc/v5/search/" + url.PathEscape(q) + "?by=name-desc"
	if err := httpJSON(u, nil, nil, 20*time.Second, &d); err != nil {
		return nil, err
	}
	sort.SliceStable(d.Results, func(i, j int) bool {
		return d.Results[i].Popularity > d.Results[j].Popularity
	})
	if len(d.Results) > 200 {
		d.Results = d.Results[:200]
	}
	inst := pacmanInstalled()
	ql := strings.ToLower(q)
	var exact, rest []map[string]any
	for _, r := range d.Results {
		_, installed := inst[r.Name]
		it := newItem("aur", r.Name, r.Name, r.Description, r.Version, "", r.Name, installed)
		it["votes"] = r.NumVotes
		it["popularity"] = float64(int(r.Popularity*100+0.5)) / 100
		it["outOfDate"] = r.OutOfDate != nil && *r.OutOfDate > 0
		if strings.Contains(strings.ToLower(r.Name), ql) {
			exact = append(exact, it)
		} else {
			rest = append(rest, it)
		}
	}
	exact = rankMaps(exact, q, func(m map[string]any) string { return strFromMap(m, "name") })
	combined := append(exact, rest...)
	if len(combined) > listLimit {
		combined = combined[:listLimit]
	}
	return combined, nil
}

func searchFlatpak(q string) ([]map[string]any, error) {
	var d struct {
		Hits []struct {
			AppID                string `json:"app_id"`
			Name                 string `json:"name"`
			Summary              string `json:"summary"`
			Icon                 string `json:"icon"`
			Type                 string `json:"type"`
			DeveloperName        string `json:"developer_name"`
			VerificationVerified bool   `json:"verification_verified"`
		} `json:"hits"`
	}
	payload := map[string]any{"query": q, "filters": []any{}}
	if err := httpJSON("https://flathub.org/api/v2/search", payload, nil, 20*time.Second, &d); err != nil {
		return nil, err
	}
	inst := flatpakInstalled()
	res := make([]map[string]any, 0, min(len(d.Hits), listLimit))
	for _, h := range d.Hits {
		tp := h.Type
		if tp == "" {
			tp = "desktop-application"
		}
		if tp != "desktop-application" && tp != "console-application" {
			continue
		}
		nm := h.Name
		if nm == "" {
			nm = h.AppID
		}
		_, installed := inst[h.AppID]
		it := newItem("flatpak", h.AppID, nm, h.Summary, "", h.Icon, "", installed)
		it["developer"] = h.DeveloperName
		it["verified"] = h.VerificationVerified
		res = append(res, it)
		if len(res) >= listLimit {
			break
		}
	}
	return res, nil
}

func searchAppImage(q string) ([]map[string]any, error) {
	f, err := appImageFeed(false)
	if err != nil {
		return nil, err
	}
	db := dbLoad()
	ql := strings.ToLower(q)
	var hits []feedEntry
	for _, it := range f {
		if strings.Contains(strings.ToLower(it.Name), ql) || strings.Contains(strings.ToLower(it.Desc), ql) {
			hits = append(hits, it)
		}
	}
	sort.SliceStable(hits, func(i, j int) bool {
		gi, gj := 1, 1
		if hits[i].GH != "" {
			gi = 0
		}
		if hits[j].GH != "" {
			gj = 0
		}
		return gi < gj
	})
	maps := make([]map[string]any, 0, len(hits))
	for _, it := range hits {
		maps = append(maps, appImageItemMap(it, db))
	}
	ranked := rankMaps(maps, q, func(m map[string]any) string { return strFromMap(m, "name") })
	if len(ranked) > listLimit {
		ranked = ranked[:listLimit]
	}
	return ranked, nil
}

func searchGitHub(q string) ([]map[string]any, error) {
	db := dbLoad()
	words := strings.Fields(strings.ToLower(q))
	seen := map[string]bool{}
	var res []map[string]any
	queries := []string{q + " topic:appimage", q + " appimage in:readme,description"}
	for _, gq := range queries {
		var d struct {
			Items []ghRepoEntry `json:"items"`
		}
		u := "https://api.github.com/search/repositories?sort=stars&per_page=30&q=" + url.QueryEscape(gq)
		if err := httpJSON(u, nil, map[string]string{"Accept": "application/vnd.github+json"}, 20*time.Second, &d); err != nil {
			if len(res) == 0 && strings.Contains(err.Error(), "403") {
				return nil, fmt.Errorf("Limit zapytań GitHub (10/min) – spróbuj za chwilę")
			}
			continue
		}
		for _, r := range d.Items {
			if r.Archived || seen[r.FullName] {
				continue
			}
			hay := strings.ToLower(r.FullName + " " + r.Description)
			ok := true
			for _, w := range words {
				if !strings.Contains(hay, w) {
					ok = false
					break
				}
			}
			if ok {
				seen[r.FullName] = true
				res = append(res, ghItemMap(r, db))
			}
		}
		if len(res) >= 40 {
			break
		}
	}
	ranked := rankMaps(res, q, func(m map[string]any) string { return strFromMap(m, "name") })
	if len(ranked) > listLimit {
		ranked = ranked[:listLimit]
	}
	return ranked, nil
}

func cmdSearch(source, q string) ([]map[string]any, error) {
	q = strings.TrimSpace(q)
	if q == "" {
		return []map[string]any{}, nil
	}
	d := detectDistro()
	switch source {
	case "arch":
		if d.NativePM != "arch" {
			return nativeSearch(d, q)
		}
		return searchArch(q)
	case "aur":
		if !d.SupportsAUR {
			return []map[string]any{}, nil
		}
		return searchAUR(q)
	case "flatpak":
		return searchFlatpak(q)
	case "appimage":
		return searchAppImage(q)
	case "github":
		return searchGitHub(q)
	default:
		return nil, fmt.Errorf("nieznane źródło wyszukiwania: %s", source)
	}
}

func cmdSearchAll(q string) map[string]any {
	q = strings.TrimSpace(q)
	d := detectDistro()
	sources := []string{"arch", "flatpak", "appimage", "github"}
	if d.SupportsAUR {
		sources = []string{"arch", "aur", "flatpak", "appimage", "github"}
	}
	results := map[string][]map[string]any{}
	errorsMap := map[string]string{}
	var mu sync.Mutex
	var wg sync.WaitGroup
	for _, s := range sources {
		wg.Add(1)
		go func(src string) {
			defer wg.Done()
			list, err := cmdSearch(src, q)
			mu.Lock()
			if err != nil {
				results[src] = []map[string]any{}
				errorsMap[src] = err.Error()
			} else {
				if list == nil {
					list = []map[string]any{}
				}
				results[src] = list
			}
			mu.Unlock()
		}(s)
	}
	wg.Wait()
	return map[string]any{"results": results, "errors": errorsMap}
}
