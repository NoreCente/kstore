package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"strings"
	"sync"
	"sync/atomic"
	"time"
)

const userAgent = "KStore/7.2.0 (+linux)"

var httpClient = &http.Client{
	Transport: &http.Transport{
		DialContext:           (&net.Dialer{Timeout: 15 * time.Second, KeepAlive: 30 * time.Second}).DialContext,
		TLSHandshakeTimeout:   15 * time.Second,
		ResponseHeaderTimeout: 30 * time.Second,
		MaxIdleConnsPerHost:   16,
		ForceAttemptHTTP2:     true,
		IdleConnTimeout:       60 * time.Second,
	},
}

// probe zwraca rozmiar pliku, końcowy URL (po przekierowaniach) i to, czy serwer obsługuje Range.
func probe(ctx context.Context, url string) (int64, string, bool, error) {
	req, err := http.NewRequestWithContext(ctx, "GET", url, nil)
	if err != nil {
		return 0, url, false, err
	}
	setHeaders(req, url)
	req.Header.Set("Range", "bytes=0-0")
	resp, err := httpClient.Do(req)
	if err != nil {
		return 0, url, false, err
	}
	defer resp.Body.Close()
	final := resp.Request.URL.String()
	if resp.StatusCode == http.StatusPartialContent {
		cr := resp.Header.Get("Content-Range") // bytes 0-0/12345
		if i := strings.LastIndex(cr, "/"); i >= 0 {
			var n int64
			if _, err := fmt.Sscan(cr[i+1:], &n); err == nil && n > 0 {
				return n, final, true, nil
			}
		}
		return -1, final, false, nil
	}
	// Niektóre serwery/CDN odrzucają Range: bytes=0-0 (405/416) albo zwracają 200.
	if resp.StatusCode == http.StatusMethodNotAllowed || resp.StatusCode == http.StatusRequestedRangeNotSatisfiable {
		return -1, final, false, nil
	}
	if resp.StatusCode >= 400 {
		return 0, final, false, httpErr{resp.StatusCode}
	}
	return resp.ContentLength, final, false, nil
}

func setHeaders(req *http.Request, url string) {
	req.Header.Set("User-Agent", userAgent)
	if strings.HasPrefix(url, "https://api.github.com/") {
		req.Header.Set("Accept", "application/octet-stream")
	}
}

// Download pobiera url do dest. Duże pliki dzieli na części pobierane równolegle.
func Download(ctx context.Context, url, dest string, sizeHint int64) error {
	var lastErr error
	for attempt := 0; attempt < 4; attempt++ {
		if attempt > 0 {
			say(fmt.Sprintf("Ponawiam pobieranie (%d/4)…", attempt+1))
			select {
			case <-time.After(time.Duration(2*attempt) * time.Second):
			case <-ctx.Done():
				return ctx.Err()
			}
		}
		lastErr = downloadOnce(ctx, url, dest, sizeHint)
		if lastErr == nil || errors.Is(lastErr, context.Canceled) {
			if lastErr != nil {
				os.Remove(dest + ".part")
			}
			return lastErr
		}
		var he httpErr
		if errors.As(lastErr, &he) && he.code < 500 && he.code != 429 {
			os.Remove(dest + ".part")
			return lastErr
		}
	}
	os.Remove(dest + ".part")
	return fmt.Errorf("problem z siecią: %w", lastErr)
}

type httpErr struct{ code int }

func (e httpErr) Error() string { return fmt.Sprintf("serwer odpowiedział błędem %d", e.code) }

func downloadOnce(ctx context.Context, url, dest string, sizeHint int64) error {
	size, final, ranges, err := probe(ctx, url)
	if err != nil {
		return err
	}
	if size <= 0 {
		size = sizeHint
	}
	part := dest + ".part"
	f, err := os.OpenFile(part, os.O_RDWR|os.O_CREATE, 0o644)
	if err != nil {
		return err
	}
	closed := false
	defer func() {
		if !closed {
			f.Close()
		}
	}()

	var done atomic.Int64
	stop := make(chan struct{})
	var pwg sync.WaitGroup
	pwg.Add(1)
	go func() {
		defer pwg.Done()
		reportProgress(&done, size, stop)
	}()
	stopProgress := sync.OnceFunc(func() {
		close(stop)
		pwg.Wait()
	})
	defer stopProgress()

	const minChunk = 4 << 20
	if !ranges || size < 2*minChunk {
		if err := f.Truncate(0); err != nil {
			return err
		}
		if err := fetchRange(ctx, final, f, 0, -1, &done); err != nil {
			return err
		}
	} else {
		if err := f.Truncate(size); err != nil {
			return err
		}
		n := int(size / minChunk)
		if n > 8 {
			n = 8
		}
		chunk := size / int64(n)
		var wg sync.WaitGroup
		errs := make(chan error, n)
		cctx, cancel := context.WithCancel(ctx)
		defer cancel()
		for i := 0; i < n; i++ {
			start := int64(i) * chunk
			end := start + chunk - 1
			if i == n-1 {
				end = size - 1
			}
			wg.Add(1)
			go func() {
				defer wg.Done()
				if err := fetchRange(cctx, final, f, start, end, &done); err != nil {
					errs <- err
					cancel()
				}
			}()
		}
		wg.Wait()
		close(errs)
		if err := <-errs; err != nil {
			return err
		}
	}
	if size > 0 {
		if st, err := f.Stat(); err != nil || st.Size() != size {
			return fmt.Errorf("plik niekompletny (%d z %d B)", done.Load(), size)
		}
	}
	if err := f.Sync(); err != nil {
		return err
	}
	closed = true
	if err := f.Close(); err != nil {
		return err
	}
	stopProgress()
	say("PROGRESS 1")
	return os.Rename(part, dest)
}

// fetchRange zapisuje bajty [start,end] (end<0 = do końca) pod właściwym offsetem.
func fetchRange(ctx context.Context, url string, f *os.File, start, end int64, done *atomic.Int64) error {
	req, err := http.NewRequestWithContext(ctx, "GET", url, nil)
	if err != nil {
		return err
	}
	setHeaders(req, url)
	if end >= 0 {
		req.Header.Set("Range", fmt.Sprintf("bytes=%d-%d", start, end))
	}
	resp, err := httpClient.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode >= 400 {
		return httpErr{resp.StatusCode}
	}
	if end >= 0 && resp.StatusCode != http.StatusPartialContent {
		return fmt.Errorf("serwer zignorował zakres bajtów")
	}
	buf := make([]byte, 256<<10)
	off := start
	for {
		n, rerr := resp.Body.Read(buf)
		if n > 0 {
			if _, werr := f.WriteAt(buf[:n], off); werr != nil {
				return werr
			}
			off += int64(n)
			done.Add(int64(n))
		}
		if rerr == io.EOF {
			break
		}
		if rerr != nil {
			return rerr
		}
	}
	if end >= 0 && off != end+1 {
		return fmt.Errorf("przerwane połączenie")
	}
	return nil
}

func reportProgress(done *atomic.Int64, total int64, stop <-chan struct{}) {
	t0 := time.Now()
	tick := time.NewTicker(250 * time.Millisecond)
	defer tick.Stop()
	for {
		select {
		case <-stop:
			return
		case <-tick.C:
			d := done.Load()
			speed := float64(d) / time.Since(t0).Seconds() / (1 << 20)
			if total > 0 {
				say(fmt.Sprintf("PROGRESS %.3f", float64(d)/float64(total)))
				say(fmt.Sprintf("Pobrano %.1f z %.1f MB  %.1f MB/s", float64(d)/(1<<20), float64(total)/(1<<20), speed))
			} else {
				say(fmt.Sprintf("Pobrano %.1f MB  %.1f MB/s", float64(d)/(1<<20), speed))
			}
		}
	}
}

func say(s string) { fmt.Println(s) }
