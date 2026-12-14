package main

import "testing"

func TestTeleperformanceListings(t *testing.T) {
	if got := CleanTitle("Job Posting Title Remote --- Automotive Customer Service Representative"); got != "Automotive Customer Service Representative (Remote)" {
		t.Errorf("clean: %q", got)
	}
	if got := CleanTitle("Job Posting Title Customer Service Representative - Remote"); got != "Customer Service Representative - Remote" {
		t.Errorf("clean2: %q", got)
	}
	if got := CleanTitle("Senior Analyst"); got != "Senior Analyst" {
		t.Errorf("clean3: %q", got)
	}
	if !TitleExcludesGeorgia("Healthcare Customer Service Representative - Remote - TX, TN, PA, MI, FL Only") {
		t.Error("should exclude")
	}
	if TitleExcludesGeorgia("Customer Service Rep - GA, FL, TX Only") || TitleExcludesGeorgia("Customer Service Representative - Remote") || TitleExcludesGeorgia("Bilingual Only Spanish Agent") {
		t.Error("false exclude")
	}
	if _, ok := LocationCheck("US-Remote | US-FL | US-MI | US-PA | US-TN | US-TX", true, ""); ok {
		t.Error("state list without GA should fail")
	}
	if s, ok := LocationCheck("US-Remote | US-AZ | US-AR | US-GA | US-FL", true, ""); !ok || s == "" {
		t.Error("state list with GA should pass")
	}
	if got := ShortLocation("US-Remote | US-AZ | US-AR | US-CT | US-DE | US-FL | US-GA | US-IN"); got != "Remote · 7 states (incl. GA)" {
		t.Errorf("short: %q", got)
	}
	if got := ShortLocation("Remote - US"); got != "Remote - US" {
		t.Errorf("short2: %q", got)
	}
}

func TestTerritoriesAndPay(t *testing.T) {
	ex := []string{"FACTS Account Executive- Florida", "Mid-Atlantic Account Executive", "Customer Service Rep (Texas)", "Account Manager - Pacific Northwest", "Customer Service Representative - Remote - TX"}
	for _, x := range ex {
		if !TitleExcludesGeorgia(x) {
			t.Errorf("should exclude %q", x)
		}
	}
	ok := []string{"Southeast Account Executive", "Customer Service Representative - Remote", "Account Executive - Georgia", "IT Support Specialist - Remote", "Customer Success LATAM", "Bilingual Customer Care Representative - Remote", "Help Desk Technician (Tier 3)", "Strategy & Operations Associate (Rotational)", "Territory Manager - Atlanta, GA / Florida"}
	for _, x := range ok {
		if TitleExcludesGeorgia(x) {
			t.Errorf("false exclude %q", x)
		}
	}
	if !UnrealisticPay("$75,000–$950,000/yr") || UnrealisticPay("$80,000–$140,000/yr") || UnrealisticPay("$18–$25/hr") || UnrealisticPay("$35/hr") {
		t.Error("pay")
	}
	if ScamCheck("Remote Data Entry Assistant - U.S Candidate Only", "Data entry work.", "Copperhead Grille", "$75,000–$950,000/yr", CatData) == "" {
		t.Error("Copperhead not flagged")
	}
}

func TestEntryLevelBait(t *testing.T) {
	if ScamCheck("Entry-Level Data Entry Clerk$45 per Hour", "Type data.", "Victory Staffing", "$45–$55/hr", CatData) == "" {
		t.Error("Victory Staffing not flagged")
	}
	ok := []struct{ title, pay, cat string }{
		{"Data Entry Clerk Remote", "$18–$22/hr", CatData},
		{"Medical Billing Specialist", "$20–$25/hr", CatHealth},
		{"Bilingual Customer Care Representative", "$18/hr", CatService},
		{"Remote Office Assistant", "$35/hr", CatData},
	}
	for _, o := range ok {
		if why := ScamCheck(o.title, "Normal job.", "Acme Health", o.pay, o.cat); why != "" {
			t.Errorf("%s flagged: %s", o.title, why)
		}
	}
}
