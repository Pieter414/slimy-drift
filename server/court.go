package main

// A single, room-wide incident is selected from actual car-to-car contact.
// Ballots are for fun. They never modify the order, times or the points.
type incident struct {
	At     int    `json:"at_ms"`
	Left   int    `json:"left"`
	Right  int    `json:"right"`
	Votes  [3]int `json:"votes"`
	Voted  uint32 `json:"voted"`
	impact float64
}

func (r *race) nominate(a, b *racer, speed float64) {
	if r.practice || speed < 3 || (r.court != nil && r.court.impact >= speed) {
		return
	}
	r.court = &incident{At: r.timeMS(), Left: a.seat.id, Right: b.seat.id, impact: speed}
}

func (r *room) judge(s *seat, cue string) {
	if r.race == nil || r.race.phase != "results" || r.race.court == nil || s.watching() || r.race.drivers[s.id-1].seat != s {
		return
	}
	bit := uint32(1) << (s.id - 1)
	c := r.race.court
	if c.Voted&bit != 0 {
		return
	}
	switch cue {
	case "left":
		c.Votes[0]++
	case "right":
		c.Votes[1]++
	case "neither":
		c.Votes[2]++
	default:
		return
	}
	c.Voted |= bit
	r.broadcast(event{Type: "verdict", Court: c})
}
