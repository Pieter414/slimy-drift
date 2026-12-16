package main

import (
	"math"
	"slices"
	"sort"
)

// Every optional marker belongs to the outgoing span of one numbered pin.
// Match client/game/workshop_layout.gd, including reverse search tie breaks.
type workshopSpan struct {
	start, end, deck, obstacle, timing int
}

const (
	viaductDeck = 2
	crossroads  = 3
)

var workshopObstacles = [...]string{"", "train", "traffic", "rock", "rotor", "bridge", "crumble"}

type junction struct {
	a, b   int
	best   int64
	bounds [4]int
}

type workshopLayout struct {
	spans []workshopSpan
	pairs map[[2]int]*junction
}

func (p *blueprint) layout(reverse bool) workshopLayout {
	spans := slices.Clone(p.scenes)
	if reverse {
		slices.Reverse(spans)
		for i, s := range spans {
			spans[i].start, spans[i].end = p.length-s.end, p.length-s.start
			if s.timing>>5 != 0 {
				spans[i].timing ^= 96 // swap early and late
			}
		}
	}
	return workshopLayout{spans, make(map[[2]int]*junction)}
}

func (l *workshopLayout) owner(distance int) int {
	for i, s := range l.spans {
		if distance >= s.start && distance < s.end {
			return i
		}
	}
	return -1 // fixed grid and approach
}

func deltaMM(a, b [3]float64) (int64, int64) {
	return int64(math.Round((b[0] - a[0]) * 1000)), int64(math.Round((b[2] - a[2]) * 1000))
}

// An intersection requires two separate spans, either exactly level or
// with an explicit bridge above at least 14 m of air. Check the *whole*
// footprint of the decks, not just one sample at the center of a crossing.
func (l *workshopLayout) crossing(a, b int, lengths []int, left, right [3]float64) bool {
	i, j := l.owner(lengths[a]), l.owner(lengths[b])
	if i < 0 || j < i+2 {
		return false
	}
	upper, lower := l.spans[i].deck, l.spans[j].deck
	height := int(math.Round((left[1] - right[1]) * 1000))
	if height < 0 {
		height, upper, lower = -height, lower, upper
	}
	if height == 0 {
		if upper != crossroads && lower != crossroads {
			return false
		}
	} else if height < 14000 || upper != viaductDeck {
		return false
	}
	key := [2]int{i, j}
	dx, dz := deltaMM(left, right)
	d := dx*dx + dz*dz
	match := l.pairs[key]
	if match == nil {
		if len(l.pairs) >= 4 {
			return false
		}
		l.pairs[key] = &junction{a, b, d, [4]int{a, a, b, b}}
		return true
	}
	if d < match.best || (d == match.best && a < match.a) {
		match.a, match.b, match.best = a, b, d
	}
	p := &match.bounds
	p[0], p[1] = min(p[0], a), max(p[1], a)
	p[2], p[3] = min(p[2], b), max(p[3], b)
	return true
}

func (l *workshopLayout) place(path *circuit, lengths []int) bool {
	if len(l.spans) == 0 {
		return true
	}
	n := len(lengths)
	section := n / gateCount
	used := make([]bool, n)
	mark := func(first, last int) {
		for i := max(0, first); i <= min(n-1, last); i++ {
			used[i] = true
		}
	}
	mark(0, 19)
	mark(n-19, n-1)
	for i, start := range path.RampStarts {
		mark(start-7, path.Landings[i]+11)
	}
	claimed := make([]bool, len(l.spans))
	for key, pair := range l.pairs {
		a, b := pair.a, pair.b
		// A near miss, a parallel road and a merge are not junctions.
		if pair.best > 3500*3500 || a < 20 || b >= n-19 {
			return false
		}
		ax, az := deltaMM(path.Points[a-1], path.Points[a+1])
		bx, bz := deltaMM(path.Points[b-1], path.Points[b+1])
		cross := ax*bz - az*bx
		if 3*max(cross, -cross) < 2*int64(math.Round(math.Sqrt(float64(ax*ax+az*az))))*int64(math.Round(math.Sqrt(float64(bx*bx+bz*bz)))) {
			return false
		}
		for k, center := range []int{a, b} {
			if center-pair.bounds[2*k] > 11 || pair.bounds[2*k+1]-center > 11 ||
				min(center%section, section-center%section) < 4 {
				return false
			}
			for i := pair.bounds[2*k]; i <= pair.bounds[2*k+1]; i++ {
				if used[i] {
					return false
				}
			}
			claimed[key[k]] = true
		}
	}
	// First validate all pairs, then reserve them, independent of map order.
	for _, pair := range l.pairs {
		for _, center := range []int{pair.a, pair.b} {
			mark(center-13, center+13)
		}
	}
	for i, span := range l.spans {
		if span.deck == crossroads && !claimed[i] {
			return false
		}
		if span.obstacle == 0 {
			continue
		}
		h := hazard{Kind: workshopObstacles[span.obstacle], Period: 60 * (3 + (span.timing & 7))}
		h.Phase = h.Period * (span.timing >> 3 & 3) / 4
		prefer := [...]int{2, 1, 3}[span.timing>>5]
		target := sort.SearchInts(lengths, span.start+(span.end-span.start)*prefer/4)
		movingDeck := h.Kind == "bridge" || h.Kind == "crumble"
		for shift := 0; shift <= 14 && h.Index == 0; shift++ {
			for _, sign := range []int{1, -1} {
				j := target + sign*shift
				margin := 5
				if movingDeck {
					margin = 8
				}
				if j < 20 || j >= n-19 || used[j] || min(j%section, section-j%section) < margin ||
					lengths[j] < span.start+8000 || lengths[j] > span.end-12000 {
					continue
				}
				if movingDeck {
					dx, dz := deltaMM(path.Points[j], path.Points[j+4])
					height := int(math.Round((path.Points[j][1] - path.Points[j+4][1]) * 1000))
					if height < -700 || height > 700 || dx*dx+dz*dz > 11500*11500 {
						continue
					}
				}
				h.Index = j
				break
			}
		}
		if h.Index == 0 {
			return false
		}
		mark(h.Index-14, h.Index+14)
		path.Hazards = append(path.Hazards, h)
	}
	return true
}
