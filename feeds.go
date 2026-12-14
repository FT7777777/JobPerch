package main

import (
	"context"
	"encoding/xml"
	"fmt"
	"net/url"
	"strconv"
	"strings"
	"time"
)

// Feed is a free public job feed covering many companies beyond the saved list.
type Feed struct {
	Name string
	Read func(ctx context.Context, sc *scanCtx, st Settings) ([]FeedJob, error)
}

type FeedJob struct {
	Raw
	Company string
}

var feeds = []Feed{
	{"Remotive", readRemotive},
	{"Himalayas", readHimalayas},
	{"RemoteOK", readRemoteOK},
	{"Jobicy", readJobicy},
	{"The Muse", readMuse},
	{"USAJOBS", readUSAJobs},
}

func readRemotive(ctx context.Context, sc *scanCtx, st Settings) ([]FeedJob, error) {
	var out []FeedJob
	var firstErr error
	for _, q := range []string{"category=customer-support", "search=data+entry", "search=claims", "search=medical+billing", "search=administrative", "search=customer+service", "category=all-others"} {
		var res struct {
			Jobs []struct {
				ID       int64  `json:"id"`
				URL      string `json:"url"`
				Title    string `json:"title"`
				Company  string `json:"company_name"`
				Pub      string `json:"publication_date"`
				Location string `json:"candidate_required_location"`
				Salary   string `json:"salary"`
				Desc     string `json:"description"`
			} `json:"jobs"`
		}
		if err := getJSON(ctx, "https://remotive.com/api/remote-jobs?"+q, &res, nil); err != nil {
			firstErr = err
			continue
		}
		for _, j := range res.Jobs {
			if !sc.wantTitle(j.Title) {
				continue
			}
			desc := StripHTML(j.Desc)
			out = append(out, FeedJob{Raw{ID: "rm:" + strconv.FormatInt(j.ID, 10), Title: j.Title, Location: j.Location, Remote: true,
				Desc: desc, Posted: ParseAnyTime(j.Pub), URL: j.URL, Pay: ParsePay(j.Salary)}, j.Company})
		}
	}
	if len(out) == 0 && firstErr != nil {
		return nil, firstErr
	}
	return out, nil
}

func readHimalayas(ctx context.Context, sc *scanCtx, st Settings) ([]FeedJob, error) {
	var out []FeedJob
	var firstErr error
	for _, q := range []string{"customer service", "customer support", "data entry", "administrative assistant", "claims", "medical billing", "insurance", "call center", "benefits"} {
		var res struct {
			Jobs []struct {
				GUID        string   `json:"guid"`
				Title       string   `json:"title"`
				Company     string   `json:"companyName"`
				Locations   []string `json:"locationRestrictions"`
				MinSalary   float64  `json:"minSalary"`
				MaxSalary   float64  `json:"maxSalary"`
				Currency    string   `json:"currency"`
				Period      string   `json:"salaryPeriod"`
				PubDate     any      `json:"pubDate"`
				AppLink     string   `json:"applicationLink"`
				Description string   `json:"description"`
			} `json:"jobs"`
		}
		if err := getJSON(ctx, "https://himalayas.app/jobs/api/search?country=US&q="+url.QueryEscape(q), &res, nil); err != nil {
			firstErr = err
			continue
		}
		for _, j := range res.Jobs {
			if !sc.wantTitle(j.Title) {
				continue
			}
			pay := ""
			if j.Currency == "" || strings.EqualFold(j.Currency, "USD") {
				pay = FormatPeriodRange(j.MinSalary, j.MaxSalary, j.Period)
			}
			loc := "Remote"
			if len(j.Locations) > 0 {
				loc = "Remote - " + strings.Join(j.Locations, ", ")
			}
			out = append(out, FeedJob{Raw{ID: "hm:" + j.GUID, Title: j.Title, Location: loc, Remote: true, Desc: StripHTML(j.Description),
				Posted: ParseAnyTime(fmt.Sprint(j.PubDate)), URL: firstNonEmpty(j.AppLink, j.GUID), Pay: pay}, j.Company})
		}
	}
	if len(out) == 0 && firstErr != nil {
		return nil, firstErr
	}
	return out, nil
}

func readRemoteOK(ctx context.Context, sc *scanCtx, st Settings) ([]FeedJob, error) {
	var res []map[string]any
	if err := getJSON(ctx, "https://remoteok.com/api", &res, nil); err != nil {
		return nil, err
	}
	var out []FeedJob
	for _, j := range res {
		title := str(j["position"])
		if title == "" || !sc.wantTitle(title) {
			continue
		}
		lo, _ := j["salary_min"].(float64)
		hi, _ := j["salary_max"].(float64)
		ep, _ := j["epoch"].(float64)
		out = append(out, FeedJob{Raw{ID: "rok:" + str(j["id"]), Title: title, Location: firstNonEmpty(str(j["location"]), "Remote"), Remote: true,
			Desc: StripHTML(str(j["description"])), Posted: time.Unix(int64(ep), 0), URL: firstNonEmpty(str(j["apply_url"]), str(j["url"])),
			Pay: FormatRange(lo, hi, "year")}, str(j["company"])})
	}
	return out, nil
}

func readJobicy(ctx context.Context, sc *scanCtx, st Settings) ([]FeedJob, error) {
	var out []FeedJob
	var firstErr error
	for _, ind := range []string{"supporting", "admin", "healthcare", "accounting-finance", "insurance"} {
		var res struct {
			Jobs []struct {
				ID       any     `json:"id"`
				URL      string  `json:"url"`
				Title    string  `json:"jobTitle"`
				Company  string  `json:"companyName"`
				Geo      string  `json:"jobGeo"`
				Pub      string  `json:"pubDate"`
				Min      float64 `json:"salaryMin"`
				Max      float64 `json:"salaryMax"`
				OldMin   float64 `json:"annualSalaryMin"`
				OldMax   float64 `json:"annualSalaryMax"`
				Period   string  `json:"salaryPeriod"`
				Currency string  `json:"salaryCurrency"`
				Desc     string  `json:"jobDescription"`
			} `json:"jobs"`
		}
		if err := getJSON(ctx, "https://jobicy.com/api/v2/remote-jobs?count=50&geo=usa&industry="+ind, &res, nil); err != nil {
			firstErr = err
			continue
		}
		for _, j := range res.Jobs {
			if !sc.wantTitle(j.Title) {
				continue
			}
			pay := ""
			if j.Currency == "" || strings.EqualFold(j.Currency, "USD") {
				if j.Min == 0 && j.Max == 0 {
					j.Min, j.Max, j.Period = j.OldMin, j.OldMax, "yearly"
				}
				pay = FormatPeriodRange(j.Min, j.Max, j.Period)
			}
			out = append(out, FeedJob{Raw{ID: "jc:" + fmt.Sprint(j.ID), Title: j.Title, Location: "Remote - " + firstNonEmpty(j.Geo, "USA"), Remote: true,
				Desc: StripHTML(j.Desc), Posted: ParseAnyTime(j.Pub), URL: j.URL, Pay: pay}, j.Company})
		}
	}
	if len(out) == 0 && firstErr != nil {
		return nil, firstErr
	}
	return out, nil
}

func readMuse(ctx context.Context, sc *scanCtx, st Settings) ([]FeedJob, error) {
	var out []FeedJob
	var firstErr error
	for _, cat := range []string{"Customer Service", "Administration and Office", "Healthcare", "Insurance"} {
		for page := 0; page < 3; page++ {
			var res struct {
				Results []struct {
					ID        int64  `json:"id"`
					Name      string `json:"name"`
					Pub       string `json:"publication_date"`
					Contents  string `json:"contents"`
					Locations []struct {
						Name string `json:"name"`
					} `json:"locations"`
					Refs struct {
						Landing string `json:"landing_page"`
					} `json:"refs"`
					Company struct {
						Name string `json:"name"`
					} `json:"company"`
				} `json:"results"`
			}
			u := "https://www.themuse.com/api/public/jobs?page=" + strconv.Itoa(page) + "&location=" + url.QueryEscape("Flexible / Remote") + "&category=" + url.QueryEscape(cat)
			if err := getJSON(ctx, u, &res, nil); err != nil {
				firstErr = err
				break
			}
			for _, j := range res.Results {
				if !sc.wantTitle(j.Name) {
					continue
				}
				var locs []string
				for _, l := range j.Locations {
					locs = append(locs, l.Name)
				}
				out = append(out, FeedJob{Raw{ID: "mu:" + strconv.FormatInt(j.ID, 10), Title: j.Name, Location: strings.Join(locs, "; "),
					Desc: StripHTML(j.Contents), Posted: ParseAnyTime(j.Pub), URL: j.Refs.Landing}, j.Company.Name})
			}
		}
	}
	if len(out) == 0 && firstErr != nil {
		return nil, firstErr
	}
	return out, nil
}

// USAJOBS needs a free API key (developer.usajobs.gov). Skipped if none is set.
func readUSAJobs(ctx context.Context, sc *scanCtx, st Settings) ([]FeedJob, error) {
	if st.USAJobsKey == "" || st.USAJobsEmail == "" {
		return nil, errSkip
	}
	h := map[string]string{"Host": "data.usajobs.gov", "User-Agent": st.USAJobsEmail, "Authorization-Key": st.USAJobsKey}
	var out []FeedJob
	for _, q := range []string{"customer service", "administrative", "claims", "medical records", "data"} {
		var res struct {
			SearchResult struct {
				Items []struct {
					D struct {
						ID      string `json:"PositionID"`
						Title   string `json:"PositionTitle"`
						URI     string `json:"PositionURI"`
						Org     string `json:"OrganizationName"`
						Dept    string `json:"DepartmentName"`
						Loc     string `json:"PositionLocationDisplay"`
						Start   string `json:"PublicationStartDate"`
						Remuner []struct {
							Min      string `json:"MinimumRange"`
							Max      string `json:"MaximumRange"`
							Interval string `json:"RateIntervalCode"`
						} `json:"PositionRemuneration"`
						Summary struct {
							Details struct {
								Summary string `json:"JobSummary"`
							} `json:"Details"`
						} `json:"UserArea"`
					} `json:"MatchedObjectDescriptor"`
				} `json:"SearchResultItems"`
			} `json:"SearchResult"`
		}
		if err := getJSON(ctx, "https://data.usajobs.gov/api/search?RemoteIndicator=True&ResultsPerPage=100&Keyword="+url.QueryEscape(q), &res, h); err != nil {
			return out, err
		}
		for _, it := range res.SearchResult.Items {
			d := it.D
			if !sc.wantTitle(d.Title) {
				continue
			}
			pay := ""
			if len(d.Remuner) > 0 {
				lo, _ := strconv.ParseFloat(d.Remuner[0].Min, 64)
				hi, _ := strconv.ParseFloat(d.Remuner[0].Max, 64)
				iv := "year"
				if d.Remuner[0].Interval == "PH" {
					iv = "hour"
				}
				pay = FormatRange(lo, hi, iv)
			}
			out = append(out, FeedJob{Raw{ID: "usa:" + d.ID, Title: d.Title, Location: "Remote - " + d.Loc, Remote: true, Desc: d.Summary.Details.Summary,
				Posted: ParseAnyTime(d.Start), URL: d.URI, Pay: pay}, firstNonEmpty(d.Org, d.Dept)})
		}
	}
	return out, nil
}

type skipErr struct{}

func (skipErr) Error() string { return "skipped" }

var errSkip = skipErr{}

func init() {
	feeds = append(feeds,
		Feed{"We Work Remotely", readWWR},
		Feed{"Working Nomads", readWorkingNomads},
		Feed{"Arbeitnow", readArbeitnow},
	)
}

// We Work Remotely publishes RSS feeds per category.
func readWWR(ctx context.Context, sc *scanCtx, st Settings) ([]FeedJob, error) {
	type item struct {
		Title   string `xml:"title"`
		Region  string `xml:"region"`
		Link    string `xml:"link"`
		PubDate string `xml:"pubDate"`
		Desc    string `xml:"description"`
		GUID    string `xml:"guid"`
	}
	var out []FeedJob
	var firstErr error
	for _, cat := range []string{"remote-customer-support-jobs", "all-other-remote-jobs", "remote-management-and-finance-jobs"} {
		b, err := doReq(ctx, "GET", "https://weworkremotely.com/categories/"+cat+".rss", nil, map[string]string{"Accept": "application/rss+xml, text/xml"})
		if err != nil {
			firstErr = err
			continue
		}
		var rss struct {
			Items []item `xml:"channel>item"`
		}
		if xml.Unmarshal(b, &rss) != nil {
			continue
		}
		for _, it := range rss.Items {
			company, title := "", it.Title
			if i := strings.Index(it.Title, ":"); i > 0 {
				company, title = strings.TrimSpace(it.Title[:i]), strings.TrimSpace(it.Title[i+1:])
			}
			if !sc.wantTitle(title) {
				continue
			}
			loc := "Remote"
			if it.Region != "" {
				loc = "Remote - " + it.Region
			}
			out = append(out, FeedJob{Raw{ID: "wwr:" + firstNonEmpty(it.GUID, it.Link), Title: title, Location: loc, Remote: true,
				Desc: StripHTML(it.Desc), Posted: ParseAnyTime(it.PubDate), URL: it.Link}, company})
		}
	}
	if len(out) == 0 && firstErr != nil {
		return nil, firstErr
	}
	return out, nil
}

func readWorkingNomads(ctx context.Context, sc *scanCtx, st Settings) ([]FeedJob, error) {
	var res []struct {
		URL      string `json:"url"`
		Title    string `json:"title"`
		Desc     string `json:"description"`
		Company  string `json:"company_name"`
		Category string `json:"category_name"`
		Location string `json:"location"`
		Pub      string `json:"pub_date"`
	}
	if err := getJSON(ctx, "https://www.workingnomads.com/api/exposed_jobs/", &res, nil); err != nil {
		return nil, err
	}
	var out []FeedJob
	for _, j := range res {
		if !sc.wantTitle(j.Title) {
			continue
		}
		loc := firstNonEmpty(j.Location, "Remote")
		if !reRemote.MatchString(loc) {
			loc = "Remote - " + loc
		}
		out = append(out, FeedJob{Raw{ID: "wn:" + j.URL, Title: j.Title, Location: loc, Remote: true, Desc: StripHTML(j.Desc),
			Posted: ParseAnyTime(j.Pub), URL: j.URL}, j.Company})
	}
	return out, nil
}

func readArbeitnow(ctx context.Context, sc *scanCtx, st Settings) ([]FeedJob, error) {
	var out []FeedJob
	for page := 1; page <= 3; page++ {
		var res struct {
			Data []struct {
				Slug      string `json:"slug"`
				Company   string `json:"company_name"`
				Title     string `json:"title"`
				Desc      string `json:"description"`
				Remote    bool   `json:"remote"`
				URL       string `json:"url"`
				Location  string `json:"location"`
				CreatedAt int64  `json:"created_at"`
			} `json:"data"`
		}
		if err := getJSON(ctx, "https://www.arbeitnow.com/api/job-board-api?page="+strconv.Itoa(page), &res, nil); err != nil {
			if page == 1 {
				return nil, err
			}
			break
		}
		for _, j := range res.Data {
			if !j.Remote || !sc.wantTitle(j.Title) {
				continue
			}
			// Arbeitnow is mostly European; only keep ones that name the US.
			if !reUS.MatchString(j.Location + " " + j.Title) {
				continue
			}
			out = append(out, FeedJob{Raw{ID: "an:" + j.Slug, Title: j.Title, Location: "Remote - " + j.Location, Remote: true, Desc: StripHTML(j.Desc),
				Posted: time.Unix(j.CreatedAt, 0), URL: j.URL}, j.Company})
		}
	}
	return out, nil
}

func init() {
	feeds = append(feeds, Feed{"Adzuna", readAdzuna}, Feed{"Jooble", readJooble})
}

// remoteFromListing decides the location label for broad job search engines, which often list a
// city even for remote jobs.
func remoteFromListing(title, desc, loc string) (string, bool, string) {
	remote := reRemote.MatchString(title) || reStrongRemote.MatchString(desc) || reRemote.MatchString(loc)
	if !remote {
		return loc, false, ""
	}
	note := ""
	if l := strings.TrimSpace(loc); l != "" && !reRemote.MatchString(l) && !reUS.MatchString(l) {
		note = "Listed under " + l + " — check that it's open to you"
	}
	return "Remote", true, note
}

// Adzuna: a large job search engine. Needs a free key from developer.adzuna.com (about 1,000 searches a month).
func readAdzuna(ctx context.Context, sc *scanCtx, st Settings) ([]FeedJob, error) {
	if st.AdzunaID == "" || st.AdzunaKey == "" {
		return nil, errSkip
	}
	days := int(time.Since(sc.cutoff).Hours()/24) + 1
	if sc.cutoff.IsZero() || days > 30 {
		days = 30
	}
	var out []FeedJob
	var firstErr error
	for _, q := range sc.terms(9) {
		what := q
		if q != "remote" && q != "work from home" {
			what = "remote " + q
		}
		var res struct {
			Results []struct {
				ID          string  `json:"id"`
				Title       string  `json:"title"`
				Description string  `json:"description"`
				RedirectURL string  `json:"redirect_url"`
				Created     string  `json:"created"`
				SalaryMin   float64 `json:"salary_min"`
				SalaryMax   float64 `json:"salary_max"`
				Predicted   any     `json:"salary_is_predicted"`
				Company     struct {
					Name string `json:"display_name"`
				} `json:"company"`
				Location struct {
					Name string `json:"display_name"`
				} `json:"location"`
			} `json:"results"`
		}
		u := "https://api.adzuna.com/v1/api/jobs/us/search/1?app_id=" + url.QueryEscape(st.AdzunaID) + "&app_key=" + url.QueryEscape(st.AdzunaKey) +
			"&results_per_page=50&max_days_old=" + strconv.Itoa(days) + "&what=" + url.QueryEscape(what) + "&content-type=application/json"
		if err := getJSON(ctx, u, &res, nil); err != nil {
			firstErr = err
			if len(out) == 0 {
				break
			}
			continue
		}
		for _, j := range res.Results {
			if !sc.wantTitle(j.Title) {
				continue
			}
			desc := StripHTML(j.Description)
			loc, remote, note := remoteFromListing(j.Title, desc, j.Location.Name)
			pay := ""
			if fmt.Sprint(j.Predicted) != "1" {
				pay = FormatRange(j.SalaryMin, j.SalaryMax, "")
			}
			raw := Raw{ID: "az:" + j.ID, Title: j.Title, Location: loc, Remote: remote, Desc: desc + " " + note, Posted: ParseAnyTime(j.Created), URL: j.RedirectURL, Pay: pay}
			out = append(out, FeedJob{raw, j.Company.Name})
		}
	}
	if len(out) == 0 && firstErr != nil {
		return nil, firstErr
	}
	return out, nil
}

// Jooble: a job search engine. Needs a free key from jooble.org/api/about.
func readJooble(ctx context.Context, sc *scanCtx, st Settings) ([]FeedJob, error) {
	if st.JoobleKey == "" {
		return nil, errSkip
	}
	var out []FeedJob
	var firstErr error
	for _, q := range sc.terms(10) {
		kw := q
		if q != "remote" && q != "work from home" {
			kw = "remote " + q
		}
		var res struct {
			Jobs []struct {
				ID       any    `json:"id"`
				Title    string `json:"title"`
				Location string `json:"location"`
				Snippet  string `json:"snippet"`
				Salary   string `json:"salary"`
				Link     string `json:"link"`
				Company  string `json:"company"`
				Updated  string `json:"updated"`
			} `json:"jobs"`
		}
		body := map[string]any{"keywords": kw, "location": "United States", "page": "1"}
		if err := postJSON(ctx, "https://jooble.org/api/"+url.PathEscape(st.JoobleKey), body, &res, nil); err != nil {
			firstErr = err
			if len(out) == 0 {
				break
			}
			continue
		}
		for _, j := range res.Jobs {
			if !sc.wantTitle(j.Title) {
				continue
			}
			desc := StripHTML(j.Snippet)
			loc, remote, note := remoteFromListing(j.Title, desc, j.Location)
			raw := Raw{ID: "jb:" + fmt.Sprint(j.ID), Title: j.Title, Location: loc, Remote: remote, Desc: desc + " " + note,
				Posted: ParseAnyTime(j.Updated), URL: j.Link, Pay: ParsePay(j.Salary)}
			out = append(out, FeedJob{raw, j.Company})
		}
	}
	if len(out) == 0 && firstErr != nil {
		return nil, firstErr
	}
	return out, nil
}
