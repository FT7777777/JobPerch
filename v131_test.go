package main

import (
	"context"
	"net/http"
	"strings"
	"testing"
	"time"
)

// Shapes below are copied from the live APIs (checked Dec 2026).
func TestLiveShapes(t *testing.T) {
	now := time.Now()
	withFake(t, func(r *http.Request) (int, string) {
		switch r.URL.Host {
		case "himalayas.app":
			return 200, `{"offset":0,"limit":20,"totalCount":1,"jobs":[{"title":"Customer Support Specialist","companyName":"Acme","minSalary":3000,"maxSalary":3500,"salaryPeriod":"monthly","currency":"USD","locationRestrictions":["United States"],"description":"<p>Help customers</p>","pubDate":` + itoa(now.Unix()) + `,"applicationLink":"https://himalayas.app/companies/acme/jobs/x?utm_source=api","guid":"https://himalayas.app/companies/acme/jobs/x"},
			{"title":"Fan Chat Specialist (18+)","companyName":"VBuzz","minSalary":1200,"maxSalary":5000,"salaryPeriod":"monthly","currency":"USD","locationRestrictions":[],"description":"<p>chat with subscribers on OnlyFans</p>","pubDate":` + itoa(now.Unix()) + `,"applicationLink":"https://himalayas.app/x","guid":"https://himalayas.app/y"}]}`
		case "jobicy.com":
			return 200, `{"apiVersion":"2","jobCount":1,"jobs":[{"id":161701,"url":"https://jobicy.com/jobs/1-customer-support","jobTitle":"Customer Support Representative","companyName":"Qventus","jobGeo":"USA","jobDescription":"<p>Support</p>","pubDate":"` + now.UTC().Format(time.RFC3339) + `","salaryMin":40000,"salaryMax":45000,"salaryCurrency":"USD","salaryPeriod":"yearly"}],"success":true}`
		}
		return 404, ""
	})
	sc := newSC()
	ctx := context.Background()
	hm, err := readHimalayas(ctx, sc, Settings{})
	if err != nil || len(hm) == 0 {
		t.Fatalf("himalayas: %v %d", err, len(hm))
	}
	if hm[0].Pay != "$36,000–$42,000/yr" {
		t.Errorf("himalayas monthly pay = %q", hm[0].Pay)
	}
	for _, j := range hm {
		_, why := Evaluate(j.Raw, j.Company, false, sc, Settings{RequirePay: true}, true)
		if strings.Contains(j.Title, "Fan Chat") && why == "" {
			t.Error("adult chat job should be filtered")
		}
	}
	jc, err := readJobicy(ctx, sc, Settings{})
	if err != nil || len(jc) == 0 || jc[0].Pay != "$40,000–$45,000/yr" {
		t.Fatalf("jobicy: %v %+v", err, jc)
	}
}

func TestOldDownloadNames(t *testing.T) {
	for _, n := range []string{"WFHScout.dmg", "WFH Scout 1.4.0.dmg", "WFH Scout 1.4.0 (1).dmg", "Remote Job Finder 1.3.zip", "Remote Job Finder.zip", "Remote Job Finder 1.1.zip", "Remote Job Finder.app", "WFH Scout 2.app"} {
		if !reOldDownloads.MatchString(n) {
			t.Errorf("should clean %q", n)
		}
	}
	for _, n := range []string{"Resume.pdf", "Scout report.dmg", "WFH notes.txt", "remote jobs.csv"} {
		if reOldDownloads.MatchString(n) {
			t.Errorf("should keep %q", n)
		}
	}
}
