package main

import (
	"cmp"
	"encoding/json"
	"errors"
	"math/rand/v2"
	"slices"
)

type StartRules struct {
	Order     string `json:"order,omitempty"`
	Slots     string `json:"slots,omitempty"`
	Limit     int    `json:"limit,omitempty"`
	Duration  int    `json:"duration,omitempty"`
	Grace     int    `json:"grace,omitempty"`
	Interval  int    `json:"interval,omitempty"`
	Countdown int    `json:"countdown,omitempty"`
}

type startProposal struct{ *StartRules }

func (o *startProposal) UnmarshalJSON(data []byte) error {
	var fields map[string]json.RawMessage
	if json.Unmarshal(data, &fields) != nil || fields == nil {
		return errors.New("expected start rules object")
	}
	var r StartRules
	targets := map[string]any{
		"order": &r.Order, "slots": &r.Slots, "limit": &r.Limit, "duration": &r.Duration,
		"grace": &r.Grace, "interval": &r.Interval, "countdown": &r.Countdown,
	}
	for key, raw := range fields {
		if targets[key] == nil || string(raw) == "null" || json.Unmarshal(raw, targets[key]) != nil {
			return errors.New("invalid start rule")
		}
	}
	if !r.valid() {
		return errors.New("invalid start rules")
	}
	o.StartRules = &r
	return nil
}

func (s StartRules) valid() bool {
	clock := func(n int) bool { return n == 0 || (n >= 30 && n <= 1800) }
	short := func(n int) bool { return n == 0 || (n >= 5 && n <= 120) }
	if !clock(s.Limit) || !clock(s.Duration) || (s.Grace != -1 && !short(s.Grace)) || !short(s.Interval) {
		return false
	}
	switch s.Countdown {
	case 0, 1, 3, 5:
	default:
		return false
	}
	switch s.Order {
	case "", "random", "humans_last", "reverse":
		return s.Slots == ""
	case "custom":
		if len(s.Slots) < 2 || len(s.Slots) > maxCars {
			return false
		}
		var seen [maxCars]bool
		for _, digit := range s.Slots {
			i := digit - '0'
			if i < 0 || int(i) >= len(s.Slots) || seen[i] {
				return false
			}
			seen[i] = true
		}
		return true
	}
	return false
}

func (r *room) gridPositions(bots []botInfo) [maxPlayers + maxBots + 1]int {
	ids := make([]int, 0, maxCars)
	for _, s := range r.seats {
		if s != nil && s.id == s.team {
			ids = append(ids, s.id)
		}
	}
	humans := len(ids)
	for _, bot := range bots {
		ids = append(ids, bot.ID)
	}
	switch r.options.StartRules.Order {
	case "random":
		rand.Shuffle(len(ids), func(i, j int) { ids[i], ids[j] = ids[j], ids[i] })
	case "humans_last":
		ids = append(ids[humans:], ids[:humans]...)
	case "reverse":
		slices.SortStableFunc(ids, func(a, b int) int {
			return cmp.Compare(r.cup.lastPlace[b], r.cup.lastPlace[a])
		})
	case "custom":
		roster := slices.Clone(ids)
		ids = ids[:0]
		slots := r.options.StartRules.Slots
		for _, digit := range slots {
			if i := int(digit - '0'); i < len(roster) {
				ids = append(ids, roster[i])
			}
		}
		ids = append(ids, roster[min(len(slots), len(roster)):]...)
	}
	var positions [maxPlayers + maxBots + 1]int
	for i, id := range ids {
		positions[id] = i + 1
	}
	return positions
}
