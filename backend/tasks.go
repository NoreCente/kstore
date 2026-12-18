package main

import (
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"
)

func bootID() string {
	b, err := os.ReadFile("/proc/sys/kernel/random/boot_id")
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(b))
}

// ensureEnv gwarantuje, że proces potomny dziedziczy środowisko i zawiera standardowe katalogi w PATH.
func ensureEnv(base []string) []string {
	out := make([]string, 0, len(base)+1)
	hasPath := false
	for _, kv := range base {
		if strings.HasPrefix(kv, "PATH=") {
			hasPath = true
			val := strings.TrimPrefix(kv, "PATH=")
			if val == "" {
				kv = "PATH=/usr/local/sbin:/usr/local/bin:/usr/bin:/bin"
			} else if !strings.Contains(val, "/usr/bin") {
				kv = "PATH=" + val + ":/usr/local/bin:/usr/bin:/bin"
			}
		}
		out = append(out, kv)
	}
	if !hasPath {
		out = append(out, "PATH=/usr/local/sbin:/usr/local/bin:/usr/bin:/bin")
	}
	return out
}

var cacheDir = func() string {
	d := os.Getenv("XDG_CACHE_HOME")
	if d == "" {
		d = filepath.Join(os.Getenv("HOME"), ".cache")
	}
	return filepath.Join(d, "kstore")
}()

var (
	tasksPath  = filepath.Join(cacheDir, "tasks.json")
	tasksLock  = filepath.Join(cacheDir, "tasks.lock")
	workerLock = filepath.Join(cacheDir, "worker.lock")
)

type Task = map[string]any

func withLock(path string, fn func()) {
	os.MkdirAll(cacheDir, 0o755)
	f, err := os.OpenFile(path, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o644)
	if err == nil {
		defer f.Close()
		syscall.Flock(int(f.Fd()), syscall.LOCK_EX)
		defer syscall.Flock(int(f.Fd()), syscall.LOCK_UN)
	}
	fn()
}

func now() float64 { return float64(time.Now().UnixNano()) / 1e9 }

func status(t Task) string { s, _ := t["status"].(string); return s }
func active(t Task) bool   { s := status(t); return s == "queued" || s == "running" }

func tasksRead() []Task {
	var d struct {
		Tasks []Task `json:"tasks"`
	}
	b, err := os.ReadFile(tasksPath)
	if err != nil || json.Unmarshal(b, &d) != nil {
		return nil
	}
	return d.Tasks
}

// tasksWrite zachowuje kolejność, trzyma wszystkie aktywne i 30 ostatnich zakończonych.
func tasksWrite(tasks []Task) {
	finished := 0
	for _, t := range tasks {
		if !active(t) {
			finished++
		}
	}
	out := make([]Task, 0, len(tasks))
	for _, t := range tasks {
		if !active(t) && finished > 30 {
			finished--
			continue
		}
		out = append(out, t)
	}
	b, _ := json.Marshal(map[string]any{"tasks": out, "updated": now()})
	tmp := tasksPath + ".tmp"
	if os.WriteFile(tmp, b, 0o644) == nil {
		os.Rename(tmp, tasksPath)
	}
}

func taskUpdate(id string, kv map[string]any) {
	withLock(tasksLock, func() {
		ts := tasksRead()
		for _, t := range ts {
			if t["id"] == id {
				for k, v := range kv {
					t[k] = v
				}
			}
		}
		tasksWrite(ts)
	})
}

func cmdEnqueue(spec string) (any, error) {
	var t Task
	if err := json.Unmarshal([]byte(spec), &t); err != nil {
		return nil, err
	}
	id := strconv.FormatInt(time.Now().UnixMilli(), 10)
	for k, v := range map[string]any{"id": id, "status": "queued", "progress": -1, "line": "", "speed": "", "created": now(), "bootId": bootID()} {
		t[k] = v
	}
	if it, ok := t["item"].(map[string]any); ok {
		if ic, _ := it["icon"].(string); len(ic) > 7 && ic[:7] == "file://" {
			t["notifyIcon"] = ic[7:]
		}
	}
	dup := false
	withLock(tasksLock, func() {
		ts := tasksRead()
		for _, x := range ts {
			if x["key"] == t["key"] && active(x) {
				dup = true
				return
			}
		}
		tasksWrite(append(ts, t))
	})
	if dup {
		return map[string]any{"ok": false, "error": "już w kolejce"}, nil
	}
	spawnWorker()
	return map[string]any{"ok": true, "id": id}, nil
}

func spawnWorker() {
	self, err := os.Executable()
	if err != nil {
		return
	}
	devnull, err := os.Open(os.DevNull)
	if err != nil {
		return
	}
	defer devnull.Close()
	c := exec.Command(self, "worker")
	// Przekazanie pełnego środowiska (PATH, HOME, DISPLAY, WAYLAND_DISPLAY, DBUS_SESSION_BUS_ADDRESS).
	// Poprzednio os.StartProcess z Env=nil czyściło cały envp, przez co np. flatpak był „niezainstalowany”.
	c.Env = ensureEnv(os.Environ())
	c.Stdin = devnull
	c.Stdout = devnull
	c.Stderr = devnull
	c.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	if err := c.Start(); err == nil {
		_ = c.Process.Release()
	}
}

func cmdCancel(id string) (any, error) {
	var res any = map[string]any{"ok": true}
	withLock(tasksLock, func() {
		ts := tasksRead()
		for _, t := range ts {
			if t["id"] != id {
				continue
			}
			switch status(t) {
			case "queued":
				t["status"], t["line"], t["finished"] = "cancelled", "Anulowano", now()
			case "running":
				if r, _ := t["root"].(bool); r {
					res = map[string]any{"ok": false, "error": "Operacji z uprawnieniami roota nie można przerwać"}
					return
				}
				if pid, ok := t["pid"].(float64); ok {
					syscall.Kill(-int(pid), syscall.SIGTERM)
				}
				t["cancelRequested"] = true
			}
		}
		tasksWrite(ts)
	})
	return res, nil
}

func cmdClear() (any, error) {
	withLock(tasksLock, func() {
		var keep []Task
		for _, t := range tasksRead() {
			if active(t) {
				keep = append(keep, t)
			}
		}
		tasksWrite(keep)
	})
	return map[string]any{"ok": true}, nil
}

func printJSON(v any) {
	b, _ := json.Marshal(v)
	fmt.Println(string(b))
}
