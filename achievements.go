package main

import (
	"sort"
	"time"
)

// Achievement is one badge in the app, with progress toward it.
type Achievement struct {
	ID       string    `json:"id"`
	Icon     string    `json:"icon"`
	Name     string    `json:"name"`
	Desc     string    `json:"desc"`
	Goal     int       `json:"goal"`
	Have     int       `json:"have"`
	Unlocked time.Time `json:"unlocked,omitempty"`
}

// Stats are the counters shown at the top of the app.
type Stats struct {
	Today      int `json:"today"`
	Week       int `json:"week"`
	Total      int `json:"total"`
	Streak     int `json:"streak"`   // days in a row with at least one application, up to today or yesterday
	BestDay    int `json:"bestDay"`  // most applications in one day
	Searches   int `json:"searches"` // searches run
	Types      int `json:"types"`    // different job types applied to
	Interviews int `json:"interviews"`
	TopRated   int `json:"topRated"` // applications to jobs rated 5 stars or more
}

func dayKey(t time.Time) string { return t.Local().Format("2006-01-02") }

// ComputeStats works out the counters from the Applied list. Caller holds s.mu.
func (s *Store) ComputeStats(now time.Time) Stats {
	st := Stats{Searches: s.State.Searches}
	perDay := map[string]int{}
	types := map[string]bool{}
	monday := now.Local().Truncate(24 * time.Hour)
	y, m, d := now.Local().Date()
	today := time.Date(y, m, d, 0, 0, 0, 0, now.Location())
	monday = today.AddDate(0, 0, -((int(today.Weekday()) + 6) % 7))
	for _, t := range s.State.Tracker {
		st.Total++
		perDay[dayKey(t.Applied)]++
		if !t.Applied.Before(today) {
			st.Today++
		}
		if !t.Applied.Before(monday) {
			st.Week++
		}
		if t.Job.Category != "" {
			types[t.Job.Category] = true
		}
		if t.Status == "Interview" || t.Status == "Offer" {
			st.Interviews++
		}
		if t.Job.Stars >= 5 {
			st.TopRated++
		}
	}
	st.Types = len(types)
	for _, n := range perDay {
		if n > st.BestDay {
			st.BestDay = n
		}
	}
	// Streak: count back from today (or yesterday, so the streak isn't lost before you apply today).
	day := today
	if perDay[dayKey(day)] == 0 {
		day = day.AddDate(0, 0, -1)
	}
	for perDay[dayKey(day)] > 0 {
		st.Streak++
		day = day.AddDate(0, 0, -1)
	}
	return st
}

var achievementDefs = []struct {
	id, icon, name, desc string
	goal                 int
	have                 func(Stats) int
}{
	{"search1", "🔎", "First Scout", "Run your first search", 1, func(s Stats) int { return s.Searches }},
	{"search10", "🧭", "Regular Scout", "Run 10 searches", 10, func(s Stats) int { return s.Searches }},
	{"search50", "🛰️", "Dedicated Scout", "Run 50 searches", 50, func(s Stats) int { return s.Searches }},
	{"search100", "🏔️", "Master Scout", "Run 100 searches", 100, func(s Stats) int { return s.Searches }},
	{"app1", "🚀", "Shot Taken", "Apply to your first job", 1, func(s Stats) int { return s.Total }},
	{"app5", "✋", "High Five", "Apply to 5 jobs", 5, func(s Stats) int { return s.Total }},
	{"app10", "🔟", "Ten Down", "Apply to 10 jobs", 10, func(s Stats) int { return s.Total }},
	{"app25", "🎯", "Quarter Century", "Apply to 25 jobs", 25, func(s Stats) int { return s.Total }},
	{"app50", "🏅", "Half Hundred", "Apply to 50 jobs", 50, func(s Stats) int { return s.Total }},
	{"app100", "🏆", "Century Club", "Apply to 100 jobs", 100, func(s Stats) int { return s.Total }},
	{"day5", "⚡", "Power Hour", "Apply to 5 jobs in one day", 5, func(s Stats) int { return s.BestDay }},
	{"day10", "🔥", "On Fire", "Apply to 10 jobs in one day", 10, func(s Stats) int { return s.BestDay }},
	{"streak3", "📅", "On a Roll", "Apply on 3 days in a row", 3, func(s Stats) int { return s.Streak }},
	{"streak7", "🗓️", "Week Warrior", "Apply on 7 days in a row", 7, func(s Stats) int { return s.Streak }},
	{"types3", "🌈", "Explorer", "Apply in 3 different job types", 3, func(s Stats) int { return s.Types }},
	{"star5", "⭐", "Aim High", "Apply to a job rated 5 stars or more", 1, func(s Stats) int { return s.TopRated }},
	{"interview1", "🎤", "Got the Call", "Mark an application as Interview", 1, func(s Stats) int { return s.Interviews }},
}

// Achievements lists every badge with progress, and records newly earned ones.
// It returns the badges unlocked by this call. Caller holds s.mu.
func (s *Store) Achievements(now time.Time) (all []Achievement, fresh []Achievement) {
	if s.State.Unlocked == nil {
		s.State.Unlocked = map[string]time.Time{}
	}
	st := s.ComputeStats(now)
	for _, d := range achievementDefs {
		a := Achievement{ID: d.id, Icon: d.icon, Name: d.name, Desc: d.desc, Goal: d.goal, Have: d.have(st)}
		if a.Have > a.Goal {
			a.Have = a.Goal
		}
		if t, ok := s.State.Unlocked[d.id]; ok {
			a.Unlocked = t
		} else if a.Have >= a.Goal {
			a.Unlocked = now
			s.State.Unlocked[d.id] = now
			fresh = append(fresh, a)
		}
		all = append(all, a)
	}
	sort.SliceStable(all, func(i, j int) bool { return !all[i].Unlocked.IsZero() && all[j].Unlocked.IsZero() })
	return all, fresh
}
