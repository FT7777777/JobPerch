package main

import (
	"context"
	"fmt"
	"net/url"
	"regexp"
	"strings"
	"time"
)

// More hiring systems used by smaller remote employers.

func init() {
	readers["Workable"] = readWorkable
	readers["Jobvite"] = readJobvite
	readers["BambooHR"] = readBamboo
	readers["Breezy"] = readBreezy
	readers["Recruitee"] = readRecruitee
	detectPatterns = append(detectPatterns,
		struct {
			ats string
			re  *regexp.Regexp
		}{"Workable", regexp.MustCompile(`https?://apply\.workable\.com/[A-Za-z0-9_\-]+`)},
		struct {
			ats string
			re  *regexp.Regexp
		}{"Jobvite", regexp.MustCompile(`https?://jobs\.jobvite\.com/[A-Za-z0-9_\-]+`)},
		struct {
			ats string
			re  *regexp.Regexp
		}{"BambooHR", regexp.MustCompile(`https?://[a-z0-9\-]+\.bamboohr\.com`)},
		struct {
			ats string
			re  *regexp.Regexp
		}{"Breezy", regexp.MustCompile(`https?://[a-z0-9\-]+\.breezy\.hr`)},
		struct {
			ats string
			re  *regexp.Regexp
		}{"Recruitee", regexp.MustCompile(`https?://[a-z0-9\-]+\.recruitee\.com`)},
	)
}

func hostSub(link string) (string, string) {
	u, err := url.Parse(link)
	if err != nil {
		return "", ""
	}
	return u.Host, strings.Split(u.Host, ".")[0]
}

// ---------------- Workable ----------------

func readWorkable(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	acct := lastPathPart(link, "")
	type wj struct {
		Shortcode string `json:"shortcode"`
		Title     string `json:"title"`
		Remote    bool   `json:"remote"`
		Workplace string `json:"workplace"`
		Published string `json:"published"`
		Location  struct {
			Country string `json:"country"`
			Region  string `json:"region"`
			City    string `json:"city"`
		} `json:"location"`
	}
	var all []wj
	token := ""
	for page := 0; page < 5; page++ {
		var res struct {
			Results  []wj   `json:"results"`
			NextPage string `json:"nextPage"`
		}
		body := map[string]any{"query": "", "location": []any{}, "department": []any{}, "worktype": []any{}, "remote": []any{}}
		if token != "" {
			body["token"] = token
		}
		if err := postJSON(ctx, "https://apply.workable.com/api/v3/accounts/"+acct+"/jobs", body, &res, nil); err != nil {
			if page == 0 {
				return nil, err
			}
			break
		}
		all = append(all, res.Results...)
		if res.NextPage == "" {
			break
		}
		token = res.NextPage
	}
	var out []Raw
	for _, j := range all {
		if !sc.wantTitle(j.Title) {
			continue
		}
		posted := ParseAnyTime(j.Published)
		if !sc.recent(posted) {
			continue
		}
		progress(j.Title)
		var d struct {
			Description  string `json:"description"`
			Requirements string `json:"requirements"`
			Benefits     string `json:"benefits"`
		}
		getJSONCached(ctx, "https://apply.workable.com/api/v2/accounts/"+acct+"/jobs/"+j.Shortcode, &d, nil)
		desc := StripHTML(d.Description + " " + d.Requirements + " " + d.Benefits)
		loc := strings.Trim(strings.Join([]string{j.Location.City, j.Location.Region, j.Location.Country}, ", "), ", ")
		out = append(out, Raw{ID: "wk:" + acct + ":" + j.Shortcode, Title: j.Title, Location: loc, Workplace: j.Workplace, Remote: j.Remote || j.Workplace == "remote",
			Desc: desc, Posted: posted, URL: "https://apply.workable.com/" + acct + "/j/" + j.Shortcode + "/"})
	}
	return out, nil
}

// ---------------- Jobvite ----------------

var reJobviteRow = regexp.MustCompile(`(?s)<a[^>]+href="(/[A-Za-z0-9_\-]+/job/[A-Za-z0-9]+)"[^>]*>(.*?)</a>`)

func readJobvite(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	co := lastPathPart(link, "")
	page, err := getText(ctx, "https://jobs.jobvite.com/"+co+"/jobs")
	if err != nil {
		return nil, err
	}
	seen := map[string]string{}
	for _, m := range reJobviteRow.FindAllStringSubmatch(page, -1) {
		seen[m[1]] = StripHTML(m[2])
	}
	var out []Raw
	for path, title := range seen {
		if !sc.wantTitle(title) {
			continue
		}
		progress(title)
		detail, err := getTextCached(ctx, "https://jobs.jobvite.com"+path)
		if err != nil {
			continue
		}
		text := StripHTML(detail)
		loc := ""
		if m := regexp.MustCompile(`(?s)class="jv-job-detail-meta"[^>]*>(.*?)</p>`).FindStringSubmatch(detail); m != nil {
			loc = StripHTML(m[1])
		}
		out = append(out, Raw{ID: "jv:" + path, Title: title, Location: loc, Remote: reStrongRemote.MatchString(text) || reRemote.MatchString(loc),
			Desc: text, URL: "https://jobs.jobvite.com" + path})
	}
	return out, nil
}

// ---------------- BambooHR ----------------

func readBamboo(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	host, _ := hostSub(link)
	var res struct {
		Result []struct {
			ID       string `json:"id"`
			Name     string `json:"jobOpeningName"`
			IsRemote any    `json:"isRemote"`
			Location struct {
				City  string `json:"city"`
				State string `json:"state"`
			} `json:"location"`
			LocationType string `json:"locationType"`
		} `json:"result"`
	}
	if err := getJSON(ctx, "https://"+host+"/careers/list", &res, nil); err != nil {
		return nil, err
	}
	var out []Raw
	for _, j := range res.Result {
		if !sc.wantTitle(j.Name) {
			continue
		}
		progress(j.Name)
		var d struct {
			Result struct {
				JobOpening struct {
					Description     string `json:"description"`
					DatePosted      string `json:"datePosted"`
					Compensation    string `json:"compensation"`
					LocationType    string `json:"locationType"`
					JobOpeningShare string `json:"jobOpeningShareUrl"`
				} `json:"jobOpening"`
			} `json:"result"`
		}
		getJSONCached(ctx, "https://"+host+"/careers/"+j.ID+"/detail", &d, nil)
		jo := d.Result.JobOpening
		posted := ParseAnyTime(jo.DatePosted)
		if !sc.recent(posted) {
			continue
		}
		remote := fmt.Sprint(j.IsRemote) == "true" || j.LocationType == "1" || jo.LocationType == "1"
		desc := StripHTML(jo.Description) + " " + jo.Compensation
		out = append(out, Raw{ID: "bb:" + host + ":" + j.ID, Title: j.Name, Location: strings.Trim(j.Location.City+", "+j.Location.State, ", "),
			Remote: remote || reStrongRemote.MatchString(desc), Desc: desc, Posted: posted, URL: firstNonEmpty(jo.JobOpeningShare, "https://"+host+"/careers/"+j.ID),
			Pay: ParsePay(jo.Compensation)})
	}
	return out, nil
}

// ---------------- Breezy HR ----------------

func readBreezy(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	host, _ := hostSub(link)
	var res []struct {
		ID        string `json:"id"`
		Name      string `json:"name"`
		URL       string `json:"url"`
		Published string `json:"published_date"`
		Location  struct {
			Name     string `json:"name"`
			IsRemote bool   `json:"is_remote"`
		} `json:"location"`
		Salary string `json:"salary"`
	}
	if err := getJSON(ctx, "https://"+host+"/json", &res, nil); err != nil {
		return nil, err
	}
	var out []Raw
	for _, j := range res {
		if !sc.wantTitle(j.Name) {
			continue
		}
		posted := ParseAnyTime(j.Published)
		if !sc.recent(posted) {
			continue
		}
		progress(j.Name)
		page, _ := getTextCached(ctx, j.URL)
		desc := StripHTML(page)
		pay := ParsePay(j.Salary)
		out = append(out, Raw{ID: "bz:" + j.ID, Title: j.Name, Location: j.Location.Name, Remote: j.Location.IsRemote, Desc: desc, Posted: posted, URL: j.URL, Pay: pay})
	}
	return out, nil
}

// ---------------- Recruitee ----------------

func readRecruitee(ctx context.Context, sc *scanCtx, link string, progress func(string)) ([]Raw, error) {
	host, _ := hostSub(link)
	var res struct {
		Offers []struct {
			ID          int64  `json:"id"`
			Title       string `json:"title"`
			Location    string `json:"location"`
			Remote      bool   `json:"remote"`
			CareersURL  string `json:"careers_url"`
			Description string `json:"description"`
			Requirement string `json:"requirements"`
			CreatedAt   string `json:"created_at"`
			Salary      *struct {
				Min    any    `json:"min"`
				Max    any    `json:"max"`
				Period string `json:"period"`
			} `json:"salary"`
		} `json:"offers"`
	}
	if err := getJSON(ctx, "https://"+host+"/api/offers/", &res, nil); err != nil {
		return nil, err
	}
	var out []Raw
	for _, j := range res.Offers {
		if !sc.wantTitle(j.Title) {
			continue
		}
		pay := ""
		if j.Salary != nil {
			var lo, hi float64
			fmt.Sscan(fmt.Sprint(j.Salary.Min), &lo)
			fmt.Sscan(fmt.Sprint(j.Salary.Max), &hi)
			pay = FormatRange(lo, hi, j.Salary.Period)
		}
		out = append(out, Raw{ID: fmt.Sprintf("rc:%s:%d", host, j.ID), Title: j.Title, Location: j.Location, Remote: j.Remote,
			Desc: StripHTML(j.Description + " " + j.Requirement), Posted: ParseAnyTime(j.CreatedAt), URL: j.CareersURL, Pay: pay})
	}
	return out, nil
}

var _ = time.Now
