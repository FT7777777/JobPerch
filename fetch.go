package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"
)

var httpClient = &http.Client{Timeout: 25 * time.Second}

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
