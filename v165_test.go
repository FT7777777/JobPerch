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
