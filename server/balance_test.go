package main

import (
	"math"
	"testing"
)

func TestGapWeightAndLimits(t *testing.T) {
	for _, tc := range []struct{ gap, want float64 }{
		{0, 0}, {.004, 0}, {.005, 0}, {.0475, .75}, {.09, 1}, {1.03, 1},
	} {
		if math.Abs(gapWeight(tc.gap)-tc.want) > 1e-12 ||
			math.Abs(gapWeight(-tc.gap)+tc.want) > 1e-12 {
			t.Fatalf("weight for ±%.5f laps", tc.gap)
		}
	}
	for id, base := range cars {
		before := *base
		if tunedCar(base, 0) != base {
			t.Fatal("fixed performance must use the original car")
		}
		for _, tc := range []struct{ assist, speed, grip, turn float64 }{
			{-2, .93, .91, .95}, {-1, .93, .91, .95},
			{.5, 1.07, 1.09, 1.05}, {1, 1.14, 1.18, 1.10}, {2, 1.14, 1.18, 1.10},
		} {
			model := tunedCar(base, tc.assist)
			if math.Abs(model.Speed/base.Speed-tc.speed) > 1e-12 ||
				math.Abs(model.Grip/base.Grip-tc.grip) > 1e-12 ||
				math.Abs(model.Turn/base.Turn-tc.turn) > 1e-12 ||
				model.Mass != before.Mass || model.Accel != before.Accel || *base != before {
				t.Fatalf("bad tune for %s at %.2f: %+v", id, tc.assist, model)
			}
		}
	}
}

func TestAdaptiveField(t *testing.T) {
	r := &race{}
	for i, progress := range []float64{1.1, 1, .9} {
		r.cars[i] = &racer{progress: progress, seat: &seat{id: i + 1, owner: newPeer()}}
	}
	lead, mid, last := r.cars[0], r.cars[1], r.cars[2]
	r.updateBalance()
	if lead.assist != 0 || mid.assist != 0 || last.assist != 0 {
		t.Fatal("fixed race changed")
	}
	r.adaptive = true
	for range 60 {
		r.updateBalance()
	}
	want := 1 - math.Pow(59.0/60.0, 60)
	if math.Abs(lead.assist+want) > 1e-12 || mid.assist != 0 || math.Abs(last.assist-want) > 1e-12 {
		t.Fatalf("1s response across lap boundary: %f, %f, %f", lead.assist, mid.assist, last.assist)
	}
	lead.progress = .899
	mid.progress = .901
	r.updateBalance()
	if lead.assist >= 0 || lead.assist <= -want || last.assist >= want {
		t.Fatal("close race should ease gradually toward even performance")
	}

	lead.progress, lead.finishMS = 2, 120000
	mid.finishMS = -1
	r.updateBalance()
	if lead.assist != 0 || mid.assist != 0 || last.assist <= want*(59.0/60.0) {
		t.Fatal("a finished car remains a benchmark, DNF is excluded")
	}
	lead.seat.owner = nil
	r.updateBalance()
	if last.assist != 0 {
		t.Fatal("a single remaining car has no opponents")
	}
	lead.crew = []*driver{{seat: &seat{id: 4, owner: newPeer()}}}
	r.updateBalance()
	if last.assist <= 0 {
		t.Fatal("a connected teammate keeps the car in the field")
	}
}
