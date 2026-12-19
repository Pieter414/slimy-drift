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
	earthquake
	magnetCars
	repulsion
	invisibleRivals
	slipperySlime
	bouncySuspension
	shrinkingRoad
	fogOfWar
	looseCargo
	doubleBack
	arcadeDamage
	hardcoreDamage
	floodWater
	stickyMud
	looseSand
	crosswinds
	breakawayRoad
	fuelStops
	towAssist
	fastBlowouts
	nightShift
	trustFall
	brokenTelephone
	remoteMechanic
	backseatCamera
	raceDirector
	crewExtras   = trustFall | brokenTelephone | remoteMechanic | backseatCamera
	surfaceMods  = floodWater | stickyMud | looseSand
	damageMask   = arcadeDamage | hardcoreDamage
	modifierMask = ((raceDirector << 1) - 1) &^ damageMask
	// Damage is a choice, never two independent toggles.
	allMods = hardcoreDamage | modifierMask
	// These affect another vehicle, or require a collision or model exchange.
	// Count cars, not seats. A single shared car can still play other rules.
	rivalModifiers = bumperCars | suddenDeath | sharedFate | growingCars | explosiveHorn |
		musicalCars | magnetCars | repulsion | invisibleRivals | slipperySlime | looseCargo | towAssist
)

func validMods(mask int) bool {
	return mask >= 0 && mask <= allMods && mask&damageMask != damageMask
}

func blockedOptions(event, mode string) int {
	blocked := blockedMods(event) | blockedCrew(mode)
	if mode != pairs && mode != trios {
		blocked |= blindDriver
	} else if event != relay {
		// Both of a trio's brake/drift controls would be ineffective.
		// Relay hands a driver the whole car, so it has no split to protect.
		blocked |= noBrakes
	}
	return blocked
}

type Options struct {
	StartRules StartRules `json:"start_rules"`
	Knockout   bool       `json:"knockout,omitempty"`
	Event      string     `json:"event,omitempty"`
	Bots       int        `json:"bots"`
	Level      int        `json:"level"`
	Rounds     int        `json:"rounds"`
	Mods       int        `json:"mods"`
	Swap       bool       `json:"swap"`
}

// A lap-changing rule must survive at least the first finish line.
// Enforce this for manual picks, random rolls, presets and later lap edits.
func (o Options) minimumLaps() int {
	if o.Event == haunted || o.Event == sabotage {
		return 2
	}
	if o.Swap || o.Mods&(musicalCars|shrinkingRoad|doubleBack) != 0 {
		return 2
	}
	return 1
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
	bracket    bracket
	condition  map[int]VehicleState
	teamScores [2]int
	round      int
	played     []string
	scores     map[int]standing
	lastPlace  map[int]int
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
	if r.race.event == journey {
		r.saveCondition()
	}
	r.cup.played = append(r.cup.played, r.track)
	if r.cup.scores == nil {
		r.cup.scores = make(map[int]standing)
	}
	r.cup.lastPlace = make(map[int]int)
	for _, d := range r.race.cars {
		if d == nil {
			continue
		}
		place := r.race.place(d)
		r.cup.lastPlace[d.seat.id] = place
		// One finish per vehicle. Personal points still go to every crew member.
		if len(r.playlist) == 0 && r.race.event == teams && d.Job >= 1 && d.Job <= 2 && d.finishMS > 0 {
			r.cup.teamScores[d.Job-1] += finishPoints[place-1]
		}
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
	if r.options.Knockout {
		r.scoreDuel()
	}
}

func (r *room) nextRound() {
	if r.options.Rounds <= 1 || r.cup.round >= r.options.Rounds {
		r.restartCup()
		return
	}
	// Vacant seats may now be reused. A new player starts with zero.
	for i, s := range r.seats {
		if s == nil {
			r.cup.release(i + 1)
		}
	}
	r.cup.round++
	r.pickRound()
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
		next, reason := r.parseOptions(cmd, r.mode)
		if reason != "" {
			return reason
		}
		order := cmd.Schedule
		// Adjusting the lobby's bots or modifiers preserves a planned cup.
		if order == nil && next.Rounds == r.options.Rounds {
			order = r.schedule
		}
		changed := next.Rounds != r.options.Rounds || !slices.Equal(order, r.schedule) ||
			next.Knockout != r.options.Knockout || !slices.Equal(cmd.Playlist, r.playlist) ||
			(len(cmd.Playlist) == 0 && (next.Event == teams) != (r.options.Event == teams)) ||
			(next.Event == journey) != (r.options.Event == journey)
		if !changed {
			if len(r.playlist) > 0 && next.Event != r.options.Event {
				return "invalid_options"
			}
			if next == r.options {
				return ""
			}
		}
		r.options = next
		if changed {
			r.schedule = slices.Clone(order)
			r.playlist = slices.Clone(cmd.Playlist)
			r.restartCup()
			r.clearVotes()
		}
	case "roll":
		// Leave the chosen event and damage level alone. Match the picker
		// by rolling two to four compatible modifiers with no duplicates.
		blocked := blockedOptions(r.options.Event, r.mode)
		for _, leg := range r.playlist {
			blocked |= blockedOptions(leg, r.mode)
		}
		if r.humanCars()+r.options.Bots < 2 {
			blocked |= rivalModifiers
		}
		if r.occupancy() < 2 {
			blocked |= blindDriver | crewExtras
		}
		if r.occupancy()%3 != 0 {
			blocked |= brokenTelephone
		}
		if r.options.Swap {
			blocked |= crewExtras
		}
		if r.options.Mods&damageMask == 0 {
			blocked |= remoteMechanic
		}
		if r.options.Event == seek || slices.Contains(r.playlist, seek) {
			blocked |= tinyTrouble // Automatically enabled for the event.
		}
		next := r.options.Mods
		for next == r.options.Mods {
			next = r.options.Mods & damageMask
			for count := 2 + rand.IntN(3); count > 0; {
				flag := 1 << rand.IntN(42)
				if flag&damageMask != 0 || blocked&flag != 0 || next&flag != 0 || !(Options{Mods: next | flag, Swap: r.options.Swap}).crewValid() {
					continue
				}
				next |= flag
				count--
			}
		}
		r.options.Mods = next
	case "restart":
		r.restartCup()
		r.clearVotes()
	case "tally":
		track := r.election()
		if track == "" {
			return "no_votes"
		}
		r.track = track
		r.clearVotes()
	}
	r.laps = max(r.laps, r.minimumLaps())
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

func (r *room) humanCars() int {
	count := 0
	for _, s := range r.seats {
		if s != nil && s.id == s.team {
			count++
		}
	}
	return count
}

func (r *room) botGrid() []botInfo {
	if r.race != nil {
		return r.race.grid
	}
	if r.options.Bots == 0 {
		return nil
	}
	spaces := maxCars - r.humanCars()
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

// Validate the whole proposal before changing any roster, vote or cup data.
func (r *room) parseOptions(cmd command, mode string) (Options, string) {
	next := Options{Knockout: cmd.Knockout, Event: cmd.Event, Bots: *cmd.Bots, Rounds: *cmd.Rounds, Mods: *cmd.Mods, Swap: *cmd.Swap}
	if cmd.Start.StartRules != nil {
		next.StartRules = *cmd.Start.StartRules
		if !next.StartRules.valid() {
			return Options{}, "invalid_options"
		}
	} else if cmd.Type == "options" {
		next.StartRules = r.options.StartRules
	}
	next.Level = r.options.Level
	if cmd.Level != nil {
		next.Level = *cmd.Level
	}
	if !next.accepts(cmd.Playlist, mode) {
		return Options{}, "invalid_options"
	}
	if !next.crewValid() || next.Bots < 0 || next.Bots > maxBots || !validMods(next.Mods) || next.Level < 0 || next.Level > 2 ||
		(next.Rounds != 1 && next.Rounds != 3 && next.Rounds != 5 && next.Rounds != 10) {
		return Options{}, "invalid_options"
	}
	if len(cmd.Schedule) > 0 {
		if next.Rounds == 1 || len(cmd.Schedule) != next.Rounds {
			return Options{}, "invalid_options"
		}
		for _, id := range cmd.Schedule {
			if tracks[id] == nil {
				return Options{}, "invalid_track"
			}
		}
	}

	return next, ""
}
