package main

import (
	"math"
	"testing"
)

func TestMasterCourses(t *testing.T) {
	for _, id := range []string{
		"puncak", "banjir", "kelok", "pasar", "bromo", "mudik",
		"bolivia", "venice", "antarctic", "volcano", "grocery", "stomach",
	} {
		for _, c := range []*circuit{tracks[id], reverseTracks[id]} {
			if c == nil || c.HalfWidth >= 4 || len(c.Ramps) != 7 || len(c.Shortcuts) != 2 || len(c.Hazards) != 6 {
				t.Fatalf("missing master features for %s", id)
			}
			legs := [gateCount]bool{}
			stride := len(c.segments) / gateCount
			for j, lip := range c.Ramps {
				leg := lip / stride
				if legs[leg] || c.RampStarts[j]/stride != leg || c.Landings[j]/stride != leg {
					t.Fatalf("%s jump %d needs its own recovery ring and landing", id, j+1)
				}
				legs[leg] = true
			}
			for i := range c.segments {
				if c.patchAt(i, 0, false) != dryPatch {
					t.Fatalf("%s has a native patch in time trial", id)
				}
			}
		}
	}
}

func TestRoadPatches(t *testing.T) {
	for id, track := range tracks {
		f, r := track.twoWay(false), track.twoWay(true)
		for i := range f.segments {
			opposite := len(r.segments) - 1 - i
			if f.patchAt(i, surfaceMods, true) != r.patchAt(opposite, surfaceMods, true) ||
				f.patchAt(i, 0, true) != r.patchAt(opposite, 0, true) {
				t.Fatalf("%s opposing drivers see different patches at %d", id, i)
			}
		}
		for _, c := range []*circuit{track, reverseTracks[id], f, r} {
			seen := [4]bool{}
			for i := range c.segments {
				patch := c.patchAt(i, surfaceMods, false)
				seen[patch] = true
				if patch == dryPatch {
					continue
				}
				if c.patchAt(i, floodWater, false) != waterPatch || c.patchAt(i, stickyMud, false) != mudPatch ||
					c.patchAt(i, looseSand, false) != sandPatch {
					t.Fatalf("%s has incomplete surface override at %d", id, i)
				}
				if i%(len(c.segments)/gateCount) < 6 {
					t.Fatalf("%s respawn inside patch at %d", id, i)
				}
				for j, start := range c.RampStarts {
					if i >= start-21 && i < c.Landings[j]+21 {
						t.Fatalf("%s patch reaches ramp %d", id, j+1)
					}
				}
			}
			if seen != [4]bool{true, true, true, true} {
				t.Fatalf("%s expected dry, flood, mud and sand sectors, saw %v", id, seen)
			}
		}
	}
}

func TestPatchPhysics(t *testing.T) {
	for id, kind := range map[string]byte{"banjir": waterPatch, "venice": waterPatch,
		"grocery": waterPatch, "stomach": waterPatch, "puncak": mudPatch, "bolivia": mudPatch, "bromo": sandPatch} {
		c := tracks[id]
		at := -1
		for i := range c.segments {
			if c.patchAt(i, 0, true) == kind {
				at = i
				break
			}
		}
		if at < 0 {
			t.Fatalf("%s needs a native patch", id)
		}
		edge := c.segments[at]
		b := body{hazards: true, elapsed: 600, pos: edge.start.add(edge.delta.mul(.5))}
		b.surface(c, c.nearest(b.pos))
		if b.patch != kind {
			t.Fatalf("%s missed patch at %d", id, at)
		}
		b.pos = b.pos.add(edge.tangent.right().mul(c.HalfWidth + .6))
		b.surface(c, c.nearest(b.pos))
		if b.patch != dryPatch {
			t.Fatalf("%s patch follows onto shoulder", id)
		}
	}
	if math.Abs(floodLevel(0)) > 1e-8 || math.Abs(floodLevel(600)-1) > 1e-8 ||
		math.Abs(floodLevel(0)-floodLevel(1200)) > 1e-8 {
		t.Fatal("water level did not repeat at 20 seconds")
	}
	drag, light := roadResistance(waterPatch, 600, .7, 20)
	_, heavy := roadResistance(waterPatch, 600, 1.3, 20)
	sand, _ := roadResistance(sandPatch, 600, .7, 20)
	mud, _ := roadResistance(mudPatch, 600, .7, 20)
	if !(0 < drag && drag < sand && sand < mud && heavy < light && light < 1) {
		t.Fatal("bad material response")
	}
}
