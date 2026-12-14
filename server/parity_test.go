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
	raw, err := json.Marshal(segments)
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
