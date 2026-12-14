package main

import (
	"fmt"
	"math"
	"strings"
	"time"
)

// Bump when the rating rules change so saved jobs are rated again.
const starsVersion = 2

// RateJob gives a job 0–6 stars from five things that matter when picking where to apply:
//
//	Company (up to 1.25): one of your companies, or a real employer with its own careers page
//	Pay     (up to 2):    higher hourly-equivalent pay scores higher; no pay scores 0
//	Degree  (up to 1):    no degree needed scores highest
//	Real    (up to 1):    listed on the company's own hiring site beats a job board; warning signs cost stars
//	Fit     (up to 0.75): open nationwide or in your state, no state warning, posted in the last 2 days
func RateJob(j *Job, direct bool) {
	var why []string
	add := func(pts, max float64, label string) float64 {
		why = append(why, fmt.Sprintf("%s: %s of %s", label, fmtPts(pts), fmtPts(max)))
		return pts
	}
	total := 0.0

	comp := 0.25
	switch {
	case j.Saved:
		comp = 1.25
	case direct:
		comp = 1.0
	case j.FollowURL != "":
		comp = 0.75
	}
	total += add(comp, 1.25, "Company")

	pay := 0.0
	switch h := j.PayHourly; {
	case h <= 0:
	case h < 15:
		pay = 0.25
	case h < 17:
		pay = 0.5
	case h < 19:
		pay = 0.75
	case h < 22:
		pay = 1.0
	case h < 26:
		pay = 1.25
	case h < 32:
		pay = 1.5
	case h < 40:
		pay = 1.75
	default:
		pay = 2
	}
	total += add(pay, 2, "Pay")

	deg := 0.5
	d := strings.ToLower(j.Degree)
	switch {
	case strings.Contains(d, "no degree"):
		deg = 1
	case strings.Contains(d, "required") && !strings.Contains(d, "not"):
		deg = 0
	}
	total += add(deg, 1, "Degree")

	real := 0.25
	switch {
	case direct:
		real = 1
	case j.FollowURL != "":
		real = 0.75
	}
	real -= 0.5 * float64(j.scamPts)
	if real < 0 {
		real = 0
	}
	total += add(real, 1, "Real")

	fit := 0.0
	if j.Note == "" {
		fit += 0.25
	}
	if !j.Posted.IsZero() && time.Since(j.Posted) < 48*time.Hour {
		fit += 0.25
	}
	if j.Scope == "US-wide" || j.Scope == HomeStateName() {
		fit += 0.25
	}
	total += add(fit, 0.75, "Fit")

	j.Stars = math.Round(total*2) / 2
	if j.Stars > 6 {
		j.Stars = 6
	}
	j.StarWhy = why
}

func fmtPts(p float64) string {
	s := fmt.Sprintf("%.2f", p)
	s = strings.TrimRight(strings.TrimRight(s, "0"), ".")
	return s
}
