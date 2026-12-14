package main

import "testing"

func TestJobInfo(t *testing.T) {
	cases := map[string]string{
		"Customer Service Representative (Part-Time)|":                    "Part-time",
		"Data Entry Clerk|Employment Type: Full time. Benefits included.": "Full-time",
		"Claims Specialist|This is a 6 month contract role.":              "Contract",
		"Paralegal|Experience with contract review required. Full-time.":  "Full-time",
		"Seasonal Tax Associate|":                                         "Seasonal",
		"Help Desk|":                                                      "",
	}
	for in, want := range cases {
		var title, desc string
		for i := 0; i < len(in); i++ {
			if in[i] == '|' {
				title, desc = in[:i], in[i+1:]
			}
		}
		if got := JobTypeOf(title, desc); got != want {
			t.Errorf("%q: got %q want %q", in, got, want)
		}
	}
	if ApplyMinutes("Workday") != 25 || ApplyMinutes("Lever") != 6 || ApplyMinutes("Remotive") != 0 {
		t.Error("minutes")
	}
	if s := SummaryOf("You will answer member calls about benefits and claims. You will document every call in our system and follow up on open issues within two business days, working closely with the team."); s != "You will answer member calls about benefits and claims." {
		t.Errorf("summary %q", s)
	}
}
