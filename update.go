package main

import (
	"archive/zip"
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
)

// Set at build time with -ldflags "-X main.Version=1.2.0 -X main.DefaultRepo=FT7777777/WFH-Scout".
var (
	Version     = "1.9.3"
	DefaultRepo = "FT7777777/WFH-Scout"
)

type Manifest struct {
	Version string `json:"version"`
	Notes   string `json:"notes"`
	URL     string `json:"url"`
	SHA256  string `json:"sha256"`
	DMG     string `json:"dmg"`
}

type UpdateInfo struct {
	Current    string    `json:"current"`
	Latest     string    `json:"latest"`
	Notes      string    `json:"notes"`
	Available  bool      `json:"available"`
	Configured bool      `json:"configured"`
	Checked    time.Time `json:"checked"`
	Error      string    `json:"error,omitempty"`
	Installing bool      `json:"installing"`
	DMG        string    `json:"dmg"`
}

type Updater struct {
	mu   sync.Mutex
	info UpdateInfo
	man  Manifest
}

func (u *Updater) Info() UpdateInfo {
	u.mu.Lock()
	defer u.mu.Unlock()
	i := u.info
	i.Current = Version
	return i
}

func repoFor(st Settings) string {
	r := strings.TrimSpace(firstNonEmpty(st.UpdateRepo, DefaultRepo))
	r = strings.TrimPrefix(strings.TrimPrefix(r, "https://github.com/"), "github.com/")
	return strings.Trim(r, "/ ")
}

func manifestURL(repo string) string {
	return "https://raw.githubusercontent.com/" + repo + "/main/dist/latest.json"
}

// newer reports whether version a is newer than b ("1.10.0" > "1.9.2").
func newer(a, b string) bool {
	pa, pb := strings.Split(strings.TrimPrefix(a, "v"), "."), strings.Split(strings.TrimPrefix(b, "v"), ".")
	for i := 0; i < 3; i++ {
		var x, y int
		if i < len(pa) {
			x, _ = strconv.Atoi(pa[i])
		}
		if i < len(pb) {
			y, _ = strconv.Atoi(pb[i])
		}
		if x != y {
			return x > y
		}
	}
	return false
}

func (u *Updater) Check(ctx context.Context, st Settings) UpdateInfo {
	repo := repoFor(st)
	u.mu.Lock()
	u.info.Configured = repo != ""
	u.mu.Unlock()
	if repo == "" {
		return u.Info()
	}
	var m Manifest
	err := getJSON(ctx, manifestURL(repo)+"?t="+strconv.FormatInt(time.Now().Unix(), 10), &m, map[string]string{"Cache-Control": "no-cache"})
	u.mu.Lock()
	u.info.Checked = time.Now()
	if err != nil {
		u.info.Error = "couldn't check for updates (" + err.Error() + ")"
	} else {
		u.info.Error = ""
		u.man = m
		u.info.Latest = m.Version
		u.info.Notes = m.Notes
		u.info.DMG = m.DMG
		u.info.Available = newer(m.Version, Version)
	}
	u.mu.Unlock()
	return u.Info()
}

// bundlePath finds the ".app" folder this program runs from.
func bundlePath() (string, error) {
	exe, err := os.Executable()
	if err != nil {
		return "", err
	}
	exe, _ = filepath.EvalSymlinks(exe)
	b := filepath.Dir(filepath.Dir(filepath.Dir(exe)))
	if !strings.HasSuffix(b, ".app") {
		return "", errors.New("the app isn't running from a .app bundle")
	}
	return b, nil
}

// Install downloads the new version, checks it, swaps it in and restarts the app.
func (u *Updater) Install(ctx context.Context, st Settings) error {
	u.mu.Lock()
	m := u.man
	if u.info.Installing {
		u.mu.Unlock()
		return errors.New("already installing")
	}
	u.info.Installing = true
	u.mu.Unlock()
	defer func() { u.mu.Lock(); u.info.Installing = false; u.mu.Unlock() }()

	if m.Version == "" || !newer(m.Version, Version) {
		return errors.New("no update to install")
	}
	bundle, err := bundlePath()
	if err != nil {
		return err
	}
	link := m.URL
	if link == "" {
		link = "https://raw.githubusercontent.com/" + repoFor(st) + "/main/dist/WFHScout.zip"
	}
	data, err := doReq(ctx, "GET", link, nil, map[string]string{"Accept": "application/octet-stream"})
	if err != nil {
		return fmt.Errorf("download failed: %w", err)
	}
	sum := sha256.Sum256(data)
	if m.SHA256 != "" && !strings.EqualFold(hex.EncodeToString(sum[:]), m.SHA256) {
		return errors.New("the download didn't match the expected file — try again later")
	}
	parent := filepath.Dir(bundle)
	stage := filepath.Join(parent, fmt.Sprintf(".rjf-update-%d", time.Now().Unix()))
	if err := os.MkdirAll(stage, 0o755); err != nil {
		return fmt.Errorf("can't write next to the app (%v). Move WFH Scout into your Applications folder and try again", err)
	}
	defer os.RemoveAll(stage)
	newApp, err := unzipApp(data, stage)
	if err != nil {
		return err
	}
	old := filepath.Join(parent, fmt.Sprintf(".rjf-old-%d.app", time.Now().Unix()))
	if err := os.Rename(bundle, old); err != nil {
		return fmt.Errorf("couldn't replace the app: %v", err)
	}
	if err := os.Rename(newApp, bundle); err != nil {
		os.Rename(old, bundle)
		return fmt.Errorf("couldn't replace the app: %v", err)
	}
	os.RemoveAll(old)
	exec.Command("/usr/bin/xattr", "-dr", "com.apple.quarantine", bundle).Run()
	// Restart: a tiny helper waits for this copy to quit, then opens the new one.
	cmd := exec.Command("/bin/sh", "-c", `sleep 0.7; /usr/bin/open "$0"`, bundle)
	cmd.SysProcAttr = &syscall.SysProcAttr{Setpgid: true}
	if err := cmd.Start(); err != nil {
		return err
	}
	go func() { time.Sleep(150 * time.Millisecond); os.Exit(0) }()
	return nil
}

func unzipApp(data []byte, dest string) (string, error) {
	zr, err := zip.NewReader(bytes.NewReader(data), int64(len(data)))
	if err != nil {
		return "", errors.New("the update file is damaged")
	}
	appDir := ""
	for _, f := range zr.File {
		name := filepath.Clean(f.Name)
		if strings.HasPrefix(name, "..") || strings.HasPrefix(name, "/") || strings.Contains(name, "__MACOSX") {
			continue
		}
		target := filepath.Join(dest, name)
		if i := strings.Index(name, ".app"); i > 0 && appDir == "" {
			appDir = filepath.Join(dest, name[:i+4])
		}
		if f.FileInfo().IsDir() {
			os.MkdirAll(target, 0o755)
			continue
		}
		os.MkdirAll(filepath.Dir(target), 0o755)
		rc, err := f.Open()
		if err != nil {
			return "", err
		}
		mode := f.Mode().Perm()
		if strings.Contains(name, "/Contents/MacOS/") {
			mode |= 0o755
		}
		w, err := os.OpenFile(target, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, mode|0o600)
		if err != nil {
			rc.Close()
			return "", err
		}
		_, err = io.Copy(w, rc)
		rc.Close()
		w.Close()
		if err != nil {
			return "", err
		}
	}
	if appDir == "" {
		return "", errors.New("the update file doesn't contain the app")
	}
	return appDir, nil
}
