package main

import (
	"math"
	"slices"
	"sync"
)

// Normal routes favour each approach independently. A head-on race must
// agree on every wheel height, ring, missing deck and moving obstacle.
// Build both views of one physical road once, even across concurrent rooms.
// See client/game/two_way.gd. No extra data is accepted from clients.
type twoWayPair struct {
	once             sync.Once
	original         *circuit
	forward, reverse *circuit
}

func pairDirections(forward, reverse *circuit) {
	pair := &twoWayPair{original: forward}
	forward.paired, reverse.paired = pair, pair
	reverse.backwards = true
}

// backwards is the desired absolute direction, not a toggle. A lap
// turnaround is just another lookup on the same pair.
func (c *circuit) twoWay(backwards bool) *circuit {
	if c == nil || c.paired == nil {
		return nil
	}
	pair := c.paired
	pair.once.Do(pair.build)
	if backwards {
		return pair.reverse
	}
	return pair.forward
}

func (pair *twoWayPair) build() {
	c := pair.original
	f := circuit{ID: c.ID, HalfWidth: c.HalfWidth, Points: slices.Clone(c.Points),
		bidirectional: true, paired: pair, Shortcuts: c.Shortcuts, Hazards: slices.Clone(c.Hazards)}
	f.timeline, f.workshop = c.timeline, c.workshop
	n := len(f.Points)
	r := circuit{ID: c.ID, HalfWidth: c.HalfWidth, Points: make([][3]float64, n),
		bidirectional: true, backwards: true, paired: pair}
	r.timeline, r.workshop = c.timeline, c.workshop
	for j, original := range c.Ramps {
		// Four samples of open air leave both sides a run-up, even on
		// switchbacks. A six-sample ascent on each side meets at equal
		// height. Work in integer mm, including on sloping Workshop roads.
		lip := max(17, original) // Keep all ten slots on flat pavement.
		bank := lip + 4
		start, end := lip-6, bank+6
		left := int(math.Round(f.Points[c.RampStarts[j]][1] * 1000))
		right := int(math.Round(f.Points[end][1] * 1000))
		crest := (left+right)/2 + workshopDropMM
		for i := c.RampStarts[j]; i <= end; i++ {
			height := crest
			if i < lip {
				height = left + (crest-left)*max(0, i-start)/6
			} else if i > bank {
				height = right + (crest-right)*(end-i)/6
			}
			f.Points[i][1] = float64(height) * .001
		}
		f.RampStarts = append(f.RampStarts, start)
		f.Ramps = append(f.Ramps, lip)
		f.Landings = append(f.Landings, bank)
		r.RampStarts = append(r.RampStarts, n-bank-6)
		r.Ramps = append(r.Ramps, n-bank)
		r.Landings = append(r.Landings, n-lip)
	}
	slices.Reverse(r.RampStarts)
	slices.Reverse(r.Ramps)
	slices.Reverse(r.Landings)
	for i, point := range f.Points {
		r.Points[(n-i)%n] = point
	}
	for _, route := range f.Shortcuts {
		r.Shortcuts = append(r.Shortcuts, shortcut{From: n - route.To, To: n - route.From})
	}
	slices.Reverse(r.Shortcuts)
	for i := range f.Hazards {
		h := &f.Hazards[i]
		// Drawbridges and crumbling planks deploy a *directional* kicker.
		// Keep them shut and divert traffic over the span in crossflow.
		switch h.Kind {
		case "bridge":
			h.Kind = "traffic"
		case "crumble":
			h.Kind = "rock"
		}
		mirrored := *h
		mirrored.Index = n - h.Index
		mirrored.mirrored = true
		r.Hazards = append(r.Hazards, mirrored)
	}
	slices.Reverse(r.Hazards)
	pair.forward = circuits([]circuit{f})[c.ID]
	pair.reverse = circuits([]circuit{r})[c.ID]
}
