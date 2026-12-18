package main

import (
	"strconv"
	"time"
)

func cmdCancelQueued() (any, error) {
	withLock(tasksLock, func() {
		ts := tasksRead()
		n := now()
		for _, t := range ts {
			if status(t) == "queued" {
				t["status"], t["line"], t["finished"] = "cancelled", "Anulowano", n
			}
		}
		tasksWrite(ts)
	})
	return map[string]any{"ok": true}, nil
}

func cmdRetry(id string) (any, error) {
	var res any
	newID := strconv.FormatInt(time.Now().UnixMilli(), 10)
	withLock(tasksLock, func() {
		ts := tasksRead()
		var src Task
		for _, t := range ts {
			if t["id"] == id {
				src = t
			}
		}
		if src == nil {
			res = map[string]any{"ok": false, "error": "Nie znaleziono zadania"}
			return
		}
		if active(src) {
			res = map[string]any{"ok": false, "error": "Zadanie jest już aktywne"}
			return
		}
		for _, x := range ts {
			if x["key"] == src["key"] && active(x) {
				res = map[string]any{"ok": false, "error": "To zadanie jest już w kolejce"}
				return
			}
		}
		item := src["item"]
		if item == nil {
			item = map[string]any{}
		}
		r, _ := src["root"].(bool)
		ni, _ := src["notifyIcon"].(string)
		nt := Task{"key": src["key"], "label": src["label"], "action": src["action"], "item": item,
			"cmd": src["cmd"], "root": r, "id": newID, "status": "queued", "progress": -1,
			"line": "", "speed": "", "log": []string{}, "created": now(), "notifyIcon": ni, "bootId": bootID()}
		tasksWrite(append(ts, nt))
		res = map[string]any{"ok": true, "id": newID}
	})
	if m, ok := res.(map[string]any); ok && m["ok"] == true {
		spawnWorker()
	}
	return res, nil
}
