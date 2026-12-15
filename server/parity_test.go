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
	}
	// Select the same stretch of road for both engines, even if a slope is
	// close enough to the cutoff for float32 rounding to change the choice.
	grades := make(map[string][2]int)
	for id, track := range tracks {
		grades[id] = [2]int{gradeSegment(t, track, 1), gradeSegment(t, track, -1)}
	}
	raw, err := json.Marshal(map[string]any{"segments": segments, "grades": grades})
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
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
			b.y, b.vy, b.air, b.fall, b.pitch, grass}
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
	for id, c := range tracks {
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
	}
	a := body{mass: 1.4, pos: vec{0, 4}, vel: vec{0, -37}}
	b := body{mass: .75, vel: vec{0, -18}}
	collide(&a, &b)
	check("impact", 0, a)
	check("impact", 1, b)
	t.Logf("compared %d samples, largest absolute difference %.9f", checked, maxError)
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
