package main

import (
	"context"
	"encoding/json"
	"fmt"
	"html"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"
)

// Raw is one posting as read from a hiring system, before filtering.
type Raw struct {
	ID        string
	Title     string
	Location  string
	Workplace string
	Remote    bool
	Desc      string
	Posted    time.Time
	URL       string
	Pay       string
}

type scanCtx struct {
	cutoff  time.Time
	cats    map[string]bool
	now     time.Time
	extra   *regexp.Regexp // user's extra job-title keywords
	exclude *regexp.Regexp // words the user never wants in a title
	senior  bool           // include senior and manager roles
	words   []string       // search words for job sites with keyword search
}

// terms returns the search words: "remote" first, then words for each chosen job type (at most max).
func (s *scanCtx) terms(max int) []string {
	out := []string{"remote"}
	seen := map[string]bool{"remote": true}
	// Call and contact center searches go first so every company is asked about them.
	words := []string{"work from home"}
	for _, w := range s.words {
		if w == "call center" || w == "contact center" {
			words = append(words, w)
		}
	}
	for _, w := range append(words, s.words...) {
		if !seen[strings.ToLower(w)] && len(out) < max {
			seen[strings.ToLower(w)] = true
			out = append(out, w)
		}
	}
	return out
}

func wordsRegexp(words []string) *regexp.Regexp {
	var parts []string
	for _, w := range words {
		w = strings.TrimSpace(w)
		if w != "" {
			parts = append(parts, regexp.QuoteMeta(w))
		}
	}
	if len(parts) == 0 {
		return nil
	}
	return regexp.MustCompile(`(?i)\b(` + strings.Join(parts, "|") + `)\b`)
}

func newScanCtx(st Settings, now time.Time) *scanCtx {
	SetHomeState(st.HomeState)
	sc := &scanCtx{now: now, cats: map[string]bool{}, cutoff: now.AddDate(0, 0, -st.Days),
		extra: wordsRegexp(st.ExtraKeywords), exclude: wordsRegexp(st.ExcludeWords), senior: st.IncludeSenior}
	if st.Days >= 365 || st.Days <= 0 {
		sc.cutoff = time.Time{}
	}
	for _, c := range st.Categories {
		sc.cats[c] = true
	}
	// one search word per job type first, then the rest, so short lists still cover every type
	var firsts, rest []string
	for _, d := range catDefs {
		if sc.cats[d.Name] {
			firsts = append(firsts, d.Terms[0])
			rest = append(rest, d.Terms[1:]...)
		}
	}
	sc.words = append(append(firsts, st.ExtraKeywords...), rest...)
	return sc
}

// category decides a title's job type using the built-in rules plus the user's own words.
func (s *scanCtx) category(t string) string {
	if s.exclude != nil && s.exclude.MatchString(t) {
		return ""
	}
	if c := CategorizeWith(t, s.senior); c != "" {
		return c
	}
	if s.extra != nil && s.extra.MatchString(t) && !reExcludeTitle.MatchString(t) {
		return CatExtra
	}
	return ""
}

// wantTitle is a cheap pre-filter before fetching job details.
func (s *scanCtx) wantTitle(t string) bool {
	c := s.category(t)
	return c != "" && s.cats[c]
}

func (s *scanCtx) recent(t time.Time) bool { return t.IsZero() || !t.Before(s.cutoff) }

var reStrongRemote = regexp.MustCompile(`(?i)(fully remote|100% remote|remote position|remote role|remote opportunity|work remotely from anywhere|this (role|position|job) is (a )?(fully )?remote|work[- ]from[- ]home (position|role|opportunity)|remote work from home|position is remote|telecommute)`)

// Search words sent to hiring systems that support keyword search.

type Reader func(ctx context.Context, sc *scanCtx, atsURL string, progress func(string)) ([]Raw, error)

var readers = map[string]Reader{
	"Workday":         readWorkday,
	"Greenhouse":      readGreenhouse,
	"Lever":           readLever,
	"Ashby":           readAshby,
	"SmartRecruiters": readSmartRecruiters,
	"Oracle":          readOracle,
	"Eightfold":       readEightfold,
	"UKG":             readUKG,
	"Paylocity":       readPaylocity,
	"Rippling":        readRippling,
	"iCIMS":           readICIMS,
	"Phenom":          readPhenom,
	"Radancy":         readRadancy,
}

// ---------------- detection ----------------

var detectPatterns = []struct {
	ats string
	re  *regexp.Regexp
}{
	{"Workday", regexp.MustCompile(`https?://[a-z0-9-]+\.wd\d+\.myworkdayjobs\.com/[A-Za-z0-9_\-/]+|https?://wd\d+\.myworkdaysite\.com/[a-z]{2}-[A-Z]{2}/recruiting/[A-Za-z0-9_\-]+/[A-Za-z0-9_\-]+`)},
	{"Greenhouse", regexp.MustCompile(`https?://(?:job-)?boards(?:-api)?\.greenhouse\.io/(?:v1/boards/|embed/job_board\?for=)?[A-Za-z0-9_\-]+`)},
	{"Lever", regexp.MustCompile(`https?://jobs\.lever\.co/[A-Za-z0-9_\-.]+`)},
	{"Ashby", regexp.MustCompile(`https?://jobs\.ashbyhq\.com/[A-Za-z0-9_\-.%]+`)},
	{"SmartRecruiters", regexp.MustCompile(`https?://(?:jobs|careers)\.smartrecruiters\.com/[A-Za-z0-9_\-]+`)},
	{"Oracle", regexp.MustCompile(`https?://[a-z0-9.\-]+\.oraclecloud\.com/hcmUI/CandidateExperience/[a-z]{2}/sites/[A-Za-z0-9_]+`)},
	{"Eightfold", regexp.MustCompile(`https?://[a-z0-9.\-]+\.eightfold\.ai/careers\?[^"' ]*domain=[a-z0-9.\-]+`)},
	{"UKG", regexp.MustCompile(`https?://(?:recruiting\d*\.ultipro\.com|[a-z0-9\-]+\.rec\.pro\.ukg\.net)/[A-Z0-9]+/JobBoard/[a-f0-9\-]{36}`)},
	{"Paylocity", regexp.MustCompile(`https?://(?:[a-z0-9]+)?recruiting\.paylocity\.com/recruiting/jobs/All/[a-f0-9\-]{36}`)},
	{"Rippling", regexp.MustCompile(`https?://ats\.rippling\.com/[A-Za-z0-9_\-]+`)},
	{"iCIMS", regexp.MustCompile(`https?://[a-z0-9\-]+\.icims\.com`)},
}

// DetectATS works out which hiring system a careers link uses.
func DetectATS(ctx context.Context, link string) (string, string, string) {
	for _, p := range detectPatterns {
		if m := p.re.FindString(link); m != "" {
			return p.ats, m, ""
		}
	}
	u, err := url.Parse(link)
	if err != nil {
		return "", "", "link isn't a web address"
	}
	if strings.Contains(u.Host, "eightfold") || (u.Query().Get("domain") != "" && strings.Contains(u.Path, "/careers")) {
		return "Eightfold", link, ""
	}
	page, err := getText(ctx, link)
	if err != nil {
		return "", "", "careers page didn't load (" + err.Error() + ")"
	}
	// Phenom career sites embed their data in the page.
	if strings.Contains(page, "phApp.ddo") || strings.Contains(page, "phenompeople") {
		return "Phenom", phenomBase(link), ""
	}
	if strings.Contains(u.Path, "search-jobs") || strings.Contains(page, "/search-jobs/results") || strings.Contains(page, "tmpwebeng") || strings.Contains(page, "radancy") {
		return "Radancy", u.Scheme + "://" + u.Host, ""
	}
	if a, m := scanPageForATS(page); a != "" {
		return a, m, ""
	}
	// Look one level deeper: careers home pages often link to a "search jobs" page or embed the job list in a frame.
	for _, next := range jobPageLinks(page, u) {
		sub, err := getText(ctx, next)
		if err != nil {
			continue
		}
		if strings.Contains(sub, "phApp.ddo") {
			return "Phenom", phenomBase(next), ""
		}
		if a, m := scanPageForATS(sub); a != "" {
			return a, m, ""
		}
	}
	return "", "", "uses a careers system this app can't read yet"
}

func scanPageForATS(page string) (string, string) {
	for _, p := range detectPatterns {
		if m := p.re.FindString(page); m != "" {
			return p.ats, m
		}
	}
	return "", ""
}

var (
	reHref     = regexp.MustCompile(`(?i)(?:href|src)\s*=\s*["']([^"'#]+)["']`)
	reJobWords = regexp.MustCompile(`(?i)(search[-_]?jobs|job[-_]?search|jobs?/search|open[-_]?(positions|roles|jobs)|current[-_]?openings|all[-_]?jobs|view[-_]?jobs|/jobs/?$|/careers/?(jobs|search|openings)|join[-_]?us|opportunities)`)
)

// jobPageLinks finds up to 4 links on a careers page that probably lead to the job list.
func jobPageLinks(page string, base *url.URL) []string {
	var out []string
	seen := map[string]bool{}
	for _, m := range reHref.FindAllStringSubmatch(page, -1) {
		ref, err := url.Parse(strings.TrimSpace(html.UnescapeString(m[1])))
		if err != nil {
			continue
		}
		abs := base.ResolveReference(ref)
		if abs.Scheme != "https" && abs.Scheme != "http" {
			continue
		}
		if !reJobWords.MatchString(abs.Path) && !strings.Contains(strings.ToLower(abs.Host), "jobs") {
			continue
		}
		s := abs.String()
		if seen[s] || s == base.String() || strings.HasSuffix(abs.Path, ".css") || strings.HasSuffix(abs.Path, ".js") || strings.HasSuffix(abs.Path, ".png") {
			continue
		}
		seen[s] = true
		out = append(out, s)
		if len(out) == 4 {
			break
		}
	}
	return out
}

// ---------------- Workday ----------------

type wdSite struct{ host, tenant, site, public string }

func parseWorkday(link string) (wdSite, error) {
	u, err := url.Parse(link)
	if err != nil {
		return wdSite{}, err
	}
	parts := []string{}
	for _, p := range strings.Split(u.Path, "/") {
		if p != "" {
			parts = append(parts, p)
		}
	}
	isLang := regexp.MustCompile(`^[a-z]{2}-[A-Z]{2}$`)
	if strings.Contains(u.Host, "myworkdaysite.com") {
		// /en-US/recruiting/{tenant}/{site}
		for i := 0; i+2 < len(parts); i++ {
			if parts[i] == "recruiting" {
				return wdSite{u.Host, parts[i+1], parts[i+2], "https://" + u.Host + "/en-US/recruiting/" + parts[i+1] + "/" + parts[i+2]}, nil
			}
		}
		return wdSite{}, fmt.Errorf("couldn't read Workday link")
	}
	tenant := strings.Split(u.Host, ".")[0]
	for _, p := range parts {
		if isLang.MatchString(p) {
			continue
		}
		return wdSite{u.Host, tenant, p, "https://" + u.Host + "/en-US/" + p}, nil
	}
	return wdSite{}, fmt.Errorf("Workday link is missing the job site name")
}

func readWorkday(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	w, err := parseWorkday(link)
	if err != nil {
		return nil, err
	}
	api := "https://" + w.host + "/wday/cxs/" + w.tenant + "/" + w.site
	type posting struct {
		Title         string   `json:"title"`
		ExternalPath  string   `json:"externalPath"`
		LocationsText string   `json:"locationsText"`
		PostedOn      string   `json:"postedOn"`
		RemoteType    string   `json:"remoteType"`
		BulletFields  []string `json:"bulletFields"`
	}
	seen := map[string]posting{}
	var mu sync.Mutex
	search := func(q string, pg int) (int, error) {
		var res struct {
			Total       int       `json:"total"`
			JobPostings []posting `json:"jobPostings"`
		}
		body := map[string]any{"appliedFacets": map[string]any{}, "limit": 20, "offset": pg * 20, "searchText": q}
		if err := postJSON(ctx, api+"/jobs", body, &res, map[string]string{"Accept": "application/json"}); err != nil {
			return 0, err
		}
		mu.Lock()
		for _, p := range res.JobPostings {
			if p.ExternalPath != "" {
				seen[p.ExternalPath] = p
			}
		}
		mu.Unlock()
		return len(res.JobPostings), nil
	}
	// First call checks that the site answers at all.
	n, err := search("remote", 0)
	if err != nil {
		return nil, err
	}
	type job struct {
		q  string
		pg int
	}
	var jobs []job
	if n == 20 {
		for pg := 1; pg < 8; pg++ {
			jobs = append(jobs, job{"remote", pg})
		}
	}
	for _, q := range sc.terms(24) {
		if q != "remote" {
			jobs = append(jobs, job{q, 0})
		}
	}
	parallel(4, len(jobs), func(i int) { search(jobs[i].q, jobs[i].pg) })
	type cand struct {
		path   string
		p      posting
		posted time.Time
	}
	var cands []cand
	for path, p := range seen {
		if !sc.wantTitle(p.Title) {
			continue
		}
		posted := ParseWorkdayPosted(p.PostedOn, sc.now)
		if !sc.recent(posted) {
			continue
		}
		cands = append(cands, cand{path, p, posted})
	}
	var out []Raw
	parallel(4, len(cands), func(i int) {
		c := cands[i]
		path, p, posted := c.path, c.p, c.posted
		progress(p.Title)
		var d struct {
			Info struct {
				Title               string   `json:"title"`
				JobDescription      string   `json:"jobDescription"`
				Location            string   `json:"location"`
				AdditionalLocations []string `json:"additionalLocations"`
				RemoteType          string   `json:"remoteType"`
				StartDate           string   `json:"startDate"`
				ExternalURL         string   `json:"externalUrl"`
				JobReqID            string   `json:"jobReqId"`
			} `json:"jobPostingInfo"`
		}
		if err := getJSONCached(ctx, api+path, &d, map[string]string{"Accept": "application/json"}); err != nil {
			return
		}
		loc := strings.TrimSpace(d.Info.Location + "; " + strings.Join(d.Info.AdditionalLocations, "; "))
		if loc == ";" || loc == "" {
			loc = p.LocationsText
		}
		desc := StripHTML(d.Info.JobDescription)
		if t := ParseAnyTime(d.Info.StartDate); !t.IsZero() && posted.IsZero() {
			posted = t
		}
		link := d.Info.ExternalURL
		if link == "" {
			link = w.public + path
		}
		r := Raw{
			ID: "wd:" + w.tenant + ":" + path, Title: p.Title, Location: loc, Workplace: firstNonEmpty(d.Info.RemoteType, p.RemoteType),
			Remote: reStrongRemote.MatchString(desc) || strings.Contains(strings.ToLower(d.Info.RemoteType), "remote"),
			Desc:   desc, Posted: posted, URL: link,
		}
		mu.Lock()
		out = append(out, r)
		mu.Unlock()
	})
	return out, nil
}

func firstNonEmpty(v ...string) string {
	for _, s := range v {
		if strings.TrimSpace(s) != "" {
			return s
		}
	}
	return ""
}

// ---------------- Greenhouse ----------------

func lastPathPart(link string, after string) string {
	u, err := url.Parse(link)
	if err != nil {
		return ""
	}
	if v := u.Query().Get("for"); v != "" {
		return v
	}
	parts := strings.Split(strings.Trim(u.Path, "/"), "/")
	if after != "" {
		for i, p := range parts {
			if p == after && i+1 < len(parts) {
				return parts[i+1]
			}
		}
	}
	if len(parts) > 0 {
		return parts[0]
	}
	return ""
}

func readGreenhouse(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	token := lastPathPart(link, "boards")
	var res struct {
		Jobs []struct {
			ID             int64  `json:"id"`
			Title          string `json:"title"`
			AbsoluteURL    string `json:"absolute_url"`
			UpdatedAt      string `json:"updated_at"`
			FirstPublished string `json:"first_published"`
			Content        string `json:"content"`
			Location       struct {
				Name string `json:"name"`
			} `json:"location"`
		} `json:"jobs"`
	}
	if err := getJSON(ctx, "https://boards-api.greenhouse.io/v1/boards/"+token+"/jobs?content=true", &res, nil); err != nil {
		return nil, err
	}
	var out []Raw
	for _, j := range res.Jobs {
		if !sc.wantTitle(j.Title) {
			continue
		}
		posted := ParseAnyTime(firstNonEmpty(j.FirstPublished, j.UpdatedAt))
		desc := StripHTML(j.Content)
		out = append(out, Raw{ID: "gh:" + strconv.FormatInt(j.ID, 10), Title: j.Title, Location: j.Location.Name,
			Remote: reStrongRemote.MatchString(desc), Desc: desc, Posted: posted, URL: j.AbsoluteURL})
	}
	return out, nil
}

// ---------------- Lever ----------------

func readLever(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	co := lastPathPart(link, "")
	var res []struct {
		ID         string `json:"id"`
		Text       string `json:"text"`
		HostedURL  string `json:"hostedUrl"`
		CreatedAt  int64  `json:"createdAt"`
		Workplace  string `json:"workplaceType"`
		Categories struct {
			Location     string   `json:"location"`
			AllLocations []string `json:"allLocations"`
		} `json:"categories"`
		DescriptionPlain string `json:"descriptionPlain"`
		AdditionalPlain  string `json:"additionalPlain"`
		Lists            []struct {
			Text    string `json:"text"`
			Content string `json:"content"`
		} `json:"lists"`
		SalaryRange *struct {
			Min      float64 `json:"min"`
			Max      float64 `json:"max"`
			Interval string  `json:"interval"`
		} `json:"salaryRange"`
	}
	if err := getJSON(ctx, "https://api.lever.co/v0/postings/"+co+"?mode=json", &res, nil); err != nil {
		return nil, err
	}
	var out []Raw
	for _, j := range res {
		if !sc.wantTitle(j.Text) {
			continue
		}
		desc := j.DescriptionPlain + " " + j.AdditionalPlain
		for _, l := range j.Lists {
			desc += " " + l.Text + " " + StripHTML(l.Content)
		}
		pay := ""
		if j.SalaryRange != nil {
			pay = FormatRange(j.SalaryRange.Min, j.SalaryRange.Max, j.SalaryRange.Interval)
		}
		loc := j.Categories.Location
		if len(j.Categories.AllLocations) > 1 {
			loc = strings.Join(j.Categories.AllLocations, "; ")
		}
		out = append(out, Raw{ID: "lv:" + j.ID, Title: j.Text, Location: loc, Workplace: j.Workplace, Desc: desc,
			Posted: time.UnixMilli(j.CreatedAt), URL: j.HostedURL, Pay: pay, Remote: j.Workplace == "remote"})
	}
	return out, nil
}

// ---------------- Ashby ----------------

func readAshby(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	org := lastPathPart(link, "")
	org, _ = url.PathUnescape(org)
	var res struct {
		Jobs []struct {
			ID                 string `json:"id"`
			Title              string `json:"title"`
			Location           string `json:"location"`
			SecondaryLocations []struct {
				Location string `json:"location"`
			} `json:"secondaryLocations"`
			IsRemote         bool   `json:"isRemote"`
			WorkplaceType    string `json:"workplaceType"`
			PublishedAt      string `json:"publishedAt"`
			JobURL           string `json:"jobUrl"`
			DescriptionPlain string `json:"descriptionPlain"`
			Compensation     *struct {
				Summary    string `json:"compensationTierSummary"`
				Components []struct {
					Type     string   `json:"compensationType"`
					Interval string   `json:"interval"`
					Currency string   `json:"currencyCode"`
					Min      *float64 `json:"minValue"`
					Max      *float64 `json:"maxValue"`
				} `json:"summaryComponents"`
			} `json:"compensation"`
		} `json:"jobs"`
	}
	if err := getJSON(ctx, "https://api.ashbyhq.com/posting-api/job-board/"+url.PathEscape(org)+"?includeCompensation=true", &res, nil); err != nil {
		return nil, err
	}
	var out []Raw
	for _, j := range res.Jobs {
		if !sc.wantTitle(j.Title) {
			continue
		}
		loc := j.Location
		for _, s := range j.SecondaryLocations {
			loc += "; " + s.Location
		}
		pay := ""
		if j.Compensation != nil {
			for _, c := range j.Compensation.Components {
				if c.Type == "Salary" && c.Min != nil && (c.Currency == "" || c.Currency == "USD") {
					hi := 0.0
					if c.Max != nil {
						hi = *c.Max
					}
					iv := "year"
					if strings.Contains(c.Interval, "HOUR") {
						iv = "hour"
					}
					pay = FormatRange(*c.Min, hi, iv)
				}
			}
			if pay == "" {
				pay = ParsePay(j.Compensation.Summary)
			}
		}
		out = append(out, Raw{ID: "ab:" + j.ID, Title: j.Title, Location: loc, Workplace: j.WorkplaceType, Remote: j.IsRemote,
			Desc: j.DescriptionPlain, Posted: ParseAnyTime(j.PublishedAt), URL: j.JobURL, Pay: pay})
	}
	return out, nil
}

// ---------------- SmartRecruiters ----------------

func readSmartRecruiters(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	co := lastPathPart(link, "")
	type item struct {
		ID           string `json:"id"`
		Name         string `json:"name"`
		ReleasedDate string `json:"releasedDate"`
		Ref          string `json:"ref"`
		Location     struct {
			Remote       bool   `json:"remote"`
			FullLocation string `json:"fullLocation"`
			City         string `json:"city"`
			Region       string `json:"region"`
			Country      string `json:"country"`
		} `json:"location"`
	}
	seen := map[string]item{}
	for _, q := range sc.terms(16) {
		var res struct {
			Content []item `json:"content"`
		}
		if err := getJSON(ctx, "https://api.smartrecruiters.com/v1/companies/"+co+"/postings?limit=100&q="+url.QueryEscape(q), &res, nil); err != nil {
			if len(seen) == 0 {
				return nil, err
			}
			continue
		}
		for _, c := range res.Content {
			seen[c.ID] = c
		}
	}
	var out []Raw
	for _, j := range seen {
		if !sc.wantTitle(j.Name) {
			continue
		}
		posted := ParseAnyTime(j.ReleasedDate)
		if !sc.recent(posted) {
			continue
		}
		progress(j.Name)
		var d struct {
			JobAd struct {
				Sections map[string]struct {
					Text string `json:"text"`
				} `json:"sections"`
			} `json:"jobAd"`
			PostingURL string `json:"postingUrl"`
		}
		desc := ""
		if getJSONCached(ctx, j.Ref, &d, nil) == nil {
			for _, s := range d.JobAd.Sections {
				desc += " " + StripHTML(s.Text)
			}
		}
		loc := firstNonEmpty(j.Location.FullLocation, strings.Join([]string{j.Location.City, j.Location.Region, strings.ToUpper(j.Location.Country)}, ", "))
		link := firstNonEmpty(d.PostingURL, "https://jobs.smartrecruiters.com/"+co+"/"+j.ID)
		out = append(out, Raw{ID: "sr:" + j.ID, Title: j.Name, Location: loc, Remote: j.Location.Remote, Desc: desc, Posted: posted, URL: link})
	}
	return out, nil
}

// ---------------- Oracle Recruiting Cloud ----------------

func readOracle(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	u, err := url.Parse(link)
	if err != nil {
		return nil, err
	}
	site := lastPathPart(link, "sites")
	host := u.Scheme + "://" + u.Host
	type req struct {
		ID                 string `json:"Id"`
		Title              string `json:"Title"`
		PostedDate         string `json:"PostedDate"`
		PrimaryLocation    string `json:"PrimaryLocation"`
		WorkplaceType      string `json:"WorkplaceType"`
		SecondaryLocations []struct {
			Name string `json:"Name"`
		} `json:"secondaryLocations"`
	}
	seen := map[string]req{}
	var firstErr error
	words := sc.terms(30)
	for _, q := range words {
		var res struct {
			Items []struct {
				RequisitionList []req `json:"requisitionList"`
			} `json:"items"`
		}
		api := host + "/hcmRestApi/resources/latest/recruitingCEJobRequisitions?onlyData=true&expand=requisitionList.secondaryLocations" +
			"&finder=findReqs;siteNumber=" + site + ",limit=50,keyword=%22" + url.PathEscape(q) + "%22,sortBy=POSTING_DATES_DESC"
		if err := getJSON(ctx, api, &res, nil); err != nil {
			if firstErr == nil {
				firstErr = err
			}
			if len(seen) == 0 && q == words[0] {
				return nil, err
			}
			continue
		}
		for _, it := range res.Items {
			for _, r := range it.RequisitionList {
				seen[r.ID] = r
			}
		}
	}
	var out []Raw
	for _, r := range seen {
		if !sc.wantTitle(r.Title) {
			continue
		}
		posted := ParseAnyTime(r.PostedDate)
		if !sc.recent(posted) {
			continue
		}
		progress(r.Title)
		loc := r.PrimaryLocation
		for _, s := range r.SecondaryLocations {
			loc += "; " + s.Name
		}
		var d struct {
			Items []struct {
				Ext  string `json:"ExternalDescriptionStr"`
				Qual string `json:"ExternalQualificationsStr"`
				Resp string `json:"ExternalResponsibilitiesStr"`
				Work string `json:"WorkplaceType"`
			} `json:"items"`
		}
		desc, wp := "", r.WorkplaceType
		if getJSONCached(ctx, host+"/hcmRestApi/resources/latest/recruitingCEJobRequisitionDetails?expand=all&onlyData=true&finder=ById;Id=%22"+r.ID+"%22,siteNumber="+site, &d, nil) == nil && len(d.Items) > 0 {
			desc = StripHTML(d.Items[0].Ext + " " + d.Items[0].Resp + " " + d.Items[0].Qual)
			wp = firstNonEmpty(d.Items[0].Work, wp)
		}
		out = append(out, Raw{ID: "or:" + u.Host + ":" + r.ID, Title: r.Title, Location: loc, Workplace: wp, Remote: reStrongRemote.MatchString(desc),
			Desc: desc, Posted: posted, URL: host + "/hcmUI/CandidateExperience/en/sites/" + site + "/job/" + r.ID})
	}
	return out, nil
}

// ---------------- Eightfold ----------------

func readEightfold(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	u, err := url.Parse(link)
	if err != nil {
		return nil, err
	}
	domain := u.Query().Get("domain")
	host := u.Scheme + "://" + u.Host
	type pos struct {
		ID           int64    `json:"id"`
		Name         string   `json:"name"`
		Location     string   `json:"location"`
		Locations    []string `json:"locations"`
		TCreate      int64    `json:"t_create"`
		CanonicalURL string   `json:"canonicalPositionUrl"`
		WorkOption   string   `json:"work_location_option"`
	}
	seen := map[int64]pos{}
	for _, q := range sc.terms(16) {
		var res struct {
			Positions []pos `json:"positions"`
		}
		if err := getJSON(ctx, host+"/api/apply/v2/jobs?domain="+url.QueryEscape(domain)+"&start=0&num=50&sort_by=timestamp&query="+url.QueryEscape(q), &res, nil); err != nil {
			if len(seen) == 0 && q == "remote" {
				return nil, err
			}
			continue
		}
		for _, p := range res.Positions {
			seen[p.ID] = p
		}
	}
	var out []Raw
	for _, p := range seen {
		if !sc.wantTitle(p.Name) {
			continue
		}
		posted := time.Unix(p.TCreate, 0)
		if p.TCreate == 0 {
			posted = time.Time{}
		}
		if !sc.recent(posted) {
			continue
		}
		progress(p.Name)
		var d struct {
			JobDescription string `json:"job_description"`
		}
		getJSONCached(ctx, host+"/api/apply/v2/jobs/"+strconv.FormatInt(p.ID, 10)+"?domain="+url.QueryEscape(domain), &d, nil)
		desc := StripHTML(d.JobDescription)
		loc := p.Location
		if len(p.Locations) > 1 {
			loc = strings.Join(p.Locations, "; ")
		}
		link := firstNonEmpty(p.CanonicalURL, host+"/careers/job/"+strconv.FormatInt(p.ID, 10)+"?domain="+domain)
		out = append(out, Raw{ID: "ef:" + domain + ":" + strconv.FormatInt(p.ID, 10), Title: p.Name, Location: loc, Workplace: p.WorkOption,
			Remote: strings.Contains(strings.ToLower(p.WorkOption), "remote") || reStrongRemote.MatchString(desc), Desc: desc, Posted: posted, URL: link})
	}
	return out, nil
}

// ---------------- UKG (UltiPro) ----------------

func readUKG(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	base := regexp.MustCompile(`https?://[^/]+/[A-Z0-9]+/JobBoard/[a-f0-9\-]{36}`).FindString(link)
	if base == "" {
		return nil, fmt.Errorf("couldn't read UKG link")
	}
	type opp struct {
		ID          string `json:"Id"`
		Title       string `json:"Title"`
		PostedDate  string `json:"PostedDate"`
		BriefDesc   string `json:"BriefDescription"`
		LocationTyp any    `json:"JobLocationType"`
		Locations   []struct {
			LocalizedDescription string `json:"LocalizedDescription"`
			Address              struct {
				City  string `json:"City"`
				State *struct {
					Code string `json:"Code"`
				} `json:"State"`
			} `json:"Address"`
		} `json:"Locations"`
	}
	var res struct {
		Opportunities []opp `json:"opportunities"`
	}
	body := map[string]any{
		"opportunitySearch": map[string]any{"Top": 100, "Skip": 0, "QueryString": "",
			"OrderBy": []map[string]any{{"Value": "postedDateDesc", "PropertyName": "PostedDate", "Ascending": false}},
			"Filters": []map[string]any{}},
		"matchCriteria": map[string]any{"PreferredJobs": []any{}, "Educations": []any{}, "LicenseAndCertifications": []any{}, "Skills": []any{}, "hasNoLicenses": false, "SkippedSkills": []any{}},
	}
	if err := postJSON(ctx, base+"/JobBoardView/LoadSearchResults", body, &res, nil); err != nil {
		return nil, err
	}
	var out []Raw
	for _, o := range res.Opportunities {
		if !sc.wantTitle(o.Title) {
			continue
		}
		posted := ParseAnyTime(o.PostedDate)
		if !sc.recent(posted) {
			continue
		}
		progress(o.Title)
		var locs []string
		for _, l := range o.Locations {
			s := l.LocalizedDescription
			if s == "" {
				s = l.Address.City
				if l.Address.State != nil {
					s += ", " + l.Address.State.Code
				}
			}
			locs = append(locs, s)
		}
		detail := base + "/OpportunityDetail?opportunityId=" + o.ID
		page, _ := getTextCached(ctx, detail)
		desc := StripHTML(strings.ReplaceAll(page, `<`, "<"))
		lt := strings.ToLower(fmt.Sprint(o.LocationTyp))
		out = append(out, Raw{ID: "ukg:" + o.ID, Title: o.Title, Location: strings.Join(locs, "; "), Workplace: lt,
			Remote: strings.Contains(lt, "remote") || reStrongRemote.MatchString(o.BriefDesc+" "+desc), Desc: o.BriefDesc + " " + desc, Posted: posted, URL: detail})
	}
	return out, nil
}

// ---------------- Paylocity ----------------

func readPaylocity(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	guid := regexp.MustCompile(`[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}`).FindString(link)
	var res struct {
		Jobs []struct {
			JobID         any    `json:"jobId"`
			Title         string `json:"title"`
			Description   string `json:"description"`
			PublishedDate string `json:"publishedDate"`
			IsRemote      bool   `json:"isRemote"`
			DisplayURL    string `json:"displayUrl"`
			JobLocation   struct {
				Display string `json:"locationDisplayName"`
				City    string `json:"city"`
				State   string `json:"state"`
			} `json:"jobLocation"`
		} `json:"jobs"`
	}
	if err := getJSON(ctx, "https://recruiting.paylocity.com/recruiting/v2/api/feed/jobs/"+guid, &res, nil); err != nil {
		return nil, err
	}
	var out []Raw
	for _, j := range res.Jobs {
		if !sc.wantTitle(j.Title) {
			continue
		}
		desc := StripHTML(j.Description)
		loc := firstNonEmpty(j.JobLocation.Display, j.JobLocation.City+", "+j.JobLocation.State)
		out = append(out, Raw{ID: "pl:" + fmt.Sprint(j.JobID), Title: j.Title, Location: loc, Remote: j.IsRemote, Desc: desc,
			Posted: ParseAnyTime(j.PublishedDate), URL: j.DisplayURL})
	}
	return out, nil
}

// ---------------- Rippling ----------------

func readRippling(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	slugName := lastPathPart(link, "")
	api := "https://api.rippling.com/platform/api/ats/v1/board/" + slugName + "/jobs"
	var list []struct {
		UUID         string `json:"uuid"`
		Name         string `json:"name"`
		URL          string `json:"url"`
		WorkLocation struct {
			Label string `json:"label"`
		} `json:"workLocation"`
	}
	if err := getJSON(ctx, api, &list, nil); err != nil {
		return nil, err
	}
	var out []Raw
	for _, j := range list {
		if !sc.wantTitle(j.Name) {
			continue
		}
		progress(j.Name)
		var d struct {
			Description struct {
				Company string `json:"company"`
				Role    string `json:"role"`
			} `json:"description"`
			PayRangeDetails []struct {
				RangeStart float64 `json:"rangeStart"`
				RangeEnd   float64 `json:"rangeEnd"`
				Frequency  string  `json:"frequency"`
			} `json:"payRangeDetails"`
			CreatedOn string `json:"createdOn"`
		}
		getJSONCached(ctx, api+"/"+j.UUID, &d, nil)
		pay := ""
		if len(d.PayRangeDetails) > 0 {
			p := d.PayRangeDetails[0]
			pay = FormatRange(p.RangeStart, p.RangeEnd, p.Frequency)
		}
		desc := StripHTML(d.Description.Role)
		out = append(out, Raw{ID: "rp:" + j.UUID, Title: j.Name, Location: j.WorkLocation.Label, Remote: reStrongRemote.MatchString(desc),
			Desc: desc, Posted: ParseAnyTime(d.CreatedOn), URL: firstNonEmpty(j.URL, "https://ats.rippling.com/"+slugName+"/jobs/"+j.UUID), Pay: pay})
	}
	return out, nil
}

// ---------------- iCIMS ----------------

var (
	reICIMSLink   = regexp.MustCompile(`(?s)href="(https://[a-z0-9\-]+\.icims\.com/jobs/(\d+)/[^"/?]+/job)[^"]*"[^>]*>(.*?)</a>`)
	reICIMSLoc    = regexp.MustCompile(`(?i)Job Locations?\s*:?\s*(.{2,160}?)\s*(?:ID|Posted|Category|Job ID|Overview|Type)`)
	reICIMSPosted = regexp.MustCompile(`(?i)Posted Date\s*:?\s*(?:(\d+)\+?\s*(hour|day|week|month)s?\s*ago|(\d{1,2}/\d{1,2}/\d{4}))`)
)

func readICIMS(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	u, err := url.Parse(link)
	if err != nil {
		return nil, err
	}
	base := "https://" + u.Host
	type hit struct{ url, title string }
	seen := map[string]hit{}
	for _, q := range sc.terms(16) {
		page, err := getText(ctx, base+"/jobs/search?ss=1&in_iframe=1&searchKeyword="+url.QueryEscape(q))
		if err != nil {
			if len(seen) == 0 && q == "remote" {
				return nil, err
			}
			continue
		}
		for _, m := range reICIMSLink.FindAllStringSubmatch(page, -1) {
			title := StripHTML(m[3])
			title = strings.TrimSpace(strings.TrimPrefix(title, "Title"))
			if title != "" {
				seen[m[2]] = hit{m[1], title}
			}
		}
	}
	var out []Raw
	for id, h := range seen {
		if !sc.wantTitle(h.title) {
			continue
		}
		progress(h.title)
		page, err := getTextCached(ctx, h.url+"?in_iframe=1")
		if err != nil {
			continue
		}
		text := StripHTML(page)
		loc := ""
		if m := reICIMSLoc.FindStringSubmatch(text); m != nil {
			loc = m[1]
		}
		posted := time.Time{}
		if m := reICIMSPosted.FindStringSubmatch(text); m != nil {
			if m[3] != "" {
				posted, _ = time.Parse("1/2/2006", m[3])
			} else {
				n, _ := strconv.Atoi(m[1])
				switch strings.ToLower(m[2]) {
				case "hour":
					posted = sc.now
				case "day":
					posted = sc.now.AddDate(0, 0, -n)
				case "week":
					posted = sc.now.AddDate(0, 0, -7*n)
				default:
					posted = sc.now.AddDate(0, -n, 0)
				}
			}
		}
		if !sc.recent(posted) {
			continue
		}
		out = append(out, Raw{ID: "ic:" + u.Host + ":" + id, Title: h.title, Location: loc, Remote: reStrongRemote.MatchString(text),
			Desc: text, Posted: posted, URL: h.url})
	}
	return out, nil
}

// ---------------- Phenom career sites ----------------

func phenomBase(link string) string {
	u, err := url.Parse(link)
	if err != nil {
		return link
	}
	p := u.Path
	if i := strings.Index(p, "/search-results"); i >= 0 {
		p = p[:i]
	} else if i := strings.Index(p, "/job/"); i >= 0 {
		p = p[:i]
	} else {
		p = strings.TrimRight(p, "/")
		if m := regexp.MustCompile(`^(/[a-z]{2,6}/[a-z]{2})`).FindString(p); m != "" {
			p = m
		} else {
			p = "/us/en"
		}
	}
	return u.Scheme + "://" + u.Host + p
}

func phenomDDO(page string) map[string]any {
	i := strings.Index(page, "phApp.ddo")
	if i < 0 {
		return nil
	}
	rest := page[i:]
	j := strings.Index(rest, "{")
	if j < 0 {
		return nil
	}
	var m map[string]any
	dec := json.NewDecoder(strings.NewReader(rest[j:]))
	if dec.Decode(&m) != nil {
		return nil
	}
	return m
}

func dig(m any, keys ...string) any {
	for _, k := range keys {
		mm, ok := m.(map[string]any)
		if !ok {
			return nil
		}
		m = mm[k]
	}
	return m
}

func str(v any) string {
	switch t := v.(type) {
	case string:
		return t
	case float64:
		return strconv.FormatFloat(t, 'f', -1, 64)
	case bool:
		return strconv.FormatBool(t)
	case []any:
		var s []string
		for _, x := range t {
			s = append(s, str(x))
		}
		return strings.Join(s, "; ")
	}
	return ""
}

func readPhenom(ctx context.Context, sc *scanCtx, base string, progress func(string)) ([]Raw, error) {
	type pj struct{ m map[string]any }
	seen := map[string]map[string]any{}
	var firstErr error
	for _, q := range sc.terms(16) {
		page, err := getText(ctx, base+"/search-results?keywords="+url.QueryEscape(q)+"&sortBy=Most%20recent")
		if err != nil {
			if firstErr == nil {
				firstErr = err
			}
			if len(seen) == 0 && q == "remote" {
				return nil, err
			}
			continue
		}
		ddo := phenomDDO(page)
		jobs, _ := dig(ddo, "eagerLoadRefineSearch", "data", "jobs").([]any)
		for _, j := range jobs {
			if jm, ok := j.(map[string]any); ok {
				id := firstNonEmpty(str(jm["jobSeqNo"]), str(jm["jobId"]), str(jm["reqId"]))
				if id != "" {
					seen[id] = jm
				}
			}
		}
	}
	if len(seen) == 0 && firstErr != nil {
		return nil, firstErr
	}
	var out []Raw
	for id, j := range seen {
		title := str(j["title"])
		if !sc.wantTitle(title) {
			continue
		}
		posted := ParseAnyTime(firstNonEmpty(str(j["postedDate"]), str(j["dateCreated"])))
		if !sc.recent(posted) {
			continue
		}
		progress(title)
		loc := firstNonEmpty(str(j["multi_location"]), str(j["location"]), str(j["cityStateCountry"]))
		wp := firstNonEmpty(str(j["remote"]), str(j["workplaceType"]), str(j["locationType"]))
		link := base + "/job/" + id
		desc := str(j["descriptionTeaser"])
		if page, err := getTextCached(ctx, link); err == nil {
			if ddo := phenomDDO(page); ddo != nil {
				if jd := dig(ddo, "jobDetail", "data", "job"); jd != nil {
					desc = StripHTML(str(dig(jd, "description")) + " " + str(dig(jd, "structureData", "description")))
					if a := str(dig(jd, "applyUrl")); a != "" && strings.HasPrefix(a, "https://") {
						// keep the career site page; it has the apply button
					}
				}
			} else {
				desc = StripHTML(page)
			}
		}
		out = append(out, Raw{ID: "ph:" + base + ":" + id, Title: title, Location: loc, Workplace: wp,
			Remote: strings.Contains(strings.ToLower(wp), "remote") || reStrongRemote.MatchString(desc), Desc: desc, Posted: posted, URL: link})
	}
	return out, nil
}

// ---------------- Radancy (TalentBrew) career sites ----------------

var reRadancyItem = regexp.MustCompile(`(?s)<a[^>]+href="(/job/[^"]+)"[^>]*>(.*?)</a>`)

func readRadancy(ctx context.Context, sc *scanCtx, base string, progress func(string)) ([]Raw, error) {
	seen := map[string]string{}
	var firstErr error
	for _, q := range sc.terms(16) {
		var res struct {
			Results string `json:"results"`
		}
		api := base + "/search-jobs/results?ActiveFacetID=0&CurrentPage=1&RecordsPerPage=50&Distance=50&RadiusUnitType=0&Keywords=" +
			url.QueryEscape(q) + "&Location=&ShowRadius=False&IsPagination=False&FacetType=0&SearchResultsModuleName=Search+Results&SearchFiltersModuleName=Search+Filters&SortCriteria=0&SortDirection=0&SearchType=5"
		if err := getJSON(ctx, api, &res, map[string]string{"X-Requested-With": "XMLHttpRequest"}); err != nil {
			if firstErr == nil {
				firstErr = err
			}
			if len(seen) == 0 && q == "remote" {
				return nil, err
			}
			continue
		}
		for _, m := range reRadancyItem.FindAllStringSubmatch(res.Results, -1) {
			seen[m[1]] = m[2]
		}
	}
	if len(seen) == 0 && firstErr != nil {
		return nil, firstErr
	}
	var out []Raw
	for path, inner := range seen {
		title := StripHTML(firstNonEmpty(regexp.MustCompile(`(?s)<h2[^>]*>(.*?)</h2>`).FindStringSubmatch(inner + "<h2></h2>")[1], inner))
		listLoc := ""
		if m := regexp.MustCompile(`(?s)class="job-location"[^>]*>(.*?)<`).FindStringSubmatch(inner); m != nil {
			listLoc = StripHTML(m[1])
		}
		if !sc.wantTitle(title) {
			continue
		}
		progress(title)
		page, err := getTextCached(ctx, base+path)
		if err != nil {
			continue
		}
		text := StripHTML(page)
		posted := time.Time{}
		if m := regexp.MustCompile(`"datePosted"\s*:\s*"([^"]+)"`).FindStringSubmatch(page); m != nil {
			posted = ParseAnyTime(m[1])
		}
		if !sc.recent(posted) {
			continue
		}
		loc := listLoc
		if m := regexp.MustCompile(`"jobLocationType"\s*:\s*"TELECOMMUTE"`).FindString(page); m != "" {
			loc = strings.TrimSpace(loc + " Remote")
		}
		out = append(out, Raw{ID: "rd:" + base + path, Title: title, Location: loc, Remote: reStrongRemote.MatchString(text) || strings.Contains(loc, "Remote"),
			Desc: text, Posted: posted, URL: base + path})
	}
	return out, nil
}

// parallel runs fn(0..n-1) with at most k running at once.
func parallel(k, n int, fn func(i int)) {
	sem := make(chan struct{}, k)
	var wg sync.WaitGroup
	for i := 0; i < n; i++ {
		wg.Add(1)
		sem <- struct{}{}
		go func(i int) {
			defer wg.Done()
			defer func() { <-sem }()
			fn(i)
		}(i)
	}
	wg.Wait()
}
