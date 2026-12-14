package main

import (
	"archive/zip"
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestNameFromURL(t *testing.T) {
	cases := map[string]string{
		"https://humana.wd5.myworkdayjobs.com/Humana_External_Careers": "Humana",
		"https://jobs.lever.co/modsquad":                               "Modsquad",
		"https://boards.greenhouse.io/affirm":                          "Affirm",
		"https://careers-crawco.icims.com/jobs/search?ss=1":            "Crawco",
		"https://jobs.ashbyhq.com/Jerry.ai":                            "Jerry",
		"https://careers.regions.com/us/en/search-results":             "Regions",
		"https://www.capitalonecareers.com/search-jobs":                "Capitalone",
		"https://symetra.eightfold.ai/careers?domain=symetra.com":      "Symetra",
		"https://wd1.myworkdaysite.com/en-US/recruiting/wf/Jobs":       "Wf",
		"https://apply.workable.com/telelanguage/":                     "Telelanguage",
	}
	for in, want := range cases {
		if got := NameFromURL(in); got != want {
			t.Errorf("NameFromURL(%s) = %q want %q", in, got, want)
		}
	}
}

func TestParseList(t *testing.T) {
	c := ParseList("Humana, https://humana.wd5.myworkdayjobs.com/X\nhttps://jobs.lever.co/modsquad\n\nnot a link\nAflac - https://careers.aflac.com/search.", "G")
	if len(c) != 3 || c[0].Name != "Humana" || c[1].Name != "Modsquad" || c[2].Name != "Aflac" || c[2].URL != "https://careers.aflac.com/search" || c[0].Group != "G" {
		t.Fatalf("%+v", c)
	}
}

func TestParseBookmarksHTML(t *testing.T) {
	doc := `<!DOCTYPE NETSCAPE-Bookmark-file-1>
<H1>Bookmarks</H1>
<DL><p>
  <DT><H3>Careers</H3>
  <DL><p>
    <DT><H3>Insurance</H3>
    <DL><p>
      <DT><A HREF="https://geico.wd1.myworkdayjobs.com/en-US/External" ADD_DATE="1">Geico</A>
      <DT><A HREF="https://careers.aflac.com/search?x=1&amp;y=2">Aflac Careers</A>
    </DL><p>
    <DT><A HREF="https://www.linkedin.com/jobs/search/?keywords=remote">Remote Jobs</A>
  </DL><p>
  <DT><H3>Games</H3>
  <DL><p>
    <DT><A HREF="https://store.steampowered.com/">Steam</A>
  </DL><p>
</DL><p>`
	c := ParseBookmarks(doc)
	if len(c) != 4 {
		t.Fatalf("got %d: %+v", len(c), c)
	}
	if c[0].Group != "Careers / Insurance" || !c[0].JobsLink || c[1].Name != "Aflac" || c[1].URL != "https://careers.aflac.com/search?x=1&y=2" {
		t.Errorf("%+v %+v", c[0], c[1])
	}
	if c[2].Group != "Careers" || c[3].JobsLink || c[3].Group != "Games" {
		t.Errorf("%+v %+v", c[2], c[3])
	}
}

func TestParseBookmarksCSV(t *testing.T) {
	csvText := "id,title,note,excerpt,url,folder,tags,created,cover,highlights,favorite\n" +
		"1,Symetra,,,https://symetra.eightfold.ai/careers?domain=symetra.com,Careers/Companies/Insurance,,2026-06-05,,,\n" +
		"2,\"Regions Bank (me@gmail.com)\",,,https://careers.regions.com/us/en/search-results,Careers/Companies/Finance,,2025,,,\n" +
		"3,Netflix,,,https://www.netflix.com/,Movies,,2025,,,\n"
	c := ParseBookmarks(csvText)
	if len(c) != 3 || c[0].Group != "Careers/Companies/Insurance" || !c[0].JobsLink || c[1].Name != "Regions Bank" || c[2].JobsLink {
		t.Fatalf("%+v", c)
	}
}

func TestAddCandidatesAndSeedMerge(t *testing.T) {
	dir := t.TempDir()
	// an "old" install with 2 companies and no seed version
	old := []Company{{ID: "humana", Name: "Humana", URL: "https://humana.wd5.myworkdayjobs.com/Humana_External_Careers", Enabled: true}, {ID: "mine", Name: "My Co", URL: "https://jobs.lever.co/myco", Enabled: false}}
	b, _ := json.Marshal(old)
	os.WriteFile(filepath.Join(dir, "companies.json"), b, 0o644)
	s := LoadStore(dir)
	if len(s.Companies) < 250 {
		t.Fatalf("merge gave %d companies", len(s.Companies))
	}
	n := 0
	for _, c := range s.Companies {
		if c.Name == "Humana" {
			n++
		}
		if c.Name == "My Co" && c.Enabled {
			t.Error("user's setting changed")
		}
	}
	if n != 1 {
		t.Errorf("Humana appears %d times", n)
	}
	added, skipped := s.AddCandidates([]Candidate{{Name: "", URL: "https://jobs.lever.co/newco"}, {Name: "Humana", URL: "https://x.com"}, {Name: "Dup", URL: "https://jobs.lever.co/newco/"}}, "G")
	if added != 1 || skipped != 2 {
		t.Errorf("added %d skipped %d", added, skipped)
	}
	if len(s.State.QuickLinks) == 0 {
		t.Error("quick links missing")
	}
}

func TestNewerAndUnzip(t *testing.T) {
	if !newer("1.10.0", "1.9.9") || newer("1.1.0", "1.1.0") || !newer("v2.0", "1.9") || newer("1.0.9", "1.1.0") {
		t.Error("version compare")
	}
	var buf bytes.Buffer
	zw := zip.NewWriter(&buf)
	h := &zip.FileHeader{Name: "WFH Scout.app/Contents/MacOS/WFHScout", Method: zip.Deflate}
	h.SetMode(0o755)
	w, _ := zw.CreateHeader(h)
	w.Write([]byte("bin"))
	w, _ = zw.Create("WFH Scout.app/Contents/Info.plist")
	w.Write([]byte("plist"))
	w, _ = zw.Create("../evil.txt")
	w.Write([]byte("x"))
	zw.Close()
	dest := t.TempDir()
	app, err := unzipApp(buf.Bytes(), dest)
	if err != nil || filepath.Base(app) != "WFH Scout.app" {
		t.Fatal(app, err)
	}
	st, err := os.Stat(filepath.Join(app, "Contents/MacOS/WFHScout"))
	if err != nil || st.Mode().Perm()&0o100 == 0 {
		t.Errorf("exec bit: %v %v", st, err)
	}
	if _, err := os.Stat(filepath.Join(filepath.Dir(dest), "evil.txt")); err == nil {
		t.Error("zip escaped folder")
	}
}

func TestFollowLink(t *testing.T) {
	a, l := FollowLink("https://job-boards.greenhouse.io/acme/jobs/123?gh_src=x")
	if a != "Greenhouse" || l != "https://job-boards.greenhouse.io/acme" {
		t.Errorf("%s %s", a, l)
	}
	a, l = FollowLink("https://acme.wd1.myworkdayjobs.com/en-US/Ext/job/Remote/CSR_R1")
	if a != "Workday" || l != "https://acme.wd1.myworkdayjobs.com/en-US/Ext" {
		t.Errorf("%s %s", a, l)
	}
	if a, _ = FollowLink("https://remotive.com/remote-jobs/x"); a != "" {
		t.Error("remotive shouldn't be followable")
	}
}

func TestMoreReaders(t *testing.T) {
	now := time.Now().UTC().Format(time.RFC3339)
	withFake(t, func(r *http.Request) (int, string) {
		switch {
		case r.URL.Host == "apply.workable.com" && strings.HasSuffix(r.URL.Path, "/jobs"):
			return 200, `{"results":[{"shortcode":"AB12","title":"Customer Support Specialist","remote":true,"published":"` + now + `","location":{"country":"United States"}}]}`
		case r.URL.Host == "apply.workable.com":
			return 200, `{"description":"<p>Pay: $20 - $23 per hour</p>","requirements":"High school diploma"}`
		case r.URL.Host == "acme.breezy.hr" && r.URL.Path == "/json":
			return 200, `[{"id":"b1","name":"Data Entry Clerk","url":"https://acme.breezy.hr/p/b1","published_date":"` + now + `","location":{"name":"Remote (US)","is_remote":true},"salary":"$17 - $19 / hr"}]`
		case r.URL.Host == "acme.breezy.hr":
			return 200, `<p>Work from home</p>`
		case r.URL.Host == "acme.recruitee.com":
			return 200, `{"offers":[{"id":5,"title":"Claims Processor","location":"Remote - Georgia","remote":true,"careers_url":"https://acme.recruitee.com/o/claims","description":"Process claims","created_at":"` + now + `","salary":{"min":"40000","max":"48000","period":"year"}}]}`
		case r.URL.Host == "acme.bamboohr.com" && r.URL.Path == "/careers/list":
			return 200, `{"result":[{"id":"9","jobOpeningName":"Medical Billing Specialist","isRemote":true,"location":{"city":"","state":""}}]}`
		case r.URL.Host == "acme.bamboohr.com":
			return 200, `{"result":{"jobOpening":{"description":"Remote role. $21/hr","datePosted":"` + now[:10] + `","compensation":"$21 per hour"}}}`
		}
		return 404, ""
	})
	sc := newSC()
	ctx := context.Background()
	for _, tc := range []struct {
		name, link, pay string
		r               Reader
	}{
		{"workable", "https://apply.workable.com/acme/", "$20–$23/hr", readWorkable},
		{"breezy", "https://acme.breezy.hr/", "$17–$19/hr", readBreezy},
		{"recruitee", "https://acme.recruitee.com/", "$40,000–$48,000/yr", readRecruitee},
		{"bamboo", "https://acme.bamboohr.com/careers", "$21/hr", readBamboo},
	} {
		raws, err := tc.r(ctx, sc, tc.link, func(string) {})
		if err != nil || len(raws) != 1 {
			t.Fatalf("%s: %v %d", tc.name, err, len(raws))
		}
		j, why := Evaluate(raws[0], "Acme", true, sc, Settings{RequirePay: true}, false)
		if why != "" || j.Pay != tc.pay {
			t.Errorf("%s: why=%q pay=%q", tc.name, why, j.Pay)
		}
	}
}
