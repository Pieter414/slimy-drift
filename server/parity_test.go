package main

import (
	"bytes"
	"context"
	"encoding/json"
	"math"
	"os"
	"os/exec"
	"testing"
	"time"
)

// Set GODOT_BIN to a Godot 4.7 console executable after importing the project.
// The normal Go-only test suite intentionally has no editor dependency.
func TestGodotParity(t *testing.T) {
	engine := os.Getenv("GODOT_BIN")
	if engine == "" {
		t.Skip("GODOT_BIN is not set")
	}
	segments := []struct {
		Frames    int     `json:"frames"`
		Throttle  float64 `json:"throttle"`
		Steer     float64 `json:"steer"`
		Handbrake bool    `json:"handbrake"`
	}{
		// Sample a steering flick on ice, including the two-second coast.
		{210, 1, 0, false}, {24, 0, 1, false}, {30, 0, 0, false},
		{30, 0, 0, false}, {60, 0, 0, false},
		// Power through a full spin, then countersteer and brake into reverse.
		{320, 1, 0, false}, {25, 1, .7, false}, {57, 1, .96, true},
		{43, 1, .96, true}, {80, 1, .96, true},
		{18, .85, -.65, false}, {64, .9, 0, false}, {360, -1, 0, false},
		{60, -1, -.8, false}, {60, 0, 0, false},
		// Stop in reverse, launch, pull the handbrake with the gas held,
		// then release it. Exercise every drive layout straight and sliding.
		{480, -1, 0, true}, {240, 1, 0, false}, {60, 1, 0, true}, {60, 1, 0, false},
	}
	// Select the same stretch of road for both engines, even if a slope is
	// close enough to the cutoff for float32 rounding to change the choice.
	grades := make(map[string][2]int)
	routes := allRoutes()
	for id, track := range routes {
		grades[id] = [2]int{gradeSegment(t, track, 1), gradeSegment(t, track, -1)}
	}
	raw, err := json.Marshal(map[string]any{"segments": segments, "grades": grades})
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(t.Context(), 90*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, engine, "--headless", "--path", "..", "--script", "res://tests/drive_parity.gd", "--quit-after", "2")
	cmd.Env = append(os.Environ(), "SLIMMY_PARITY_INPUTS="+string(raw))
	out, err := cmd.CombinedOutput()
	if err != nil || bytes.Contains(out, []byte("SCRIPT ERROR")) {
		t.Fatalf("Godot failed: %v\n%s", err, out)
	}
	var samples map[string][][]float64
	for line := range bytes.Lines(out) {
		if data, ok := bytes.CutPrefix(line, []byte("PARITY ")); ok {
			if err := json.Unmarshal(data, &samples); err != nil {
				t.Fatal(err)
			}
		}
	}
	if samples == nil {
		t.Fatalf("no Godot samples\n%s", out)
	}

	var checked int
	var maxError float64
	check := func(id string, i int, b body) {
		t.Helper()
		braking := 0.0
		if b.braking {
			braking = 1
		}
		grass := 0.0
		if b.offroad {
			grass = 1
		}
		want := []float64{b.pos.x, b.pos.z, b.vel.x, b.vel.z, b.yaw, b.yawRate, b.steer, b.drifting, braking,
			float64(b.hits), b.spin, b.stun, b.crash, b.protect,
			b.y, b.vy, b.air, b.fall, b.pitch, grass,
			float64(b.contacts), float64(b.victims), float64(b.victimTicks) * dt,
			float64(b.dirt), float64(b.draft), float64(b.Tune), b.Temp, b.Wear, b.Heat,
			float64(b.Flat), float64(b.Lost), b.Pull, b.Roll, float64(b.Pit), float64(b.Slime),
			float64(b.Streak), float64(b.Narrow), b.Fuel, float64(b.Burst), float64(b.Tow), float64(b.Towing)}
		want = append(want, b.Debris[:]...)
		want = append(want, b.Trail[:]...)
		if len(samples[id]) <= i || len(samples[id][i]) != len(want) {
			t.Fatalf("missing %s sample %d", id, i)
		}
		checked++
		for j, got := range samples[id][i] {
			delta := math.Abs(got - want[j])
			maxError = max(maxError, delta)
			if math.IsNaN(delta) || delta > .0001 {
				t.Errorf("%s sample %d component %d: Go %.6f Godot %.6f", id, i, j, want[j], got)
			}
		}
	}
	for id, m := range cars {
		b := body{}
		for i, part := range segments {
			for range part.Frames {
				b.drive(m, controls{part.Throttle, part.Steer, part.Handbrake})
			}
			check(id, i, b)
		}
	}
	for id, c := range routes {
		b := c.grid(8)
		check(id, 0, b)
		b.pos.x, b.vel = c.HalfWidth+1, vec{20, -16}
		b.surface(c, c.nearest(b.pos))
		check(id, 1, b)
		model := cars[defaultCar]
		step := func() {
			b.drive(model, controls{})
			b.surface(c, c.nearest(b.pos))
		}
		for range 45 {
			step()
		}
		check(id, 2, b)
		d := racer{body: b}
		r := race{track: c}
		r.recover(&d)
		check(id, 3, d.body)
		sample := 4
		for _, i := range grades[id] {
			road := c.segments[i]
			b = approach(road, 12)
			flat := b
			for tick := range 12 {
				step()
				flat.drive(model, controls{})
				if tick == 5 || tick == 11 {
					check(id, sample, b)
					sample++
				}
			}
			if b.air != 0 || b.offroad || c.nearest(b.pos).segment != i {
				t.Fatalf("%s left grade segment %d", id, i)
			}
			// Agreement alone cannot catch gravity missing on both sides.
			loss := flat.vel.length() - b.vel.length()
			if loss*math.Copysign(1, road.slope) < .01 {
				t.Fatalf("%s segment %d slope %.3f: expected a signed speed loss, got %.6f m/s", id, i, road.slope, loss)
			}
		}
		for _, lip := range c.Ramps {
			for _, trial := range []struct {
				car   string
				speed float64
			}{{defaultCar, 10}, {"bison", 12}, {"bison", 16.5}, {"bison", 19}, {defaultCar, 26}} {
				model = cars[trial.car]
				b = approach(c.segments[lip], trial.speed)
				for tick := range 127 {
					step()
					if tick == 0 || tick == 22 || tick == 75 || tick == 126 {
						check(id, sample, b)
						sample++
					}
				}
			}
		}
		// Verify extended takeoff and flight in both directions.
		b = approach(c.segments[c.Ramps[0]], 24)
		b.mods = lowGravity
		model = cars[defaultCar]
		for tick := range 90 {
			step()
			if tick == 0 || tick == 22 || tick == 75 || tick == 89 {
				check(id, sample, b)
				sample++
			}
		}
	}
	a := body{mass: 1.4, pos: vec{0, 4}, vel: vec{0, -37}}
	b := body{mass: .75, vel: vec{0, -18}}
	collide(&a, &b)
	check("impact", 0, a)
	check("impact", 1, b)
	// Award a fall caused by a recent ram, up to and excluding 2.5 s.
	for i, delay := range []int{0, 149, 150} {
		victim := b
		for range delay {
			victim.drive(cars[defaultCar], controls{})
		}
		victim.beginFall(-1)
		check("impact", i+2, victim)
		if (victim.victims == 1) != (delay < 150) {
			t.Fatalf("incorrect victim credit %d ticks after contact", delay)
		}
	}
	checkModifiers := body{mods: blackIce | unstableWeather}
	for stage := 0; stage < 5; stage++ {
		for i := range 120 {
			checkModifiers.elapsed = 900*stage + i
			checkModifiers.drive(cars[defaultCar], controls{throttle: .8, steer: .15, handbrake: i >= 97})
		}
		check("weather", stage, checkModifiers)
	}
	// Hit both ends of the ice and wind speed ramps and both sides of
	// every weather boundary. Reuse the same launch speed in each stage.
	index := 0
	for stage := 1; stage <= 5; stage++ {
		for _, tick := range []int{stage*weatherTicks - 1, stage * weatherTicks} {
			for _, speed := range []float64{3, 8, 12, 17} {
				b := body{mods: blackIce | unstableWeather, elapsed: tick, vel: vec{1, -speed}}
				b.drive(cars[defaultCar], controls{throttle: .6, steer: .85})
				check("fronts", index, b)
				index++
			}
		}
	}
	for i, z := range []float64{4, 2.5, 2.4} {
		a = body{mass: 1.4, pos: vec{0, z}, vel: vec{0, -30}, mods: tinyTrouble | bumperCars}
		b = body{mass: .75, vel: vec{0, -18}, mods: a.mods}
		if i == 2 {
			b.vel.z = 25
		}
		collide(&a, &b)
		check("bumpers", 2*i, a)
		check("bumpers", 2*i+1, b)
	}
	// Replay each modifier on both engines, including an asymmetric
	// collision, camera-independent wake, rope, shockwave and moving gaps.
	for i, tick := range []int{0, 616, 617, 796, 797, 1200, 2450, 3940} {
		car := body{vel: vec{2, -16}, mods: noBrakes | randomSteering | missingWheel | unstableWeather,
			dirt: 87, draft: 74, elapsed: tick}
		for j := range 20 {
			car.drive(cars["grt"], controls{steer: .45, throttle: 1, handbrake: true})
			if j == 7 {
				car.drive(cars["grt"], controls{steer: .35, throttle: -1})
			}
			car.elapsed++
		}
		check("controls", i, car)
	}
	a = body{mass: 1.3, hits: 4, forklift: true, pos: vec{0, 4.85}, vel: vec{0, -22}, mods: growingCars}
	b = body{mass: .84, vel: vec{0, -12}, mods: growingCars}
	collide(&a, &b)
	check("forks", 0, a)
	check("forks", 1, b)
	for i, mode := range []int{0, tinyTrouble, growingCars, tinyTrouble | growingCars} {
		small, large := body{mods: mode, hits: 5}, body{mods: mode}
		small.drive(cars["chair"], controls{})
		large.drive(cars["bus"], controls{})
		small.pos, small.vel = vec{0, 3.85}, vec{0, -16}
		collide(&small, &large)
		check("capsules", i*2, small)
		check("capsules", i*2+1, large)
	}
	r, tail, lead, extra := chaosTraffic(t, sharedFate|explosiveHorn)
	tail.pos, lead.pos, extra.pos = vec{-.5, 12}, vec{}, vec{8, -9}
	tail.vel, lead.vel, extra.vel = vec{0, -15}, vec{0, -18}, vec{16, 0}
	for range 18 {
		r.interactions()
	}
	for i, car := range r.order {
		check("rope", i, car.body)
	}
	r.blast(lead)
	for i, car := range r.order {
		check("pulse", i, car.body)
	}
	testRoad := *tracks[defaultTrack]
	for i, vertical := range []float64{-3, -7, -13} {
		car := approach(testRoad.segments[6], 20)
		car.mods, car.air, car.vy = noBrakes, .9, vertical
		car.drive(cars["grt"], controls{})
		car.surface(&testRoad, testRoad.nearest(car.pos))
		check("coast", i, car)
	}
	for _, kind := range []string{"rock", "train", "traffic", "rotor", "bridge", "crumble"} {
		testRoad.Hazards = []hazard{{Kind: kind, Index: 6, Phase: 300, Period: 600}}
		if kind == "rotor" {
			testRoad.Hazards[0].Phase = 150
		}
		car := approach(testRoad.segments[6], 18)
		car.hazards = true
		for tick := range 65 {
			car.elapsed = tick
			car.drive(cars["grt"], controls{})
			car.surface(&testRoad, testRoad.nearest(car.pos))
			if tick%16 == 0 {
				check("hazard_"+kind, tick/16, car)
			}
		}
	}
	verifyMechanics(check)
	verifyConditions(check)
	t.Logf("compared %d samples, largest absolute difference %.9f", checked, maxError)
}

func verifyConditions(check func(string, int, body)) {
	index := 0
	for _, id := range []string{"becak", "grt", "oleng"} {
		for patch := dryPatch; patch <= sandPatch; patch++ {
			b := body{mods: crosswinds | fuelStops | fastBlowouts, patch: patch, vel: vec{9, -31}, timeline: 4 << 3}
			b.Fuel, b.Burst = .12, 116
			if patch%2 == 1 {
				b.vel.x = -9
			}
			for tick := range 120 {
				if tick >= 60 {
					b.mods |= stormForce
				}
				b.elapsed = 1020 + tick
				b.drive(cars[id], controls{throttle: .85, steer: .37, handbrake: tick < 8})
				switch tick {
				case 3, 9, 35, 89, 119:
					check("conditions", index, b)
					index++
				}
			}
		}
	}
	track := tracks[defaultTrack]
	b := body{mods: fuelStops | fastBlowouts, pos: vec{track.HalfWidth + .75, 0}, vel: vec{0, -.19}}
	b.Flat, b.Burst = 3, 120
	for tick := range pitTicks {
		b.drive(cars["grt"], controls{handbrake: true})
		b.surface(track, track.nearest(b.pos))
		if tick >= pitTicks-2 {
			check("conditions", index, b)
			index++
		}
	}
}

// Cover the full gearbox × countersteer × suspension matrix, then each
// physical damage tier. Mirror the same inputs in tests/drive_parity.gd.
func verifyMechanics(check func(string, int, body)) {
	for tune := range 54 {
		car := cars[[3]string{"rotary", "civic", "grt"}[tune%3]]
		b := body{mods: hardcoreDamage | earthquake | slipperySlime | looseCargo, tune: tune, vel: vec{10, -14}}
		for tick := range 72 {
			b.elapsed = 1060 + tick
			b.drive(car, controls{throttle: .89, steer: .42, handbrake: tick < 13})
			if tick%24 == 23 {
				check("setups", tune*3+tick/24, b)
			}
		}
	}
	for i, mods := range []int{0, arcadeDamage, hardcoreDamage} {
		b := body{mods: mods, vel: vec{0, -16}}
		b.impact(.95, -4, .3)
		check("damage", i*4, b)
		for tick := range 54 {
			b.drive(cars["grt"], controls{throttle: 1})
			if tick%18 == 17 {
				check("damage", i*4+1+tick/18, b)
			}
		}
	}
	track := tracks[defaultTrack]
	b := body{mods: hardcoreDamage, pos: vec{track.HalfWidth + .75, 0}}
	b.impact(.91, 1.5, .2)
	for tick := range pitTicks {
		b.drive(cars["grt"], controls{})
		b.surface(track, track.nearest(b.pos))
		if tick >= pitTicks-2 {
			check("repair", tick-(pitTicks-2), b)
		}
	}
	for i := range 3 {
		b := approach(track.segments[6], 15)
		b.tune, b.air, b.vy, b.mods = i*18, .2, -8, bouncySuspension
		b.drive(cars["grt"], controls{})
		b.surface(track, track.nearest(b.pos))
		check("springs", i, b)
	}
}

// Twelve ticks at 12 m/s cover roughly 2.4 m. Leave a segment of clearance
// at each end of a jump so the approach starts on the natural road too.
func gradeSegment(t *testing.T, c *circuit, direction float64) int {
	t.Helper()
next:
	for i, s := range c.segments[:len(c.segments)-1] {
		if s.slope*direction < .12 || s.lengthSquared < 2.6*2.6 {
			continue
		}
		for j, start := range c.RampStarts {
			if start-1 <= i && i <= c.Landings[j] {
				continue next
			}
		}
		return i
	}
	t.Fatalf("no natural grade in direction %g on %s", direction, c.ID)
	return -1
}
