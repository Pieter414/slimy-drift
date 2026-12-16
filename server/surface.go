package main

import "math"

// The wheel contact for this step is the patch sampled at the end of
// the previous one. A jump, shortcut, shoulder or respawn clears it.
// Mirror client/driving/surface.gd. No surface state comes from clients.
const (
	dryPatch byte = iota
	waterPatch
	mudPatch
	sandPatch
)

// Keep run-ups, landing banks, start grids, obstacles, pit pads and
// checkpoint recoveries dry. Reserve at most one 73 m patch on each
// leg. A very short Workshop leg can have no usable space.
func (c *circuit) preparePatches() {
	n := len(c.segments)
	blocked := make([]bool, n)
	reserve := func(a, b int) {
		for i := max(0, a); i < min(n, b); i++ {
			blocked[i] = true
		}
	}
	landingMargin, hazardMargin := 21, 8
	if c.bidirectional {
		landingMargin, hazardMargin = 27, 12 // six more segments of ramp facing us
	}
	for j, start := range c.RampStarts {
		reserve(start-21, c.Landings[j]+landingMargin)
	}
	for _, h := range c.Hazards {
		reserve(h.Index-hazardMargin, h.Index+12)
	}
	c.patches = make([]byte, n)
	stride := n / gateCount
	zone := byte(0)
	// A Wrong Way room has just one road in world space. Search in
	// the original physical direction so a tie picks the same stretch.
	reverse := c.bidirectional && c.backwards
	for leg := range gateCount {
		begin, length, run := 0, 0, 0
		for j := leg*stride + 6; j < (leg+1)*stride-6; j++ {
			i := j
			if reverse {
				i = n - 1 - j
			}
			if blocked[i] {
				run = 0
				continue
			}
			run++
			if run > length {
				begin, length = j+1-run, run
			}
		}
		if length < 6 {
			continue
		}
		zone++
		take := min(26, length)
		begin += (length - take) / 2
		for j := begin; j < begin+take; j++ {
			i := j
			if reverse {
				i = n - 1 - j
			}
			c.patches[i] = zone
		}
	}
}

func (c *circuit) patchAt(index, mods int, hazards bool) byte {
	if index < 0 || index >= len(c.patches) {
		return dryPatch
	}
	if mods&(breakawayRoad|raceDirector) != 0 && index < len(c.incidentSpans) && c.incidentSpans[index].zone != 0 {
		return dryPatch
	}
	zone := int(c.patches[index])
	if zone == 0 {
		return dryPatch
	}
	mask := mods & surfaceMods
	if mask == 0 {
		if !hazards {
			return dryPatch
		}
		switch c.ID {
		case "banjir":
			return waterPatch
		case "venice", "grocery", "stomach":
			if zone%2 != 0 {
				return waterPatch
			}
		case "puncak", "bolivia":
			if zone%2 == 0 {
				return mudPatch
			}
		case "bromo":
			if zone%2 == 0 {
				return sandPatch
			}
		}
		return dryPatch
	}
	// A deliberate rule overrides the map. Cycle the selected materials
	// in the same order for every car, including the opposing grid.
	var kinds [3]byte
	n := 0
	for i, flag := range [3]int{floodWater, stickyMud, looseSand} {
		if mask&flag != 0 {
			kinds[n] = byte(i + 1)
			n++
		}
	}
	return kinds[(zone-1)%n]
}

// Water rises and falls with the race clock, not the render frame. A light
// car floats sooner and loses more lateral bite at speed. Sand is draggy
// but predictable, mud also clings to the tyres on the way out.
func floodLevel(tick int) float64 {
	return .5 - .5*math.Cos(float64(max(0, tick)%1200)*(2*math.Pi/1200))
}

func roadResistance(kind byte, tick int, mass, speed float64) (drag, loss float64) {
	switch kind {
	case waterPatch:
		depth := floodLevel(tick)
		lift := clamp((speed-6)/13, 0, 1) * (.30 + .56*depth)
		return .022 + .045*depth, min(.91, lift/max(.7, mass))
	case mudPatch:
		return .13, .34 * clamp(speed/10, 0, 1)
	case sandPatch:
		return .085, .12 * clamp(speed/12, 0, 1)
	}
	return 0, 0
}
