package main

import (
	"testing"
	"time"
)

func TestAchievements(t *testing.T) {
	s := &Store{}
	now := time.Date(2026, 12, 13, 15, 0, 0, 0, time.Local)
	s.State.Tracker = map[string]*Tracked{}
	add := func(id string, at time.Time, cat string, stars float64) {
		s.State.Tracker[id] = &Tracked{Job: Job{Category: cat, Stars: stars}, Status: "Applied", Applied: at}
	}
	for i := 0; i < 5; i++ {
		add("t"+string(rune('a'+i)), now.Add(-time.Duration(i)*time.Minute), CatService, 3)
	}
	add("y1", now.AddDate(0, 0, -1), CatData, 5.5)
	add("y2", now.AddDate(0, 0, -2), CatHealth, 4)
	s.State.Searches = 1
	st := s.ComputeStats(now)
	if st.Today != 5 || st.Total != 7 || st.Streak != 3 || st.BestDay != 5 || st.Types != 3 || st.TopRated != 1 {
		t.Fatalf("%+v", st)
	}
	_, fresh := s.Achievements(now)
	got := map[string]bool{}
	for _, a := range fresh {
		got[a.ID] = true
	}
	for _, id := range []string{"search1", "app1", "app5", "day5", "streak3", "types3", "star5"} {
		if !got[id] {
			t.Errorf("missing %s", id)
		}
	}
	if got["app10"] {
		t.Error("app10 too early")
	}
	if _, again := s.Achievements(now); len(again) != 0 {
		t.Error("unlocked twice")
	}
}
