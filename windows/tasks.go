package main

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"os"
	"path/filepath"
	"sync"
	"time"
)

type Task struct {
	ID       string   `json:"id"`
	Key      string   `json:"key"`
	Label    string   `json:"label"`
	Action   string   `json:"action"`
	Source   string   `json:"source"`
	TargetID string   `json:"targetId"`
	Asset    string   `json:"asset,omitempty"`
	Status   string   `json:"status"` // queued | running | done | failed | cancelled
	Progress float64  `json:"progress"`
	Speed    string   `json:"speed,omitempty"`
	Line     string   `json:"line"`
	Log      []string `json:"log,omitempty"`
	Created  int64    `json:"created"`
	Finished int64    `json:"finished,omitempty"`
}

type TaskManager struct {
	mu      sync.Mutex
	tasks   []*Task
	cancels map[string]context.CancelFunc
	path    string
	ch      chan string
}

func newTaskManager() *TaskManager {
	p := filepath.Join(appDataDir(), "tasks.json")
	tm := &TaskManager{
		tasks:   []*Task{},
		cancels: map[string]context.CancelFunc{},
		path:    p,
		ch:      make(chan string, 64),
	}
	tm.load()
	go tm.worker()
	return tm
}

func (tm *TaskManager) load() {
	b, err := os.ReadFile(tm.path)
	if err != nil {
		return
	}
	var list []*Task
	if json.Unmarshal(b, &list) == nil {
		for _, t := range list {
			if t.Status == "running" || t.Status == "queued" {
				t.Status = "failed"
				t.Line = "Przerwane przy zamknięciu aplikacji"
			}
		}
		tm.tasks = list
	}
}

func (tm *TaskManager) saveLocked() {
	_ = os.MkdirAll(filepath.Dir(tm.path), 0o755)
	b, err := json.MarshalIndent(tm.tasks, "", "  ")
	if err != nil {
		return
	}
	tmp := tm.path + ".tmp"
	if os.WriteFile(tmp, b, 0o644) == nil {
		_ = os.Rename(tmp, tm.path)
	}
}

func randomID() string {
	var b [6]byte
	_, _ = rand.Read(b[:])
	return hex.EncodeToString(b[:])
}

func (tm *TaskManager) List() []Task {
	tm.mu.Lock()
	defer tm.mu.Unlock()
	out := make([]Task, 0, len(tm.tasks))
	for i := len(tm.tasks) - 1; i >= 0; i-- {
		cp := *tm.tasks[i]
		if tm.tasks[i].Log != nil {
			cp.Log = append([]string{}, tm.tasks[i].Log...)
		}
		out = append(out, cp)
	}
	return out
}

func (tm *TaskManager) Enqueue(t Task) Task {
	tm.mu.Lock()
	t.ID = randomID()
	t.Key = t.Source + ":" + t.TargetID
	t.Status = "queued"
	t.Progress = -1
	t.Line = "W kolejce"
	t.Created = time.Now().Unix()
	t.Log = []string{}
	cp := t
	tm.tasks = append(tm.tasks, &cp)
	if len(tm.tasks) > 80 {
		tm.tasks = tm.tasks[len(tm.tasks)-80:]
	}
	tm.saveLocked()
	tm.mu.Unlock()
	tm.ch <- cp.ID
	return cp
}

func (tm *TaskManager) Cancel(id string) bool {
	tm.mu.Lock()
	defer tm.mu.Unlock()
	if cancel, ok := tm.cancels[id]; ok {
		cancel()
		return true
	}
	for _, t := range tm.tasks {
		if t.ID == id && t.Status == "queued" {
			t.Status = "cancelled"
			t.Line = "Anulowano"
			t.Finished = time.Now().Unix()
			tm.saveLocked()
			return true
		}
	}
	return false
}

func (tm *TaskManager) ClearFinished() {
	tm.mu.Lock()
	defer tm.mu.Unlock()
	kept := make([]*Task, 0, len(tm.tasks))
	for _, t := range tm.tasks {
		if t.Status == "queued" || t.Status == "running" {
			kept = append(kept, t)
		}
	}
	tm.tasks = kept
	tm.saveLocked()
}

func (tm *TaskManager) Retry(id string) (Task, bool) {
	tm.mu.Lock()
	var found *Task
	for _, t := range tm.tasks {
		if t.ID == id && (t.Status == "failed" || t.Status == "cancelled") {
			found = t
			break
		}
	}
	tm.mu.Unlock()
	if found == nil {
		return Task{}, false
	}
	return tm.Enqueue(Task{
		Label:    found.Label,
		Action:   found.Action,
		Source:   found.Source,
		TargetID: found.TargetID,
		Asset:    found.Asset,
	}), true
}

func (tm *TaskManager) worker() {
	for id := range tm.ch {
		tm.runOne(id)
	}
}

func (tm *TaskManager) runOne(id string) {
	tm.mu.Lock()
	var t *Task
	for _, x := range tm.tasks {
		if x.ID == id && x.Status == "queued" {
			t = x
			break
		}
	}
	if t == nil {
		tm.mu.Unlock()
		return
	}
	ctx, cancel := context.WithCancel(context.Background())
	tm.cancels[id] = cancel
	t.Status = "running"
	t.Line = "Uruchamiam…"
	tm.saveLocked()
	src, act, target, asset, label := t.Source, t.Action, t.TargetID, t.Asset, t.Label
	tm.mu.Unlock()

	onLine := func(ln string) {
		tm.mu.Lock()
		defer tm.mu.Unlock()
		t.Line = truncateRunes(ln, 220)
		if m := rePct.FindStringSubmatch(ln); m != nil {
			var p int
			if _, err := parsePositiveInt(m[1], &p); err == nil && p <= 100 {
				t.Progress = float64(p) / 100.0
			}
		}
		t.Log = append(t.Log, ln)
		if len(t.Log) > 60 {
			t.Log = t.Log[len(t.Log)-60:]
		}
	}
	onProg := func(pct float64, speed string) {
		tm.mu.Lock()
		defer tm.mu.Unlock()
		t.Progress = pct
		t.Speed = speed
	}

	var err error
	switch {
	case src == "cleanup":
		err = runCleanupAction(target, onLine)
	case src == "github" && (act == "install" || act == "asset"):
		err = installGitHubAsset(ctx, target, asset, onLine, onProg)
	case src == "file" && act == "install":
		err = installLocalFile(target, onLine)
	case src == "kstore" && act == "selfupdate":
		err = runSelfUpdate(ctx, onLine, onProg)
	default:
		err = runManagerAction(ctx, src, act, target, onLine)
	}

	tm.mu.Lock()
	delete(tm.cancels, id)
	cancel()
	t.Finished = time.Now().Unix()
	if ctx.Err() == context.Canceled {
		t.Status = "cancelled"
		t.Line = "Anulowano"
	} else if err != nil {
		t.Status = "failed"
		t.Line = truncateRunes(err.Error(), 240)
		t.Log = append(t.Log, "BŁĄD: "+err.Error())
	} else {
		t.Status = "done"
		t.Progress = 1
		t.Line = "Gotowe"
	}
	st := t.Status
	msg := t.Line
	tm.saveLocked()
	tm.mu.Unlock()

	if loadSettings().Notifications {
		notifyDesktop("KStore: "+label, msg)
	}
	_ = st
}

func parsePositiveInt(s string, dst *int) (int, error) {
	v := 0
	for _, c := range s {
		if c < '0' || c > '9' {
			return 0, os.ErrInvalid
		}
		v = v*10 + int(c-'0')
	}
	*dst = v
	return v, nil
}
