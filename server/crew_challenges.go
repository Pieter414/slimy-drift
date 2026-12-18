package main

import "math/rand/v2"

// A shared race may override seats without rewriting the host's saved split.
// Each room message still carries a complete six-bit base assignment so a
// rematch, disconnect or return to the editor cannot lose anyone's controls.
const (
	trustPeriod = 15 * 60
	helpers     = remoteMechanic | backseatCamera
)

func blockedCrew(mode string) int {
	switch mode {
	case pairs, trios:
		return brokenTelephone
	case guidedTrios:
		return blindDriver | (crewExtras &^ brokenTelephone)
	default:
		return blindDriver | crewExtras
	}
}

func (o Options) crewValid() bool {
	roles := o.Mods & crewExtras
	return roles == 0 || (!o.Swap && roles&(roles-1) == 0 && o.Mods&blindDriver == 0 &&
		(roles != remoteMechanic || o.Mods&damageMask != 0))
}

type crewState struct {
	blindIndex                         int // Captain first, then other seats in ascending order.
	special                            int
	gear                               int
	nextRepair, nextCool, viewDeadline int
	view                               int
}

// Randomness belongs to the server. Every draw gives each driver exactly
// 6/n actions. If a redraw is identical for any seat, rotate the prior split.
func (d *racer) trustDraw(tick int) {
	if len(d.crew) < 2 {
		d.swapTick = 0
		return
	}
	order := rand.Perm(6)
	var masks [3]int
	for i, bit := range order {
		masks[i%len(d.crew)] |= 1 << bit
	}
	for i, p := range d.crew {
		if masks[i] == p.assigned() {
			d.rotate(tick)
			return
		}
	}
	for i, p := range d.crew {
		p.input, p.tune, p.base = controls{}, 0, masks[i]
	}
	d.swapTick = 0
	d.reassign(tick)
}

func (d *racer) prepareSwap(tick int) bool {
	if d.finishMS != 0 {
		return false
	}
	if d.special == trustFall && tick > greenTick && (tick-greenTick)%trustPeriod == trustPeriod-180 {
		d.swapTick = tick + 180
	}
	if d.swapTick == 0 || tick < d.swapTick {
		return false
	}
	if d.special == trustFall {
		d.trustDraw(tick)
	} else {
		d.rotate(tick)
	}
	return true
}

// The next seat in rotation relays directions. Do not skip an absent
// messenger here: that would connect the driver directly to the navigator.
func (d *racer) relaySeat() int {
	if len(d.crew) < 2 {
		return 0
	}
	return d.crew[(d.blindIndex+1)%len(d.crew)].seat.id
}

func (d *racer) hears(from, to int) bool {
	return d.special != brokenTelephone || from == to || from == d.relaySeat() || to == d.relaySeat()
}

// Horns and reactions can also carry directions. Keep those cues public
// outside the car, but enforce the same route as voice within a trio.
func (r *room) raceCue(from *seat, cue event) {
	d := r.race.cars[from.team-1]
	if d == nil || d.finishMS != 0 {
		return
	}
	packet := cue.encode()
	for _, to := range r.seats {
		if to == nil || to.owner == nil || (from.team == to.team && !d.hears(from.id, to.id)) {
			continue
		}
		to.owner.send(packet)
	}
}

func (d *racer) helperAssignments() {
	var pilot *driver
	for _, p := range d.crew {
		if p.seat.owner != nil && (p.seat == d.seat || pilot == nil) {
			pilot = p
		}
	}
	d.assignDriver(pilot)
}

func (d *racer) assignDriver(pilot *driver) {
	for _, p := range d.crew {
		next := 0
		if p == pilot && p.seat.owner != nil {
			next = allActions
		}
		if p.mask != next {
			p.input, p.tune = controls{}, 0
		}
		p.mask = next
	}
}

// Buttons are the same four radio slots on touch, keyboard and gamepad.
// A mechanic never gets access to the driver's throttle or steering values.
func (d *racer) support(p *driver, word string, tick int) {
	if p.mask != 0 || p.seat.owner == nil || tick < greenTick {
		return
	}
	switch d.special {
	case backseatCamera:
		d.view = map[string]int{"left": 1, "go": 0, "brake": 2, "right": -1}[word]
		d.viewDeadline = tick + 240
	case remoteMechanic:
		switch word {
		case "left":
			d.gear = max(1, d.gear-1)
		case "right":
			d.gear = min(5, d.gear+1)
		case "go":
			if tick >= d.nextCool {
				d.Heat, d.Temp = max(0, d.Heat-40), max(0, d.Temp-30)
				d.nextCool = tick + 8*60
			}
		case "brake":
			if tick >= d.nextRepair {
				d.Lost, d.Flat, d.Pull, d.Wear = 0, 0, 0, max(0, d.Wear-60)
				d.stun = 0
				d.nextRepair = tick + 20*60
			}
		}
	}
}

func (d *racer) supportGear(tick int) {
	if d.special&helpers == 0 {
		return
	}
	assisted := false
	for _, p := range d.crew {
		if p.seat.owner != nil && p.mask == 0 {
			assisted = true
		}
	}
	if !assisted || tick >= d.viewDeadline {
		d.view = 0
	}
	if assisted && d.special == remoteMechanic {
		d.tune = d.tune/6*6 + max(1, d.gear)
	}
}
