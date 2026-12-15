package main

import (
	"cmp"
	"maps"
	"math/rand/v2"
	"slices"
)

// The modifier bits are shared with client/game/rules.gd. Race-specific
// choices never mutate the immutable model or circuit catalogs.
const (
	blackIce = 1 << iota
	lowGravity
	bumperCars
	tinyTrouble
	randomGarage
	suddenDeath
	reverseCircuit
	unstableWeather
	noBrakes
	sharedFate
	growingCars
	randomSteering
	explosiveHorn
	blindDriver
	musicalCars
	missingWheel
	allMods = 2*missingWheel - 1
)

type Options struct {
	Bots   int  `json:"bots"`
	Level  int  `json:"level"`
	Rounds int  `json:"rounds"`
	Mods   int  `json:"mods"`
	Swap   bool `json:"swap"`
}

type standing struct {
	ID     int    `json:"id"`
	Name   string `json:"name"`
	Points int    `json:"points"`
	Wins   int    `json:"wins"`
}

// Standings belong to a driver's reservation, independent of who is
// currently steering the car or captain. Bots have their own stable IDs.
type championship struct {
	round  int
	played []string
	scores map[int]standing
}

func (c *championship) table() []standing {
	table := slices.Collect(maps.Values(c.scores))
	slices.SortFunc(table, func(a, b standing) int {
		return cmp.Or(cmp.Compare(b.Points, a.Points), cmp.Compare(b.Wins, a.Wins), cmp.Compare(a.ID, b.ID))
	})
	return table
}

var finishPoints = [maxCars]int{25, 18, 15, 12, 10, 8, 6, 4, 2, 1}

// Called before the first results broadcast. Reconnects, departures and
// host migration can all trigger another snapshot of an already scored race.
func (r *room) scoreRound() {
	if r.options.Rounds <= 1 || r.race.scored {
		return
	}
	r.race.scored = true
	r.cup.played = append(r.cup.played, r.track)
	if r.cup.scores == nil {
		r.cup.scores = make(map[int]standing)
	}
	for _, d := range r.race.cars {
		if d == nil {
			continue
		}
		place := r.race.place(d)
		credit := func(s *seat) {
			entry := r.cup.scores[s.id]
			entry.ID, entry.Name = s.id, s.name
			if d.finishMS > 0 {
				entry.Points += finishPoints[place-1]
				if place == 1 {
					entry.Wins++
				}
			}
			r.cup.scores[s.id] = entry
		}
		if d.bot != nil {
			credit(d.seat)
		}
		for _, p := range d.crew {
			credit(p.seat)
		}
	}
}

func (r *room) nextRound() {
	if r.options.Rounds <= 1 || r.cup.round >= r.options.Rounds {
		r.cup = championship{round: 1}
		if len(r.schedule) > 0 {
			r.track = r.schedule[0]
		}
		return
	}
	// Vacant seats may now be reused. A new player starts with zero.
	for i, s := range r.seats {
		if s == nil {
			delete(r.cup.scores, i+1)
		}
	}
	r.cup.round++
	if r.cup.round <= len(r.schedule) {
		r.track = r.schedule[r.cup.round-1]
	} else {
		r.track = r.drawCourse()
	}
}

func (r *room) drawCourse() string {
	candidates := make([]string, 0, len(tracks))
	for id := range tracks {
		if !slices.Contains(r.cup.played, id) {
			candidates = append(candidates, id)
		}
	}
	if len(candidates) == 0 {
		candidates = slices.Collect(maps.Keys(tracks))
	}
	return candidates[rand.IntN(len(candidates))]
}

func (r *room) clearVotes() {
	for _, s := range r.seats {
		if s != nil {
			s.vote = ""
		}
	}
}

// A random ballot is one choice, just like a named circuit. Resolve
// ties uniformly and draw a fresh course only if that option wins.
func (r *room) election() string {
	counts := map[string]int{}
	most := 0
	for _, s := range r.seats {
		if s != nil && s.owner != nil && s.vote != "" {
			counts[s.vote]++
			most = max(most, counts[s.vote])
		}
	}
	if most == 0 {
		return ""
	}
	winners := []string{}
	for choice, n := range counts {
		if n == most {
			winners = append(winners, choice)
		}
	}
	winner := winners[rand.IntN(len(winners))]
	if winner == "random" {
		return r.drawCourse()
	}
	return winner
}

func (r *room) changeOptions(cmd command) string {
	switch cmd.Type {
	case "options":
		next := Options{Bots: *cmd.Bots, Rounds: *cmd.Rounds, Mods: *cmd.Mods, Swap: *cmd.Swap}
		next.Level = r.options.Level
		if cmd.Level != nil {
			next.Level = *cmd.Level
		}
		if next.Bots < 0 || next.Bots > maxBots || next.Mods < 0 || next.Mods > allMods || next.Level < 0 || next.Level > 2 ||
			(next.Rounds != 1 && next.Rounds != 3 && next.Rounds != 5 && next.Rounds != 10) {
			return "invalid_options"
		}
		if len(cmd.Schedule) > 0 {
			if next.Rounds == 1 || len(cmd.Schedule) != next.Rounds {
				return "invalid_options"
			}
			for _, id := range cmd.Schedule {
				if tracks[id] == nil {
					return "invalid_track"
				}
			}
		}
		order := cmd.Schedule
		// Adjusting the lobby's bots or modifiers preserves a planned cup.
		if order == nil && next.Rounds == r.options.Rounds {
			order = r.schedule
		}
		changed := next.Rounds != r.options.Rounds || !slices.Equal(order, r.schedule)
		if next == r.options && !changed {
			return ""
		}
		if changed {
			r.cup = championship{round: 1}
			r.schedule = slices.Clone(order)
			if len(order) > 0 {
				r.track = order[0]
			}
			r.clearVotes()
		}
		r.options = next
	case "roll":
		// At least one modifier, and never the same roll twice in a row.
		next := 1 + rand.IntN(allMods)
		for next == r.options.Mods || (r.mode == classic && next&blindDriver != 0) {
			next = 1 + rand.IntN(allMods)
		}
		r.options.Mods = next
	case "restart":
		r.cup = championship{round: 1}
		if len(r.schedule) > 0 {
			r.track = r.schedule[0]
		}
		r.clearVotes()
	case "tally":
		track := r.election()
		if track == "" {
			return "no_votes"
		}
		r.track = track
		r.clearVotes()
	}
	r.revision++
	r.unready(0)
	r.snapshot()
	return ""
}

// Bots take only otherwise empty grid positions. In shared modes up to
// twenty actual seats still fit; no bot can take over a human's seat ID.
type botInfo struct {
	ID    int    `json:"id"`
	Name  string `json:"name"`
	Car   string `json:"car"`
	Paint int    `json:"paint"`
	Style int    `json:"style"`
}

var botNames = [maxBots]string{"Fizz", "Pebble", "Miso", "Bubble", "Crumb", "Toast", "Mochi", "Noodle", "Basil"}
var garageIDs = slices.Sorted(maps.Keys(cars))

func (r *room) botGrid() []botInfo {
	if r.race != nil {
		return r.race.grid
	}
	if r.options.Bots == 0 {
		return nil
	}
	spaces := maxCars
	for _, s := range r.seats {
		if s != nil && s.id == s.team {
			spaces--
		}
	}
	grid := make([]botInfo, min(spaces, r.options.Bots))
	for i := range grid {
		model := cars[garageIDs[i%len(garageIDs)]]
		grid[i] = botInfo{ID: maxPlayers + 1 + i, Name: botNames[i], Car: model.ID, Paint: model.Paint}
	}
	return grid
}

func randomGrid() []string {
	choices := slices.Clone(garageIDs)
	rand.Shuffle(len(choices), func(i, j int) { choices[i], choices[j] = choices[j], choices[i] })
	return choices
}
