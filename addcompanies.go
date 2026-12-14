package main

import (
	"context"
	"encoding/csv"
	"html"
	"net/url"
	"regexp"
	"strings"
	"time"
	"unicode"
)

// Candidate is one link offered for adding to the company list.
type Candidate struct {
	Name     string `json:"name"`
	URL      string `json:"url"`
	Group    string `json:"group"`
	JobsLink bool   `json:"jobsLink"` // looks like a careers / jobs page
	Already  bool   `json:"already"`  // already on the list
}

var reJobsy = regexp.MustCompile(`(?i)(career|jobs?\b|jobs\.|/jobs|hiring|recruit|talent|opportunit|employment|join-?us|work-?with-?us|myworkdayjobs|myworkdaysite|greenhouse\.io|lever\.co|ashbyhq|icims|smartrecruiters|oraclecloud\.com/hcmUI|eightfold|ultipro|ukg\.net|paylocity|rippling|workable|jobvite|bamboohr|breezy\.hr|recruitee|taleo|avature|applytojob|dayforce|selectminds|governmentjobs|usajobs|brassring|successfactors|adp\.com)`)

func titleCase(s string) string {
	s = strings.NewReplacer("-", " ", "_", " ", ".", " ").Replace(s)
	words := strings.Fields(s)
	for i, w := range words {
		r := []rune(w)
		r[0] = unicode.ToUpper(r[0])
		words[i] = string(r)
	}
	return strings.Join(words, " ")
}

// NameFromURL guesses a company name from a careers or job link.
func NameFromURL(link string) string {
	u, err := url.Parse(strings.TrimSpace(link))
	if err != nil || u.Host == "" {
		return ""
	}
	host := strings.TrimPrefix(strings.ToLower(u.Host), "www.")
	parts := strings.Split(strings.Trim(u.Path, "/"), "/")
	first := ""
	if len(parts) > 0 {
		first = parts[0]
	}
	switch {
	case strings.Contains(host, "myworkdayjobs.com"):
		return titleCase(strings.Split(host, ".")[0])
	case strings.Contains(host, "myworkdaysite.com"):
		for i, p := range parts {
			if p == "recruiting" && i+1 < len(parts) {
				return titleCase(parts[i+1])
			}
		}
	case strings.Contains(host, "greenhouse.io"), host == "jobs.lever.co", host == "jobs.ashbyhq.com", host == "apply.workable.com",
		host == "jobs.jobvite.com", strings.Contains(host, "smartrecruiters.com"), host == "ats.rippling.com":
		if v := u.Query().Get("for"); v != "" {
			return titleCase(v)
		}
		if first == "v1" && len(parts) > 2 {
			return titleCase(parts[2])
		}
		n, _ := url.PathUnescape(first)
		return titleCase(strings.TrimSuffix(strings.TrimSuffix(n, ".ai"), ".com"))
	case strings.Contains(host, "icims.com"):
		sub := strings.Split(host, ".")[0]
		sub = strings.TrimPrefix(strings.TrimPrefix(strings.TrimPrefix(sub, "careers-"), "external-"), "jobs-")
		sub = strings.TrimSuffix(sub, "-careers")
		return titleCase(sub)
	case strings.Contains(host, "eightfold.ai"), u.Query().Get("domain") != "":
		if d := u.Query().Get("domain"); d != "" {
			return titleCase(strings.Split(d, ".")[0])
		}
	case strings.Contains(host, "bamboohr.com"), strings.Contains(host, "breezy.hr"), strings.Contains(host, "recruitee.com"):
		return titleCase(strings.Split(host, ".")[0])
	}
	// Generic: use the main part of the domain, skipping words like careers/jobs.
	labels := strings.Split(host, ".")
	skip := map[string]bool{"careers": true, "jobs": true, "job": true, "career": true, "apply": true, "work": true, "hire": true, "recruiting": true, "www": true, "us": true, "global": true, "external": true}
	for i := 0; i < len(labels)-1; i++ {
		l := labels[i]
		if skip[l] || len(l) <= 1 {
			continue
		}
		l = strings.TrimPrefix(strings.TrimPrefix(l, "careers-"), "jobs-")
		l = strings.TrimSuffix(strings.TrimSuffix(l, "careers"), "jobs")
		if l != "" {
			return titleCase(l)
		}
	}
	return titleCase(labels[0])
}

var reURLInLine = regexp.MustCompile(`https?://[^\s"'<>]+`)

// ParseList reads pasted text: one company per line as "Name, link", "Name - link", "Name<TAB>link" or just a link.
func ParseList(text, group string) []Candidate {
	var out []Candidate
	for _, line := range strings.Split(text, "\n") {
		line = strings.TrimSpace(line)
		if line == "" {
			continue
		}
		link := reURLInLine.FindString(line)
		if link == "" {
			continue
		}
		name := strings.TrimSpace(strings.Replace(line, link, "", 1))
		link = strings.TrimRight(link, ".,;)")
		name = strings.Trim(name, " \t,;|:-–—()")
		if name == "" {
			name = NameFromURL(link)
		}
		out = append(out, Candidate{Name: name, URL: link, Group: group, JobsLink: reJobsy.MatchString(link)})
	}
	return out
}

var (
	reBMFolder = regexp.MustCompile(`(?is)<h3[^>]*>(.*?)</h3>`)
	reBMLink   = regexp.MustCompile(`(?is)<a\s[^>]*href="([^"]+)"[^>]*>(.*?)</a>`)
	reBMToken  = regexp.MustCompile(`(?is)<h3[^>]*>.*?</h3>|<a\s[^>]*href="[^"]+"[^>]*>.*?</a>|<dl[^>]*>|</dl>`)
)

// ParseBookmarks reads a bookmarks export: the HTML file from Raindrop, Chrome, Safari, Firefox or Edge,
// or Raindrop's CSV export.
func ParseBookmarks(data string) []Candidate {
	trim := strings.TrimSpace(data)
	low := strings.ToLower(trim[:min(len(trim), 400)])
	if !strings.Contains(low, "<") && (strings.Contains(low, "url") || strings.Contains(low, ",")) {
		return parseBookmarkCSV(data)
	}
	var out []Candidate
	var stack []string
	pending := ""
	for _, tok := range reBMToken.FindAllString(data, -1) {
		lt := strings.ToLower(tok)
		switch {
		case strings.HasPrefix(lt, "<h3"):
			pending = html.UnescapeString(strings.TrimSpace(reTags.ReplaceAllString(reBMFolder.FindStringSubmatch(tok)[1], "")))
		case strings.HasPrefix(lt, "<dl"):
			stack = append(stack, pending)
			pending = ""
		case strings.HasPrefix(lt, "</dl"):
			if len(stack) > 0 {
				stack = stack[:len(stack)-1]
			}
		default:
			m := reBMLink.FindStringSubmatch(tok)
			if m == nil {
				continue
			}
			link := html.UnescapeString(m[1])
			if !strings.HasPrefix(link, "http") {
				continue
			}
			name := html.UnescapeString(strings.TrimSpace(reTags.ReplaceAllString(m[2], "")))
			if name == "" {
				name = NameFromURL(link)
			}
			var path []string
			for _, f := range stack {
				if f != "" && !strings.EqualFold(f, "Bookmarks") && !strings.EqualFold(f, "Bookmarks Bar") && !strings.EqualFold(f, "Favorites") {
					path = append(path, f)
				}
			}
			out = append(out, Candidate{Name: cleanName(name), URL: link, Group: strings.Join(path, " / "), JobsLink: reJobsy.MatchString(link + " " + name + " " + strings.Join(path, " "))})
		}
	}
	return out
}

func parseBookmarkCSV(data string) []Candidate {
	r := csv.NewReader(strings.NewReader(data))
	r.FieldsPerRecord = -1
	r.LazyQuotes = true
	rows, err := r.ReadAll()
	if err != nil || len(rows) < 2 {
		return ParseList(data, "")
	}
	col := map[string]int{}
	for i, h := range rows[0] {
		col[strings.ToLower(strings.TrimSpace(h))] = i
	}
	get := func(row []string, name string) string {
		if i, ok := col[name]; ok && i < len(row) {
			return strings.TrimSpace(row[i])
		}
		return ""
	}
	if _, ok := col["url"]; !ok {
		return ParseList(data, "")
	}
	var out []Candidate
	for _, row := range rows[1:] {
		link := get(row, "url")
		if !strings.HasPrefix(link, "http") {
			continue
		}
		name := firstNonEmpty(get(row, "title"), NameFromURL(link))
		folder := get(row, "folder")
		out = append(out, Candidate{Name: cleanName(name), URL: link, Group: folder, JobsLink: reJobsy.MatchString(link + " " + name + " " + folder)})
	}
	return out
}

// cleanName drops noise like "Careers", "| Jobs", "(you@email.com)" from bookmark titles.
func cleanName(n string) string {
	n = regexp.MustCompile(`\([^)]*@[^)]*\)`).ReplaceAllString(n, "")
	n = regexp.MustCompile(`(?i)\s*[|\-–—:]\s*(careers?|jobs?|job search|search jobs|job openings|open positions|current openings|careers? home|dashboard).*$`).ReplaceAllString(n, "")
	n = regexp.MustCompile(`(?i)\s+(corporate )?(careers?|jobs?|career opportunities|application portal|careers? site)$`).ReplaceAllString(n, "")
	return strings.TrimSpace(n)
}

// MarkExisting sets Already on candidates that match a company on the list. Caller holds the store lock.
func (s *Store) MarkExisting(cands []Candidate) []Candidate {
	have := map[string]bool{}
	for _, c := range s.Companies {
		have[normURL(c.URL)] = true
		have["n:"+strings.ToLower(c.Name)] = true
	}
	for i := range cands {
		cands[i].Already = have[normURL(cands[i].URL)] || have["n:"+strings.ToLower(cands[i].Name)]
	}
	return cands
}

// AddCandidates adds companies, skipping ones already on the list. Caller holds the store lock.
func (s *Store) AddCandidates(cands []Candidate, defaultGroup string) (added, skipped int) {
	cands = s.MarkExisting(cands)
	seen := map[string]bool{}
	for _, c := range cands {
		key := normURL(c.URL)
		if c.Already || seen[key] || !strings.HasPrefix(c.URL, "http") {
			skipped++
			continue
		}
		seen[key] = true
		name := strings.TrimSpace(c.Name)
		if name == "" {
			name = NameFromURL(c.URL)
		}
		group := firstNonEmpty(c.Group, defaultGroup, "Added by me")
		id := slug(name)
		for _, x := range s.Companies {
			if x.ID == id {
				id += "-" + time.Now().Format("150405")
				break
			}
		}
		s.Companies = append(s.Companies, &Company{ID: id, Name: name, Group: group, URL: strings.TrimSpace(c.URL), Enabled: true})
		added++
	}
	return
}

type LinkTest struct {
	ATS      string   `json:"ats"`
	ATSURL   string   `json:"atsUrl"`
	Name     string   `json:"name"`
	Matching int      `json:"matching"`
	Good     int      `json:"good"`
	Examples []string `json:"examples"`
	Problem  string   `json:"problem"`
}

// TestLink checks a careers link right away: which system it uses and how many matching jobs it has now.
func TestLink(ctx context.Context, link string, st Settings) LinkTest {
	res := LinkTest{Name: NameFromURL(link)}
	ats, atsURL, why := DetectATS(ctx, link)
	if ats == "" {
		res.Problem = why
		return res
	}
	res.ATS, res.ATSURL = ats, atsURL
	st.Days = 30
	st.Categories = append(append([]string{}, AllCategories...), CatExtra)
	sc := newScanCtx(st, time.Now())
	raws, err := readers[ats](ctx, sc, atsURL, func(string) {})
	if err != nil {
		res.Problem = "found " + ats + ", but it didn't answer: " + err.Error()
		return res
	}
	res.Matching = len(raws)
	for _, r := range raws {
		if j, why := Evaluate(r, res.Name, true, sc, Settings{RequirePay: st.RequirePay}, false); why == "" {
			res.Good++
			if len(res.Examples) < 3 {
				res.Examples = append(res.Examples, j.Title+" ("+j.Pay+")")
			}
		}
	}
	return res
}

// FollowLink returns the company's hiring-system link if a job link points at one this app can read.
func FollowLink(jobURL string) (string, string) {
	for _, p := range detectPatterns {
		if m := p.re.FindString(jobURL); m != "" {
			if p.ats == "Workday" {
				if w, err := parseWorkday(m); err == nil {
					return p.ats, w.public
				}
			}
			return p.ats, m
		}
	}
	return "", ""
}
