package main

import (
	"math"
	"os"
	"testing"
)

func TestExpertCourses(t *testing.T) {
	// Keep the leap from the original courses visible in the actual
	// embedded catalog, even when a checkout hasn't run the generator.
	for _, id := range []string{"himalaya", "shibuya", "bath", "airport", "wall", "build", "bedroom", "orbit", "stone", "dino"} {
		for _, c := range []*circuit{tracks[id], reverseTracks[id]} {
			if c == nil || c.HalfWidth >= 4.1 || len(c.Ramps) != 6 || len(c.Shortcuts) != 2 || len(c.Hazards) != 5 {
				t.Fatalf("missing course or incomplete expert features for %s", id)
			}
			stride := len(c.segments) / gateCount
			var occupied [gateCount]bool
			for j, lip := range c.Ramps {
				leg := lip / stride
				if occupied[leg] || c.RampStarts[j]/stride != leg || c.Landings[j]/stride != leg {
					t.Fatalf("%s must have an independent recovery ring for jump %d", id, j+1)
				}
				occupied[leg] = true
			}
		}
	}
}

func TestTwoWayCourses(t *testing.T) {
	custom := parseWorkshop(demoWorkshop)
	if custom == nil {
		t.Fatal("Workshop circuit missing")
	}
	paths := allRoutes()
	paths[demoWorkshop] = custom.forward
	paths["reverse-workshop"] = custom.reverse
	for id, original := range paths {
		f, r := original.twoWay(false), original.twoWay(true)
		if f == nil || r == nil || f.twoWay(true) != r || r.twoWay(false) != f ||
			!f.bidirectional || !r.bidirectional || f.backwards || !r.backwards ||
			original.bidirectional || len(f.Points) != len(r.Points) || len(f.Ramps) != len(original.Ramps) {
			t.Fatalf("%s has inconsistent bidirectional views", id)
		}
		n := len(f.Points)
		for i, p := range f.Points {
			if p != r.Points[(n-i)%n] {
				t.Fatalf("%s point %d differs across opposing traffic", id, i)
			}
			s, opposite := f.segments[i], r.segments[n-1-i]
			if math.Abs(s.roadAccel+opposite.roadAccel) > 1e-9 {
				t.Fatalf("%s slope force mismatch at %d", id, i)
			}
		}
		for j, lip := range f.Ramps {
			k := len(f.Ramps) - 1 - j
			bank := f.Landings[j]
			if n-r.Ramps[k] != bank || n-r.Landings[k] != lip ||
				f.Points[lip][1] != f.Points[bank][1] || lip/(n/gateCount) != bank/(n/gateCount) {
				t.Fatalf("%s unequal gap or checkpoint in jump at %d", id, lip)
			}
		}
		for j, h := range f.Hazards {
			mirror := r.Hazards[len(f.Hazards)-1-j]
			if h.mirrored || !mirror.mirrored || h.Index+mirror.Index != n ||
				h.clock(934) != mirror.clock(934) || h.Kind != mirror.Kind {
				t.Fatalf("%s inconsistent crossing at %d", id, h.Index)
			}
			if h.Kind == "bridge" || h.Kind == "crumble" {
				t.Fatalf("one-way deck in head-on race at %s", id)
			}
			// Both cars arrive at exactly the same physical crossing. The
			// direction of the hit must not depend on point ordering.
			hit := func(track *circuit, spec hazard) body {
				base := track.segments[spec.Index]
				elapsed := (spec.Period + spec.Period/2 - spec.Phase) % spec.Period
				if h.Kind == "rotor" {
					elapsed = (spec.Period + spec.Period/4 - spec.Phase) % spec.Period
				}
				b := body{pos: base.start, y: base.height, elapsed: elapsed}
				b.hazardContact(track, projection{segment: spec.Index}, 15)
				return b
			}
			a, b := hit(f, h), hit(r, mirror)
			if a.crash == 0 || a.vel.sub(b.vel).length() > 1e-8 || a.spin != b.spin {
				t.Fatalf("%s hazard %d hit differs between directions", id, h.Index)
			}
		}
	}
}

func TestOpposingLips(t *testing.T) {
	for name, original := range allRoutes() {
		c := original.twoWay(original.backwards)
		for j, lip := range c.Ramps {
			for _, speed := range []float64{7.5, 15., 21.} {
				b := approach(c.segments[lip], speed)
				for range 100 {
					b.drive(cars[defaultCar], controls{})
					b.surface(c, c.nearest(b.pos))
					if b.fall > 0 || b.air == 0 {
						break
					}
				}
				if speed < 8 && b.fall == 0 || speed >= 8 && (b.fall > 0 || b.air > 0 || c.nearest(b.pos).segment < c.Landings[j]) {
					t.Errorf("%s wrong-way jump at %d, speed %.1f, air %.2f, fall %.2f", name, lip, speed, b.air, b.fall)
				}
			}
		}
	}
}

func TestOpposingPilotMatrix(t *testing.T) {
	if os.Getenv("SLIMMY_BOT_MATRIX") != "1" {
		t.Skip("set SLIMMY_BOT_MATRIX=1 for the full driving suite")
	}
	for name, original := range allRoutes() {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			c := original.twoWay(original.backwards)
			for _, id := range []string{"grt", "bus", "cart", "flint"} {
				t.Run(id, func(t *testing.T) { runPilotLap(t, c, id, 1, 0) })
			}
		})
	}
}
