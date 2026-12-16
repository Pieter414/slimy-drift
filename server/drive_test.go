package main

import (
	"maps"
	"math"
	"testing"
)

// Reversed courses have their own launch ramps and landing geometry.
// Exercise both directions against the same driving and physics criteria.
func allRoutes() map[string]*circuit {
	routes := maps.Clone(tracks)
	for id, track := range reverseTracks {
		routes[id+"/reverse"] = track
	}
	return routes
}

func TestForwardAndReverse(t *testing.T) {
	for id, model := range cars {
		t.Run(id, func(t *testing.T) {
			b := body{}
			for range 60 {
				b.drive(model, controls{throttle: 1})
			}
			if math.Abs(-b.vel.z-model.Accel) > .1 {
				t.Fatalf("speed after 1s %.2f, expected %.2f", -b.vel.z, model.Accel)
			}
			for range 19 * 60 {
				b.drive(model, controls{throttle: 1})
			}
			if math.Abs(-b.vel.z-model.Speed) > .2 || b.pos.x != 0 {
				t.Fatalf("top speed %v, expected %.2f", b.vel, model.Speed)
			}
			for range 10 * 60 {
				b.drive(model, controls{throttle: -1})
			}
			if speed := b.vel.dot(forward(b.yaw)); speed >= -10 || speed < -12.1 {
				t.Fatalf("reverse speed %.2f", speed)
			}
		})
	}
}

func TestRoadGravity(t *testing.T) {
	for name, track := range allRoutes() {
		for i, road := range track.segments {
			artificial := false
			for j, start := range track.RampStarts {
				if i >= start && i < track.Landings[j] {
					artificial = true
					break
				}
			}
			if artificial || road.rise == 0 {
				if road.roadAccel != 0 {
					t.Fatalf("%s segment %d: gravity on flat road, ramp or gap", name, i)
				}
				continue
			}
			if road.roadAccel*road.rise >= 0 || math.Abs(road.roadAccel) > .7 {
				t.Fatalf("%s segment %d: unexpected acceleration %.3f for grade %.3f", name, i, road.roadAccel, road.slope)
			}
			pos := road.start.add(road.delta.mul(.5))
			near := track.project(pos, float64(i)/float64(len(track.segments)))
			// Rotating or reversing the car must not change the direction of gravity.
			for _, speed := range []float64{-10, 0, 10} {
				vel := road.tangent.mul(speed)
				b := body{pos: pos, lastPos: pos, vel: vel, yaw: speed}
				b.surface(track, near)
				angle := math.Atan(road.slope)
				want := -roadGravity * math.Sin(angle) * math.Cos(angle) * dt
				if speed == 0 {
					want = 0
				}
				if b.vel.sub(vel.add(road.tangent.mul(want))).length() > 1e-10 ||
					math.Abs(b.vy-b.vel.dot(road.tangent)*road.slope) > 1e-10 {
					t.Fatalf("%s segment %d: speed %.1f, got %v, expected change %.6f along the road", name, i, speed, b.vel, want)
				}
			}
			flight := body{pos: pos, lastPos: pos, vel: road.tangent, air: dt, y: near.height + 5}
			flight.surface(track, near)
			if flight.vel != road.tangent || flight.vy != -gravity*dt {
				t.Fatalf("%s segment %d: road grade affected flight", name, i)
			}
		}
	}
}

func TestBrakingDoesNotPowerAChangeOfDirection(t *testing.T) {
	for name, car := range cars {
		for _, sign := range []float64{-1, 1} {
			b := body{vel: vec{0, sign * 20}}
			b.drive(car, controls{throttle: sign})
			if !b.braking || b.vel.length() > 20-brake*dt {
				t.Errorf("%s delayed braking at %.2f m/s", name, b.vel.z)
			}
			b = body{vel: vec{18, sign * .05}}
			b.drive(car, controls{throttle: sign})
			if b.vel.z != 0 || !b.braking {
				t.Errorf("%s braking pushed through zero during spin, speed %.3f", name, b.vel.z)
			}
		}
		b := body{vel: vec{18, .25}}
		b.drive(car, controls{throttle: -1})
		if b.vel.z > .25 {
			t.Errorf("%s powered reverse at %.2f m/s during spin", name, b.vel.length())
		}
	}
}

func TestHandbrakeUnderPower(t *testing.T) {
	// Compare the same flat, straight second at 72 km/h for every stock car.
	var gas, drift, lift float64
	for id, model := range cars {
		a := body{vel: vec{0, -20}}
		b, c := a, a
		for range 60 {
			a.drive(model, controls{throttle: 1})
			b.drive(model, controls{throttle: 1, handbrake: true})
			c.drive(model, controls{handbrake: true})
		}
		gas += -a.vel.z
		drift += -b.vel.z
		lift += -c.vel.z
		if !b.braking || -b.vel.z >= 19 || -b.vel.z <= -c.vel.z || -a.vel.z < 21 {
			t.Errorf("%s speeds in m/s: gas %.2f, gas + handbrake %.2f, handbrake %.2f", id, -a.vel.z, -b.vel.z, -c.vel.z)
		}
		before := -b.vel.z
		b.drive(model, controls{throttle: 1})
		if b.braking || -b.vel.z <= before {
			t.Errorf("%s handbrake stayed on after release", id)
		}
	}
	factor := 3.6 / float64(len(cars))
	t.Logf("mean km/h after 1 s, %d cars: gas %.1f, gas + handbrake %.1f, handbrake %.1f", len(cars), gas*factor, drift*factor, lift*factor)
}

func TestHandbrakeStopAndFlight(t *testing.T) {
	for id, model := range cars {
		for _, sign := range []float64{-1, 1} {
			in := controls{throttle: sign, handbrake: true}
			b := body{vel: vec{0, -sign * 0.1}}
			for i := range 60 {
				before := b.vel.length()
				b.drive(model, in)
				if b.vel.length() > before || b.vel.z*sign > 0 || !b.braking || i == 59 && b.vel != (vec{}) {
					t.Fatalf("%s crept with locked wheels, throttle %.0f: %v", id, sign, b.vel)
				}
			}
			b.vel.z = -sign * 10
			b.air = 0.8
			b.drive(model, in)
			if b.braking || b.vel.z != -sign*10 {
				t.Fatalf("%s brakes affected a jump", id)
			}
			b.air = 0
			b.drive(model, in)
			if !b.braking || b.vel.length() >= 10 || b.vel.z*sign >= 0 {
				t.Fatalf("%s failed to slow after landing: %v", id, b.vel)
			}
		}
	}
}

func TestDriftTapVersusHold(t *testing.T) {
	// Check travel speed, not just the component along a rotating chassis.
	for id, model := range cars {
		for _, steer := range []float64{-1, -.6, .6, 1} {
			hold := body{vel: vec{0, -20}}
			tap := hold
			for tick := range 60 {
				hold.drive(model, controls{throttle: 1, steer: steer, handbrake: true})
				tap.drive(model, controls{throttle: 1, steer: steer, handbrake: tick < 7})
			}
			if hold.vel.length() >= 20 || hold.vel.length() >= tap.vel.length() || hold.drifting < .8 {
				t.Errorf("%s steer %.1f: hold %.2f m/s, tap %.2f m/s, drift %.2f",
					id, steer, hold.vel.length(), tap.vel.length(), hold.drifting)
			}
		}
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
	r := race{phase: "racing", tick: greenTick, deadlineMS: lapTimeMS, track: track, laps: 1}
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
	if d.y >= -6 || d.vy >= -15 || d.gates != 1 || d.recoveries != 0 {
		t.Fatalf("incorrect falling state %+v", d)
	}
	for range 24 {
		r.step()
	}
	if d.pos != (vec{}) || d.y != 0 || d.air != 0 || d.fall != 0 || d.recoveries != 1 || d.protect <= .5 {
		t.Fatalf("failed to recover at the start ring %+v", d)
	}
}

func approach(ramp segment, speed float64) body {
	return body{
		pos: ramp.start.sub(ramp.tangent.mul(.1)), y: ramp.height,
		vel: ramp.tangent.mul(speed), yaw: math.Atan2(-ramp.tangent.x, -ramp.tangent.z),
	}
}

func TestLaunchAndLanding(t *testing.T) {
	for id, track := range allRoutes() {
		for index, lip := range track.Ramps {
			for _, speed := range []float64{21, 25, 37.5, 45} {
				ramp := track.segments[lip]
				b := approach(ramp, speed)
				b.drive(cars[defaultCar], controls{})
				near := track.nearest(b.pos)
				if near.segment != lip {
					t.Fatalf("expected to clear the lip in one tick, segment %d", near.segment)
				}
				before := b.vel
				b.surface(track, near)
				if b.vel != before {
					t.Errorf("%s lip %d accelerated a fast approach", id, lip)
				}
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
				landing := track.nearest(b.pos)
				if b.air != 0 || b.fall != 0 || peak < .65 || b.vel != takeoff.vel || b.y != landing.height ||
					landing.segment < track.Landings[index] {
					t.Fatalf("%s lip %d landing failed %.1f %+v", id, lip, speed, b)
				}
			}
		}
	}
}

func TestTakeoffAssist(t *testing.T) {
	for name, track := range allRoutes() {
		for i, lip := range track.Ramps {
			ramp := track.segments[lip]
			bank := track.segments[track.Landings[i]]
			span := bank.start.sub(ramp.start).length()
			for id, model := range cars {
				// Deliberately approach below the unassisted distance.
				// The truck would still fall short with a hatchback's boost.
				deficit := 1.0
				if id == "bison" {
					deficit = 2.2
				}
				b := approach(ramp, span-deficit)
				b.drive(model, controls{})
				incoming := b.vel
				b.surface(track, track.nearest(b.pos))
				change := b.vel.sub(incoming)
				if b.air == 0 || change.length() <= deficit || change.length() > 2.701 ||
					math.Abs(change.dot(ramp.tangent.right())) > .00001 {
					t.Fatalf("%s/%s lip %d invalid boost %+v", name, id, lip, change)
				}
				takeoff := b.vel
				for tick := 0; tick < 120 && b.air > 0; tick++ {
					b.drive(model, controls{throttle: 1})
					b.surface(track, track.nearest(b.pos))
				}
				if b.air != 0 || b.fall != 0 || b.vel != takeoff || track.nearest(b.pos).segment < track.Landings[i] {
					t.Fatalf("%s/%s lip %d assisted landing failed", name, id, lip)
				}
			}
			slow := approach(ramp, 10)
			for tick := 0; tick < 90 && slow.fall == 0; tick++ {
				slow.drive(cars["bison"], controls{})
				slow.surface(track, track.nearest(slow.pos))
			}
			if slow.fall == 0 {
				t.Errorf("%s lip %d truck cleared a gap at crawling speed", name, lip)
			}
		}
	}
}

func TestShortJumpsFallAndRecover(t *testing.T) {
	for id, track := range allRoutes() {
		for index, lip := range track.Ramps {
			landing := track.segments[track.Landings[index]]
			stride := len(track.segments) / gateCount
			last := lip / stride
			start := track.segments[last*stride]
			r := race{phase: "racing", tick: greenTick, deadlineMS: lapTimeMS, track: track, laps: 1}
			d := &racer{
				body: approach(track.segments[lip], 10), gates: last + 1,
				seat: &seat{id: 1, car: cars[defaultCar], owner: newPeer()},
			}
			d.previous = track.nearest(d.pos).progress
			r.cars[0] = d
			r.step()
			if d.air <= 0 || d.fall != 0 || d.vy != 5.5 {
				t.Fatalf("%s lip %d, slow approach must still launch", id, lip)
			}
			for tick := 0; tick < 90 && d.fall == 0; tick++ {
				r.step()
			}
			if d.fall == 0 || d.y > landing.height || d.vy >= 0 || d.crash != 1 || d.spin == 0 {
				t.Fatalf("%s lip %d, expected a tumble below the bank %+v", id, lip, d)
			}
			ricochet := false
			for tick := 0; tick < 90 && d.recoveries == 0; tick++ {
				if d.fall == 0 || d.pos.sub(landing.start).dot(landing.tangent) > 0 || d.gates != last+1 {
					t.Fatalf("%s lip %d, fell through cliff or advanced a gate", id, lip)
				}
				ricochet = ricochet || d.vel.dot(landing.tangent) < 0
				r.step()
				if float64(tick+2)*dt < fallTime && d.recoveries != 0 {
					t.Fatalf("%s lip %d, restored too early", id, lip)
				}
			}
			if !ricochet || d.pos != start.start || d.y != start.height || d.air != 0 || d.fall != 0 ||
				d.gates != last+1 || d.recoveries != 1 || d.protect != 1.25 {
				t.Fatalf("%s lip %d, failed to recover at ring %d %+v", id, lip, last, d)
			}
		}
	}
}

func TestGapHasNoSurface(t *testing.T) {
	track := tracks[defaultTrack]
	lip := track.segments[track.Ramps[0]]
	bank := track.segments[track.Landings[0]]
	for _, tc := range []struct {
		name          string
		edge          segment
		speed, offset float64
	}{
		{"crawl", lip, 1, 0},
		{"left grass", lip, 25, -track.HalfWidth - 1},
		{"right grass", lip, 25, track.HalfWidth + 1},
		{"reverse", bank, -10, 0},
	} {
		b := approach(tc.edge, tc.speed)
		b.pos = tc.edge.start.add(tc.edge.tangent.right().mul(tc.offset))
		b.drive(cars[defaultCar], controls{})
		b.surface(track, track.nearest(b.pos))
		if b.fall <= 0 || b.y != tc.edge.height || b.offroad {
			t.Errorf("%s could drive on missing road %+v", tc.name, b)
		}
	}

	// Both cars finish the step lower than the bank. Only the car which
	// was high enough at the crossing may land.
	for _, clear := range []bool{false, true} {
		height := bank.height + .04
		if clear {
			height += .10
		}
		b := body{pos: bank.start.sub(bank.tangent.mul(.15)), vel: bank.tangent.mul(18), air: 1, y: height, vy: -12}
		b.drive(cars[defaultCar], controls{})
		b.surface(track, track.nearest(b.pos))
		if clear && (b.air != 0 || b.y != bank.height) || !clear && (b.fall == 0 || b.y >= bank.height) {
			t.Errorf("bank crossing clear=%t %+v", clear, b)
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

func angle(a, b vec) float64 {
	return math.Atan2(b.dot(a.right()), b.dot(a))
}

// Aim for a steady turn rate on ice. Plan speeds in both directions so
// the driver slows down before a corner and accelerates gradually out of
// it. Each pass wraps the track twice to handle the start/finish seam.
func testSpeedPlan(track *circuit) []float64 {
	n := len(track.segments)
	limits := make([]float64, n)
	const spacing = 2.8 // meters between centerline samples
	for i, s := range track.segments {
		a := s.start.sub(track.segments[(i+n-3)%n].start)
		b := track.segments[(i+3)%n].start.sub(s.start)
		curvature := math.Abs(angle(a, b)) / (3 * spacing)
		speed := max(.24/max(.001, curvature), 4.5)
		// Leave cornering margin on a descent. Apply the straight-line
		// limit last so the driver can carry speed on an open downhill.
		limits[(i+n-5)%n] = min(23*23, speed*speed*clamp(1-s.roadAccel, .4, 1))
	}
	// Squared speed changes by 2ad under constant acceleration.
	for j := range 2 * n {
		i := j % n
		limits[(i+1)%n] = min(limits[(i+1)%n], limits[i]+2*4*spacing)
	}
	for j := 2*n - 1; j >= 0; j-- {
		i := j % n
		limits[i] = min(limits[i], limits[(i+1)%n]+2*8*spacing)
		for k, lip := range track.Ramps {
			if i <= track.Landings[k] {
				// Commit to the jump early, leaving room for weaker engines.
				distance := float64(max(0, lip-i)) * spacing
				limits[i] = max(limits[i], 23*23-2*3.6*distance)
			}
		}
	}
	for i := range limits {
		limits[i] = math.Sqrt(limits[i])
	}
	return limits
}

func testDriver(d *racer, track *circuit, limits []float64) controls {
	speed := d.vel.length()
	n := len(track.segments)
	at := d.previous * float64(n)
	i := int(at)
	goal := limits[i] + (limits[(i+1)%n]-limits[i])*(at-float64(i))
	look := at + (8+speed*1.3)/2.8
	segment := track.segments[int(look)%n]
	target := segment.start.add(segment.delta.mul(look - math.Floor(look))).sub(d.pos)
	front := forward(d.yaw)
	if speed < 3 {
		return controls{throttle: 1, steer: clamp(angle(front, target)*2.1, -1, 1)}
	}

	// Turn the velocity vector toward the target. Angle the nose into
	// the slide to power through bends, then straighten it under braking.
	curvature := 2 * math.Sin(angle(d.vel, target)) / max(3, target.length())
	lateral := curvature * speed * speed
	slip := angle(d.vel, front)
	accel := d.seat.car.Accel
	along := clamp((goal-speed)*3.75, -brake, accel)
	desired := clamp(math.Atan2(lateral, .1*(max(0, along)+speed)), -1.25, 1.25)
	desired *= clamp(1+.5*along, 0, 1)
	steer := (desired-slip)*4 + .5*curvature*speed + .25*d.yawRate
	thrust := along
	if along >= -1.5 {
		thrust = along*math.Cos(slip) + .25*lateral*math.Sin(slip)
	}
	if thrust < 0 {
		accel = brake
	}
	return controls{steer: clamp(steer, -1, 1), throttle: clamp(thrust/accel, -1, 1)}
}

// Exercise the server's normal tick, gate, gravity and recovery code.
// The driver only updates controls at the client's 20 Hz send rate.
func TestCircuitsAreDrivable(t *testing.T) {
	for name, track := range allRoutes() {
		limits := testSpeedPlan(track)
		for id, model := range cars {
			t.Run(name+"/"+id, func(t *testing.T) {
				r := race{track: track, laps: 1, phase: "racing", tick: greenTick, deadlineMS: lapTimeMS}
				s := seat{id: 1, owner: newPeer(), car: model}
				d := &racer{body: track.grid(1), seat: &s}
				d.crew = []*driver{{seat: &s}}
				d.previous = track.nearest(d.pos).progress
				r.cars[0] = d
				jumps := 0
				for tick := 0; tick < lapTimeMS*60/1000 && d.finishMS == 0; tick++ {
					if r.tick%3 == 0 {
						d.crew[0].input, d.crew[0].lastInput = testDriver(d, track, limits), r.tick
					}
					r.step()
					if d.air == dt {
						jumps++
					}
					if d.fall > 0 || d.recoveries > 0 {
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

// Starting from rest after a missed jump must leave enough run-up for
// every car. Use the actual recovery pose and the same driver as the lap.
func TestJumpsAfterCheckpointReset(t *testing.T) {
	for name, track := range allRoutes() {
		limits := testSpeedPlan(track)
		stride := len(track.segments) / gateCount
		for id, model := range cars {
			for index, lip := range track.Ramps {
				r := race{track: track, laps: 1, phase: "racing", tick: greenTick, deadlineMS: lapTimeMS}
				d := &racer{seat: &seat{id: 1, owner: newPeer(), car: model}, gates: 1 + lip/stride}
				d.crew = []*driver{{seat: d.seat}}
				r.cars[0] = d
				r.recover(d)
				launch := 0.0
				for tick := 0; tick < 45*60; tick++ {
					if r.tick%3 == 0 {
						d.crew[0].input, d.crew[0].lastInput = testDriver(d, track, limits), r.tick
					}
					r.step()
					if d.fall > 0 || d.recoveries != 1 {
						break
					}
					if d.air == dt {
						launch = d.vel.length()
					} else if launch > 0 && d.air == 0 {
						break
					}
				}
				if launch == 0 || d.air != 0 || d.recoveries != 1 || track.nearest(d.pos).segment < track.Landings[index] {
					t.Errorf("%s/%s failed standing approach at lip %d, launched at %.2f m/s", name, id, lip, launch)
				}
			}
		}
	}
}
