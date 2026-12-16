package main

// Director-only forces live above the options mask. Never accept them
// from a client, save them with a preset or leave them on recovered cars.
const (
	stormForce   = 1 << 42
	quakeForce   = 1 << 43
	bridgeForce  = 1 << 44
	warningTicks = 4 * 60
	directorRest = 10 * 60
)

type disaster struct {
	name                 string
	cost, seconds, flags int
}

var disasters = [...]disaster{
	{"storm", 25, 15, stormForce},
	{"herd", 35, 10, herdForce},
	{"fridge", 20, 8, fridgeForce},
	{"float", 30, 12, lowGravity},
	{"traffic", 30, 10, trafficForce},
	{"bridge", 40, 10, bridgeForce},
	{"night", 20, 12, nightShift},
	{"quake", 55, 30, quakeForce},
}

func findDisaster(name string) *disaster {
	for i := range disasters {
		if disasters[i].name == name {
			return &disasters[i]
		}
	}
	return nil
}

type directorState struct {
	next   int
	ID     int    `json:"id"`
	Points int    `json:"points"`
	Hazard string `json:"hazard"`
	Start  int    `json:"start"`
	End    int    `json:"end"`
	Ready  int    `json:"ready"`
}

func newDirector() *directorState {
	return &directorState{Points: 50, Ready: greenTick + 5*60}
}

func (s *directorState) active(tick int) string {
	if s == nil || tick < s.Start || tick >= s.End {
		return ""
	}
	return s.Hazard
}

func (s *directorState) effects(tick, mods int) int {
	if name := s.active(tick); name != "" {
		return mods | findDisaster(name).flags
	}
	return mods
}

func (s *directorState) call(tick int, name string) bool {
	h := findDisaster(name)
	if s == nil || h == nil || tick < s.Ready || s.Points < h.cost {
		return false
	}
	s.Points -= h.cost
	s.Hazard = h.name
	s.Start = tick + warningTicks
	s.End = s.Start + 60*h.seconds
	s.Ready = s.End + directorRest
	return true
}

// The slot belongs to the first connected spectator. Joining, dropping and
// reconnecting cannot refill points or bypass an already announced effect.
func (room *room) chooseDirector() {
	if room.race == nil || room.race.director == nil {
		return
	}
	s := room.race.director
	for _, p := range room.seats {
		if p != nil && p.id == s.ID && p.owner != nil && p.pick == nil && p.watching() {
			return
		}
	}
	s.ID = 0
	for _, p := range room.seats {
		if p != nil && p.owner != nil && p.pick == nil && p.watching() {
			s.ID = p.id
			break
		}
	}
}

func (s *directorState) advance(tick int) {
	if s == nil || tick <= greenTick {
		return
	}
	if (tick-greenTick)%60 == 0 {
		s.Points = min(100, s.Points+1)
	}
	if tick >= s.End {
		s.Hazard, s.Start, s.End = "", 0, 0
	}
	if s.ID != 0 || tick < s.Ready+180 {
		return
	}
	// Keep a complete rotation. A costly earthquake can wait a few
	// seconds to recharge rather than being starved by cheaper calls.
	if s.call(tick, disasters[s.next].name) {
		s.next = (s.next + 5) % len(disasters)
	}
}

func (r *room) direct(s *seat, name string) {
	if r.race == nil || !s.watching() || r.race.phase != "racing" {
		return
	}
	r.chooseDirector()
	d := r.race.director
	if d != nil && d.ID == s.id && d.call(r.race.tick, name) {
		r.broadcast(r.race.snapshot())
	}
}
