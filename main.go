package main

import (
	"context"
	_ "embed"
	"encoding/base64"
	"encoding/csv"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"sort"
	"strings"
	"sync/atomic"
	"time"
)

//go:embed ui.html
var uiHTML []byte

const port = 47821

var lastPing atomic.Int64

func openBrowser(u string) {
	switch runtime.GOOS {
	case "darwin":
		exec.Command("open", u).Start()
	case "windows":
		exec.Command("rundll32", "url.dll,FileProtocolHandler", u).Start()
	default:
		exec.Command("xdg-open", u).Start()
	}
}

func writeJ(w http.ResponseWriter, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Cache-Control", "no-store")
	json.NewEncoder(w).Encode(v)
}

func main() {
	addr := fmt.Sprintf("127.0.0.1:%d", port)
	home := "http://" + addr + "/"
	auto := len(os.Args) > 1 && os.Args[1] == "--auto-search"
	// Opened from the disk image or Downloads: install into Applications and reopen from there.
	if !auto && SelfInstall() {
		return
	}
	ln, err := net.Listen("tcp", addr)
	if err != nil {
		if auto {
			// The app is already open: ask it to search.
			httpClient.Post(home+"api/scan?auto=1", "application/json", nil)
			return
		}
		// Already running.
		if !NativeAvailable() {
			openBrowser(home)
		}
		return
	}
	dir := appDir()
	if len(os.Args) > 2 && os.Args[1] == "--data" {
		dir = os.Args[2]
	}
	store := LoadStore(dir)
	cacheDir = filepath.Join(dir, "cache")
	os.MkdirAll(cacheDir, 0o755)
	go PruneCache()
	MigrateSchedule(store.State.Settings.AutoSearch, store.State.Settings.AutoTime)
	go Cleanup()
	scanner := NewScanner(store)
	updater := &Updater{}
	settingsNow := func() Settings { store.mu.Lock(); defer store.mu.Unlock(); return store.State.Settings }
	go func() {
		// Check right away at launch. If a new version is out (and automatic updates are on),
		// install it immediately: the window closes and the new version opens a few seconds later.
		first := true
		for {
			ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
			info := updater.Check(ctx, settingsNow())
			cancel()
			if first && info.Available && settingsNow().AutoUpdate && !auto {
				ictx, icancel := context.WithTimeout(context.Background(), 3*time.Minute)
				updater.Install(ictx, settingsNow())
				icancel()
			}
			first = false
			time.Sleep(3 * time.Hour)
		}
	}()
	lastPing.Store(time.Now().Unix())

	// Auto search while the app is open: at launch when results are stale, then every N hours.
	if !auto {
		go func() {
			time.Sleep(25 * time.Second) // let a pending update install first
			for {
				st := settingsNow()
				if h := st.OpenSearchHours; h > 0 {
					store.mu.Lock()
					last := store.State.LastScan
					store.mu.Unlock()
					if time.Since(last) >= time.Duration(h)*time.Hour && !scanner.Progress().Running {
						logf("automatic search (results were %s old)", time.Since(last).Round(time.Minute))
						scanner.StartOpts(false, false)
					}
				}
				time.Sleep(5 * time.Minute)
			}
		}()
	}

	mux := http.NewServeMux()
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Header().Set("Cache-Control", "no-store")
		w.Write(uiHTML)
	})
	mux.HandleFunc("/api/ping", func(w http.ResponseWriter, r *http.Request) {
		lastPing.Store(time.Now().Unix())
		writeJ(w, map[string]bool{"ok": true})
	})
	mux.HandleFunc("/api/state", func(w http.ResponseWriter, r *http.Request) {
		os.Remove(filepath.Join(dir, ".window-starting")) // the window loaded fine
		store.mu.Lock()
		defer store.mu.Unlock()
		enabled := 0
		for _, c := range store.Companies {
			if c.Enabled {
				enabled++
			}
		}
		cats := append([]string{}, AllCategories...)
		if len(store.State.Settings.ExtraKeywords) > 0 {
			cats = append(cats, CatExtra)
		}
		// suggestions not already on the list
		var sugg []Suggestion
		have := map[string]bool{}
		for _, c := range store.Companies {
			have[strings.ToLower(c.Name)] = true
			have[normURL(c.URL)] = true
		}
		for _, x := range store.State.Suggestions {
			if !have[strings.ToLower(x.Company)] && !have[normURL(x.URL)] {
				sugg = append(sugg, x)
			}
		}
		writeJ(w, map[string]any{
			"stats": store.ComputeStats(time.Now()), "achievements": func() []Achievement { a, _ := store.Achievements(time.Now()); return a }(),
			"settings": store.State.Settings, "results": store.Results, "applied": store.State.Applied, "hidden": store.State.Hidden,
			"lastScan": store.State.LastScan, "progress": scanner.Progress(), "companyCount": enabled, "categories": cats,
			"quickLinks": store.State.QuickLinks, "suggestions": sugg, "update": updater.Info(), "version": Version, "followed": have,
			"tracker": store.State.Tracker, "resumeName": store.State.ResumeName, "resumeSkills": store.State.ResumeSkills, "allCategories": append(append([]string{}, AllCategories...), CatExtra),
		})
	})
	mux.HandleFunc("/api/scan", func(w http.ResponseWriter, r *http.Request) {
		if r.Method != "POST" {
			http.Error(w, "POST only", 405)
			return
		}
		if err := scanner.StartOpts(r.URL.Query().Get("auto") == "1", r.URL.Query().Get("only") == "problems"); err != nil {
			writeJ(w, map[string]string{"error": err.Error()})
			return
		}
		writeJ(w, map[string]bool{"ok": true})
	})
	mux.HandleFunc("/api/stop", func(w http.ResponseWriter, r *http.Request) {
		scanner.Stop()
		writeJ(w, map[string]bool{"ok": true})
	})
	mux.HandleFunc("/api/events", func(w http.ResponseWriter, r *http.Request) {
		fl, ok := w.(http.Flusher)
		if !ok {
			http.Error(w, "no streaming", 500)
			return
		}
		w.Header().Set("Content-Type", "text/event-stream")
		w.Header().Set("Cache-Control", "no-store")
		ch := scanner.subscribe()
		defer scanner.unsubscribe(ch)
		send := func(p Progress) {
			b, _ := json.Marshal(p)
			fmt.Fprintf(w, "data: %s\n\n", b)
			fl.Flush()
		}
		send(scanner.Progress())
		tick := time.NewTicker(15 * time.Second)
		defer tick.Stop()
		var last time.Time
		for {
			select {
			case <-r.Context().Done():
				return
			case p := <-ch:
				// throttle to ~8 updates per second
				if time.Since(last) < 120*time.Millisecond && p.Running {
					continue
				}
				last = time.Now()
				send(p)
			case <-tick.C:
				lastPing.Store(time.Now().Unix())
				send(scanner.Progress())
			}
		}
	})
	mux.HandleFunc("/api/settings", func(w http.ResponseWriter, r *http.Request) {
		var st Settings
		if json.NewDecoder(r.Body).Decode(&st) != nil {
			http.Error(w, "bad settings", 400)
			return
		}
		if st.Days <= 0 {
			st.Days = 3
		}
		store.mu.Lock()
		changedState := store.State.Settings.HomeState != st.HomeState
		store.State.Settings = st
		SetHomeState(st.HomeState)
		if changedState {
			// Re-rate and re-label saved results for the new state where possible.
			for i := range store.Results {
				j := &store.Results[i]
				_, direct := readers[j.Source]
				RateJob(j, direct)
			}
		}
		store.Save()
		store.mu.Unlock()
		writeJ(w, map[string]bool{"ok": true, "stateChanged": changedState})
	})
	mux.HandleFunc("/api/job", func(w http.ResponseWriter, r *http.Request) {
		var req struct{ ID, Action string }
		json.NewDecoder(r.Body).Decode(&req)
		store.mu.Lock()
		switch req.Action {
		case "applied":
			store.State.Applied[req.ID] = time.Now()
			if store.State.Tracker[req.ID] == nil {
				for _, j := range store.Results {
					if j.ID == req.ID {
						store.State.Tracker[req.ID] = &Tracked{Job: j, Status: "Applied", Applied: time.Now(), Updated: time.Now()}
					}
				}
			}
		case "unapplied":
			delete(store.State.Applied, req.ID)
			delete(store.State.Tracker, req.ID)
		case "hide":
			store.State.Hidden[req.ID] = time.Now()
		case "unhide":
			delete(store.State.Hidden, req.ID)
		case "unhideall":
			store.State.Hidden = map[string]time.Time{}
		}
		store.Save()
		store.mu.Unlock()
		writeJ(w, map[string]bool{"ok": true})
	})
	mux.HandleFunc("/api/companies", func(w http.ResponseWriter, r *http.Request) {
		switch r.Method {
		case "GET":
			store.mu.Lock()
			list := store.SortedCompanies()
			b, _ := json.Marshal(list)
			store.mu.Unlock()
			w.Header().Set("Content-Type", "application/json")
			w.Write(b)
		case "POST": // add
			var c Company
			if json.NewDecoder(r.Body).Decode(&c) != nil || strings.TrimSpace(c.Name) == "" || !strings.HasPrefix(c.URL, "http") {
				writeJ(w, map[string]string{"error": "Enter a company name and a careers link starting with https://"})
				return
			}
			c.Name, c.URL = strings.TrimSpace(c.Name), strings.TrimSpace(c.URL)
			if c.Group == "" {
				c.Group = "Added by me"
			}
			c.ID = slug(c.Name) + "-" + fmt.Sprint(time.Now().Unix()%100000)
			c.Enabled = true
			store.mu.Lock()
			store.Companies = append(store.Companies, &c)
			store.Save()
			store.mu.Unlock()
			writeJ(w, map[string]bool{"ok": true})
		case "PUT": // update one
			var c Company
			json.NewDecoder(r.Body).Decode(&c)
			store.mu.Lock()
			for _, x := range store.Companies {
				if x.ID == c.ID {
					if c.URL != "" && c.URL != x.URL {
						x.URL = strings.TrimSpace(c.URL)
						x.ATS, x.ATSURL, x.LastStatus, x.LastNote = "", "", "", "link changed — will check next time"
					}
					if c.Name != "" {
						x.Name = strings.TrimSpace(c.Name)
					}
					if c.Group != "" {
						x.Group = strings.TrimSpace(c.Group)
					}
					x.Enabled = c.Enabled
				}
			}
			store.Save()
			store.mu.Unlock()
			writeJ(w, map[string]bool{"ok": true})
		case "DELETE":
			id := r.URL.Query().Get("id")
			store.mu.Lock()
			var removed *Company
			out := make([]*Company, 0, len(store.Companies))
			for _, x := range store.Companies {
				if x.ID == id {
					removed = x
					continue
				}
				out = append(out, x)
			}
			store.Companies = out
			if removed != nil {
				// Remember it so built-in companies don't come back with a future update.
				store.State.Removed = append(store.State.Removed, strings.ToLower(removed.Name), normURL(removed.URL))
			}
			store.Save()
			store.mu.Unlock()
			writeJ(w, map[string]any{"ok": removed != nil, "removed": removed})
		}
	})
	// Undo for Remove: put a company back exactly as it was.
	mux.HandleFunc("/api/companies/restore", func(w http.ResponseWriter, r *http.Request) {
		var c Company
		if json.NewDecoder(r.Body).Decode(&c) != nil || c.ID == "" {
			http.Error(w, "bad company", 400)
			return
		}
		store.mu.Lock()
		exists := false
		for _, x := range store.Companies {
			if x.ID == c.ID {
				exists = true
			}
		}
		if !exists {
			store.Companies = append(store.Companies, &c)
		}
		keep := store.State.Removed[:0]
		for _, k := range store.State.Removed {
			if k != strings.ToLower(c.Name) && k != normURL(c.URL) {
				keep = append(keep, k)
			}
		}
		store.State.Removed = keep
		store.Save()
		store.mu.Unlock()
		writeJ(w, map[string]bool{"ok": true})
	})
	mux.HandleFunc("/api/test-link", func(w http.ResponseWriter, r *http.Request) {
		var req struct{ URL string }
		json.NewDecoder(r.Body).Decode(&req)
		if !strings.HasPrefix(strings.TrimSpace(req.URL), "http") {
			writeJ(w, LinkTest{Problem: "Paste a link starting with https://"})
			return
		}
		ctx, cancel := context.WithTimeout(r.Context(), 2*time.Minute)
		defer cancel()
		writeJ(w, TestLink(ctx, strings.TrimSpace(req.URL), settingsNow()))
	})
	mux.HandleFunc("/api/parse-list", func(w http.ResponseWriter, r *http.Request) {
		var req struct{ Text, Kind string }
		json.NewDecoder(io.LimitReader(r.Body, 20<<20)).Decode(&req)
		var c []Candidate
		if req.Kind == "bookmarks" {
			c = ParseBookmarks(req.Text)
		} else {
			c = ParseList(req.Text, "")
		}
		store.mu.Lock()
		c = store.MarkExisting(c)
		store.mu.Unlock()
		if c == nil {
			c = []Candidate{}
		}
		writeJ(w, c)
	})
	mux.HandleFunc("/api/companies/add", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Items []Candidate `json:"items"`
			Group string      `json:"group"`
		}
		json.NewDecoder(io.LimitReader(r.Body, 20<<20)).Decode(&req)
		store.mu.Lock()
		added, skipped := store.AddCandidates(req.Items, req.Group)
		store.Save()
		store.mu.Unlock()
		writeJ(w, map[string]int{"added": added, "skipped": skipped})
	})
	mux.HandleFunc("/api/quicklinks", func(w http.ResponseWriter, r *http.Request) {
		var links []QuickLink
		if json.NewDecoder(r.Body).Decode(&links) != nil {
			http.Error(w, "bad list", 400)
			return
		}
		var clean []QuickLink
		for _, l := range links {
			if strings.HasPrefix(l.URL, "http") && strings.TrimSpace(l.Name) != "" {
				clean = append(clean, QuickLink{strings.TrimSpace(l.Name), strings.TrimSpace(l.URL)})
			}
		}
		store.mu.Lock()
		store.State.QuickLinks = clean
		store.Save()
		store.mu.Unlock()
		writeJ(w, map[string]bool{"ok": true})
	})
	mux.HandleFunc("/api/update/check", func(w http.ResponseWriter, r *http.Request) {
		ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
		defer cancel()
		writeJ(w, updater.Check(ctx, settingsNow()))
	})
	mux.HandleFunc("/api/update/install", func(w http.ResponseWriter, r *http.Request) {
		if scanner.Progress().Running {
			writeJ(w, map[string]string{"error": "Wait for the search to finish, then update."})
			return
		}
		ctx, cancel := context.WithTimeout(r.Context(), 5*time.Minute)
		defer cancel()
		if err := updater.Install(ctx, settingsNow()); err != nil {
			writeJ(w, map[string]string{"error": err.Error()})
			return
		}
		writeJ(w, map[string]bool{"ok": true})
	})
	mux.HandleFunc("/api/schedule", func(w http.ResponseWriter, r *http.Request) {
		var req struct{ Mode, Time string }
		json.NewDecoder(r.Body).Decode(&req)
		if err := SetSchedule(req.Mode, req.Time); err != nil {
			writeJ(w, map[string]string{"error": err.Error()})
			return
		}
		store.mu.Lock()
		store.State.Settings.AutoSearch, store.State.Settings.AutoTime = req.Mode, req.Time
		store.Save()
		store.mu.Unlock()
		writeJ(w, map[string]bool{"ok": true})
	})
	mux.HandleFunc("/api/tracker", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ID     string `json:"id"`
			Status string `json:"status"`
			Notes  string `json:"notes"`
			Remove bool   `json:"remove"`
		}
		json.NewDecoder(r.Body).Decode(&req)
		store.mu.Lock()
		if t := store.State.Tracker[req.ID]; t != nil {
			if req.Remove {
				delete(store.State.Tracker, req.ID)
				delete(store.State.Applied, req.ID)
			} else {
				if req.Status != "" {
					t.Status = req.Status
				}
				t.Notes = req.Notes
				t.Updated = time.Now()
			}
			store.Save()
		}
		store.mu.Unlock()
		writeJ(w, map[string]bool{"ok": true})
	})
	mux.HandleFunc("/api/resume", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Name  string `json:"name"`
			Data  string `json:"data"` // base64 file
			Text  string `json:"text"`
			Clear bool   `json:"clear"`
		}
		json.NewDecoder(io.LimitReader(r.Body, 30<<20)).Decode(&req)
		store.mu.Lock()
		defer store.mu.Unlock()
		if req.Clear {
			store.State.ResumeName, store.State.ResumeSkills = "", nil
			store.Save()
			writeJ(w, map[string]any{"skills": []string{}})
			return
		}
		text := req.Text
		if req.Data != "" {
			raw, err := base64.StdEncoding.DecodeString(req.Data)
			if err == nil {
				text, err = ResumeText(req.Name, raw)
			}
			if err != nil {
				writeJ(w, map[string]string{"error": err.Error()})
				return
			}
		}
		skills := FindSkills(text)
		if len(skills) == 0 {
			writeJ(w, map[string]string{"error": "No skills recognized in that text. Paste the full resume, including the skills section."})
			return
		}
		store.State.ResumeName = firstNonEmpty(req.Name, "Pasted resume")
		store.State.ResumeSkills = skills
		store.Save()
		writeJ(w, map[string]any{"skills": skills, "name": store.State.ResumeName})
	})
	mux.HandleFunc("/api/export/applied.csv", func(w http.ResponseWriter, r *http.Request) {
		store.mu.Lock()
		var list []*Tracked
		for _, t := range store.State.Tracker {
			list = append(list, t)
		}
		store.mu.Unlock()
		sort.Slice(list, func(i, k int) bool { return list[i].Applied.Before(list[k].Applied) })
		w.Header().Set("Content-Type", "text/csv; charset=utf-8")
		w.Header().Set("Content-Disposition", `attachment; filename="Job applications `+time.Now().Format("2006-01-02")+`.csv"`)
		cw := csv.NewWriter(w)
		cw.Write([]string{"Date applied", "Employer", "Position", "Pay", "Location", "How I applied", "Link", "Status", "Notes"})
		for _, t := range list {
			cw.Write([]string{t.Applied.Format("01/02/2006"), t.Job.Company, t.Job.Title, t.Job.Pay, "Remote (" + t.Job.Scope + ")",
				"Online - employer website", t.Job.URL, t.Status, t.Notes})
		}
		cw.Flush()
	})
	mux.HandleFunc("/api/export/open", func(w http.ResponseWriter, r *http.Request) {
		// Write the spreadsheet to a temporary file and open it in Numbers or Excel (no folder permission needed).
		rec := httptest.NewRecorder()
		mux.ServeHTTP(rec, httptest.NewRequest("GET", "/api/export/applied.csv", nil))
		path := filepath.Join(os.TempDir(), "WFH Scout applications "+time.Now().Format("2006-01-02")+".csv")
		if err := os.WriteFile(path, rec.Body.Bytes(), 0o644); err != nil {
			writeJ(w, map[string]string{"error": err.Error()})
			return
		}
		exec.Command("/usr/bin/open", path).Start()
		writeJ(w, map[string]bool{"ok": true})
	})
	mux.HandleFunc("/api/copy", func(w http.ResponseWriter, r *http.Request) {
		var req struct{ Text string }
		json.NewDecoder(io.LimitReader(r.Body, 1<<20)).Decode(&req)
		cmd := exec.Command("/usr/bin/pbcopy")
		cmd.Stdin = strings.NewReader(req.Text)
		if err := cmd.Run(); err != nil {
			writeJ(w, map[string]string{"error": err.Error()})
			return
		}
		writeJ(w, map[string]bool{"ok": true})
	})
	mux.HandleFunc("/api/open", func(w http.ResponseWriter, r *http.Request) {
		var req struct{ URL string }
		json.NewDecoder(r.Body).Decode(&req)
		if strings.HasPrefix(req.URL, "https://") || strings.HasPrefix(req.URL, "http://") {
			openBrowser(req.URL)
		}
		writeJ(w, map[string]bool{"ok": true})
	})
	mux.HandleFunc("/api/live", func(w http.ResponseWriter, r *http.Request) {
		writeJ(w, map[string]any{"jobs": scanner.Live(), "progress": scanner.Progress()})
	})
	mux.HandleFunc("/api/history", func(w http.ResponseWriter, r *http.Request) {
		id := r.URL.Query().Get("id")
		if id == "" {
			writeJ(w, store.History(false))
			return
		}
		for _, e := range store.History(true) {
			if e.ID == id {
				writeJ(w, e)
				return
			}
		}
		http.NotFound(w, r)
	})
	mux.HandleFunc("/api/history/clear", func(w http.ResponseWriter, r *http.Request) {
		os.Remove(store.historyPath())
		writeJ(w, map[string]bool{"ok": true})
	})
	mux.HandleFunc("/api/update/status", func(w http.ResponseWriter, r *http.Request) {
		writeJ(w, updater.Info())
	})
	mux.HandleFunc("/api/quit", func(w http.ResponseWriter, r *http.Request) {
		writeJ(w, map[string]bool{"ok": true})
		go func() { time.Sleep(300 * time.Millisecond); os.Exit(0) }()
	})

	// Browser mode (non-Mac only): quit by itself once the window has been closed for a while.
	if !NativeAvailable() && !auto {
		go func() {
			for range time.Tick(time.Minute) {
				idle := time.Since(time.Unix(lastPing.Load(), 0))
				if idle > 20*time.Minute && !scanner.Progress().Running {
					os.Exit(0)
				}
			}
		}()
	}

	if auto {
		// Scheduled search: run, notify, and quit. Nothing stays running in the background.
		go http.Serve(ln, mux)
		scanner.StartWith(true)
		for {
			time.Sleep(2 * time.Second)
			if p := scanner.Progress(); !p.Running && !p.Finished.IsZero() {
				time.Sleep(2 * time.Second) // let the notification go out
				os.Exit(0)
			}
		}
	}
	// Safety net: if the app window failed to appear last time (marker still there), use the browser
	// this once so the app stays usable and can still install a fixed update.
	marker := filepath.Join(dir, ".window-starting")
	if st, err := os.Stat(marker); err == nil && time.Since(st.ModTime()) < 30*time.Minute {
		os.Remove(marker)
		go func() { time.Sleep(250 * time.Millisecond); openBrowser(home) }()
		http.Serve(ln, mux)
		return
	}
	if NativeAvailable() && os.Getenv("RJF_NO_BROWSER") == "" {
		os.WriteFile(marker, []byte(time.Now().String()), 0o644)
		// Its own Mac window. Closing the window quits the app.
		go http.Serve(ln, mux)
		nativeSearch = func() {
			if !scanner.Progress().Running {
				scanner.StartOpts(false, false)
			}
		}
		RunNativeApp(home, func() {
			scanner.Stop()
			store.mu.Lock()
			store.Save()
			store.mu.Unlock()
		})
		return
	}
	if os.Getenv("RJF_NO_BROWSER") == "" {
		go func() { time.Sleep(250 * time.Millisecond); openBrowser(home) }()
	}
	http.Serve(ln, mux)
}

// nativeSearch is called by the Mac menu's View › Search for Jobs (⌘R).
var nativeSearch func()
