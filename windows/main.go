package main

import (
	"crypto/rand"
	"encoding/hex"
	"flag"
	"fmt"
	"net"
	"net/http"
	"os"
	"os/signal"
	"runtime"
	"syscall"
	"time"
)

func main() {
	port := flag.Int("port", 0, "port nasłuchiwania na 127.0.0.1 (0 = losowy)")
	noOpen := flag.Bool("no-open", false, "nie otwieraj okna aplikacji automatycznie")
	keepAlive := flag.Bool("keep-alive", false, "nie zamykaj serwera po utracie połączenia z oknem")
	showVer := flag.Bool("version", false, "wyświetl wersję i wyjdź")
	_ = flag.Bool("background", false, "uruchomienie z autostartu Windows")
	flag.Parse()

	if *showVer {
		fmt.Printf("KStore Windows %s (%s/%s, %s)\n", appVersion, runtime.GOOS, runtime.GOARCH, runtime.Version())
		return
	}

	cleanupOldSelfBinary()

	var tokBytes [16]byte
	_, _ = rand.Read(tokBytes[:])
	token := hex.EncodeToString(tokBytes[:])

	ln, err := net.Listen("tcp", fmt.Sprintf("127.0.0.1:%d", *port))
	if err != nil {
		fmt.Fprintf(os.Stderr, "BŁĄD uruchomienia serwera: %v\n", err)
		os.Exit(1)
	}
	actualPort := ln.Addr().(*net.TCPAddr).Port
	url := fmt.Sprintf("http://127.0.0.1:%d/?t=%s", actualPort, token)

	quitCh := make(chan struct{}, 1)
	tasks := newTaskManager()
	srv := newServer(token, tasks, quitCh)
	httpSrv := &http.Server{
		Handler:           srv.handler(),
		ReadHeaderTimeout: 10 * time.Second,
	}

	go func() {
		if err := httpSrv.Serve(ln); err != nil && err != http.ErrServerClosed {
			fmt.Fprintf(os.Stderr, "BŁĄD HTTP: %v\n", err)
			os.Exit(1)
		}
	}()

	if *noOpen {
		fmt.Printf("KSTORE_URL=%s\n", url)
	} else {
		_ = openAppWindow(url)
	}

	sigCh := make(chan os.Signal, 1)
	signal.Notify(sigCh, os.Interrupt, syscall.SIGTERM)

	// Zamykamy serwer tylko gdy okno zamknie się i nie ma aktywnych zadań.
	if !*keepAlive {
		go func() {
			t := time.NewTicker(15 * time.Second)
			defer t.Stop()
			for range t.C {
				idle := time.Since(time.Unix(srv.lastBeat.Load(), 0))
				if idle < 2*time.Minute {
					continue
				}
				active := false
				for _, task := range tasks.List() {
					if task.Status == "running" || task.Status == "queued" {
						active = true
						break
					}
				}
				if !active {
					select {
					case quitCh <- struct{}{}:
					default:
					}
					return
				}
			}
		}()
	}

	select {
	case <-sigCh:
	case <-quitCh:
	}
	_ = httpSrv.Close()
}
