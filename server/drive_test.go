package main

import (
	"math"
	"testing"
)

func TestDriveAndRecover(t *testing.T) {
	for id, model := range cars {
		t.Run(id, func(t *testing.T) {
			b := body{}
			for range 600 {
				b.drive(model, controls{throttle: 1})
			}
			if math.Abs(-b.vel.z-model.Speed) > .2 || b.pos.x != 0 {
				t.Fatalf("top speed %v, expected %.2f", b.vel, model.Speed)
			}
			for range 60 {
				b.drive(model, controls{throttle: 1, steer: 1, handbrake: true})
			}
			if b.drifting < .3 || b.vel.length() < 22 || b.yaw >= 0 || b.yaw < -2.4 {
				t.Fatalf("uncontrollable drift: %+v", b)
			}
			for range 60 {
				b.drive(model, controls{throttle: 1})
			}
			if b.drifting > .01 || math.Abs(b.yawRate) > .05 {
				t.Fatal("car did not regain traction on release")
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
	for id, model := range cars {
		b := body{vel: vec{0, -20}}
		handbrake := b
		for range 24 {
			b.drive(model, controls{steer: 1})
			handbrake.drive(model, controls{steer: 1, handbrake: true})
		}
		side := func(car body) float64 { return math.Abs(car.vel.dot(forward(car.yaw).right())) }
		atRelease := side(b)
		braking := b
		for range 30 {
			b.drive(model, controls{})
			braking.drive(model, controls{throttle: -1})
		}
		t.Logf("%s lateral at release %.2f, 0.5 s later %.2f, handbrake %.2f m/s", id, atRelease, side(b), side(handbrake))
		if atRelease < 4 || side(b) < 1.5 || side(handbrake) < atRelease*1.4 || braking.vel.length() >= b.vel.length()*.7 {
			t.Fatalf("%s slide or braking regressed", id)
		}
		for range 360 {
			handbrake.drive(model, controls{throttle: 1, steer: 1, handbrake: true})
		}
		if handbrake.drifting < .6 || handbrake.vel.length() > model.Speed+1 {
			t.Fatalf("%s powerslide lost or unbounded acceleration", id)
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

// An ordinary closed-loop driver must be able to clear every real circuit.
// It receives no extra grip, teleports, checkpoint credit or speed boost.
func TestCircuitsAreDrivable(t *testing.T) {
	for name, track := range tracks {
		for id, model := range cars {
			t.Run(name+"/"+id, func(t *testing.T) {
				r := race{track: track, laps: 1}
				d := racer{body: track.grid(1)}
				d.previous = track.nearest(d.pos).progress
				var input controls
				jumps := 0
				for tick := 0; tick < 60*80; tick++ {
					if tick%3 == 0 {
						speed := d.vel.length()
						n := len(track.segments)
						ahead := (int(d.previous*float64(n)) + 3 + int(speed*.16)) % n
						target := track.segments[ahead].start.sub(d.pos)
						front := forward(d.yaw)
						angle := math.Atan2(target.dot(front.right()), target.dot(front))
						slip := math.Atan2(d.vel.dot(front.right()), d.vel.dot(front))
						input = controls{throttle: clamp((23-speed)*.3, -1, 1), steer: clamp((angle-.6*slip)*2.35-.14*d.steer, -1, 1)}
					}
					d.drive(model, input)
					near := track.project(d.pos, d.previous)
					d.surface(track, near)
					if d.air == dt {
						jumps++
					}
					if d.fall > 0 || d.penaltyMS > 0 {
						t.Fatalf("lost the course at segment %d", near.segment)
					}
					if r.cross(&d, near) {
						if jumps != len(track.Ramps) {
							t.Fatalf("took %d/%d jumps", jumps, len(track.Ramps))
						}
						t.Logf("lap %.2fs", float64(tick)*dt)
						return
					}
				}
				t.Fatalf("failed to complete lap: %+v", d)
			})
		}
	}
}
