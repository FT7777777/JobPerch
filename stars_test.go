package main

import (
	"testing"
	"time"
)

func TestStars(t *testing.T) {
	best := Job{Saved: true, PayHourly: 34, Degree: "No degree required", Posted: time.Now(), Scope: "US-wide"}
	RateJob(&best, true)
	if best.Stars < 5.5 {
		t.Errorf("best got %v %v", best.Stars, best.StarWhy)
	}
	weak := Job{PayHourly: 14, Degree: "Degree required", scamPts: 2}
	RateJob(&weak, false)
	if weak.Stars > 1.5 {
		t.Errorf("weak got %v %v", weak.Stars, weak.StarWhy)
	}
	mid := Job{FollowURL: "https://x.com", PayHourly: 19, Degree: "Degree not stated", Posted: time.Now().Add(-72 * time.Hour)}
	RateJob(&mid, false)
	typical := Job{Saved: true, PayHourly: 20, Degree: "Degree not stated", Posted: time.Now().Add(-60 * time.Hour), Scope: "US-wide"}
	RateJob(&typical, true)
	if typical.Stars < 3.5 || typical.Stars > 4.5 {
		t.Errorf("typical got %v %v", typical.Stars, typical.StarWhy)
	}
	if mid.Stars < 2.5 || mid.Stars > 4 {
		t.Errorf("mid got %v %v", mid.Stars, mid.StarWhy)
	}
	if best.Stars != float64(int(best.Stars*2))/2 {
		t.Error("not half-star")
	}
}
