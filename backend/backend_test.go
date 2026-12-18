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
	if args := pacmanArgs([]string{"flatpak", "update", "-y"}); args != nil {
		t.Fatalf("expected nil for flatpak, got %v", args)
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
