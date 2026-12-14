package main

import "testing"

func TestOtherStates(t *testing.T) {
	defer SetHomeState("GA")
	SetHomeState("TX")
	if s, ok := LocationCheck("US-Remote | US-FL | US-MI | US-PA | US-TN | US-TX", true, ""); !ok || s != "5 states (incl. TX)" {
		t.Errorf("TX list: %q %v", s, ok)
	}
	if _, ok := LocationCheck("US-Remote | US-AZ | US-GA | US-FL", true, ""); ok {
		t.Error("list without TX should fail")
	}
	if s, ok := LocationCheck("Remote - Texas", true, ""); !ok || s != "Texas" {
		t.Errorf("Texas only: %q %v", s, ok)
	}
	if TitleExcludesHome("Customer Service Representative - Remote - TX, TN, PA, MI, FL Only") {
		t.Error("TX is in the list")
	}
	if !TitleExcludesHome("Account Executive - Southeast") || TitleExcludesHome("Account Executive - Southwest") || TitleExcludesHome("Customer Service Rep (Texas)") {
		t.Error("regions for TX")
	}
	if StateNote("Only residents of the following states may apply: Texas, Ohio.") != "" {
		t.Error("TX mentioned, no warning")
	}
	if n := StateNote("Only residents of the following states may apply: Georgia, Ohio."); n != "Only some states can apply — check that Texas is eligible" {
		t.Errorf("note %q", n)
	}
	if ShortLocation("US-Remote | US-AZ | US-AR | US-TX | US-GA") != "Remote · 4 states (incl. TX)" {
		t.Error("short")
	}
	SetHomeState("NY")
	if HomeStateName() != "New York" || !TitleExcludesHome("Mid-Atlantic Rep") == true && false {
		t.Error("NY name")
	}
	if TitleExcludesHome("Mid-Atlantic Account Executive") {
		t.Error("NY is in Mid-Atlantic")
	}
	SetHomeState("zz")
	if HomeState() != "GA" {
		t.Error("bad code should fall back to GA")
	}
}
