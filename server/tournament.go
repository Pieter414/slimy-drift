package main

import "slices"

// A mixed championship keeps one set of physics and crew rules. Validate
// future events too, so rematching can't strand a lobby on an invalid leg.
func (o Options) allows(event, mode string) bool {
	if !validEvent(event) || o.Mods&blockedOptions(event, mode) != 0 {
		return false
	}
	if o.Swap && ((mode != pairs && mode != trios) || event == arena || event == seek || event == relay || event == double) {
		return false
	}
	switch event {
	case double:
		return mode == pairs
	case relay:
		return mode == pairs || mode == trios
	case journey:
		return o.Rounds > 1 && o.Mods&damageMask != 0
	}
	return true
}

func (o Options) accepts(plan []string, mode string) bool {
	if o.Knockout && (mode != classic || o.Rounds < 3 || o.Event == teams || o.Event == journey) {
		return false
	}
	if !o.allows(o.Event, mode) {
		return false
	}
	if len(plan) == 0 {
		return true
	}
	if o.Rounds == 1 || len(plan) != o.Rounds {
		return false
	}
	for _, event := range plan {
		// A journey carries damage on every leg and must be run as a series.
		if event == journey || (o.Knockout && event == teams) || !o.allows(event, mode) {
			return false
		}
	}
	return true
}

func (r *room) minimumLaps() int {
	if slices.Contains(r.playlist, haunted) || slices.Contains(r.playlist, sabotage) {
		return 2
	}
	return r.options.minimumLaps()
}

func (r *room) pickRound() {
	if len(r.playlist) >= r.cup.round && r.cup.round > 0 {
		r.options.Event = r.playlist[r.cup.round-1]
	}
}

func (r *room) restartCup() {
	r.cup = championship{round: 1}
	r.pickRound()
	if len(r.schedule) > 0 {
		r.track = r.schedule[0]
	}
}

// The last two races are knockout rounds on a shared track. Wildcards
// remain on the grid and can win a race, but never inherit a bracket slot.
// Zero means a bye. Qualifying points seed 1 vs 4 and 2 vs 3.
type bracket struct {
	Semis  [4]int `json:"semis"`
	Final  [2]int `json:"final"`
	Winner int    `json:"winner"`
}

func (c *championship) release(id int) {
	delete(c.lastPlace, id)
	delete(c.scores, id)
	delete(c.condition, id)
	for i, seed := range c.bracket.Semis {
		if seed == id {
			c.bracket.Semis[i] = 0
		}
	}
	for i, seed := range c.bracket.Final {
		if seed == id {
			c.bracket.Final[i] = 0
		}
	}
}

func (r *room) scoreDuel() {
	b := &r.cup.bracket
	competitor := func(id int) *racer {
		if id == 0 {
			return nil
		}
		return r.race.cars[id-1]
	}
	advance := func(a, z int) int {
		first, second := competitor(a), competitor(z)
		switch {
		case first == nil && second == nil:
			return 0
		case first == nil:
			return z
		case second == nil:
			return a
		case r.race.place(first) < r.race.place(second):
			return a
		default:
			return z
		}
	}
	switch r.options.Rounds - r.cup.round {
	case 2:
		seed := 0
		for _, row := range r.cup.table() {
			if competitor(row.ID) == nil {
				continue
			}
			b.Semis[[4]int{0, 2, 3, 1}[seed]] = row.ID
			seed++
			if seed == len(b.Semis) {
				break
			}
		}
	case 1:
		b.Final = [2]int{advance(b.Semis[0], b.Semis[1]), advance(b.Semis[2], b.Semis[3])}
	case 0:
		b.Winner = advance(b.Final[0], b.Final[1])
	}
}
