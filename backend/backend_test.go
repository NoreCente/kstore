package main

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync/atomic"
	"testing"
)

func TestValidArgs(t *testing.T) {
	dir := t.TempDir()
	pkg := filepath.Join(dir, "kstore-5.2.0-1-x86_64.pkg.tar.zst")
	if err := os.WriteFile(pkg, []byte("pkg"), 0o644); err != nil {
		t.Fatal(err)
	}
	notPkg := filepath.Join(dir, "notes.txt")
	if err := os.WriteFile(notPkg, []byte("txt"), 0o644); err != nil {
		t.Fatal(err)
	}
	badLink := filepath.Join(dir, "fake.pkg.tar.zst")
	if err := os.Symlink(notPkg, badLink); err != nil {
		t.Fatal(err)
	}

	cases := []struct {
		name string
		argv []string
		want bool
	}{
		{"install brave-bin", []string{"pacman", "-S", "--needed", "--noconfirm", "brave-bin"}, true},
		{"sysupgrade", []string{"pacman", "-Syu", "--noconfirm"}, true},
		{"remove", []string{"pacman", "-Rns", "--noconfirm", "foo"}, true},
		{"install local pkg", []string{"pacman", "-U", "--noconfirm", pkg}, true},
		{"block non-pkg", []string{"pacman", "-U", "--noconfirm", notPkg}, false},
		{"block symlink to non-pkg", []string{"pacman", "-U", "--noconfirm", badLink}, false},
		{"block --root", []string{"pacman", "-S", "--root=/tmp", "foo"}, false},
		{"block --dbpath", []string{"pacman", "-S", "--dbpath", "/tmp", "foo"}, false},
		{"block --overwrite", []string{"pacman", "-S", "--overwrite=*", "foo"}, false},
		{"block -r", []string{"pacman", "-S", "-r", "/tmp", "foo"}, false},
		{"block combined -rb", []string{"pacman", "-S", "-rb", "/tmp", "foo"}, false},
		{"block newline", []string{"pacman", "-S", "foo\nbar"}, false},
		{"block unknown op", []string{"pacman", "-Q", "foo"}, false},
		{"block non-pacman", []string{"sh", "-S", "foo"}, false},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			if got := validArgs(tc.argv); got != tc.want {
				t.Fatalf("validArgs(%v) = %v, want %v", tc.argv, got, tc.want)
			}
		})
	}
}

func TestStripAnsiOSC(t *testing.T) {
	in := "\x1b[32mOK\x1b[0m \x1b]3008;end=abc123\x1b\\done \x1b]0;title\x07end"
	got := reAnsi.ReplaceAllString(in, "")
	if got != "OK done end" {
		t.Fatalf("got %q, want %q", got, "OK done end")
	}
}

func TestPacmanArgs(t *testing.T) {
	got := pacmanArgs([]string{"python3", "/usr/share/kstore/kstore.py", "pacman", "-S", "--needed", "vlc"})
	want := []string{"-S", "--needed", "vlc"}
	if strings.Join(got, " ") != strings.Join(want, " ") {
		t.Fatalf("got %v, want %v", got, want)
	}
	if args := pacmanArgs([]string{"python3", "/usr/share/kstore/kstore.py", "cleanup", "pacman-cache"}); strings.Join(args, " ") != "-Scc --noconfirm" {
		t.Fatalf("unexpected cleanup args: %v", args)
	}
	if args := pacmanArgs([]string{"/usr/share/kstore/kstore-backend", "pacman", "-S", "htop"}); strings.Join(args, " ") != "-S htop" {
		t.Fatalf("unexpected go pacman args: %v", args)
	}
	if args := pacmanArgs([]string{"/usr/share/kstore/kstore-backend", "cleanup", "pacman-cache-keep"}); strings.Join(args, " ") != "-Sc --noconfirm" {
		t.Fatalf("unexpected pacman-cache-keep args: %v", args)
	}
	if args := pacmanArgs([]string{"flatpak", "update", "-y"}); args != nil {
		t.Fatalf("expected nil for flatpak, got %v", args)
	}
}

func TestGoBackendParity(t *testing.T) {
	// aurHelperFlags
	if f := strings.Join(aurHelperFlags("paru"), " "); !strings.Contains(f, "--skipreview") || strings.Contains(f, "--answerclean") {
		t.Fatalf("bad paru flags: %s", f)
	}
	if f := strings.Join(aurHelperFlags("yay"), " "); !strings.Contains(f, "--answerclean") {
		t.Fatalf("bad yay flags: %s", f)
	}

	// elevateCmd
	argv, _ := elevateCmd([]string{"pacman", "-S", "vlc"})
	if argv[0] != "sudo" && argv[0] != "pkexec" {
		t.Fatalf("unexpected elevate cmd: %v", argv)
	}

	// versionNewer & versionTuple
	if !versionNewer("7.3.0", "7.2.1") {
		t.Fatal("expected 7.3.0 > 7.2.1")
	}
	if versionNewer("7.2.1", "7.2.1") || versionNewer("6.9.0", "7.0.0") {
		t.Fatal("bad version comparison")
	}

	// categorizeAUR
	if cats := categorizeAUR("beammp-launcher", "multiplayer mod for BeamNG"); !strings.Contains(strings.Join(cats, ","), "games") {
		t.Fatalf("expected games category, got %v", cats)
	}
	if cats := categorizeAUR("antigravity-ide", "Google agentic IDE"); !strings.Contains(strings.Join(cats, ","), "development") {
		t.Fatalf("expected development category, got %v", cats)
	}

	// classifyFile
	if k, _, ok := classifyFile("App-x86_64.AppImage"); !ok || k != "appimage" {
		t.Fatalf("expected appimage, got %s %v", k, ok)
	}
	if k, _, ok := classifyFile("foo-win64.zip"); !ok || k != "winzip" {
		t.Fatalf("expected winzip, got %s %v", k, ok)
	}
	if _, _, ok := classifyFile("foo-arm64.deb"); ok {
		t.Fatal("expected arm64 deb rejected")
	}
	if _, _, ok := classifyFile("foo.sha256"); ok {
		t.Fatal("expected sha256 rejected")
	}

	// stripHTML
	if got := stripHTML("<ul><li>One</li><li>Two &amp; Three</li></ul>"); !strings.Contains(got, "• One") || !strings.Contains(got, "Two & Three") {
		t.Fatalf("bad stripHTML: %q", got)
	}

	// collections integrity (all 11 collections + key packages)
	if len(collections) != 11 {
		t.Fatalf("expected 11 collections, got %d", len(collections))
	}
	allIDs := map[string]bool{}
	for _, c := range collections {
		if c.ID == "" || c.Title == "" || len(c.Packages) == 0 {
			t.Fatalf("invalid collection: %+v", c)
		}
		for _, p := range c.Packages {
			allIDs[p.ID] = true
		}
	}
	for _, req := range []string{"antigravity", "antigravity-cli", "antigravity-ide", "beammp-launcher", "r2modman-bin", "prismlauncher", "modrinth-app", "minecraft-launcher"} {
		if !allIDs[req] {
			t.Fatalf("missing %s in collections", req)
		}
	}

	// dirSize
	d := t.TempDir()
	if err := os.WriteFile(filepath.Join(d, "a.bin"), bytes.Repeat([]byte("x"), 1024), 0o644); err != nil {
		t.Fatal(err)
	}
	if sz, cnt := dirSize(d); sz != 1024 || cnt != 1 {
		t.Fatalf("dirSize got %d %d, want 1024 1", sz, cnt)
	}

	// cachedLoad (TTL + force bypass + stale fallback)
	oldCache := cacheDir
	cacheDir = t.TempDir()
	defer func() { cacheDir = oldCache }()
	calls := 0
	v1, err := cachedLoad("test-item.json", 60*1e9, false, func() (map[string]int, error) {
		calls++
		return map[string]int{"n": calls}, nil
	})
	if err != nil || v1["n"] != 1 {
		t.Fatalf("first cachedLoad failed: %v %v", v1, err)
	}
	v2, _ := cachedLoad("test-item.json", 60*1e9, false, func() (map[string]int, error) {
		calls++
		return map[string]int{"n": calls}, nil
	})
	if v2["n"] != 1 || calls != 1 {
		t.Fatalf("expected cache hit, got %v calls=%d", v2, calls)
	}
	v3, _ := cachedLoad("test-item.json", 60*1e9, true, func() (map[string]int, error) {
		calls++
		return map[string]int{"n": calls}, nil
	})
	if v3["n"] != 2 || calls != 2 {
		t.Fatalf("expected force bypass, got %v calls=%d", v3, calls)
	}
	v4, err := cachedLoad("test-item.json", 60*1e9, true, func() (map[string]int, error) {
		return nil, errors.New("offline")
	})
	if err != nil || v4["n"] != 2 {
		t.Fatalf("expected stale fallback, got %v %v", v4, err)
	}

	// parsePacmanSize
	if got := parsePacmanSize("1.50 MiB"); got != 1572864 {
		t.Fatalf("parsePacmanSize got %d, want 1572864", got)
	}
	if got := parsePacmanSize("2048 B"); got != 2048 {
		t.Fatalf("parsePacmanSize got %d, want 2048", got)
	}
}

func TestEnsureEnv(t *testing.T) {
	env := ensureEnv([]string{"HOME=/home/test"})
	found := false
	for _, kv := range env {
		if strings.HasPrefix(kv, "PATH=") && strings.Contains(kv, "/usr/bin") {
			found = true
		}
	}
	if !found {
		t.Fatalf("expected PATH containing /usr/bin, got %v", env)
	}
	env2 := ensureEnv([]string{"PATH=/custom/bin", "HOME=/home/test"})
	foundCustom := false
	for _, kv := range env2 {
		if strings.HasPrefix(kv, "PATH=/custom/bin:") && strings.Contains(kv, "/usr/bin") {
			foundCustom = true
		}
	}
	if !foundCustom {
		t.Fatalf("expected custom PATH extended with /usr/bin, got %v", env2)
	}
}

func TestDownloadParallelRange(t *testing.T) {
	payload := bytes.Repeat([]byte("0123456789abcdef"), (9<<20)/16) // 9 MiB
	var rangeReqs atomic.Int32
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		rng := r.Header.Get("Range")
		if rng == "" {
			w.Header().Set("Content-Length", strconv.Itoa(len(payload)))
			w.Write(payload)
			return
		}
		rangeReqs.Add(1)
		parts := strings.Split(strings.TrimPrefix(rng, "bytes="), "-")
		start, _ := strconv.Atoi(parts[0])
		end, _ := strconv.Atoi(parts[1])
		if end >= len(payload) {
			end = len(payload) - 1
		}
		w.Header().Set("Content-Range", fmt.Sprintf("bytes %d-%d/%d", start, end, len(payload)))
		w.Header().Set("Content-Length", strconv.Itoa(end-start+1))
		w.WriteHeader(http.StatusPartialContent)
		w.Write(payload[start : end+1])
	}))
	defer srv.Close()

	dest := filepath.Join(t.TempDir(), "file.bin")
	if err := Download(context.Background(), srv.URL+"/file.bin", dest, 0); err != nil {
		t.Fatalf("Download failed: %v", err)
	}
	got, err := os.ReadFile(dest)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(got, payload) {
		t.Fatalf("downloaded bytes mismatch: got %d, want %d", len(got), len(payload))
	}
	if rangeReqs.Load() < 3 {
		t.Fatalf("expected probe + parallel range requests, got %d", rangeReqs.Load())
	}
	if _, err := os.Stat(dest + ".part"); !errors.Is(err, os.ErrNotExist) {
		t.Fatalf("leftover .part file exists")
	}
}

func TestDownload416Fallback(t *testing.T) {
	payload := []byte("hello from server that rejects range probe")
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Range") != "" {
			w.WriteHeader(http.StatusRequestedRangeNotSatisfiable)
			return
		}
		w.Header().Set("Content-Length", strconv.Itoa(len(payload)))
		w.Write(payload)
	}))
	defer srv.Close()

	dest := filepath.Join(t.TempDir(), "fallback.bin")
	if err := Download(context.Background(), srv.URL, dest, 0); err != nil {
		t.Fatalf("Download failed: %v", err)
	}
	got, err := os.ReadFile(dest)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(got, payload) {
		t.Fatalf("got %q, want %q", got, payload)
	}
}

func TestDownload404NoRetry(t *testing.T) {
	var hits atomic.Int32
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		hits.Add(1)
		w.WriteHeader(http.StatusNotFound)
	}))
	defer srv.Close()

	dest := filepath.Join(t.TempDir(), "missing.bin")
	err := Download(context.Background(), srv.URL, dest, 0)
	var he httpErr
	if !errors.As(err, &he) || he.code != 404 {
		t.Fatalf("expected httpErr 404, got %v", err)
	}
	if hits.Load() != 1 {
		t.Fatalf("expected 1 hit (no retry on 404), got %d", hits.Load())
	}
	if _, err := os.Stat(dest + ".part"); !errors.Is(err, os.ErrNotExist) {
		t.Fatalf("leftover .part file exists after 404")
	}
}

func TestDistroDetection(t *testing.T) {
	rel := parseOSRelease(`
# comment line
NAME="NixOS"
ID=nixos
PRETTY_NAME="NixOS 25.11 (Xantusia)"
VERSION_ID="25.11"
`)
	if rel["ID"] != "nixos" || rel["PRETTY_NAME"] != "NixOS 25.11 (Xantusia)" || rel["VERSION_ID"] != "25.11" {
		t.Fatalf("unexpected parseOSRelease result: %#v", rel)
	}

	cases := []struct {
		name      string
		osRel     string
		bins      map[string]bool
		wantPM    string
		wantFam   string
		wantAUR   bool
		wantDeb   bool
		wantRPM   bool
		wantShort string
	}{
		{"cachyos", "ID=cachyos\nID_LIKE=arch\nPRETTY_NAME=\"CachyOS Linux\"\n", map[string]bool{"pacman": true, "flatpak": true}, "arch", "arch", true, true, true, "Arch"},
		{"ubuntu", "ID=ubuntu\nID_LIKE=debian\nPRETTY_NAME=\"Ubuntu 24.04 LTS\"\n", map[string]bool{"apt-get": true}, "apt", "debian", false, true, false, "APT"},
		{"mint", "ID=linuxmint\nID_LIKE=\"ubuntu debian\"\nPRETTY_NAME=\"Linux Mint 22\"\n", map[string]bool{"apt-get": true}, "apt", "debian", false, true, false, "APT"},
		{"fedora41", "ID=fedora\nPRETTY_NAME=\"Fedora Linux 41\"\n", map[string]bool{"dnf5": true}, "dnf", "fedora", false, false, true, "DNF"},
		{"opensuse", "ID=opensuse-tumbleweed\nID_LIKE=\"opensuse suse\"\nPRETTY_NAME=\"openSUSE Tumbleweed\"\n", map[string]bool{"zypper": true}, "zypper", "suse", false, false, true, "Zypper"},
		{"nixos", "ID=nixos\nPRETTY_NAME=\"NixOS 25.11\"\n", map[string]bool{"nix": true}, "nix", "nix", false, false, false, "Nix"},
		{"gentoo", "ID=gentoo\nPRETTY_NAME=\"Gentoo Linux\"\n", map[string]bool{"emerge": true}, "portage", "gentoo", false, false, false, "Portage"},
		{"void", "ID=void\nPRETTY_NAME=\"Void\"\n", map[string]bool{"xbps-install": true}, "xbps", "void", false, false, false, "XBPS"},
		{"alpine", "ID=alpine\nPRETTY_NAME=\"Alpine Linux 3.21\"\n", map[string]bool{"apk": true}, "apk", "alpine", false, false, false, "APK"},
		{"solus", "ID=solus\nPRETTY_NAME=\"Solus 4.6\"\n", map[string]bool{"eopkg": true}, "eopkg", "solus", false, false, false, "eopkg"},
		{"fallback-apt", "ID=customlinux\nPRETTY_NAME=\"Custom\"\n", map[string]bool{"apt-get": true}, "apt", "debian", false, true, false, "APT"},
		{"generic-none", "ID=unknown\nPRETTY_NAME=\"Minimal\"\n", map[string]bool{"flatpak": true}, "none", "generic", false, false, false, "Sys"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			d := detectDistroFrom(parseOSRelease(tc.osRel), func(b string) bool { return tc.bins[b] })
			if d.NativePM != tc.wantPM || d.Family != tc.wantFam || d.SupportsAUR != tc.wantAUR || d.SupportsDeb != tc.wantDeb || d.SupportsRPM != tc.wantRPM || d.NativeShort != tc.wantShort {
				t.Fatalf("got %+v, want pm=%s fam=%s aur=%v deb=%v rpm=%v short=%s", d, tc.wantPM, tc.wantFam, tc.wantAUR, tc.wantDeb, tc.wantRPM, tc.wantShort)
			}
			if d.UniversalMode != (tc.wantPM != "arch") {
				t.Fatalf("UniversalMode mismatch: %+v", d)
			}
		})
	}

	// Ensure dnf5 is listed in AvailablePMs as "dnf"
	fed := detectDistroFrom(parseOSRelease("ID=fedora\n"), func(b string) bool { return b == "dnf5" })
	foundDNF := false
	for _, p := range fed.AvailablePMs {
		if p == "dnf" {
			foundDNF = true
		}
	}
	if !foundDNF {
		t.Fatalf("expected dnf in AvailablePMs for dnf5-only system, got %v", fed.AvailablePMs)
	}
}

func TestNativeCatalogAndHelpers(t *testing.T) {
	nix := detectDistroFrom(parseOSRelease("ID=nixos\n"), func(b string) bool { return b == "nix" })
	items := nativeCatalogItems(nix, map[string]string{"firefox": "nix"})
	if len(items) < 20 {
		t.Fatalf("expected >= 20 nix curated items, got %d", len(items))
	}
	foundFF := false
	for _, it := range items {
		if strFromMap(it, "id") == "firefox" {
			foundFF = true
			if !boolFromMap(it, "installed") {
				t.Fatalf("expected firefox to be marked installed")
			}
		}
	}
	if !foundFF {
		t.Fatalf("firefox not found in nix catalog")
	}

	gen := detectDistroFrom(parseOSRelease("ID=gentoo\n"), func(b string) bool { return b == "emerge" })
	gItems := nativeCatalogItems(gen, map[string]string{"firefox": ""})
	gFound := false
	for _, it := range gItems {
		if strFromMap(it, "id") == "www-client/firefox" && boolFromMap(it, "installed") {
			gFound = true
		}
	}
	if !gFound {
		t.Fatalf("expected gentoo www-client/firefox basename fallback to mark installed")
	}

	if got := nativeCacheDir(nix); got != "" {
		t.Fatalf("expected empty cache dir for nix, got %q", got)
	}
	if got := nativeCacheDir(gen); got != "/var/cache/distfiles" {
		t.Fatalf("expected /var/cache/distfiles for gentoo, got %q", got)
	}
	if got := nativeInstallHint(nix, "flatpak"); got != "nix profile install nixpkgs#flatpak" {
		t.Fatalf("unexpected nix hint: %q", got)
	}
}
