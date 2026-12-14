package main

import (
	"math"
	"testing"
)

func TestForwardAndReverse(t *testing.T) {
	for id, model := range cars {
		t.Run(id, func(t *testing.T) {
			b := body{}
			for range 600 {
				b.drive(model, controls{throttle: 1})
			}
			if math.Abs(-b.vel.z-model.Speed) > .2 || b.pos.x != 0 {
				t.Fatalf("top speed %v, expected %.2f", b.vel, model.Speed)
			}
			for range 300 {
				b.drive(model, controls{throttle: -1})
			}
			if speed := b.vel.dot(forward(b.yaw)); speed >= -10 || speed < -12.1 {
				t.Fatalf("reverse speed %.2f", speed)
			}
		})
	}
}

func TestIceSlide(t *testing.T) {
	side := func(car body) float64 { return math.Abs(car.vel.dot(forward(car.yaw).right())) }
	for id, model := range cars {
		// Start at 20 m/s, steer for 0.4 s, then compare three ways of
		// recovering from exactly the same slide.
		b := body{vel: vec{0, -20}}
		handbrake := b
		for range 24 {
			b.drive(model, controls{steer: 1})
			handbrake.drive(model, controls{steer: 1, handbrake: true})
		}
		atRelease := side(b)
		braking, counter := b, b
		for range 30 {
			b.drive(model, controls{})
			braking.drive(model, controls{throttle: -1})
			counter.drive(model, controls{steer: -1})
		}
		coasting := side(b)
		if side(counter) > coasting*.25 || braking.vel.length() > b.vel.length()-4 {
			t.Errorf("%s failed to catch the slide, side speed %.2f, braking speed %.2f", id, side(counter), braking.vel.length())
		}
		for range 90 {
			b.drive(model, controls{})
		}
		t.Logf("%s lateral m/s at release %.2f, +0.5 s %.2f, +2 s %.2f, handbrake %.2f", id, atRelease, coasting, side(b), side(handbrake))
		if atRelease < 5 || coasting < 7 || side(b) < 2 || side(handbrake) < atRelease*1.3 {
			t.Errorf("%s lost sideways momentum", id)
		}
	}
}

func TestHandbrakeSpin(t *testing.T) {
	for id, model := range cars {
		for _, direction := range []float64{-1, 1} {
			b := body{vel: vec{0, -model.Speed}}
			var turn, peakDrift, backwards float64
			for range 180 {
				before := b.yaw
				b.drive(model, controls{throttle: 1, steer: direction, handbrake: true})
				turn += direction * (wrap(before-b.yaw+math.Pi, 2*math.Pi) - math.Pi)
				peakDrift = max(peakDrift, b.drifting)
				backwards = max(backwards, -b.vel.dot(forward(b.yaw)))
				if speed := b.vel.length(); speed > model.Speed+1 || speed < 5 {
					t.Fatalf("%s unstable speed %.2f during handbrake spin", id, speed)
				}
			}
			// Heading can swing through reverse while the car keeps sliding
			// faster than the 12 m/s reverse gear can drive it.
			if turn < 2*math.Pi || backwards < 18 || peakDrift < .8 {
				t.Errorf("%s spin %.1f°, peak reverse %.2f m/s, drift %.2f", id, turn*180/math.Pi, backwards, peakDrift)
			}
		}
	}
}

func TestBroadsideScoring(t *testing.T) {
	for _, tc := range []struct {
		name  string
		state body
		want  float64
	}{
		{"sideways", body{vel: vec{15, 0}}, 1},
		{"past sideways", body{vel: vec{-15, 4}}, 1},
		{"straight reverse", body{vel: vec{0, 15}}, 0},
		{"low speed", body{vel: vec{5, 0}}, 0},
		{"stunned", body{vel: vec{15, 0}, stun: .1}, 0},
		{"in flight", body{vel: vec{15, 0}, air: .1, drifting: 1}, 0},
	} {
		tc.state.drive(cars[defaultCar], controls{})
		if tc.state.drifting != tc.want {
			t.Errorf("%s intensity %.2f, want %.2f", tc.name, tc.state.drifting, tc.want)
		}
	}
}

func TestGrassAndFall(t *testing.T) {
	track := tracks[defaultTrack]
	car := cars[defaultCar]
	b := body{pos: vec{track.HalfWidth + 1, -12}, vel: vec{0, -20}}
	b.surface(track, track.nearest(b.pos))
	if !b.offroad || b.fall != 0 || b.pos.x <= track.HalfWidth {
		t.Fatal("grass shoulder must be drivable")
	}
	road := b
	road.offroad = false
	b.drive(car, controls{throttle: 1})
	road.drive(car, controls{throttle: 1})
	if b.vel.length() >= road.vel.length() {
		t.Fatal("grass failed to slow car")
	}
	r := race{phase: "racing", tick: countdownTicks, deadlineMS: 120000, track: track, laps: 1}
	s := seat{id: 1, car: car, owner: newPeer()}
	d := &racer{body: b, seat: &s, gates: 1, previous: .01}
	r.cars[0] = d
	d.pos.x = track.HalfWidth + shoulder + .3
	d.vel.x = 10
	r.step()
	if d.fall <= 0 || d.vel.x <= 0 || d.spin <= 0 || d.crash <= 0 {
		t.Fatal("expected free fall without a barrier")
	}
	for range 60 {
		r.step()
	}
	if d.y >= -6 || d.vy >= -15 || d.gates != 1 || d.penaltyMS != 0 {
		t.Fatalf("incorrect falling state %+v", d)
	}
	for range 24 {
		r.step()
	}
	if d.pos != (vec{}) || d.y != 0 || d.air != 0 || d.fall != 0 || d.penaltyMS != 2000 || d.protect <= .5 {
		t.Fatalf("failed to recover at the start ring %+v", d)
	}
}

func TestLaunchAndLanding(t *testing.T) {
	for id, track := range tracks {
		for _, lip := range track.Ramps {
			for _, speed := range []float64{16, 25, 37.5} {
				ramp := track.segments[lip]
				b := body{pos: ramp.start.sub(ramp.tangent.mul(.1)), vel: ramp.tangent.mul(speed), yaw: math.Atan2(-ramp.tangent.x, -ramp.tangent.z)}
				b.drive(cars[defaultCar], controls{})
				b.surface(track, track.nearest(b.pos))
				if b.air <= 0 || b.vy < 5.5 || b.y != ramp.height {
					t.Fatalf("%s lip %d no launch %.1f %+v", id, lip, speed, b)
				}
				takeoff := b
				peak := 0.0
				for i := 0; i < 120 && b.air > 0; i++ {
					b.drive(cars[defaultCar], controls{throttle: -1})
					b.surface(track, track.nearest(b.pos))
					peak = max(peak, b.y-takeoff.y)
				}
				if b.air != 0 || b.fall != 0 || peak < .65 || b.vel != takeoff.vel || b.y != track.nearest(b.pos).height {
					t.Fatalf("%s lip %d landing failed %.1f %+v", id, lip, speed, b)
				}
			}
		}
	}
}

func TestRamming(t *testing.T) {
	hit := func(massA, massB float64) (body, body) {
		a := body{pos: vec{0, 4}, vel: vec{0, -46}, mass: massA}
		b := body{vel: vec{0, -23}, mass: massB}
		collide(&a, &b)
		if a.hits != 1 || b.hits != 0 || a.crash <= 0 || b.crash <= 0 || b.stun <= a.stun ||
			b.vel.z >= a.vel.z || b.pos.sub(a.pos).length() < 4.099 {
			t.Fatalf("bad rear impact: %+v / %+v", a, b)
		}
		return a, b
	}
	heavy, small := hit(1.4, .75)
	light, large := hit(.75, 1.4)
	if heavy.vel.z >= light.vel.z || math.Abs(small.spin) <= math.Abs(large.spin) {
		t.Fatal("mass advantage lost")
	}
	// Repeat contact during cooldown separates bodies without a stun loop.
	heavy.pos, heavy.vel = vec{2, 0}, vec{-25, 0}
	small.pos, small.vel = vec{}, vec{}
	collide(&heavy, &small)
	if heavy.hits != 1 || small.hits != 0 || heavy.vel.x <= small.vel.x {
		t.Fatal("bad recovery impulse")
	}
	a := body{mass: 1}
	b := body{mass: 1}
	a.y = 2
	collide(&a, &b)
	if a.pos != b.pos {
		t.Fatal("airborne car collided with car underneath")
	}
	a.y = 0
	a.protect = 1.25
	collide(&a, &b)
	if a.pos != b.pos {
		t.Fatal("spawn struck a passing car")
	}
	a.protect = 0
	collide(&a, &b)
	if a.pos.sub(b.pos).length() < 2 {
		t.Fatal("coincident spawns stayed interlocked")
	}
}

// Preview the upcoming curve and brake before turning. The target sits
// farther down the road at speed, and steering accounts for sideways slip.
func testDriver(d *racer, track *circuit) controls {
	speed := d.vel.length()
	n := len(track.segments)
	at := d.previous * float64(n)
	look := at + 2.6 + speed*.44
	segment := track.segments[int(look)%n]
	target := segment.start.add(segment.delta.mul(look - math.Floor(look))).sub(d.pos)
	front := forward(d.yaw)
	heading := math.Atan2(target.dot(front.right()), target.dot(front))
	slip := 0.0
	if speed > 1 {
		slip = math.Atan2(d.vel.dot(front.right()), d.vel.dot(front))
	}

	// Estimate curvature from two road tangents six samples apart.
	i := int(at + speed*.22)
	a, b := track.segments[i%n], track.segments[(i+6)%n]
	distance := b.start.sub(a.start).length()
	bend := math.Abs(math.Atan2(b.tangent.dot(a.tangent.right()), b.tangent.dot(a.tangent))) / distance
	goal := min(20, math.Sqrt(4.1/max(.001, bend)))
	return controls{
		steer:    clamp((heading-.65*slip)*2.3-.12*d.steer, -1, 1),
		throttle: clamp((goal-speed)*.55+.1, -1, 1),
	}
}

// Exercise the server's normal tick, gate, gravity and recovery code.
// The driver only updates controls at the client's 20 Hz send rate.
func TestCircuitsAreDrivable(t *testing.T) {
	for name, track := range tracks {
		for id, model := range cars {
			t.Run(name+"/"+id, func(t *testing.T) {
				r := race{track: track, laps: 1, phase: "racing", tick: countdownTicks, deadlineMS: 120000}
				s := seat{id: 1, owner: newPeer(), car: model}
				d := &racer{body: track.grid(1), seat: &s}
				d.previous = track.nearest(d.pos).progress
				r.cars[0] = d
				jumps := 0
				for tick := 0; tick < 80*60 && d.finishMS == 0; tick++ {
					if r.tick%3 == 0 {
						d.input, d.lastInput = testDriver(d, track), r.tick
					}
					r.step()
					if d.air == dt {
						jumps++
					}
					if d.fall > 0 || d.penaltyMS > 0 {
						t.Fatalf("lost the course at gate %d, tick %d", d.gates, r.tick)
					}
				}
				if d.finishMS <= 0 || d.progress != 1 || jumps != len(track.Ramps) {
					t.Fatalf("time %d ms, progress %.3f, took %d/%d jumps", d.finishMS, d.progress, jumps, len(track.Ramps))
				}
				t.Logf("lap %.2fs, %d drift points", float64(d.finishMS)/1000, int(d.points))
			})
		}
	}
}
