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
		{180, 1, 0, false}, {25, 1, .7, false}, {57, 1, .96, true},
		{18, .85, -.65, false}, {64, .9, 0, false}, {140, -1, 0, false},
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
		for j, got := range samples[id][i] {
			if math.Abs(got-want[j]) > .0001 {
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
		step := func() {
			b.drive(cars[defaultCar], controls{})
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
			ramp := c.segments[lip]
			b = body{pos: ramp.start.sub(ramp.tangent.mul(.1)), vel: ramp.tangent.mul(26), yaw: math.Atan2(-ramp.tangent.x, -ramp.tangent.z)}
			for tick := range 76 {
				step()
				if tick == 0 || tick == 22 || tick == 75 {
					check(id, sample, b)
					sample++
				}
			}
		}
	}
	a := body{mass: 1.4, pos: vec{0, 4}, vel: vec{0, -37}}
	b := body{mass: .75, vel: vec{0, -18}}
	collide(&a, &b)
	check("impact", 0, a)
	check("impact", 1, b)
}
