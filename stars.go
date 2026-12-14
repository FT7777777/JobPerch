package main

import (
	"fmt"
	"math"
	"strings"
	"time"
)

// RateJob gives a job 0–6 stars from five things that matter when picking where to apply:
//
//	Company (up to 1.5): one of your companies, or a real employer with its own careers page
//	Pay     (up to 1.5): higher hourly-equivalent pay scores higher; no pay scores 0
//	Degree  (up to 1):   no degree needed scores highest
//	Real    (up to 1.5): listed on the company's own hiring site beats a job board; warning signs cost stars
//	Fit     (up to 0.5): open to Georgia without a state warning, and posted in the last 2 days
func RateJob(j *Job, direct bool) {
	var why []string
	add := func(pts float64, label string) float64 {
		why = append(why, fmt.Sprintf("%s: %s", label, fmtPts(pts)))
		return pts
	}
	total := 0.0

	// Company reputation
	comp := 0.25
	switch {
	case j.Saved:
		comp = 1.5
	case j.FollowURL != "":
		comp = 1.0
	case direct:
		comp = 1.25
	}
	total += add(comp, "Company")

	// Pay
	pay := 0.0
	switch h := j.PayHourly; {
	case h <= 0:
	case h < 15:
		pay = 0.25
	case h < 17:
		pay = 0.5
	case h < 20:
		pay = 0.75
	case h < 25:
		pay = 1.0
	case h < 35:
		pay = 1.25
	default:
		pay = 1.5
	}
	total += add(pay, "Pay")

	// Degree
	deg := 0.75
	d := strings.ToLower(j.Degree)
	switch {
	case strings.Contains(d, "no degree"):
		deg = 1
	case strings.Contains(d, "required") && !strings.Contains(d, "not"):
		deg = 0
	case strings.Contains(d, "preferred"), strings.Contains(d, "or experience"):
		deg = 0.5
	}
	total += add(deg, "Degree")

	// Realness
	real := 0.5
	switch {
	case direct:
		real = 1.5
	case j.FollowURL != "":
		real = 1.0
	}
	real -= 0.5 * float64(j.scamPts)
	if real < 0 {
		real = 0
	}
	total += add(real, "Real")

	// Fit
	fit := 0.0
	if j.Note == "" {
		fit += 0.25
	}
	if !j.Posted.IsZero() && time.Since(j.Posted) < 48*time.Hour {
		fit += 0.25
	}
	total += add(fit, "Fit")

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
