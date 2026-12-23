package main

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"
)

func TestValidPkgID(t *testing.T) {
	good := []string{"Mozilla.Firefox", "7zip.7zip", "Notepad++.Notepad++", "prism-launcher", "git/tool"}
	for _, id := range good {
		if !validPkgID(id) {
			t.Fatalf("expected valid ID: %q", id)
		}
	}
	bad := []string{"", "-flag", "foo; rm -rf", "a b", "$(whoami)", "foo`id`"}
	for _, id := range bad {
		if validPkgID(id) {
			t.Fatalf("expected invalid ID: %q", id)
		}
	}
}

func TestParseWingetTableENAndPL(t *testing.T) {
	en := `
Name                Id                     Version   Available Source
---------------------------------------------------------------------
Mozilla Firefox     Mozilla.Firefox        135.0     136.0     winget
7-Zip 24.09         7zip.7zip              24.09               winget
2 upgrades available.
`
	inst := parseWingetTable(en, "installed")
	if len(inst) != 2 {
		t.Fatalf("expected 2 installed, got %d: %+v", len(inst), inst)
	}
	if inst[0].ID != "Mozilla.Firefox" || inst[0].OldVersion != "135.0" || inst[0].Version != "136.0" || !inst[0].Installed {
		t.Fatalf("unexpected firefox row: %+v", inst[0])
	}
	upd := parseWingetTable(en, "updates")
	if len(upd) != 1 || upd[0].ID != "Mozilla.Firefox" {
		t.Fatalf("expected 1 update (Firefox), got %+v", upd)
	}

	pl := `
Nazwa               Identyfikator               Wersja  Dostępne  Źródło
------------------------------------------------------------------------
Visual Studio Code  Microsoft.VisualStudioCode  1.97    1.98      winget
`
	plUpd := parseWingetTable(pl, "updates")
	if len(plUpd) != 1 || plUpd[0].ID != "Microsoft.VisualStudioCode" || plUpd[0].Version != "1.98" {
		t.Fatalf("unexpected Polish winget parse: %+v", plUpd)
	}
}

func TestParseScoopAndChoco(t *testing.T) {
	sList := `
Installed apps:

Name   Version  Source  Updated
----   -------  ------  -------
git    2.48.1   main    2026-01-01
jq     1.7.1    main    2026-01-02
`
	sl := parseScoopList(sList)
	if len(sl) != 2 || sl[0].ID != "git" || sl[1].Version != "1.7.1" {
		t.Fatalf("unexpected scoop list: %+v", sl)
	}

	sSearch := "git (2.48.1)\n7zip (24.09)\n"
	ss := parseScoopSearch(sSearch)
	if len(ss) != 2 || ss[1].ID != "7zip" {
		t.Fatalf("unexpected scoop search: %+v", ss)
	}

	sStatus := `
Scoop is up to date.

Name   Installed Version   Latest Version   Missing Dependencies
----   -----------------   --------------   --------------------
git    2.47.0              2.48.1
`
	st := parseScoopStatus(sStatus)
	if len(st) != 1 || st[0].OldVersion != "2.47.0" || st[0].Version != "2.48.1" {
		t.Fatalf("unexpected scoop status: %+v", st)
	}

	chUpd := "firefox|135.0|136.0|false\n7zip|24.08|24.09|true\n"
	cu := parseChocoPipes(chUpd, "updates")
	if len(cu) != 2 || cu[0].ID != "firefox" || cu[1].Version != "24.09" {
		t.Fatalf("unexpected choco updates: %+v", cu)
	}
}

func TestClassifyAndPickWindowsAsset(t *testing.T) {
	assets := []GHAsset{
		{Name: "app-linux-x86_64.AppImage", Size: 10},
		{Name: "app-darwin-arm64.dmg", Size: 10},
		{Name: "app-1.0-win-x64.zip", Size: 100},
		{Name: "app-1.0-win-x64-setup.exe", Size: 200},
		{Name: "app-1.0-win-x64.msi", Size: 210},
		{Name: "app-1.0-win-x64.msi.sha256", Size: 1},
	}
	best, ok := bestWindowsAsset(assets)
	if !ok {
		t.Fatalf("expected best Windows asset")
	}
	if best.Name != "app-1.0-win-x64.msi" || best.Kind != "msi" {
		t.Fatalf("got %+v, want msi installer", best)
	}
}

func TestPickLatestWindowsRelease(t *testing.T) {
	rels := []ghReleaseInfo{
		{
			TagName: "v7.4.0",
			Assets:  []GHAsset{{Name: "kstore-7.4.0-linux-x86_64.tar.gz", BrowserDownloadURL: "https://example/lin"}},
		},
		{
			TagName: "windows-v1.0.0",
			Assets: []GHAsset{
				{Name: "kstore-windows-amd64.exe", BrowserDownloadURL: "https://example/1.0.0"},
				{Name: "kstore-windows-amd64.exe.sha256", BrowserDownloadURL: "https://example/1.0.0.sha"},
			},
		},
		{
			TagName: "windows-v1.2.0",
			Assets: []GHAsset{
				{Name: "kstore-windows-amd64.exe", BrowserDownloadURL: "https://example/1.2.0"},
				{Name: "kstore-windows-amd64.exe.sha256", BrowserDownloadURL: "https://example/1.2.0.sha"},
			},
		},
	}
	tag, latest, exeURL, _, shaURL, _, _, ok := pickLatestWindowsRelease(rels, "amd64")
	if !ok || tag != "windows-v1.2.0" || latest != "1.2.0" || exeURL != "https://example/1.2.0" || shaURL != "https://example/1.2.0.sha" {
		t.Fatalf("unexpected release pick: ok=%v tag=%s latest=%s exe=%s sha=%s", ok, tag, latest, exeURL, shaURL)
	}
}

func TestServerAuthAndEndpoints(t *testing.T) {
	t.Setenv("XDG_CACHE_HOME", t.TempDir())
	t.Setenv("XDG_CONFIG_HOME", t.TempDir())
	tasks := newTaskManager()
	quit := make(chan struct{}, 1)
	srv := newServer("secret-token-123", tasks, quit)
	ts := httptest.NewServer(srv.handler())
	defer ts.Close()

	// Unauthenticated API request must be rejected.
	resp, err := http.Get(ts.URL + "/api/status")
	if err != nil {
		t.Fatal(err)
	}
	resp.Body.Close()
	if resp.StatusCode != http.StatusForbidden {
		t.Fatalf("expected 403 without token, got %d", resp.StatusCode)
	}

	// Authenticated catalog request must return curated items & collections.
	req, _ := http.NewRequest(http.MethodGet, ts.URL+"/api/catalog", nil)
	req.Header.Set("X-KStore-Token", "secret-token-123")
	resp2, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp2.Body.Close()
	if resp2.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 with token, got %d", resp2.StatusCode)
	}
	var cat struct {
		Items       []AppItem    `json:"items"`
		Collections []Collection `json:"collections"`
	}
	if err := json.NewDecoder(resp2.Body).Decode(&cat); err != nil {
		t.Fatal(err)
	}
	if len(cat.Items) < 50 || len(cat.Collections) < 6 {
		t.Fatalf("unexpected catalog sizes: items=%d collections=%d", len(cat.Items), len(cat.Collections))
	}

	// Settings roundtrip.
	body, _ := json.Marshal(Settings{Mode: "light", Preset: "ocean", Accent: "#2563eb", Notifications: false, AutoCheck: false, ConfirmDelete: true})
	reqS, _ := http.NewRequest(http.MethodPost, ts.URL+"/api/settings", bytes.NewReader(body))
	reqS.Header.Set("X-KStore-Token", "secret-token-123")
	respS, err := http.DefaultClient.Do(reqS)
	if err != nil {
		t.Fatal(err)
	}
	respS.Body.Close()
	if respS.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 saving settings, got %d", respS.StatusCode)
	}
	loaded := loadSettings()
	if loaded.Mode != "light" || loaded.Preset != "ocean" || loaded.Notifications {
		t.Fatalf("settings roundtrip mismatch: %+v", loaded)
	}

	// Embedded UI serves index.html.
	respUI, err := http.Get(ts.URL + "/")
	if err != nil {
		t.Fatal(err)
	}
	defer respUI.Body.Close()
	if respUI.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 for embedded UI, got %d", respUI.StatusCode)
	}
}

func TestDownloadParallelRange(t *testing.T) {
	payload := bytes.Repeat([]byte("KSTORE-WIN-"), 1024)
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Range") == "bytes=0-0" {
			w.Header().Set("Content-Range", "bytes 0-0/11264")
			w.WriteHeader(http.StatusPartialContent)
			_, _ = w.Write(payload[:1])
			return
		}
		w.Write(payload)
	}))
	defer srv.Close()
	dest := filepath.Join(t.TempDir(), "test.bin")
	if err := downloadFile(context.Background(), srv.URL+"/test.bin", dest, nil); err != nil {
		t.Fatal(err)
	}
	got, err := os.ReadFile(dest)
	if err != nil || !bytes.Equal(got, payload) {
		t.Fatalf("downloaded payload mismatch (err=%v)", err)
	}
}
