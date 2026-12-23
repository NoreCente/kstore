package main

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"time"
)

const (
	appVersion = "1.0.0"
	selfRepo   = "RedPands2221/kstore"
	userAgent  = "KStore-Windows/1.0.0 (+windows)"
)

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

type httpErr struct{ code int }

func (e httpErr) Error() string { return fmt.Sprintf("HTTP %d", e.code) }

func httpBytes(ctx context.Context, url string, headers map[string]string, timeout time.Duration) ([]byte, error) {
	if timeout <= 0 {
		timeout = 20 * time.Second
	}
	var lastErr error
	for attempt := 0; attempt < 3; attempt++ {
		if attempt > 0 {
			select {
			case <-time.After(time.Duration(attempt) * time.Second):
			case <-ctx.Done():
				return nil, ctx.Err()
			}
		}
		rctx, cancel := context.WithTimeout(ctx, timeout)
		req, err := http.NewRequestWithContext(rctx, http.MethodGet, url, nil)
		if err != nil {
			cancel()
			return nil, err
		}
		req.Header.Set("User-Agent", userAgent)
		for k, v := range headers {
			req.Header.Set(k, v)
		}
		resp, err := httpClient.Do(req)
		if err != nil {
			cancel()
			lastErr = err
			continue
		}
		data, rerr := io.ReadAll(resp.Body)
		resp.Body.Close()
		cancel()
		if resp.StatusCode >= 400 {
			lastErr = httpErr{resp.StatusCode}
			if resp.StatusCode < 500 && resp.StatusCode != 429 {
				return nil, lastErr
			}
			continue
		}
		if rerr != nil {
			lastErr = rerr
			continue
		}
		return data, nil
	}
	return nil, lastErr
}

func httpJSON(ctx context.Context, url string, headers map[string]string, timeout time.Duration, out any) error {
	b, err := httpBytes(ctx, url, headers, timeout)
	if err != nil {
		return err
	}
	return json.Unmarshal(b, out)
}

func probeDownload(ctx context.Context, url string) (int64, string, bool, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return 0, url, false, err
	}
	req.Header.Set("User-Agent", userAgent)
	if strings.HasPrefix(url, "https://api.github.com/") {
		req.Header.Set("Accept", "application/octet-stream")
	}
	req.Header.Set("Range", "bytes=0-0")
	resp, err := httpClient.Do(req)
	if err != nil {
		return 0, url, false, err
	}
	defer resp.Body.Close()
	final := resp.Request.URL.String()
	if resp.StatusCode == http.StatusPartialContent {
		cr := resp.Header.Get("Content-Range")
		if i := strings.LastIndex(cr, "/"); i >= 0 {
			var n int64
			if _, err := fmt.Sscan(cr[i+1:], &n); err == nil && n > 0 {
				return n, final, true, nil
			}
		}
		return -1, final, false, nil
	}
	if resp.StatusCode == http.StatusMethodNotAllowed || resp.StatusCode == http.StatusRequestedRangeNotSatisfiable {
		return -1, final, false, nil
	}
	if resp.StatusCode >= 400 {
		return 0, final, false, httpErr{resp.StatusCode}
	}
	return resp.ContentLength, final, false, nil
}

// downloadFile pobiera url do dest, dzieląc większe pliki obsługujące Range na równoległe segmenty.
func downloadFile(ctx context.Context, url, dest string, onProgress func(pct float64, speed string)) error {
	if err := os.MkdirAll(filepath.Dir(dest), 0o755); err != nil {
		return err
	}
	var lastErr error
	for attempt := 0; attempt < 3; attempt++ {
		if attempt > 0 {
			select {
			case <-time.After(time.Duration(2*attempt) * time.Second):
			case <-ctx.Done():
				return ctx.Err()
			}
		}
		lastErr = downloadOnce(ctx, url, dest, onProgress)
		if lastErr == nil || errors.Is(lastErr, context.Canceled) {
			if lastErr != nil {
				_ = os.Remove(dest + ".part")
			}
			return lastErr
		}
		var he httpErr
		if errors.As(lastErr, &he) && he.code < 500 && he.code != 429 {
			_ = os.Remove(dest + ".part")
			return lastErr
		}
	}
	_ = os.Remove(dest + ".part")
	return fmt.Errorf("błąd pobierania: %w", lastErr)
}

func downloadOnce(ctx context.Context, url, dest string, onProgress func(float64, string)) error {
	size, finalURL, acceptsRange, err := probeDownload(ctx, url)
	if err != nil {
		return err
	}
	part := dest + ".part"
	const parallelThreshold = 8 << 20
	const workers = 4
	if !acceptsRange || size < parallelThreshold {
		req, err := http.NewRequestWithContext(ctx, http.MethodGet, finalURL, nil)
		if err != nil {
			return err
		}
		req.Header.Set("User-Agent", userAgent)
		resp, err := httpClient.Do(req)
		if err != nil {
			return err
		}
		defer resp.Body.Close()
		if resp.StatusCode >= 400 {
			return httpErr{resp.StatusCode}
		}
		f, err := os.Create(part)
		if err != nil {
			return err
		}
		total := resp.ContentLength
		if total <= 0 {
			total = size
		}
		var got int64
		buf := make([]byte, 64<<10)
		start := time.Now()
		lastTick := time.Time{}
		for {
			n, rerr := resp.Body.Read(buf)
			if n > 0 {
				if _, werr := f.Write(buf[:n]); werr != nil {
					f.Close()
					return werr
				}
				got += int64(n)
				if onProgress != nil && time.Since(lastTick) > 200*time.Millisecond {
					lastTick = time.Now()
					pct := -1.0
					if total > 0 {
						pct = float64(got) / float64(total)
					}
					onProgress(pct, fmtSpeed(got, time.Since(start)))
				}
			}
			if rerr == io.EOF {
				break
			}
			if rerr != nil {
				f.Close()
				return rerr
			}
		}
		if err := f.Close(); err != nil {
			return err
		}
		if onProgress != nil {
			onProgress(1, "")
		}
		return os.Rename(part, dest)
	}

	f, err := os.Create(part)
	if err != nil {
		return err
	}
	if err := f.Truncate(size); err != nil {
		f.Close()
		return err
	}
	var got atomic.Int64
	chunk := (size + workers - 1) / workers
	ctx2, cancel := context.WithCancel(ctx)
	defer cancel()
	start := time.Now()
	doneTick := make(chan struct{})
	go func() {
		t := time.NewTicker(250 * time.Millisecond)
		defer t.Stop()
		for {
			select {
			case <-doneTick:
				return
			case <-t.C:
				if onProgress != nil {
					cur := got.Load()
					onProgress(float64(cur)/float64(size), fmtSpeed(cur, time.Since(start)))
				}
			}
		}
	}()

	var wg sync.WaitGroup
	var firstErr error
	var mu sync.Mutex
	setErr := func(e error) {
		mu.Lock()
		if firstErr == nil {
			firstErr = e
			cancel()
		}
		mu.Unlock()
	}

	for i := int64(0); i < workers; i++ {
		lo := i * chunk
		if lo >= size {
			break
		}
		hi := lo + chunk - 1
		if hi >= size {
			hi = size - 1
		}
		wg.Add(1)
		go func(a, b int64) {
			defer wg.Done()
			req, rerr := http.NewRequestWithContext(ctx2, http.MethodGet, finalURL, nil)
			if rerr != nil {
				setErr(rerr)
				return
			}
			req.Header.Set("User-Agent", userAgent)
			req.Header.Set("Range", fmt.Sprintf("bytes=%d-%d", a, b))
			resp, rerr := httpClient.Do(req)
			if rerr != nil {
				setErr(rerr)
				return
			}
			defer resp.Body.Close()
			if resp.StatusCode != http.StatusPartialContent {
				setErr(fmt.Errorf("serwer nie zwrócił 206 Partial Content (%d)", resp.StatusCode))
				return
			}
			buf := make([]byte, 64<<10)
			off := a
			for {
				n, e := resp.Body.Read(buf)
				if n > 0 {
					if _, werr := f.WriteAt(buf[:n], off); werr != nil {
						setErr(werr)
						return
					}
					off += int64(n)
					got.Add(int64(n))
				}
				if e == io.EOF {
					break
				}
				if e != nil {
					setErr(e)
					return
				}
			}
		}(lo, hi)
	}
	wg.Wait()
	close(doneTick)
	if err := f.Close(); err != nil {
		return err
	}
	if firstErr != nil {
		_ = os.Remove(part)
		return firstErr
	}
	if onProgress != nil {
		onProgress(1, "")
	}
	return os.Rename(part, dest)
}

func fmtSpeed(bytes int64, dur time.Duration) string {
	secs := dur.Seconds()
	if secs <= 0.05 {
		return ""
	}
	bps := float64(bytes) / secs
	switch {
	case bps >= 1<<20:
		return fmt.Sprintf("%.1f MB/s", bps/(1<<20))
	case bps >= 1<<10:
		return fmt.Sprintf("%.0f KB/s", bps/(1<<10))
	default:
		return fmt.Sprintf("%.0f B/s", bps)
	}
}

func fileSHA256(path string) (string, error) {
	f, err := os.Open(path)
	if err != nil {
		return "", err
	}
	defer f.Close()
	h := sha256.New()
	if _, err := io.Copy(h, f); err != nil {
		return "", err
	}
	return hex.EncodeToString(h.Sum(nil)), nil
}

func fileExists(p string) bool {
	st, err := os.Stat(p)
	return err == nil && !st.IsDir()
}

func dirExists(p string) bool {
	st, err := os.Stat(p)
	return err == nil && st.IsDir()
}
