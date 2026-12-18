package main

import "math/bits"

const (
	classic     = "classic"
	pairs       = "pairs"
	trios       = "trios"
	guidedPairs = "guided"
	guidedTrios = "guided3"
)

const (
	gas = 1 << iota
	stop
	left
	right
	drift
	recoverCar
	allActions = gas | stop | left | right | drift | recoverCar
)

func guided(mode string) bool { return mode == guidedPairs || mode == guidedTrios }

// Groups are ordered smallest first. Leave three at the end of an odd
// pairs lobby. In trios, take pairs until the remaining count divides by 3.
func nextGroup(mode string, remaining int) int {
	if mode == classic || remaining == 1 {
		return 1
	}
	if remaining == 3 || ((mode == trios || mode == guidedTrios) && remaining%3 == 0) {
		return 3
	}
	return 2
}

func (r *room) regroup() {
	var members []*seat
	for _, s := range r.seats {
		if s != nil {
			members = append(members, s)
		}
	}
	for len(members) > 0 {
		size := nextGroup(r.mode, len(members))
		masks := [3]int{allActions}
		switch {
		case guided(r.mode):
			// The captain starts. Gate handoffs never rewrite the lobby split.
		case size == 2:
			masks = [3]int{gas | stop | drift, left | right | recoverCar}
		case size == 3:
			masks = [3]int{gas | recoverCar, left | right, stop | drift}
		}
		for i, s := range members[:size] {
			s.team, s.controls = members[0].id, masks[i]
		}
		members = members[size:]
	}
}

// Accept manual groups in any seat order. Validate the whole proposal
// before changing the lobby, including captain identity and group sizes.
func (r *room) validCrew(proposal []assignment) bool {
	var roster [maxPlayers]assignment
	var used, sizes [maxPlayers]int
	count := 0
	for _, s := range r.seats {
		if s != nil {
			count++
		}
	}
	if len(proposal) != count {
		return false
	}
	for _, a := range proposal {
		i, team := a.ID-1, a.Team-1
		if i < 0 || i >= len(r.seats) || r.seats[i] == nil || roster[i].ID != 0 ||
			team < 0 || team >= len(r.seats) || r.seats[team] == nil ||
			a.Controls < 0 || a.Controls > allActions || used[team]&a.Controls != 0 {
			return false
		}
		roster[i] = a
		used[team] |= a.Controls
		sizes[team]++
	}
	var expected [4]int
	for count > 0 {
		size := nextGroup(r.mode, count)
		expected[size]++
		count -= size
	}
	for _, a := range proposal {
		team := a.Team - 1
		size := sizes[team]
		if roster[team].Team != a.Team || used[team] != allActions || size > 3 ||
			(!guided(r.mode) && bits.OnesCount(uint(a.Controls))*size != 6) ||
			(guided(r.mode) && ((a.ID == a.Team && a.Controls != allActions) || (a.ID != a.Team && a.Controls != 0))) {
			return false
		}
		if a.ID == a.Team {
			expected[size]--
			if expected[size] < 0 {
				return false
			}
		}
	}
	return true
}

// Race inputs belong to a seat, even when several people share one car.
// The base control masks in the lobby remain unchanged through results.
type driver struct {
	seat                           *seat
	mask, seq, lastInput, nextHorn int
	base, nextCall, tune           int
	input                          controls
}

func (p *driver) assigned() int {
	if p.base != 0 {
		return p.base
	}
	return p.seat.controls
}

// Rotate only the driver's in-race role. If a player is absent their
// new controls are redistributed too. Rematches use the original roles.
func (d *racer) rotate(tick int) {
	first := d.crew[0].assigned()
	for i, p := range d.crew {
		p.input, p.tune = controls{}, 0
		p.base = first
		if i+1 < len(d.crew) {
			p.base = d.crew[i+1].assigned()
		}
	}
	d.swapTick = 0
	d.reassign(tick)
}

// A disconnected player's reserved seat keeps the car in the race
// throughout the reconnect grace period, even when nobody is online.
func (d *racer) hasSeats(seats []*seat) bool {
	for _, p := range d.crew {
		if seats[p.seat.id-1] != nil {
			return true
		}
	}
	return false
}

func (r *room) drive(s *seat, cmd command) {
	if r.race == nil || s.watching() || (r.race.phase != "countdown" && r.race.phase != "racing") {
		return
	}
	d := r.race.cars[s.team-1]
	if d.finishMS != 0 {
		return
	}
	p := &r.race.drivers[s.id-1]
	switch cmd.Type {
	case "horn":
		if r.race.tick >= p.nextHorn {
			p.nextHorn = r.race.tick + hornCooldown
			d.honks++
			if r.race.event == sabotage && r.race.phase == "racing" {
				r.race.selectTrap(d)
			}
			if !r.race.attachTow(d) {
				r.race.blast(d)
			}
			r.raceCue(s, event{Type: "horn", ID: s.id})
		}
	case "call":
		if len(d.crew) < 2 || r.race.tick < p.nextCall {
			return
		}
		p.nextCall = r.race.tick + 60
		if d.special&helpers != 0 && p.mask == 0 {
			p.nextCall = r.race.tick + 15
			d.support(p, cmd.Cue, r.race.tick)
		}
		payload := event{Type: "call", ID: s.id, Cue: cmd.Cue}.encode()
		for _, teammate := range d.crew {
			if teammate.seat.owner != nil && d.hears(s.id, teammate.seat.id) {
				teammate.seat.owner.send(payload)
			}
		}
	case "reset":
		if p.mask&recoverCar != 0 {
			r.race.reset(d)
		}
	case "input":
		if cmd.Seq > p.seq {
			p.seq, p.lastInput = cmd.Seq, r.race.tick
			if p.mask&gas != 0 {
				p.tune = cmd.Tune
			}
			p.input = controls{*cmd.Throttle, *cmd.Steer, *cmd.Handbrake}.allowed(p.mask)
		}
	}
}

func (d *racer) online() bool {
	if d.bot != nil || d.seat.owner != nil {
		return true
	}
	for _, p := range d.crew {
		if p.seat.owner != nil {
			return true
		}
	}
	return false
}

func (in controls) allowed(mask int) controls {
	if (in.throttle > 0 && mask&gas == 0) || (in.throttle < 0 && mask&stop == 0) {
		in.throttle = 0
	}
	if (in.steer < 0 && mask&left == 0) || (in.steer > 0 && mask&right == 0) {
		in.steer = 0
	}
	in.handbrake = in.handbrake && mask&drift != 0
	return in
}

// Older protocol v8 clients always drive as captain. Keep those crews
// together without disabling checkpoint swaps for other cars in the room.
func (d *racer) rotatesBlind() bool {
	if !d.guided || len(d.crew) < 2 {
		return false
	}
	for _, p := range d.crew {
		if !p.seat.blindSwap {
			return false
		}
	}
	return true
}

// Advance from the actual driver, not the checkpoint number. Offline seats
// miss a turn and rejoin the rotation at a future checkpoint.
func (d *racer) passBlindWheel(tick int) bool {
	if !d.rotatesBlind() {
		return false
	}
	for step := 1; step < len(d.crew); step++ {
		next := (d.blindIndex + step) % len(d.crew)
		if d.crew[next].seat.owner != nil {
			d.blindIndex = next
			d.reassign(tick)
			return true
		}
	}
	return false
}

// Distribute missing actions in bit order across connected teammates in
// ascending seat order. Each input is filtered on receipt and on handoff,
// so newly assigned actions always have to arrive in a fresh command.
func (d *racer) reassign(tick int) {
	if d.guided {
		// A temporary disconnect alone cannot hand a navigator the wheel.
		d.assignDriver(d.crew[d.blindIndex])
		d.merge(tick)
		return
	}
	if d.special&helpers != 0 {
		d.helperAssignments()
		d.merge(tick)
		return
	}
	if d.twin {
		d.axleAssignments()
		d.merge(tick)
		return
	}
	var online [3]*driver
	n, missing := 0, allActions
	for _, p := range d.crew {
		p.mask = 0
		if p.seat.owner != nil {
			p.mask = p.assigned()
			missing &^= p.mask
			online[n] = p
			n++
		}
	}
	if n > 0 {
		for i := 0; missing != 0; i++ {
			bit := missing & -missing
			online[i%n].mask |= bit
			missing &^= bit
		}
	}
	for _, p := range d.crew {
		p.input = p.input.allowed(p.mask)
		if p.mask&gas == 0 {
			p.tune = 0
		}
	}
	d.handoff()
	d.merge(tick)
}

func (d *racer) merge(tick int) {
	d.input, d.held, d.tune = controls{}, 0, 0
	if d.finishMS != 0 {
		return
	}
	if d.twin {
		d.mergeAxles(tick)
		return
	}
	for _, p := range d.crew {
		if p.seat.owner == nil || tick-p.lastInput > inputLifetime {
			p.input, p.tune = controls{}, 0
			continue
		}
		if p.mask&gas != 0 {
			d.tune = p.tune
		}
		in := p.input
		if in.throttle < 0 {
			d.held |= stop
			d.input.throttle = in.throttle
		} else if in.throttle > 0 {
			d.held |= gas
			if d.held&stop == 0 {
				d.input.throttle = in.throttle
			}
		}
		if in.steer < 0 {
			d.held |= left
			d.input.steer = in.steer
		} else if in.steer > 0 {
			d.held |= right
			d.input.steer = in.steer
		}
		if in.handbrake {
			d.held |= drift
			d.input.handbrake = true
		}
	}
	d.supportGear(tick)
	if d.held&(left|right) == left|right {
		d.input.steer = 0
	}
}
