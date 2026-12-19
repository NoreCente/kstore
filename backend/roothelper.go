package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

// rootHelper działa jako root (sudo -A / pkexec) i wykonuje WYŁĄCZNIE pacmana z dozwolonymi operacjami.
var allowedOps = map[string]bool{"-S": true, "-Sy": true, "-Syu": true, "-U": true, "-R": true,
	"-Rs": true, "-Rns": true, "-Sc": true, "-Scc": true}

var forbiddenLong = []string{"--root", "--dbpath", "--config", "--gpgdir", "--hookdir",
	"--cachedir", "--sysroot", "--overwrite"}

func isPkgArchive(path string) bool {
	for _, ext := range []string{".pkg.tar.zst", ".pkg.tar.xz", ".pkg.tar.gz", ".pkg.tar.bz2", ".pkg.tar"} {
		if strings.HasSuffix(path, ext) {
			return true
		}
	}
	return false
}

func validArgs(argv []string) bool {
	if len(argv) < 2 || argv[0] != "pacman" || !allowedOps[argv[1]] {
		return false
	}
	for _, a := range argv[2:] {
		if strings.ContainsAny(a, "\n\x00") {
			return false
		}
		if a == "-r" || strings.HasPrefix(a, "-r=") || a == "-b" || strings.HasPrefix(a, "-b=") ||
			(strings.HasPrefix(a, "-") && !strings.HasPrefix(a, "--") && strings.ContainsAny(a[1:], "rb")) {
			return false
		}
		for _, f := range forbiddenLong {
			if a == f || strings.HasPrefix(a, f+"=") {
				return false
			}
		}
		if argv[1] == "-U" && !strings.HasPrefix(a, "-") {
			resolved, err := filepath.EvalSymlinks(a)
			if err != nil {
				return false
			}
			st, err := os.Stat(resolved)
			if err != nil || !st.Mode().IsRegular() || !isPkgArchive(resolved) {
				return false
			}
		}
	}
	return true
}

func rootHelper() {
	w := bufio.NewWriter(os.Stdout)
	emit := func(s string) { w.WriteString(s); w.Flush() }
	emit("__KSTORE_READY__\n")
	in := bufio.NewScanner(os.Stdin)
	in.Buffer(make([]byte, 64<<10), 1<<20)
	for in.Scan() {
		var req struct {
			Argv []string `json:"argv"`
		}
		if json.Unmarshal(in.Bytes(), &req) != nil || !validArgs(req.Argv) {
			emit("BŁĄD: niedozwolone polecenie\n__KSTORE_RC__ 126\n")
			continue
		}
		if _, err := os.Stat("/var/lib/pacman/db.lck"); err == nil {
			emit("BŁĄD: Inny program używa teraz pacmana\n__KSTORE_RC__ 1\n")
			continue
		}
		c := exec.Command("/usr/bin/pacman", req.Argv[1:]...)
		c.Env = []string{"PATH=/usr/bin:/bin", "LANG=" + os.Getenv("LANG"), "COLUMNS=100", "TERM=dumb"}
		pr, pw := io.Pipe()
		c.Stdout, c.Stderr = pw, pw
		rc := 127
		if c.Start() == nil {
			waitErr := make(chan error, 1)
			go func() {
				err := c.Wait()
				pw.Close()
				waitErr <- err
			}()
			buf := make([]byte, 32<<10)
			for {
				n, err := pr.Read(buf)
				if n > 0 {
					w.Write(buf[:n])
					w.Flush()
				}
				if err != nil {
					break
				}
			}
			<-waitErr
			if c.ProcessState != nil {
				rc = c.ProcessState.ExitCode()
			}
		}
		emit(fmt.Sprintf("\n__KSTORE_RC__ %d\n", rc))
	}
}
