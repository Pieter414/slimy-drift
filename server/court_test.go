package main

import "testing"

func TestCrashCourt(t *testing.T) {
	r := setupEvent(t, "", classic, 3)
	a, b, c := r.race.order[0], r.race.order[1], r.race.order[2]
	r.race.nominate(a, b, 2)
	if r.race.court != nil {
		t.Fatal("tiny tap")
	}
	r.race.nominate(a, b, 9)
	r.race.tick += 60
	r.race.nominate(c, a, 22)
	r.race.nominate(a, b, 15)
	report := r.race.court
	if report.Left != c.seat.id || report.Right != a.seat.id || report.At != 1000 {
		t.Fatalf("incident %+v", report)
	}
	r.judge(a.seat, "left")
	if report.Voted != 0 {
		t.Fatal("early vote")
	}
	r.race.phase = "results"
	r.judge(a.seat, "left")
	r.judge(a.seat, "right")
	r.judge(b.seat, "neither")
	if report.Votes != [3]int{1, 0, 1} || report.Voted != 3 {
		t.Fatal("votes", report)
	}
	for _, cue := range []string{"left", "right", "neither", "nonsense"} {
		_, code := decode([]byte(`{"type":"judge","v":8,"cue":"` + cue + `"}`))
		if (code == "") != (cue != "nonsense") {
			t.Fatal(cue)
		}
	}
	if reason := r.action(a.seat, command{Type: "rematch"}); reason != "" || r.race != nil {
		t.Fatal("reset", reason)
	}
	r.judge(c.seat, "right")
	if report.Votes != [3]int{1, 0, 1} {
		t.Fatal("late vote")
	}
}
