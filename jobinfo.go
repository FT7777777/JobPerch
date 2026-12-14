package main

import (
	"regexp"
	"strings"
)

var jobTypeRes = []struct {
	name string
	re   *regexp.Regexp
}{
	{"Part-time", regexp.MustCompile(`(?i)\bpart[- ]?time\b`)},
	{"Seasonal", regexp.MustCompile(`(?i)\bseasonal\b`)},
	{"Temporary", regexp.MustCompile(`(?i)\b(temporary|temp[- ]to[- ]hire|temp role|temp position)\b`)},
	{"Contract", regexp.MustCompile(`(?i)\b(contract(or)?|1099|freelance|independent contractor)\b`)},
	{"Internship", regexp.MustCompile(`(?i)\bintern(ship)?\b`)},
	{"Full-time", regexp.MustCompile(`(?i)\bfull[- ]?time\b`)},
}

// JobTypeOf reads the kind of job from the title first, then the description.
func JobTypeOf(title, desc string) string {
	for _, t := range jobTypeRes {
		if t.re.MatchString(title) {
			return t.name
		}
	}
	d := desc
	if len(d) > 4000 {
		d = d[:4000]
	}
	// In descriptions, an explicit "employment type" line wins; otherwise the first type mentioned.
	if m := regexp.MustCompile(`(?i)(employment|job|position|worker) type\W{0,5}([a-z -]{3,30})`).FindStringSubmatch(d); m != nil {
		for _, t := range jobTypeRes {
			if t.re.MatchString(m[2]) {
				return t.name
			}
		}
	}
	best, at := "", len(d)+1
	for _, t := range jobTypeRes {
		if loc := t.re.FindStringIndex(d); loc != nil && loc[0] < at {
			if t.name == "Contract" && regexp.MustCompile(`(?i)contract(s|ual)? (management|review|negotiation|language|administration)`).MatchString(d[loc[0]:min(len(d), loc[0]+40)]) {
				continue
			}
			best, at = t.name, loc[0]
		}
	}
	return best
}

// ApplyMinutes is a rough guide to how long an application takes on each hiring system.
func ApplyMinutes(ats string) int {
	switch ats {
	case "Workday", "Oracle":
		return 25 // usually needs an account and retyping your work history
	case "iCIMS", "Phenom", "Radancy":
		return 20
	case "UKG", "Eightfold", "Jobvite":
		return 15
	case "SmartRecruiters", "Paylocity":
		return 10
	case "Greenhouse", "BambooHR", "Rippling", "Workable":
		return 8
	case "Lever", "Ashby", "Breezy", "Recruitee":
		return 6
	}
	return 0
}

// SummaryOf gives the first sentence or two of the description.
func SummaryOf(snippet string) string {
	s := strings.TrimSpace(strings.TrimSuffix(snippet, " …"))
	if s == "" {
		return ""
	}
	r := []rune(s)
	if len(r) <= 180 {
		return s
	}
	cut := string(r[:180])
	if i := strings.LastIndex(cut, ". "); i > 40 {
		return cut[:i+1]
	}
	if i := strings.LastIndex(cut, " "); i > 100 {
		return cut[:i] + "…"
	}
	return cut + "…"
}
