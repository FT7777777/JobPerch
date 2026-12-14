package main

import (
	"bytes"
	"context"
	"crypto/sha1"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"
)

var httpClient = &http.Client{Timeout: 15 * time.Second, Transport: &http.Transport{
	Proxy: http.ProxyFromEnvironment, MaxIdleConns: 200, MaxIdleConnsPerHost: 8, IdleConnTimeout: 60 * time.Second,
	TLSHandshakeTimeout: 8 * time.Second, ForceAttemptHTTP2: true,
}}

const userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15"

type httpError struct {
	Code int
	URL  string
}

func (e httpError) Error() string { return fmt.Sprintf("site answered %d", e.Code) }

func doReq(ctx context.Context, method, url string, body any, headers map[string]string) ([]byte, error) {
	var rd io.Reader
	if body != nil {
		switch b := body.(type) {
		case string:
			rd = strings.NewReader(b)
		default:
			j, _ := json.Marshal(b)
			rd = bytes.NewReader(j)
		}
	}
	var lastErr error
	for attempt := 0; attempt < 2; attempt++ {
		req, err := http.NewRequestWithContext(ctx, method, url, rd)
		if err != nil {
			return nil, err
		}
		req.Header.Set("User-Agent", userAgent)
		req.Header.Set("Accept", "application/json, text/html;q=0.9, */*;q=0.8")
		req.Header.Set("Accept-Language", "en-US,en;q=0.9")
		if body != nil {
			req.Header.Set("Content-Type", "application/json")
		}
		for k, v := range headers {
			req.Header.Set(k, v)
		}
		resp, err := httpClient.Do(req)
		if err != nil {
			lastErr = err
			if ctx.Err() != nil {
				return nil, ctx.Err()
			}
			time.Sleep(800 * time.Millisecond)
			if body != nil { // rebuild body for retry
				switch b := body.(type) {
				case string:
					rd = strings.NewReader(b)
				default:
					j, _ := json.Marshal(b)
					rd = bytes.NewReader(j)
				}
			}
			continue
		}
		data, err := io.ReadAll(io.LimitReader(resp.Body, 12<<20))
		resp.Body.Close()
		if resp.StatusCode == 429 || resp.StatusCode >= 500 {
			lastErr = httpError{resp.StatusCode, url}
			time.Sleep(1500 * time.Millisecond)
			if body != nil {
				switch b := body.(type) {
				case string:
					rd = strings.NewReader(b)
				default:
					j, _ := json.Marshal(b)
					rd = bytes.NewReader(j)
				}
			}
			continue
		}
		if resp.StatusCode >= 400 {
			return nil, httpError{resp.StatusCode, url}
		}
		return data, err
	}
	if lastErr == nil {
		lastErr = errors.New("no response")
	}
	return nil, lastErr
}

func getJSON(ctx context.Context, url string, out any, headers map[string]string) error {
	b, err := doReq(ctx, "GET", url, nil, headers)
	if err != nil {
		return err
	}
	if err := json.Unmarshal(b, out); err != nil {
		return fmt.Errorf("unexpected reply from site")
	}
	return nil
}

func postJSON(ctx context.Context, url string, body any, out any, headers map[string]string) error {
	b, err := doReq(ctx, "POST", url, body, headers)
	if err != nil {
		return err
	}
	if err := json.Unmarshal(b, out); err != nil {
		return fmt.Errorf("unexpected reply from site")
	}
	return nil
}

func getText(ctx context.Context, url string) (string, error) {
	b, err := doReq(ctx, "GET", url, nil, map[string]string{"Accept": "text/html,application/xhtml+xml"})
	return string(b), err
}

// Job detail pages rarely change, so they are kept on disk for a few days. Repeat searches then
// only download listings that are new, which makes them much faster.
var cacheDir string

const detailTTL = 72 * time.Hour

func cachePath(url string) string {
	h := sha1.Sum([]byte(url))
	return filepath.Join(cacheDir, hex.EncodeToString(h[:]))
}

func cachedReq(ctx context.Context, url string, headers map[string]string) ([]byte, error) {
	if cacheDir != "" {
		p := cachePath(url)
		if st, err := os.Stat(p); err == nil && time.Since(st.ModTime()) < detailTTL {
			if b, err := os.ReadFile(p); err == nil {
				return b, nil
			}
		}
	}
	b, err := doReq(ctx, "GET", url, nil, headers)
	if err == nil && cacheDir != "" && len(b) > 0 {
		os.WriteFile(cachePath(url), b, 0o644)
	}
	return b, err
}

// getJSONCached and getTextCached are getJSON / getText for job detail pages.
func getJSONCached(ctx context.Context, url string, out any, headers map[string]string) error {
	b, err := cachedReq(ctx, url, headers)
	if err != nil {
		return err
	}
	if err := json.Unmarshal(b, out); err != nil {
		os.Remove(cachePath(url))
		return fmt.Errorf("unexpected reply from site")
	}
	return nil
}

func getTextCached(ctx context.Context, url string) (string, error) {
	b, err := cachedReq(ctx, url, map[string]string{"Accept": "text/html,application/xhtml+xml"})
	return string(b), err
}

// PruneCache deletes cached pages older than the cache lifetime.
func PruneCache() {
	if cacheDir == "" {
		return
	}
	entries, _ := os.ReadDir(cacheDir)
	for _, e := range entries {
		if info, err := e.Info(); err == nil && time.Since(info.ModTime()) > detailTTL {
			os.Remove(filepath.Join(cacheDir, e.Name()))
		}
	}
}
