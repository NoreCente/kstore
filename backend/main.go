package main

import (
	"context"
	"fmt"
	"os"
	"os/signal"
	"strconv"
	"syscall"
)

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "użycie: kstore-backend download|enqueue|cancel|cancel-queued|retry|clear|worker|root-helper …")
		os.Exit(2)
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	a := os.Args[1:]
	arg := func(i int) string {
		if i < len(a) {
			return a[i]
		}
		return ""
	}
	var res any
	var err error
	switch a[0] {
	case "download":
		hint, _ := strconv.ParseInt(arg(3), 10, 64)
		err = Download(ctx, arg(1), arg(2), hint)
	case "enqueue":
		res, err = cmdEnqueue(arg(1))
	case "cancel":
		res, err = cmdCancel(arg(1))
	case "cancel-queued":
		res, err = cmdCancelQueued()
	case "retry":
		res, err = cmdRetry(arg(1))
	case "clear":
		res, err = cmdClear()
	case "worker":
		cmdWorker()
	case "root-helper":
		rootHelper()
	default:
		err = fmt.Errorf("nieznane polecenie: %s", a[0])
	}
	if err != nil {
		fmt.Println("BŁĄD:", err)
		os.Exit(1)
	}
	if res != nil {
		printJSON(res)
	}
}
