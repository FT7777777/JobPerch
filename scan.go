package main

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"sync"
	"time"
)

type Progress struct {
	Running  bool      `json:"running"`
	Done     int       `json:"done"`
	Total    int       `json:"total"`
	Current  string    `json:"current"`
	Found    int       `json:"found"`
	Started  time.Time `json:"started"`
	Finished time.Time `json:"finished"`
	Message  string    `json:"message"`
}

type Scanner struct {
	store  *Store
	mu     sync.Mutex
	prog   Progress
	cancel context.CancelFunc
	subs   map[chan Progress]bool
	sugg   map[string]*Suggestion
	live   []Job          // jobs found so far in the running search
	left   []LeftOut      // scams and closed postings left out, so they can be double-checked
	counts map[string]int // why listings were left out
}

// countReason tallies why a listing was left out (shown after each search).
func (sc *Scanner) countReason(why string) {
	group := ""
	switch {
	case strings.HasPrefix(why, "possible scam"):
		group = "possible scams"
	case strings.HasPrefix(why, "closed"):
		group = "closed or expired"
	case why == "older than your date range":
		group = "too old"
	case why == "not fully remote for Georgia", why == "hybrid":
		group = "not fully remote for you"
	case why == "no pay listed":
		group = "no pay listed"
	default:
		return
	}
	sc.mu.Lock()
	if sc.counts == nil {
		sc.counts = map[string]int{}
	}
	sc.counts[group]++
	sc.mu.Unlock()
}

// Live returns the jobs found so far while a search runs.
func (sc *Scanner) Live() []Job {
	sc.mu.Lock()
	defer sc.mu.Unlock()
	return append([]Job(nil), sc.live...)
}

func (sc *Scanner) Counts() map[string]int {
	sc.mu.Lock()
	defer sc.mu.Unlock()
	out := map[string]int{}
	for k, v := range sc.counts {
		out[k] = v
	}
	return out
}

func (sc *Scanner) suggest(x Suggestion) {
	sc.mu.Lock()
	defer sc.mu.Unlock()
	if sc.sugg == nil {
		sc.sugg = map[string]*Suggestion{}
	}
	k := strings.ToLower(x.Company)
	if e, ok := sc.sugg[k]; ok {
		e.Jobs++
		return
	}
	sc.sugg[k] = &x
}

func NewScanner(s *Store) *Scanner { return &Scanner{store: s, subs: map[chan Progress]bool{}} }

func (sc *Scanner) Progress() Progress {
	sc.mu.Lock()
	defer sc.mu.Unlock()
	return sc.prog
}

func (sc *Scanner) subscribe() chan Progress {
	ch := make(chan Progress, 64)
	sc.mu.Lock()
	sc.subs[ch] = true
	sc.mu.Unlock()
	return ch
}

func (sc *Scanner) unsubscribe(ch chan Progress) {
	sc.mu.Lock()
	delete(sc.subs, ch)
	sc.mu.Unlock()
}

func (sc *Scanner) update(f func(p *Progress)) {
	sc.mu.Lock()
	f(&sc.prog)
	p := sc.prog
	for ch := range sc.subs {
		select {
		case ch <- p:
		default:
		}
	}
	sc.mu.Unlock()
}

func (sc *Scanner) Stop() {
	sc.mu.Lock()
	if sc.cancel != nil {
		sc.cancel()
	}
	sc.mu.Unlock()
}

var reHybridDesc = regexp.MustCompile(`(?i)(this (role|position|job) is (a )?hybrid|hybrid (work )?(schedule|model|role|position)|in[- ]office \d+ days|\d+ days (a|per) week (in|on)[- ](the )?(office|site)|must (be able to )?commute)`)

// Evaluate applies all of the user's rules to one posting.
func Evaluate(r Raw, company string, saved bool, sc *scanCtx, st Settings, isFeed bool) (Job, string) {
	r.Title = CleanTitle(r.Title)
	cat := sc.category(r.Title)
	if cat == "" || !sc.cats[cat] {
		return Job{}, "not one of your job types"
	}
	if !sc.recent(r.Posted) {
		return Job{}, "older than your date range"
	}
	loc := strings.TrimSpace(strings.Trim(r.Location, "; "))
	scope, ok := LocationCheck(loc, r.Remote, r.Workplace)
	if !ok && loc == "" && r.Remote {
		scope, ok = "US-wide", true
	}
	if !ok {
		return Job{}, "not fully remote for Georgia"
	}
	if TitleExcludesGeorgia(r.Title) {
		return Job{}, "not fully remote for Georgia"
	}
	if reHybridDesc.MatchString(r.Desc) {
		return Job{}, "hybrid"
	}
	if why := ClosedReason(r.Desc); why != "" {
		return Job{}, "closed: " + why
	}
	pay := r.Pay
	if pay == "" {
		pay = ParsePay(r.Desc)
	}
	if isFeed && !trusted(st, company) {
		if why := ScamCheck(r.Title, r.Desc, company, pay, cat); why != "" {
			return Job{}, "possible scam: " + why
		}
		if company == "" || !strings.HasPrefix(r.URL, "https://") {
			return Job{}, "possible scam: no real company or link"
		}
	}
	if pay == "" && st.RequirePay {
		return Job{}, "no pay listed"
	}
	if loc == "" {
		loc = "Remote"
	}
	j := Job{scamPts: ScamPoints(r.Title, r.Desc, company, pay, cat), ID: r.ID, Title: strings.TrimSpace(r.Title), Company: company, Saved: saved, Category: cat, Location: loc, Scope: scope,
		Pay: pay, Degree: DegreeStatus(r.Desc), Note: StateNote(r.Desc), Posted: r.Posted, URL: r.URL,
		Snippet: Snippet(r.Desc), PayHourly: PayHourly(pay), Skills: FindSkills(r.Title + " " + r.Desc)}
	j.Location = ShortLocation(j.Location)
	j.JobType = JobTypeOf(r.Title, r.Desc)
	j.Summary = SummaryOf(j.Snippet)
	if len(j.Location) > 140 {
		j.Location = j.Location[:137] + "…"
	}
	return j, ""
}

func (sc *Scanner) Start() error { return sc.StartWith(false) }

func (sc *Scanner) StartWith(auto bool) error { return sc.StartOpts(auto, false) }

// StartOpts starts a search; auto marks a scheduled background search, problemsOnly re-checks
// only the companies whose last check failed (and skips the job boards).
func (sc *Scanner) StartOpts(auto, problemsOnly bool) error {
	sc.mu.Lock()
	if sc.prog.Running {
		sc.mu.Unlock()
		return errors.New("already running")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Minute)
	sc.cancel = cancel
	sc.prog = Progress{Running: true, Started: time.Now(), Message: "Starting…"}
	sc.sugg = map[string]*Suggestion{}
	sc.live = nil
	sc.left = nil
	sc.counts = map[string]int{}
	sc.mu.Unlock()
	go func() {
		defer func() {
			if r := recover(); r != nil {
				logf("search stopped by an error: %v", r)
				sc.update(func(p *Progress) {
					p.Running = false
					p.Finished = time.Now()
					p.Message = "The search hit a problem and stopped. Earlier results are kept — try again."
				})
			}
		}()
		sc.run(ctx, cancel, problemsOnly)
		sc.afterRun(auto)
	}()
	return nil
}

func (sc *Scanner) run(ctx context.Context, cancel context.CancelFunc, problemsOnly bool) {
	defer cancel()
	s := sc.store
	s.mu.Lock()
	st := s.State.Settings
	var comps []*Company
	if st.UseSaved || problemsOnly {
		for _, c := range s.Companies {
			if !c.Enabled {
				continue
			}
			if problemsOnly {
				if c.LastStatus != "error" && c.LastStatus != "unsupported" {
					continue
				}
				c.ATS = "" // detect again from scratch
			}
			comps = append(comps, c)
		}
	}
	s.mu.Unlock()

	now := time.Now()
	sctx := newScanCtx(st, now)
	var activeFeeds []Feed
	if st.UseFeeds && !problemsOnly {
		activeFeeds = feeds
	}
	total := len(comps) + len(activeFeeds)
	sc.update(func(p *Progress) { p.Total = total; p.Message = "Checking companies…" })

	var mu sync.Mutex
	var jobs []Job
	add := func(j Job) {
		mu.Lock()
		jobs = append(jobs, j)
		n := len(jobs)
		mu.Unlock()
		sc.mu.Lock()
		sc.live = append(sc.live, j)
		sc.mu.Unlock()
		sc.update(func(p *Progress) { p.Found = n })
	}

	type task struct {
		comp *Company
		feed *Feed
	}
	work := make(chan task)
	var wg sync.WaitGroup
	for w := 0; w < 24; w++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for t := range work {
				if ctx.Err() != nil {
					continue
				}
				func() {
					// A problem with one company or job board must never close the app.
					defer func() {
						if r := recover(); r != nil {
							name := "job board"
							if t.comp != nil {
								name = t.comp.Name
							} else if t.feed != nil {
								name = t.feed.Name
							}
							logf("recovered while checking %s: %v", name, r)
						}
					}()
					if t.comp != nil {
						sc.checkCompany(ctx, sctx, st, t.comp, add)
					} else {
						sc.checkFeed(ctx, sctx, st, t.feed, add)
					}
				}()
				sc.update(func(p *Progress) { p.Done++ })
			}
		}()
	}
	for _, c := range comps {
		work <- task{comp: c}
	}
	for i := range activeFeeds {
		work <- task{feed: &activeFeeds[i]}
	}
	close(work)
	wg.Wait()

	// de-duplicate: same company + title
	sort.SliceStable(jobs, func(i, j int) bool {
		if jobs[i].Saved != jobs[j].Saved {
			return jobs[i].Saved
		}
		return jobs[i].Posted.After(jobs[j].Posted)
	})
	dedup := map[string]bool{}
	var final []Job
	s.mu.Lock()
	for _, j := range jobs {
		key := strings.ToLower(strings.TrimSpace(j.Company)) + "|" + strings.ToLower(j.Title)
		if dedup[key] || dedup[j.ID] {
			continue
		}
		dedup[key], dedup[j.ID] = true, true
		// No posting date: if this app first saw it before your date range, it's an old posting.
		if t, ok := s.State.Seen[j.ID]; ok && j.Posted.IsZero() && !sctx.cutoff.IsZero() && t.Before(sctx.cutoff) {
			sc.countReason("older than your date range")
			continue
		}
		if t, ok := s.State.Seen[j.ID]; ok {
			j.FirstSeen = t
		} else {
			j.New = true
			j.FirstSeen = now
			s.State.Seen[j.ID] = now
		}
		final = append(final, j)
	}
	order := map[string]int{}
	for i, c := range AllCategories {
		order[c] = i
	}
	sort.SliceStable(final, func(i, k int) bool {
		a, b := final[i], final[k]
		if order[a.Category] != order[b.Category] {
			return order[a.Category] < order[b.Category]
		}
		if a.Saved != b.Saved {
			return a.Saved
		}
		if a.New != b.New {
			return a.New
		}
		return a.Posted.After(b.Posted)
	})
	stopped := ctx.Err() != nil
	if stopped || problemsOnly {
		// keep earlier results when a search is cut short
		have := map[string]bool{}
		for _, j := range final {
			have[j.ID] = true
		}
		for _, j := range s.Results {
			if !have[j.ID] {
				j.New = false
				final = append(final, j)
			}
		}
	}
	s.Results = final
	s.State.LastScan = now
	if !problemsOnly {
		if s.State.Searches == 0 {
			s.State.Searches = len(s.History(false)) // count searches from before achievements existed
		}
		s.State.Searches++
	}
	s.Achievements(time.Now())
	sc.mu.Lock()
	var sugg []Suggestion
	for _, x := range sc.sugg {
		sugg = append(sugg, *x)
	}
	sc.mu.Unlock()
	sort.Slice(sugg, func(i, k int) bool { return sugg[i].Jobs > sugg[k].Jobs })
	if len(sugg) > 0 || !stopped {
		s.State.Suggestions = sugg
	}
	s.Save()
	s.mu.Unlock()
	counts := sc.Counts()
	newN := 0
	for _, j := range final {
		if j.New {
			newN++
		}
	}
	s.AddHistory(HistoryEntry{ID: now.Format("20060102-150405"), Started: now, Finished: time.Now(), Companies: len(comps),
		Boards: len(activeFeeds), Found: len(final), New: newN, Filtered: counts, Days: st.Days, Types: len(st.Categories),
		Stopped: stopped, Jobs: final, LeftOut: sc.leftOut()})
	var parts []string
	for _, k := range []string{"possible scams", "closed or expired", "too old", "not fully remote for you", "no pay listed"} {
		if counts[k] > 0 {
			parts = append(parts, fmt.Sprintf("%d %s", counts[k], k))
		}
	}
	filtered := ""
	if len(parts) > 0 {
		filtered = " · left out: " + strings.Join(parts, ", ")
	}

	sc.update(func(p *Progress) {
		p.Running = false
		p.Finished = time.Now()
		p.Found = len(final)
		p.Current = ""
		if stopped {
			p.Message = fmt.Sprintf("Stopped early — showing %d jobs found so far", len(final))
		} else {
			p.Message = fmt.Sprintf("Done in %s — %d jobs found (%d new)%s", time.Since(now).Round(time.Second), len(final), newN, filtered)
		}
	})
}

func (sc *Scanner) checkCompany(ctx context.Context, sctx *scanCtx, st Settings, c *Company, add func(Job)) {
	sc.update(func(p *Progress) { p.Current = c.Name })
	s := sc.store
	s.mu.Lock()
	ats, atsURL, url := c.ATS, c.ATSURL, c.URL
	s.mu.Unlock()

	setStatus := func(status, note string, found int) {
		s.mu.Lock()
		c.LastStatus, c.LastNote, c.LastFound, c.LastCheck = status, note, found, time.Now()
		s.mu.Unlock()
	}
	s.mu.Lock()
	recentlyUnreadable := ats == "" && c.LastStatus == "unsupported" && time.Since(c.LastCheck) < 7*24*time.Hour
	s.mu.Unlock()
	if recentlyUnreadable {
		return // can't be read; it's checked again once a week (or right away if its link changes)
	}
	if ats == "" || ats == "unsupported" {
		a, u, why := DetectATS(ctx, url)
		if a == "" {
			setStatus("unsupported", why, 0)
			s.mu.Lock()
			c.ATS, c.ATSURL = "", ""
			s.mu.Unlock()
			return
		}
		ats, atsURL = a, u
		s.mu.Lock()
		c.ATS, c.ATSURL = a, u
		s.mu.Unlock()
	}
	reader := readers[ats]
	if reader == nil {
		setStatus("unsupported", "uses a careers system this app can't read yet", 0)
		return
	}
	cctx, cancel := context.WithTimeout(ctx, 75*time.Second)
	defer cancel()
	raws, err := reader(cctx, sctx, atsURL, func(t string) {
		sc.update(func(p *Progress) { p.Current = c.Name + " — " + t })
	})
	if err != nil {
		msg := err.Error()
		var he httpError
		if errors.As(err, &he) && (he.Code == 404 || he.Code == 400 || he.Code == 422) {
			msg = "the saved hiring-system link doesn't work any more — paste a new one"
			s.mu.Lock()
			c.ATS = "" // re-detect next time
			s.mu.Unlock()
		} else if errors.Is(err, context.DeadlineExceeded) {
			msg = "took too long to answer"
		}
		setStatus("error", msg, 0)
		return
	}
	found := 0
	for _, r := range raws {
		j, why := Evaluate(r, c.Name, true, sctx, st, false)
		if why == "" {
			j.Source = ats
			j.ApplyVia, j.ApplyMins = ats, ApplyMinutes(ats)
			RateJob(&j, true)
			add(j)
			found++
		} else {
			sc.countReason(why)
			sc.noteLeftOut(r, c.Name, ats, why)
		}
	}
	if found > 0 {
		setStatus("ok", fmt.Sprintf("%d matching job(s)", found), found)
	} else {
		setStatus("nomatch", "no matching remote jobs right now", 0)
	}
}

func (sc *Scanner) checkFeed(ctx context.Context, sctx *scanCtx, st Settings, f *Feed, add func(Job)) {
	sc.update(func(p *Progress) { p.Current = "Job board: " + f.Name })
	cctx, cancel := context.WithTimeout(ctx, 90*time.Second)
	defer cancel()
	items, err := f.Read(cctx, sctx, st)
	if err != nil && len(items) == 0 {
		return
	}
	s := sc.store
	s.mu.Lock()
	savedNames := map[string]bool{}
	for _, c := range s.Companies {
		savedNames[strings.ToLower(c.Name)] = true
	}
	s.mu.Unlock()
	for _, it := range items {
		j, why := Evaluate(it.Raw, it.Company, savedNames[strings.ToLower(it.Company)], sctx, st, true)
		if why != "" {
			sc.countReason(why)
			sc.noteLeftOut(it.Raw, it.Company, f.Name, why)
		}
		if why == "" {
			j.Source = f.Name
			if !j.Saved {
				if ats, link := FollowLink(j.URL); link != "" {
					j.FollowURL = link
					j.ApplyVia, j.ApplyMins = ats, ApplyMinutes(ats)
					sc.suggest(Suggestion{Company: j.Company, URL: link, ATS: ats, Jobs: 1, Example: j.Title})
				}
			}
			if j.ApplyVia == "" {
				if ats, _ := FollowLink(j.URL); ats != "" {
					j.ApplyVia, j.ApplyMins = ats, ApplyMinutes(ats)
				}
			}
			RateJob(&j, false)
			add(j)
		}
	}
}

// afterRun sends a Mac notification about new jobs.
func (sc *Scanner) afterRun(auto bool) {
	s := sc.store
	s.mu.Lock()
	st := s.State.Settings
	newN, total := 0, len(s.Results)
	var first Job
	for _, j := range s.Results {
		if j.New && s.State.Hidden[j.ID].IsZero() {
			if newN == 0 {
				first = j
			}
			newN++
		}
	}
	s.mu.Unlock()
	if !st.Notify {
		return
	}
	switch {
	case newN == 1:
		notify("1 new remote job", first.Title+" at "+first.Company+" ("+first.Pay+")")
	case newN > 1:
		notify(fmt.Sprintf("%d new remote jobs", newN), fmt.Sprintf("For example: %s at %s. Open WFH Scout to see all %d.", first.Title, first.Company, total))
	case auto:
		// stay quiet when a scheduled search finds nothing new
	default:
		notify("Search finished", fmt.Sprintf("No new jobs this time (%d total).", total))
	}
}

// logf appends a line to the app's log file (WFH Scout/log.txt) for troubleshooting.
func logf(format string, a ...any) {
	dir := appDir()
	f, err := os.OpenFile(filepath.Join(dir, "log.txt"), os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o644)
	if err != nil {
		return
	}
	defer f.Close()
	fmt.Fprintf(f, "%s  %s\n", time.Now().Format("2006-01-02 15:04:05"), fmt.Sprintf(format, a...))
}

// LeftOut is a posting dropped as a likely scam or a closed listing, kept so it can be double-checked.
type LeftOut struct {
	Title   string `json:"title"`
	Company string `json:"company"`
	URL     string `json:"url"`
	Source  string `json:"source"`
	Reason  string `json:"reason"`
}

func (sc *Scanner) noteLeftOut(r Raw, company, source, why string) {
	if !strings.HasPrefix(why, "possible scam") && !strings.HasPrefix(why, "closed") {
		return
	}
	sc.mu.Lock()
	defer sc.mu.Unlock()
	if len(sc.left) < 300 {
		sc.left = append(sc.left, LeftOut{Title: r.Title, Company: company, URL: r.URL, Source: source, Reason: why})
	}
}

func (sc *Scanner) leftOut() []LeftOut {
	sc.mu.Lock()
	defer sc.mu.Unlock()
	return append([]LeftOut(nil), sc.left...)
}

// trusted reports a company you marked as "not a scam".
func trusted(st Settings, company string) bool {
	c := strings.ToLower(strings.TrimSpace(company))
	for _, t := range st.TrustCompanies {
		if c != "" && strings.ToLower(strings.TrimSpace(t)) == c {
			return true
		}
	}
	return false
}
