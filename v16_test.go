package main

import "testing"

func TestScamCheck(t *testing.T) {
	bad := []struct{ title, desc, company, pay, cat string }{
		{"Data Entry Clerk", "Interview will be on Telegram. We send you a check to buy equipment.", "Acme", "$30/hr", CatData},
		{"Customer Service Rep", "Earn $50/hr, no experience. Contact us on WhatsApp.", "Acme", "$50/hr", CatService},
		{"Data Entry", "Simple typing work, start immediately and get paid", "Remote Jobs Hiring", "$45/hr", CatData},
		{"Package Handler", "Receive packages at home and reship them", "Acme Logistics", "$25/hr", CatLogistics},
		{"Admin Assistant", "Email your resume to hiring.team22@gmail.com. Pay the training fee of $50.", "Acme", "$20/hr", CatData},
	}
	for _, b := range bad {
		if ScamCheck(b.title, b.desc, b.company, b.pay, b.cat) == "" {
			t.Errorf("should flag %q", b.title)
		}
	}
	good := []struct{ title, desc, company, pay, cat string }{
		{"Customer Service Representative", "Answer calls. Pay range $18-$21 per hour. Benefits include 401(k).", "Humana", "$18–$21/hr", CatService},
		{"Senior Data Engineer", "Build pipelines.", "Stripe", "$180,000–$220,000/yr", CatTech},
		{"Claims Specialist", "Review claims. Apply through our careers site.", "Progressive", "$45,000–$55,000/yr", CatInsClaim},
	}
	for _, g := range good {
		if why := ScamCheck(g.title, g.desc, g.company, g.pay, g.cat); why != "" {
			t.Errorf("false alarm on %q: %s", g.title, why)
		}
	}
}

func TestClosed(t *testing.T) {
	if ClosedReason("Sorry, this job is no longer accepting applications.") == "" || ClosedReason("This position has been filled") == "" {
		t.Error("closed not detected")
	}
	if ClosedReason("We are accepting applications on a rolling basis") != "" {
		t.Error("false alarm")
	}
}

func TestCountReasonFresh(t *testing.T) {
	sc := &Scanner{}
	sc.countReason("possible scam: x")
	sc.countReason("closed: y")
	sc.countReason("older than your date range")
	if c := sc.Counts(); c["possible scams"] != 1 || c["closed or expired"] != 1 || c["too old"] != 1 {
		t.Fatal(c)
	}
}

func TestTrustedAndLeftOut(t *testing.T) {
	st := Settings{TrustCompanies: []string{"Acme Remote"}}
	if !trusted(st, " acme remote ") || trusted(st, "Other") || trusted(st, "") {
		t.Fatal("trusted")
	}
	sc := &Scanner{}
	sc.noteLeftOut(Raw{Title: "A"}, "X", "Remotive", "possible scam: chat apps")
	sc.noteLeftOut(Raw{Title: "B"}, "X", "Remotive", "no pay listed")
	sc.noteLeftOut(Raw{Title: "C"}, "X", "Lever", "closed: says x")
	if l := sc.leftOut(); len(l) != 2 || l[1].Title != "C" {
		t.Fatal(l)
	}
}
