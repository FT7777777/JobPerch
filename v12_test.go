package main

import (
	"net/url"
	"strings"
	"testing"
	"time"
)

func TestExtraAndExclude(t *testing.T) {
	st := Settings{Days: 3, Categories: append(append([]string{}, AllCategories...), CatExtra), ExtraKeywords: []string{"recruiting coordinator", "bookkeeper"}, ExcludeWords: []string{"bilingual"}}
	sc := newScanCtx(st, time.Now())
	if sc.category("Recruiting Coordinator") != CatExtra || sc.category("Bookkeeper - Remote") != CatExtra {
		t.Error("extra keywords")
	}
	if sc.category("Bilingual Customer Service Rep") != "" || sc.category("Customer Service Rep") != CatService {
		t.Error("exclude")
	}
	if sc.category("Senior Bookkeeper Manager") != "" {
		t.Error("senior extra should be skipped")
	}
}

func TestPayHourlyAndSnippet(t *testing.T) {
	if PayHourly("$18–$22/hr") != 18 || PayHourly("$41,600–$50,000/yr") != 20 || PayHourly("") != 0 {
		t.Errorf("%v %v", PayHourly("$18–$22/hr"), PayHourly("$41,600–$50,000/yr"))
	}
	long := "Home Careers Sign in " + strings.Repeat("menu ", 50) + "Job Summary We are hiring a remote rep. " + strings.Repeat("You will help customers every day. ", 40)
	sn := Snippet(long)
	if !strings.HasPrefix(sn, "Job Summary") || len([]rune(sn)) > 660 {
		t.Errorf("snippet: %q", sn[:80])
	}
}

func TestJobPageLinks(t *testing.T) {
	base, _ := url.Parse("https://www.acme.com/careers")
	page := `<a href="/careers/search-jobs">Search jobs</a><a href="/about">About</a><iframe src="https://acme.wd1.myworkdayjobs.com/x"></iframe><a href="https://jobs.acme.com/">Jobs</a><a href="/style.css">x</a>`
	links := jobPageLinks(page, base)
	if len(links) != 3 || links[0] != "https://www.acme.com/careers/search-jobs" || links[2] != "https://jobs.acme.com/" {
		t.Errorf("%v", links)
	}
}
