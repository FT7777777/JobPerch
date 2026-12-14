package main

import (
	"testing"
	"time"
)

func TestCategorize(t *testing.T) {
	cases := map[string]string{
		"Customer Service Representative - Remote": CatService,
		"Member Services Advocate":                 CatService,
		"Data Entry Clerk":                         CatData,
		"Administrative Assistant II":              CatData,
		"Medical Billing Specialist":               CatHealth,
		"Insurance Verification Specialist":        CatHealth,
		"Prior Authorization Coordinator":          CatHealth,
		"Claims Specialist - PIP":                  CatInsClaim,
		"Benefits Analyst":                         CatInsClaim,
		"Claims Processor":                         CatInsClaim,
		"Medical Claims Processor":                 CatHealth,
		"Senior Customer Service Manager":          "",
		"Software Engineer":                        CatTech,
		"Registered Nurse Case Manager":            CatClinical,
		"Call Center Agent (Work From Home)":       CatCallCenter,
		"Patient Access Representative":            CatHealth,
		"Drug Rebate Data Entry Clerk - Remote US": CatData,
		"Recruiting Coordinator":                   CatHR,
		"Policy Service Representative":            CatInsClaim,
		"Technical Support Specialist":             CatIT,
		"Senior Software Engineer":                 "",
		"Admissions Counselor":                     CatEducation,
		"Bookkeeper":                               CatAccounting,
		"Loan Processor":                           CatFinance,
		"Social Media Coordinator":                 CatMarketing,
		"Spanish Interpreter":                      CatTranslation,
		"Paralegal":                                CatLegal,
		"AI Trainer - Writing":                     CatAI,
		"Freight Dispatcher":                       CatLogistics,
		"Leasing Consultant":                       CatRealEstate,
		"Graphic Designer":                         CatDesign,
		"Content Writer":                           CatWriting,
		"Project Coordinator":                      CatProject,
		"Inside Sales Representative":              CatSales,
		"Customer Success Manager":                 CatSales,
		"Office Coordinator":                       CatData,
		"Lead Generation Specialist":               CatSales,
		"Software Engineering Intern":              "",
	}
	for title, want := range cases {
		if got := Categorize(title); got != want {
			t.Errorf("Categorize(%q) = %q, want %q", title, got, want)
		}
	}
}

func TestLocation(t *testing.T) {
	type c struct {
		loc    string
		remote bool
		wp     string
		scope  string
		ok     bool
	}
	cases := []c{
		{"Remote, USA", false, "", "US-wide", true},
		{"US-Remote", false, "", "US-wide", true},
		{"Remote - Georgia", false, "", "Georgia", true},
		{"Atlanta, GA", false, "", "", false},
		{"Atlanta, GA", true, "", "Georgia", true},
		{"Remote - TX", false, "", "", false},
		{"Remote - Florida; Remote - Georgia; Remote - Texas", false, "", "3 states (incl. GA)", true},
		{"Hybrid - Atlanta, GA", true, "", "", false},
		{"Remote", false, "Hybrid", "", false},
		{"Remote - Canada", false, "", "", false},
		{"Remote (Any US State) - HQ Austin, TX", false, "", "US-wide", true},
		{"Philippines - Remote", false, "", "", false},
		{"Remote - West Virginia", false, "", "", false},
		{"Work From Home, United States", false, "", "US-wide", true},
		{"New York, NY", false, "", "", false},
		{"", false, "Remote", "US-wide", true},
		{"USA-GA-Remote", false, "", "Georgia", true},
	}
	for _, k := range cases {
		s, ok := LocationCheck(k.loc, k.remote, k.wp)
		if ok != k.ok || s != k.scope {
			t.Errorf("LocationCheck(%q,%v,%q) = %q,%v want %q,%v", k.loc, k.remote, k.wp, s, ok, k.scope, k.ok)
		}
	}
}

func TestPay(t *testing.T) {
	cases := map[string]string{
		"Pay Range: $17.26 - $24.66 per hour":                                      "$17.26–$24.66/hr",
		"The salary range for this role is $45,000 - $55,000 annually.":            "$45,000–$55,000/yr",
		"Starting pay $19/hr plus benefits":                                        "$19/hr",
		"Compensation: $50k–$70k":                                                  "$50,000–$70,000/yr",
		"We offer a $500 sign-on bonus and $18.00 - $21.00 hourly":                 "$18–$21/hr",
		"Company revenue of $5 billion":                                            "",
		"No pay mentioned here":                                                    "",
		"Hiring range $31,200.00 - $44,600.00 per year. 401(k) match up to $2,000": "$31,200–$44,600/yr",
		"$16.83 to $17.78 an hour":                                                 "$16.83–$17.78/hr",
	}
	for in, want := range cases {
		if got := ParsePay(in); got != want {
			t.Errorf("ParsePay(%q) = %q, want %q", in, got, want)
		}
	}
	if got := FormatRange(25.76, 38.7, "hourly"); got != "$25.76–$38.70/hr" {
		t.Errorf("FormatRange hourly = %q", got)
	}
	if got := FormatRange(50000, 70000, ""); got != "$50,000–$70,000/yr" {
		t.Errorf("FormatRange yearly = %q", got)
	}
}

func TestDegree(t *testing.T) {
	cases := map[string]string{
		"Bachelor's degree required.":                     "Degree required",
		"Bachelor's degree or equivalent work experience": "Degree preferred / or experience",
		"High school diploma or GED required":             "No degree required",
		"Must have great attitude":                        "Degree not stated",
	}
	for in, want := range cases {
		if got := DegreeStatus(in); got != want {
			t.Errorf("DegreeStatus(%q) = %q, want %q", in, got, want)
		}
	}
}

func TestScamAndStateNote(t *testing.T) {
	if ScamReason("Interview will be held on Telegram") == "" {
		t.Error("telegram not flagged")
	}
	if ScamReason("We will send you a check to buy your equipment") == "" {
		t.Error("check not flagged")
	}
	if ScamReason("Great benefits and 401k") != "" {
		t.Error("false positive")
	}
	if StateNote("We can only hire residents of the following states: FL, TX, AZ.") == "" {
		t.Error("state list without GA should warn")
	}
	if StateNote("Must reside in one of: Georgia, Florida, Texas") != "" {
		t.Error("state list with Georgia should not warn")
	}
}

func TestWorkdayPosted(t *testing.T) {
	now := time.Date(2026, 12, 13, 12, 0, 0, 0, time.UTC)
	if d := now.Sub(ParseWorkdayPosted("Posted 3 Days Ago", now)).Hours(); d != 72 {
		t.Errorf("3 days = %v", d)
	}
	if ParseWorkdayPosted("Posted Today", now) != now {
		t.Error("today")
	}
	if !ParseWorkdayPosted("Posted 30+ Days Ago", now).Before(now.AddDate(0, 0, -30)) {
		t.Error("30+")
	}
}

func TestEvaluate(t *testing.T) {
	now := time.Now()
	sc := &scanCtx{now: now, cutoff: now.AddDate(0, 0, -3), cats: map[string]bool{CatService: true, CatData: true, CatHealth: true, CatInsClaim: true}}
	st := Settings{RequirePay: true}
	r := Raw{ID: "x", Title: "Customer Service Representative", Location: "Remote, USA", Desc: "Pay: $18.00 - $20.00 per hour. High school diploma required.", Posted: now, URL: "https://example.com/j"}
	j, why := Evaluate(r, "Acme", true, sc, st, false)
	if why != "" || j.Pay != "$18–$20/hr" || j.Degree != "No degree required" || j.Scope != "US-wide" {
		t.Errorf("evaluate good job: %q %+v", why, j)
	}
	r.Desc = "This position is hybrid schedule, 3 days in office. $18/hr"
	if _, why := Evaluate(r, "Acme", true, sc, st, false); why == "" {
		t.Error("hybrid should be rejected")
	}
	r.Desc = "Great job, apply now"
	if _, why := Evaluate(r, "Acme", true, sc, st, false); why != "no pay listed" {
		t.Errorf("no pay: %q", why)
	}
	r.Desc = "Earn $25/hr! Interview on Telegram"
	if _, why := Evaluate(r, "Acme", false, sc, st, true); why == "" {
		t.Error("scam feed job should be rejected")
	}
	r.Desc = "$18/hr"
	r.Posted = now.AddDate(0, 0, -10)
	if _, why := Evaluate(r, "Acme", true, sc, st, false); why == "" {
		t.Error("old job should be rejected")
	}
}
