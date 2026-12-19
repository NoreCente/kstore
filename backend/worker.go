package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"syscall"
	"time"
)

var (
	rePct   = regexp.MustCompile(`(\d{1,3})(?:[.,]\d+)?\s?%`)
	reSpeed = regexp.MustCompile(`(\d+(?:[.,]\d+)?\s?[KMG]i?B/s)`)
	reAnsi  = regexp.MustCompile(`\x1b\[[0-9;?]*[A-Za-z]|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)|\x1b[()][A-Z0-9]`)
)

// rootSession – jeden uprzywilejowany proces na całą kolejkę (jedno okno z hasłem KStore).
type rootSession struct {
	cmd *exec.Cmd
	in  io.WriteCloser
	out *bufio.Reader
}

var root *rootSession

func rootStart() error {
	self, err := os.Executable()
	if err != nil {
		return err
	}
	askpass := filepath.Join(filepath.Dir(self), "askpass.sh")
	var c *exec.Cmd
	if sudoBin, err := exec.LookPath("sudo"); err == nil {
		if st, serr := os.Stat(askpass); serr == nil && st.Mode()&0o111 != 0 {
			c = exec.Command(sudoBin, "-A", self, "root-helper")
			c.Env = append(ensureEnv(os.Environ()), "SUDO_ASKPASS="+askpass)
		}
	}
	if c == nil {
		c = exec.Command("pkexec", self, "root-helper")
		c.Env = ensureEnv(os.Environ())
	}
	in, err := c.StdinPipe()
	if err != nil {
		return err
	}
	op, err := c.StdoutPipe()
	if err != nil {
		return err
	}
	c.Stderr = c.Stdout
	if err := c.Start(); err != nil {
		return err
	}
	r := bufio.NewReader(op)
	ready := false
	for i := 0; i < 6; i++ {
		line, rerr := r.ReadString('\n')
		if strings.TrimSpace(line) == "__KSTORE_READY__" {
			ready = true
			break
		}
		if rerr != nil {
			break
		}
	}
	if !ready {
		in.Close()
		c.Wait()
		return fmt.Errorf("Anulowano uwierzytelnianie")
	}
	root = &rootSession{c, in, r}
	return nil
}

func rootStop() {
	if root != nil {
		root.in.Close()
		root.cmd.Wait()
		root = nil
	}
}

// pacmanArgs wyciąga argumenty pacmana z polecenia z QML (kstore-backend pacman … / cleanup, także legacy python3).
func pacmanArgs(cmd []string) []string {
	for i, c := range cmd {
		if c == "pacman" {
			return cmd[i+1:]
		}
		if c == "cleanup" && i+1 < len(cmd) {
			switch cmd[i+1] {
			case "pacman-cache":
				return []string{"-Scc", "--noconfirm"}
			case "pacman-cache-keep":
				return []string{"-Sc", "--noconfirm"}
			case "orphans":
				out, _ := exec.Command("pacman", "-Qdtq").Output()
				o := strings.Fields(string(out))
				if len(o) == 0 {
					return nil
				}
				return append([]string{"-Rns", "--noconfirm"}, o...)
			}
		}
	}
	return nil
}

func cmdWorker() {
	lf, err := os.OpenFile(workerLock, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o644)
	if err != nil || syscall.Flock(int(lf.Fd()), syscall.LOCK_EX|syscall.LOCK_NB) != nil {
		return // inny worker już działa
	}
	defer rootStop()
	for {
		var next Task
		withLock(tasksLock, func() {
			ts := tasksRead()
			curBoot := bootID()
			for _, t := range ts {
				if status(t) == "running" {
					alive := false
					tb, _ := t["bootId"].(string)
					sameBoot := curBoot == "" || tb == "" || tb == curBoot
					if sameBoot {
						if pid, ok := t["pid"].(float64); ok && pid > 0 && syscall.Kill(int(pid), 0) == nil {
							alive = true
						}
					}
					if !alive {
						t["status"], t["line"], t["finished"] = "failed", "Przerwane", now()
					}
				}
			}
			for _, t := range ts {
				if status(t) == "queued" {
					next = t
					break
				}
			}
			tasksWrite(ts)
		})
		if next == nil {
			return
		}
		runTask(next)
	}
}

func runTask(t Task) {
	id, _ := t["id"].(string)
	var cmd []string
	if raw, ok := t["cmd"].([]any); ok {
		for _, c := range raw {
			s, _ := c.(string)
			cmd = append(cmd, s)
		}
	}
	taskUpdate(id, map[string]any{"status": "running", "started": now(), "line": "Uruchamiam…", "pid": float64(os.Getpid()), "bootId": bootID()})
	var lines []string
	prog, lastWrite := -1.0, time.Time{}
	onLine := func(raw string) {
		line := strings.TrimSpace(reAnsi.ReplaceAllString(raw, ""))
		if line == "" || strings.HasPrefix(line, "RESULT ") {
			return
		}
		if strings.HasPrefix(line, "PROGRESS ") {
			prog, _ = strconv.ParseFloat(strings.TrimSpace(line[9:]), 64)
		} else {
			if m := rePct.FindAllStringSubmatch(line, -1); m != nil {
				p, _ := strconv.Atoi(m[len(m)-1][1])
				prog = float64(min(p, 100)) / 100
			}
			if s := reSpeed.FindString(line); s != "" {
				t["speed"] = s
			}
			lines = append(lines, line)
			if len(lines) > 40 {
				lines = lines[len(lines)-40:]
			}
		}
		if time.Since(lastWrite) > 250*time.Millisecond {
			lastWrite = time.Now()
			upd := map[string]any{"progress": prog, "speed": t["speed"]}
			if len(lines) > 0 {
				upd["line"] = trunc(lines[len(lines)-1], 200)
			}
			taskUpdate(id, upd)
		}
	}

	code := 0
	if args := pacmanArgs(cmd); args != nil || isRoot(t) {
		code = runRoot(args, onLine)
	} else if len(cmd) > 0 {
		c := exec.Command(cmd[0], cmd[1:]...)
		c.Env = append(ensureEnv(os.Environ()), "COLUMNS=100")
		c.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
		pr, pw := io.Pipe()
		c.Stdout, c.Stderr = pw, pw
		if err := c.Start(); err != nil {
			onLine("BŁĄD: " + err.Error())
			code = 127
		} else {
			taskUpdate(id, map[string]any{"pid": float64(c.Process.Pid)})
			waitDone := make(chan struct{})
			go func() {
				c.Wait()
				pw.Close()
				close(waitDone)
			}()
			scan(pr, onLine)
			<-waitDone
			if c.ProcessState != nil {
				code = c.ProcessState.ExitCode()
			} else {
				code = 1
			}
		}
	}
	finish(t, id, code, lines)
}

func isRoot(t Task) bool { r, _ := t["root"].(bool); return r }

func runRoot(args []string, onLine func(string)) int {
	if args == nil {
		onLine("Brak pakietów do usunięcia")
		return 0
	}
	if root == nil {
		onLine("Wpisz hasło administratora (raz na całą kolejkę)…")
		if err := rootStart(); err != nil {
			onLine(err.Error())
			return 126
		}
	}
	b, _ := json.Marshal(map[string]any{"argv": append([]string{"pacman"}, args...)})
	if _, err := root.in.Write(append(b, '\n')); err != nil {
		rootStop()
		return 1
	}
	for {
		line, err := root.out.ReadString('\n')
		if strings.HasPrefix(line, "__KSTORE_RC__ ") {
			rc, _ := strconv.Atoi(strings.TrimSpace(line[14:]))
			return rc
		}
		for _, l := range strings.FieldsFunc(line, func(r rune) bool { return r == '\r' || r == '\n' }) {
			onLine(l)
		}
		if err != nil {
			rootStop()
			return 1
		}
	}
}

func scan(r io.Reader, onLine func(string)) {
	s := bufio.NewScanner(r)
	s.Buffer(make([]byte, 64<<10), 1<<20)
	s.Split(func(d []byte, eof bool) (int, []byte, error) {
		for i, c := range d {
			if c == '\n' || c == '\r' {
				return i + 1, d[:i], nil
			}
		}
		if eof && len(d) > 0 {
			return len(d), d, nil
		}
		return 0, nil, nil
	})
	for s.Scan() {
		onLine(s.Text())
	}
}

func finish(t Task, id string, code int, lines []string) {
	cancelled := false
	for _, x := range tasksRead() {
		if x["id"] == id {
			cancelled, _ = x["cancelRequested"].(bool)
		}
	}
	st, msg := "done", "Gotowe"
	switch {
	case cancelled:
		st, msg = "cancelled", "Anulowano"
	case code == 0:
		if m, ok := map[string]string{"install": "Zainstalowano", "remove": "Usunięto", "update": "Zaktualizowano", "updateall": "Zaktualizowano", "cleanup": "Wyczyszczono"}[fmt.Sprint(t["action"])]; ok {
			msg = m
		}
	default:
		st = "failed"
		msg = fmt.Sprintf("Błąd (kod %d)", code)
		if code == 126 {
			msg = "Anulowano uwierzytelnianie"
		}
		for i := len(lines) - 1; i >= 0; i-- {
			if l := strings.ToLower(lines[i]); strings.Contains(l, "error") || strings.Contains(l, "błąd") || strings.Contains(l, "failed") {
				msg = lines[i]
				break
			}
		}
	}
	p := -1.0
	if st == "done" {
		p = 1
	}
	if len(lines) > 15 {
		lines = lines[len(lines)-15:]
	}
	taskUpdate(id, map[string]any{"status": st, "finished": now(), "progress": p, "line": trunc(msg, 300), "log": lines})
	if notificationsEnabled() {
		if _, err := exec.LookPath("notify-send"); err == nil {
			urg := "normal"
			if st != "done" {
				urg = "critical"
			}
			exec.Command("notify-send", "-a", "KStore", "-u", urg, fmt.Sprint(t["label"]), msg).Run()
		}
	}
}

func notificationsEnabled() bool {
	st := settingsLoad()
	if v, ok := st["desktopNotifications"]; ok {
		if b, ok := v.(bool); ok {
			return b
		}
	}
	return true
}

func trunc(s string, n int) string {
	r := []rune(s)
	if len(r) > n {
		return string(r[:n])
	}
	return s
}
