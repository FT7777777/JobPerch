package main

import (
	"context"
	"io"
	"net/http"
	"strconv"
	"strings"
	"testing"
	"time"
)

type fakeRT struct {
	handle func(r *http.Request) (int, string)
}

func (f fakeRT) RoundTrip(r *http.Request) (*http.Response, error) {
	code, body := f.handle(r)
	return &http.Response{StatusCode: code, Body: io.NopCloser(strings.NewReader(body)), Header: http.Header{}, Request: r}, nil
}

func withFake(t *testing.T, h func(r *http.Request) (int, string)) {
	old := httpClient.Transport
	httpClient.Transport = fakeRT{h}
	t.Cleanup(func() { httpClient.Transport = old })
}

func newSC() *scanCtx {
	now := time.Now()
	return &scanCtx{now: now, cutoff: now.AddDate(0, 0, -3), cats: map[string]bool{CatService: true, CatData: true, CatHealth: true, CatInsClaim: true}}
}

func TestParseWorkday(t *testing.T) {
	w, err := parseWorkday("https://cigna.wd5.myworkdayjobs.com/en-US/cignacareers/jobs?Location_Country=x")
	if err != nil || w.tenant != "cigna" || w.site != "cignacareers" || w.host != "cigna.wd5.myworkdayjobs.com" {
		t.Fatalf("%+v %v", w, err)
	}
	w, err = parseWorkday("https://wd1.myworkdaysite.com/en-US/recruiting/wf/WellsFargoJobs?x=1")
	if err != nil || w.tenant != "wf" || w.site != "WellsFargoJobs" {
		t.Fatalf("%+v %v", w, err)
	}
	w, _ = parseWorkday("https://nelnet.wd1.myworkdayjobs.com/MyNelnet")
	if w.site != "MyNelnet" || w.tenant != "nelnet" {
		t.Fatalf("%+v", w)
	}
}

func TestDetectByURL(t *testing.T) {
	ctx := context.Background()
	cases := map[string]string{
		"https://humana.wd5.myworkdayjobs.com/Humana_External_Careers":                                            "Workday",
		"https://job-boards.greenhouse.io/calyxo":                                                                 "Greenhouse",
		"https://jobs.lever.co/plaid":                                                                             "Lever",
		"https://jobs.ashbyhq.com/Jerry.ai?utm_source=x":                                                          "Ashby",
		"https://careers-crawco.icims.com/jobs/search?ss=1":                                                       "iCIMS",
		"https://jpmc.fa.oraclecloud.com/hcmUI/CandidateExperience/en/sites/CX_1001/jobs?location=x":              "Oracle",
		"https://recruiting.ultipro.com/CHE1007CHEV/JobBoard/604b85b9-c229-47a8-8319-5b9130e7bd81/":               "UKG",
		"https://ats.rippling.com/reserv/jobs?page=0":                                                             "Rippling",
		"https://symetra.eightfold.ai/careers?domain=symetra.com&pid=1":                                           "Eightfold",
		"https://searchjobs.libertymutualgroup.com/careers?domain=libertymutual.com&pid=618494160656":             "Eightfold",
		"https://2000recruiting.paylocity.com/recruiting/jobs/All/e2bcef5a-b6e5-4c5a-8fdd-c4da179dd98c/Paylocity": "Paylocity",
	}
	for u, want := range cases {
		if got, _, _ := DetectATS(ctx, u); got != want {
			t.Errorf("DetectATS(%s) = %q want %q", u, got, want)
		}
	}
}

func TestDetectByPage(t *testing.T) {
	withFake(t, func(r *http.Request) (int, string) {
		switch r.URL.Host {
		case "careers.regions.com":
			return 200, `<html><script>phApp.ddo = {"siteConfig":{}};</script></html>`
		case "www.capitalonecareers.com":
			return 200, `<html>tmpwebeng</html>`
		case "jobs.example.com":
			return 200, `<a href="https://example.wd1.myworkdayjobs.com/External/job/x">Apply</a>`
		}
		return 200, "<html>nothing</html>"
	})
	ctx := context.Background()
	if a, u, _ := DetectATS(ctx, "https://careers.regions.com/us/en/search-results"); a != "Phenom" || u != "https://careers.regions.com/us/en" {
		t.Errorf("phenom: %s %s", a, u)
	}
	if a, u, _ := DetectATS(ctx, "https://www.capitalonecareers.com/search-jobs"); a != "Radancy" || u != "https://www.capitalonecareers.com" {
		t.Errorf("radancy: %s %s", a, u)
	}
	if a, u, _ := DetectATS(ctx, "https://jobs.example.com/careers"); a != "Workday" || !strings.Contains(u, "example.wd1.myworkdayjobs.com/External") {
		t.Errorf("embedded workday: %s %s", a, u)
	}
	if a, _, why := DetectATS(ctx, "https://other.example.org/jobs"); a != "" || why == "" {
		t.Errorf("unsupported: %s %s", a, why)
	}
}

func TestReadWorkday(t *testing.T) {
	withFake(t, func(r *http.Request) (int, string) {
		if r.Method == "POST" && strings.HasSuffix(r.URL.Path, "/wday/cxs/acme/Ext/jobs") {
			b, _ := io.ReadAll(r.Body)
			if !strings.Contains(string(b), `"searchText":"customer service"`) {
				return 200, `{"total":0,"jobPostings":[]}`
			}
			return 200, `{"total":3,"jobPostings":[
			 {"title":"Customer Service Representative","externalPath":"/job/Remote-USA/CSR_R1","locationsText":"Remote - USA","postedOn":"Posted Yesterday"},
			 {"title":"Customer Service Rep (Hybrid)","externalPath":"/job/Atlanta/CSR_R2","locationsText":"Atlanta, GA","postedOn":"Posted Today"},
			 {"title":"Software Engineer","externalPath":"/job/Remote/SE_R3","locationsText":"Remote","postedOn":"Posted Today"}]}`
		}
		if r.Method == "GET" && strings.HasSuffix(r.URL.Path, "/job/Remote-USA/CSR_R1") {
			return 200, `{"jobPostingInfo":{"title":"Customer Service Representative","jobDescription":"<p>Fully remote.</p><p>Pay range: $18.00 - $22.00 per hour</p><p>High school diploma required</p>","location":"Remote - USA","startDate":"2026-12-12"}}`
		}
		if r.Method == "GET" && strings.HasSuffix(r.URL.Path, "/job/Atlanta/CSR_R2") {
			return 200, `{"jobPostingInfo":{"title":"Customer Service Rep (Hybrid)","jobDescription":"Hybrid schedule, $17/hr","location":"Atlanta, GA"}}`
		}
		return 404, ""
	})
	sc := newSC()
	raws, err := readWorkday(context.Background(), sc, "https://acme.wd1.myworkdayjobs.com/en-US/Ext", func(string) {})
	if err != nil {
		t.Fatal(err)
	}
	var good []Job
	for _, r := range raws {
		if j, why := Evaluate(r, "Acme", true, sc, Settings{RequirePay: true}, false); why == "" {
			good = append(good, j)
		}
	}
	if len(good) != 1 || good[0].Pay != "$18–$22/hr" || good[0].URL != "https://acme.wd1.myworkdayjobs.com/en-US/Ext/job/Remote-USA/CSR_R1" {
		t.Fatalf("got %+v (raws %d)", good, len(raws))
	}
}

func TestReadGreenhouseLeverAshby(t *testing.T) {
	now := time.Now().UTC().Format(time.RFC3339)
	ms := time.Now().UnixMilli()
	withFake(t, func(r *http.Request) (int, string) {
		switch {
		case r.URL.Host == "boards-api.greenhouse.io":
			return 200, `{"jobs":[{"id":1,"title":"Claims Specialist","absolute_url":"https://job-boards.greenhouse.io/x/jobs/1","updated_at":"` + now + `","location":{"name":"Remote - US"},"content":"&lt;p&gt;Salary $50,000 - $60,000 per year&lt;/p&gt;"}]}`
		case r.URL.Host == "api.lever.co":
			return 200, `[{"id":"a","text":"Support Specialist","hostedUrl":"https://jobs.lever.co/x/a","createdAt":` + itoa(ms) + `,"workplaceType":"remote","categories":{"location":"United States"},"descriptionPlain":"Help customers","salaryRange":{"min":20,"max":24,"interval":"per-hour-wage"}}]`
		case r.URL.Host == "api.ashbyhq.com":
			return 200, `{"jobs":[{"id":"z","title":"Data Entry Specialist","location":"Atlanta, GA","isRemote":true,"publishedAt":"` + now + `","jobUrl":"https://jobs.ashbyhq.com/x/z","descriptionPlain":"Enter data","compensation":{"compensationTierSummary":"$40K – $45K"}}]}`
		}
		return 404, ""
	})
	sc := newSC()
	ctx := context.Background()
	check := func(name string, raws []Raw, err error, pay string) {
		if err != nil || len(raws) != 1 {
			t.Fatalf("%s: %v %d", name, err, len(raws))
		}
		j, why := Evaluate(raws[0], "X", true, sc, Settings{RequirePay: true}, false)
		if why != "" || j.Pay != pay {
			t.Errorf("%s: why=%q pay=%q", name, why, j.Pay)
		}
	}
	r, err := readGreenhouse(ctx, sc, "https://job-boards.greenhouse.io/x", nil)
	check("greenhouse", r, err, "$50,000–$60,000/yr")
	r, err = readLever(ctx, sc, "https://jobs.lever.co/x", nil)
	check("lever", r, err, "$20–$24/hr")
	r, err = readAshby(ctx, sc, "https://jobs.ashbyhq.com/x", nil)
	check("ashby", r, err, "$40,000–$45,000/yr")
}

func itoa(n int64) string { return strconv.FormatInt(n, 10) }

func TestReadPhenom(t *testing.T) {
	today := time.Now().UTC().Format("2006-01-02T15:04:05.000+0000")
	withFake(t, func(r *http.Request) (int, string) {
		if strings.Contains(r.URL.Path, "search-results") {
			return 200, `<script>phApp.ddo = {"eagerLoadRefineSearch":{"status":200,"data":{"jobs":[{"title":"Member Services Representative","jobSeqNo":"ABC123","location":"Remote, United States","postedDate":"` + today + `"}]}}}; phApp.x=1;</script>`
		}
		if strings.Contains(r.URL.Path, "/job/ABC123") {
			return 200, `<script>phApp.ddo = {"jobDetail":{"data":{"job":{"description":"<p>Remote role. Pay: $19.50 - $23.00 hourly. High school diploma.</p>"}}}};</script>`
		}
		return 404, ""
	})
	sc := newSC()
	raws, err := readPhenom(context.Background(), sc, "https://careers.example.com/us/en", func(string) {})
	if err != nil || len(raws) != 1 {
		t.Fatalf("%v %d", err, len(raws))
	}
	j, why := Evaluate(raws[0], "Ex", true, sc, Settings{RequirePay: true}, false)
	if why != "" || j.Pay != "$19.50–$23/hr" || j.URL != "https://careers.example.com/us/en/job/ABC123" {
		t.Fatalf("%q %+v", why, j)
	}
}

func TestStoreSeed(t *testing.T) {
	s := LoadStore(t.TempDir())
	if len(s.Companies) < 150 {
		t.Fatalf("seed has %d companies", len(s.Companies))
	}
	ids := map[string]bool{}
	for _, c := range s.Companies {
		if ids[c.ID] {
			t.Errorf("duplicate id %s", c.ID)
		}
		ids[c.ID] = true
	}
}
