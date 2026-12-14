package main

import (
	_ "embed"
	"encoding/json"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"
)

//go:embed seed_companies.json
var seedCompanies []byte

//go:embed seed_more.json
var seedMore []byte

//go:embed seed_v15.json
var seedV15 []byte

//go:embed seed_v18.json
var seedV18 []byte

// Bump when new built-in companies are added so existing installs get them.
const seedVersion = 4

type QuickLink struct {
	Name string `json:"name"`
	URL  string `json:"url"`
}

type Suggestion struct {
	Company string `json:"company"`
	URL     string `json:"url"`
	ATS     string `json:"ats"`
	Jobs    int    `json:"jobs"`
	Example string `json:"example"`
}

var defaultQuickLinks = []QuickLink{
	{"LinkedIn: remote jobs", "https://www.linkedin.com/jobs/search/?geoId=90000052&keywords=remote&f_WT=2&f_TPR=r259200"},
	{"LinkedIn: remote CSR", "https://www.linkedin.com/jobs/search/?keywords=customer%20service%20representative&f_WT=2&f_TPR=r259200"},
	{"LinkedIn: call center remote", "https://www.linkedin.com/jobs/search/?keywords=call%20center&f_WT=2&f_TPR=r259200"},
	{"LinkedIn: claims specialist", "https://www.linkedin.com/jobs/search/?keywords=claims%20specialist&f_WT=2&f_TPR=r259200"},
	{"LinkedIn: PIP claims", "https://www.linkedin.com/jobs/search/?keywords=pip%20claims&f_WT=2"},
	{"LinkedIn: benefits specialist", "https://www.linkedin.com/jobs/search/?keywords=benefits%20specialist&f_WT=2&f_TPR=r259200"},
	{"Indeed: remote customer service", "https://www.indeed.com/jobs?q=customer+service&l=Remote&fromage=3"},
	{"Indeed: remote data entry", "https://www.indeed.com/jobs?q=data+entry&l=Remote&fromage=3"},
	{"ZipRecruiter: remote", "https://www.ziprecruiter.com/jobs-search?search=customer+service&location=Remote+%28USA%29&days=3"},
	{"Reddit r/RemoteJobs", "https://www.reddit.com/r/RemoteJobs/"},
}

type Company struct {
	ID      string `json:"id"`
	Name    string `json:"name"`
	Group   string `json:"group"`
	URL     string `json:"url"`
	Enabled bool   `json:"enabled"`
	// Detected hiring system (filled in automatically).
	ATS    string `json:"ats,omitempty"`
	ATSURL string `json:"atsUrl,omitempty"`
	// Result of the last check.
	LastStatus string    `json:"lastStatus,omitempty"` // ok | nomatch | error | unsupported
	LastNote   string    `json:"lastNote,omitempty"`
	LastFound  int       `json:"lastFound"`
	LastCheck  time.Time `json:"lastCheck,omitempty"`
}

type Job struct {
	ID        string    `json:"id"`
	Title     string    `json:"title"`
	Company   string    `json:"company"`
	Saved     bool      `json:"saved"`
	Source    string    `json:"source"`
	Category  string    `json:"category"`
	Location  string    `json:"location"`
	Scope     string    `json:"scope"`
	Pay       string    `json:"pay"`
	Degree    string    `json:"degree"`
	Note      string    `json:"note,omitempty"`
	Posted    time.Time `json:"posted"`
	URL       string    `json:"url"`
	New       bool      `json:"new"`
	FollowURL string    `json:"followUrl,omitempty"`
	Snippet   string    `json:"snippet,omitempty"`
	Skills    []string  `json:"skills,omitempty"`
	PayHourly float64   `json:"payHourly"`
	FirstSeen time.Time `json:"firstSeen"`
	Stars     float64   `json:"stars"`
	JobType   string    `json:"jobType,omitempty"`   // Full-time, Part-time, Contract…
	ApplyMins int       `json:"applyMins,omitempty"` // rough minutes to apply
	ApplyVia  string    `json:"applyVia,omitempty"`  // hiring system the application goes through
	Summary   string    `json:"summary,omitempty"`   // one or two sentences about the job
	StarWhy   []string  `json:"starWhy,omitempty"`
	scamPts   int
}

type Settings struct {
	Days         int      `json:"days"`
	Categories   []string `json:"categories"`
	UseSaved     bool     `json:"useSaved"`
	UseFeeds     bool     `json:"useFeeds"`
	USAJobsKey   string   `json:"usajobsKey"`
	USAJobsEmail string   `json:"usajobsEmail"`
	RequirePay   bool     `json:"requirePay"`
	UpdateRepo   string   `json:"updateRepo"`
	AutoUpdate   bool     `json:"autoUpdate"`
	// added in 1.2
	ExcludeWords    []string `json:"excludeWords"`
	ExtraKeywords   []string `json:"extraKeywords"`
	MinPayHourly    float64  `json:"minPayHourly"`
	OwnWindow       bool     `json:"ownWindow"`
	Notify          bool     `json:"notify"`
	AutoSearch      string   `json:"autoSearch"` // off | daily | twice | every4
	AutoTime        string   `json:"autoTime"`   // "08:00"
	V12Defaults     bool     `json:"v12"`
	IncludeSenior   bool     `json:"includeSenior"`
	AdzunaID        string   `json:"adzunaId"`
	AdzunaKey       string   `json:"adzunaKey"`
	JoobleKey       string   `json:"joobleKey"`
	V16             bool     `json:"v16"`
	TrustCompanies  []string `json:"trustCompanies"`
	CollapseFilters bool     `json:"collapseFilters"`
	HomeState       string   `json:"homeState"`       // two-letter code of the state you live in (default GA)
	OpenSearchHours int      `json:"openSearchHours"` // while the app is open: search when results are older than this (0 = off)
	V18             bool     `json:"v18"`
	V19             bool     `json:"v19"`
	V15Types        bool     `json:"v15"`
}

type State struct {
	Seen         map[string]time.Time `json:"seen"`
	Applied      map[string]time.Time `json:"applied"`
	Hidden       map[string]time.Time `json:"hidden"`
	Settings     Settings             `json:"settings"`
	LastScan     time.Time            `json:"lastScan"`
	SeedVersion  int                  `json:"seedVersion"`
	Searches     int                  `json:"searches"`
	Removed      []string             `json:"removed,omitempty"` // companies you removed (names and links), never re-added
	StarsVersion int                  `json:"starsVersion"`
	Unlocked     map[string]time.Time `json:"unlocked"`
	QuickLinks   []QuickLink          `json:"quickLinks"`
	Suggestions  []Suggestion         `json:"suggestions"`
	Tracker      map[string]*Tracked  `json:"tracker"`
	ResumeName   string               `json:"resumeName"`
	ResumeSkills []string             `json:"resumeSkills"`
}

// Tracked is a job the user applied to, kept even after it drops out of search results.
type Tracked struct {
	Job     Job       `json:"job"`
	Status  string    `json:"status"` // Applied | Interview | Offer | Rejected | Withdrew
	Notes   string    `json:"notes"`
	Applied time.Time `json:"applied"`
	Updated time.Time `json:"updated"`
}

type Store struct {
	mu        sync.Mutex
	dir       string
	Companies []*Company
	State     State
	Results   []Job
}

func appDir() string {
	home, _ := os.UserHomeDir()
	d := filepath.Join(home, "Library", "Application Support", "WFH Scout")
	if _, err := os.Stat(filepath.Join(home, "Library")); err != nil {
		d = filepath.Join(home, ".wfh-scout")
	}
	// Bring over data saved by the app's earlier name, Remote Job Finder.
	old := filepath.Join(home, "Library", "Application Support", "Remote Job Finder")
	if _, err := os.Stat(d); err != nil {
		if _, err := os.Stat(old); err == nil {
			os.Rename(old, d)
		}
	}
	os.MkdirAll(d, 0o755)
	return d
}

func slug(s string) string {
	s = strings.ToLower(s)
	var b strings.Builder
	for _, r := range s {
		if (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') {
			b.WriteRune(r)
		} else if b.Len() > 0 && !strings.HasSuffix(b.String(), "-") {
			b.WriteByte('-')
		}
	}
	return strings.Trim(b.String(), "-")
}

func LoadStore(dir string) *Store {
	os.MkdirAll(dir, 0o755)
	s := &Store{dir: dir}
	if b, err := os.ReadFile(filepath.Join(dir, "companies.json")); err == nil {
		json.Unmarshal(b, &s.Companies)
	}
	if b, err := os.ReadFile(filepath.Join(dir, "state.json")); err == nil {
		json.Unmarshal(b, &s.State)
	}
	if len(s.Companies) == 0 || s.State.SeedVersion < seedVersion {
		have := map[string]bool{}
		for _, c := range s.Companies {
			have[strings.ToLower(c.Name)] = true
			have[normURL(c.URL)] = true
		}
		for _, k := range s.State.Removed {
			have[k] = true
		}
		var seed, more, v15, v18 []Company
		json.Unmarshal(seedCompanies, &seed)
		json.Unmarshal(seedMore, &more)
		json.Unmarshal(seedV15, &v15)
		json.Unmarshal(seedV18, &v18)
		for _, c := range append(append(append(seed, more...), v15...), v18...) {
			if have[strings.ToLower(c.Name)] || have[normURL(c.URL)] {
				continue
			}
			c := c
			c.ID = slug(c.Name)
			c.Enabled = true
			s.Companies = append(s.Companies, &c)
			have[strings.ToLower(c.Name)] = true
		}
		s.State.SeedVersion = seedVersion
	}
	if !s.State.Settings.V12Defaults {
		st := &s.State.Settings
		st.OwnWindow, st.Notify, st.V12Defaults = true, true, true
		if st.AutoSearch == "" {
			st.AutoSearch, st.AutoTime = "off", "08:00"
		}
	}
	if !s.State.Settings.V15Types {
		// 1.5 added many job types: switch the new ones on once, keep the user's other choices.
		st := &s.State.Settings
		have := map[string]bool{}
		for _, c := range st.Categories {
			have[c] = true
		}
		for _, c := range DefaultCategories() {
			if !have[c] {
				st.Categories = append(st.Categories, c)
			}
		}
		st.V15Types = true
	}
	if !s.State.Settings.V19 {
		// 1.9.3 added Call & contact center: switch it on once.
		st := &s.State.Settings
		has := false
		for _, c := range st.Categories {
			has = has || c == CatCallCenter
		}
		if !has {
			st.Categories = append(st.Categories, CatCallCenter)
		}
		st.V19 = true
	}
	if !s.State.Settings.V18 {
		s.State.Settings.OpenSearchHours, s.State.Settings.V18 = 4, true
	}
	if !s.State.Settings.V16 {
		s.State.Settings.AutoUpdate, s.State.Settings.V16 = true, true
	}
	if s.State.Tracker == nil {
		s.State.Tracker = map[string]*Tracked{}
	}
	if s.State.QuickLinks == nil {
		s.State.QuickLinks = append([]QuickLink(nil), defaultQuickLinks...)
	}
	if s.State.Seen == nil {
		s.State.Seen = map[string]time.Time{}
	}
	if s.State.Applied == nil {
		s.State.Applied = map[string]time.Time{}
	}
	if s.State.Hidden == nil {
		s.State.Hidden = map[string]time.Time{}
	}
	if s.State.Settings.Days == 0 {
		s.State.Settings = Settings{Days: 3, Categories: DefaultCategories(), UseSaved: true, V15Types: true, UseFeeds: true, RequirePay: true, AutoUpdate: true}
	}
	if b, err := os.ReadFile(filepath.Join(dir, "results.json")); err == nil {
		json.Unmarshal(b, &s.Results)
	}
	SetHomeState(s.State.Settings.HomeState)
	// Rate jobs saved before stars existed.
	for i := range s.Results {
		j := &s.Results[i]
		if j.Summary == "" && j.Snippet != "" {
			j.Summary = SummaryOf(j.Snippet)
		}
		if j.JobType == "" {
			j.JobType = JobTypeOf(j.Title, j.Snippet)
		}
		if j.ApplyMins == 0 {
			if _, direct := readers[j.Source]; direct {
				j.ApplyVia, j.ApplyMins = j.Source, ApplyMinutes(j.Source)
			}
		}
		if s.Results[i].Stars == 0 || s.State.StarsVersion < starsVersion {
			_, direct := readers[s.Results[i].Source]
			RateJob(&s.Results[i], direct)
		}
	}
	s.State.StarsVersion = starsVersion
	return s
}

func writeJSON(path string, v any) {
	b, _ := json.MarshalIndent(v, "", " ")
	tmp := path + ".tmp"
	if os.WriteFile(tmp, b, 0o644) == nil {
		os.Rename(tmp, path)
	}
}

// Save must be called with s.mu held.
func (s *Store) Save() {
	writeJSON(filepath.Join(s.dir, "companies.json"), s.Companies)
	// forget "seen" entries older than 60 days
	cut := time.Now().AddDate(0, 0, -60)
	for k, t := range s.State.Seen {
		if t.Before(cut) {
			delete(s.State.Seen, k)
		}
	}
	writeJSON(filepath.Join(s.dir, "state.json"), s.State)
	writeJSON(filepath.Join(s.dir, "results.json"), s.Results)
}

func (s *Store) SortedCompanies() []*Company {
	out := append([]*Company(nil), s.Companies...)
	sort.SliceStable(out, func(i, j int) bool {
		if out[i].Group != out[j].Group {
			return out[i].Group < out[j].Group
		}
		return strings.ToLower(out[i].Name) < strings.ToLower(out[j].Name)
	})
	return out
}

// normURL makes links comparable: host + path, lower case, no trailing slash or query.
func normURL(u string) string {
	u = strings.ToLower(strings.TrimSpace(u))
	u = strings.TrimPrefix(strings.TrimPrefix(u, "https://"), "http://")
	u = strings.TrimPrefix(u, "www.")
	if i := strings.IndexAny(u, "?#"); i >= 0 {
		u = u[:i]
	}
	return strings.TrimRight(u, "/")
}
