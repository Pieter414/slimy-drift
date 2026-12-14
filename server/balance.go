package main

import "math"

// Compare verified distance around the course, including completed laps.
// A finish counts as the finish line. A DNF or a car with no connected
// drivers cannot slow the rest of the field. See client/driving/balance.gd.
func (r *race) updateBalance() {
	if !r.adaptive {
		return
	}
	var field [maxPlayers]*racer
	n := 0
	for _, d := range r.cars {
		if d == nil {
			continue
		}
		if d.finishMS < 0 || !d.online() {
			d.assist = 0
			continue
		}
		field[n] = d
		n++
	}
	for _, d := range field[:n] {
		if d.finishMS != 0 || n < 2 {
			d.assist = 0
			continue
		}
		target := 0.0
		for _, other := range field[:n] {
			if other != d {
				target += gapWeight(other.progress - d.progress)
			}
		}
		// A roughly one-second response avoids instant changes on a pass.
		d.assist += (target/float64(n-1) - d.assist) / 60
	}
}

func gapWeight(gap float64) float64 {
	// Leave bumper-to-bumper battles alone. Full effect at 9% of a lap.
	x := clamp((math.Abs(gap)-.005)/.085, 0, 1)
	return math.Copysign(x*(2-x), gap)
}

func tunedCar(base *carSpec, assist float64) *carSpec {
	if assist == 0 {
		return base
	}
	s := *base
	strength := clamp(assist, -1, 1)
	if strength < 0 {
		strength *= .5
	}
	s.Speed *= 1 + .14*strength
	s.Grip *= 1 + .18*strength
	s.Turn *= 1 + .10*strength
	return &s
}
