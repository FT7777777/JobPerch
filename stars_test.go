package main

import (
	"testing"
	"time"
)

func TestStars(t *testing.T) {
	best := Job{Saved: true, PayHourly: 26, Degree: "No degree required", Posted: time.Now()}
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
	if mid.Stars < 3 || mid.Stars > 4.5 {
		t.Errorf("mid got %v %v", mid.Stars, mid.StarWhy)
	}
	if best.Stars != float64(int(best.Stars*2))/2 {
		t.Error("not half-star")
	}
}
