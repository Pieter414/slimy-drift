package main

import (
	"cmp"
	"math"
)

// Event IDs are stable on the wire and in SDR3. The empty event is the
// original first-across circuit. Event meters and winners belong to the
// server, never client commands. See client/driving/events.gd.
const (
	wrongWay  = "wrong_way"
	potato    = "potato"
	cops      = "cops"
	arena     = "arena"
	infection = "infection"
	delivery  = "delivery"
	tandem    = "tandem"
	relay     = "relay"
	lava      = "lava"
	seek      = "seek"
	teams     = "teams"
	chained   = "chained"
	kiri      = "kiri"
	haunted   = "haunted"
	sabotage  = "sabotage"
	double    = "double"
	crown     = "crown"
	convoy    = "convoy"
	bounty    = "bounty"
	boss      = "boss"
	journey   = "journey"
	hideTicks = 20 * 60
)

func validEvent(name string) bool {
	switch name {
	case "", wrongWay, potato, cops, arena, infection, delivery, tandem, relay, lava, seek, teams,
		chained, kiri, haunted, sabotage, double, crown, convoy, bounty, boss, journey:
		return true
	}
	return false
}

func blockedMods(name string) int {
	switch name {
	case seek, arena:
		return suddenDeath | doubleBack | shrinkingRoad | musicalCars | sharedFate | invisibleRivals |
			lowGravity | bouncySuspension | reverseCircuit | surfaceMods | fuelStops | breakawayRoad | raceDirector | fastBlowouts | towAssist
	case cops, infection, potato, lava, tandem:
		return suddenDeath
	case relay:
		return blindDriver | crewExtras
	case chained:
		return suddenDeath | doubleBack | sharedFate | invisibleRivals | towAssist
	case kiri:
		return suddenDeath | noBrakes | randomGarage | musicalCars
	case haunted:
		return doubleBack
	case sabotage:
		return doubleBack | explosiveHorn | towAssist
	case double:
		return blindDriver | noBrakes | crewExtras
	case crown, bounty:
		return suddenDeath | doubleBack | invisibleRivals
	case convoy:
		return suddenDeath | doubleBack | invisibleRivals | randomGarage | musicalCars | tinyTrouble
	case boss:
		return suddenDeath | doubleBack
	case journey:
		return suddenDeath | musicalCars | randomGarage
	}
	return 0
}

func (r *race) platform() bool { return r.event == arena || r.event == seek }

// This is a compact state shared by the HUD, spectators and replays. Job
// denotes the active driver in Relay, or a role / squad in other events.
type EventState struct {
	Job      int           `json:"job,omitempty"`
	Meter    int           `json:"meter,omitempty"`
	Until    int           `json:"until,omitempty"`
	Opposite bool          `json:"opposite,omitempty"`
	Echoes   *[][4]float64 `json:"echoes,omitempty"` // previous laps, x/y/z/yaw
}

func (r *race) courseFor(d *racer) *circuit {
	if d.Opposite && r.other != nil {
		return r.other
	}
	return r.track
}

func (r *race) prepareEvent() bool {
	if r.event == wrongWay || r.mods&doubleBack != 0 {
		r.other = r.track.twoWay(!r.track.backwards)
		r.track = r.track.twoWay(r.track.backwards)
		if r.other == nil || r.track == nil {
			return false
		}
	}
	duration := r.startRules.Duration
	switch r.event {
	case seek:
		r.mods |= tinyTrouble
		r.deadlineMS = cmp.Or(duration, 110) * 1000
	case arena, crown, bounty:
		r.deadlineMS = cmp.Or(duration, 90) * 1000
	case tandem:
		r.deadlineMS = cmp.Or(duration, 150) * 1000
	case infection:
		r.deadlineMS = cmp.Or(duration, 120) * 1000
	default:
		r.deadlineMS = cmp.Or(r.startRules.Limit*1000, lapTimeMS*r.laps)
	}
	return true
}

func (r *race) placeGrid(d *racer) {
	position := d.startPlace
	d.Opposite = r.event == wrongWay && position%2 == 0
	index := position
	if r.event == wrongWay {
		// Single file on opposite sides of the centreline, facing one
		// another. Do not spawn two cars at the same point.
		index = position - (position+1)%2
	}
	c := r.courseFor(d)
	d.body = c.grid(index)
	d.previous = c.nearest(d.pos).progress
	switch r.event {
	case teams, cops:
		d.Job = 1 + d.slot%2
	case seek, infection, potato:
		if d.slot == 0 {
			d.Job = 1
			if r.event == potato {
				d.Until = greenTick + 18*60
			}
			if r.event == seek {
				d.Until = greenTick + hideTicks
			}
		}
	case delivery:
		d.Meter = 100
	case tandem:
		d.Job = 1 + d.slot/2
	case chained:
		d.Job = 1 + d.slot/2
	case kiri:
		d.spec = cars["angkot"]
	case convoy:
		d.Meter = 100
		if d.slot == 0 {
			d.Job, d.spec = 1, cars["oleng"]
		} else {
			d.Job = 2 + (d.slot-1)%2
		}
	case haunted:
		d.haunt = &lapHistory{}
	case double:
		d.Job, d.Meter, d.Until = 10, 100, 100
	}
	if r.platform() {
		angle := float64(position-1) * math.Pi / 5
		d.pos = vec{math.Sin(angle) * 17, math.Cos(angle) * 17}
		d.yaw, d.y = angle, r.deck()
	}
}

func (r *race) deck() float64 { return r.track.segments[0].height + 44 }
func (r *race) ring() float64 {
	if r.event == seek {
		return 105
	}
	return max(2., 36.-max(0., float64(r.tick-greenTick-6*60))*.0075)
}

// Crates provide real cover in the hide-and-seek playground. No collision
// mesh sampling or random number streams are shared with clients.
func crate(i int) vec {
	a := float64(i%10)*math.Pi/5 + float64(i/10)*.31
	radius := 28. + float64(i/10)*27.
	return vec{math.Sin(a) * radius, math.Cos(a) * radius}
}

func (r *race) platformSurface(d *racer) {
	if r.event == seek {
		for i := 0; i < 30; i++ {
			offset := d.pos.sub(crate(i))
			length := offset.length()
			if length >= 7.5 || length == 0 {
				continue
			}
			normal := offset.mul(1 / length)
			d.pos = d.pos.add(normal.mul(7.5 - length))
			d.vel = d.vel.sub(normal.mul(1.5 * min(0., d.vel.dot(normal))))
		}
	}
	if d.pos.length() > r.ring() {
		if r.event == arena {
			r.retire(d)
			return
		}
		// Hiders cannot leave the search area. Rejoin inside the ring.
		d.pos = d.pos.mul(93 / d.pos.length())
		d.vel = d.vel.mul(-.3)
		d.recoveries++
	}
	d.y, d.vy, d.air, d.pitch, d.fall = r.deck(), 0, 0, 0, 0
	d.offroad = false
}

func (r *race) retire(d *racer) {
	d.retiredTick = r.tick
	d.finish(-1)
}

func (r *race) win(d *racer) {
	d.finishTick = float64(r.tick - greenTick)
	d.finish(max(1, r.timeMS()))
}

func (r *race) eventHit(a, b *racer) {
	switch r.event {
	case convoy:
		if a.Job == 1 && b.Job == 2 || a.Job == 2 && b.Job == 1 {
			truck := r.order[0]
			if r.tick >= truck.Until {
				truck.Meter = max(0, truck.Meter-12-int(math.Round(10*truck.crash)))
				truck.Until = r.tick + 75
			}
		}
	case crown:
		if a.Job != b.Job && r.tick >= r.cooldown {
			a.Job, b.Job = b.Job, a.Job
			r.cooldown = r.tick + 75
			r.stalled = 0
		}
	case bounty:
		if a.mission == b.seat.id && !b.offroad {
			a.claim = r.tick + 4*60
		}
		if b.mission == a.seat.id && !a.offroad {
			b.claim = r.tick + 4*60
		}
	case potato:
		if r.tick >= r.cooldown && a.Job != b.Job {
			a.Job, b.Job = b.Job, a.Job
			a.Until, b.Until = b.Until, a.Until
			r.cooldown = r.tick + 90
		}
	case infection:
		if a.Job != b.Job && r.tick >= r.cooldown {
			a.Job, b.Job = 1, 1
			r.cooldown = r.tick + 36
		}
	case delivery:
		for _, d := range []*racer{a, b} {
			if r.tick >= d.Until && d.Meter > 0 {
				d.Meter = max(0, d.Meter-25)
				d.Until = r.tick + 45
			}
		}
	case cops:
		if a.Job != b.Job {
			if a.Job == 1 {
				a, b = b, a
			}
			if r.tick >= b.Until {
				b.Meter += 30
				b.Until = r.tick + 60
			}
		}
	}
}

func (r *race) eventInputs() {
	if r.event == "" {
		return
	}
	if r.event == chained {
		r.linkedInputs()
	}
	elapsed := r.tick - greenTick
	for _, d := range r.order {
		if d.finishMS != 0 {
			continue
		}
		if r.event == seek && d.Job == 1 && elapsed <= hideTicks {
			d.vel, d.input, d.held = vec{}, controls{}, 0
			d.protect = 1
			continue
		}
		if r.event == delivery && d.Meter == 0 {
			d.input, d.held = controls{}, 0
			d.vel = d.vel.mul(.92)
			if r.tick >= d.Until {
				d.Meter = 100
			}
		}
		if d.bot == nil && d.standIn == nil {
			continue
		}
		switch r.event {
		case kiri, crown, convoy, bounty, sabotage, chained:
			r.eventPilot(d)
		}
		if r.platform() || r.event == cops || r.event == infection || r.event == potato {
			r.chase(d)
		}
		if r.event == tandem && math.Abs(d.input.steer) > .46 && d.vel.length() > 9 {
			d.input.handbrake = true
			d.held |= drift
		}
	}
}

// AI uses exactly the players' controls. Road pursuits commit only at a
// short distance; the existing speed plan still takes care of jump gaps.
func (r *race) chase(d *racer) {
	if !r.platform() && d.Job != 1 && !(r.event == cops && d.Job == 2) {
		return
	}
	if r.event == cops && d.Job != 2 {
		return
	}
	var nearest *racer
	gap := math.Inf(1)
	for _, b := range r.order {
		if b == d || b.finishMS != 0 || (r.event != arena && b.Job == d.Job) {
			continue
		}
		if dist := d.pos.sub(b.pos).length(); dist < gap {
			nearest, gap = b, dist
		}
	}
	if nearest == nil {
		return
	}
	// A rookie follows the bumper. A pro aims ahead to intercept.
	lead := .32
	if d.bot != nil {
		lead *= 1 - d.bot.caution
	}
	target := nearest.pos.add(nearest.vel.mul(lead))
	if !r.platform() && (gap > 14 || math.Abs(d.y-nearest.y) > 2 || forward(d.yaw).dot(target.sub(d.pos)) < 0) {
		return
	}
	if r.event == arena && d.pos.add(d.vel.mul(.96)).length() > r.ring()*.88 {
		target = vec{}
	}
	if r.event == seek {
		if d.Job != 1 {
			// Circle the far side of cover until the seeker closes in.
			target = crate(20 + d.slot%10).mul(1.14)
			if gap < 27 {
				target = d.pos.sub(nearest.pos.sub(d.pos)).mul(.75)
			}
		}
		for i := 0; i < 30; i++ {
			offset := crate(i).sub(d.pos)
			if offset.length() < 14 && offset.dot(target.sub(d.pos)) > 0 {
				target = crate(i).add(offset.right().mul(10 / max(.01, offset.length())))
				break
			}
		}
	}
	angle := forward(d.yaw).angleTo(target.sub(d.pos))
	pace := 16.
	if r.event == arena {
		pace = 8
	}
	if math.Abs(angle) > 1.15 {
		pace = 3
	}
	if r.event == seek && d.Job != 1 && target.sub(d.pos).length() < 4 {
		pace = 0
	}
	d.input = controls{clamp((pace-d.vel.length())*.5, -1, 1), clamp(angle*2, -1, 1), false}
	d.held = 0
	if d.input.steer > 0 {
		d.held |= right
	} else if d.input.steer < 0 {
		d.held |= left
	}
	if d.input.throttle > 0 {
		d.held |= gas
	} else if d.input.throttle < 0 {
		d.held |= stop
	}
}

func (r *race) eventStep() bool {
	switch r.event {
	case chained:
		r.chainResults()
		return false
	case sabotage:
		r.springTraps()
		return false
	case haunted:
		return false
	case convoy:
		return r.truckRun()
	case boss:
		return r.slimeChase()
	case bounty, crown:
		return r.timedContest()
	case double, kiri, journey:
		return false
	}
	if r.event == "" || r.event == wrongWay || r.event == delivery || r.event == teams || r.event == relay {
		return false
	}
	active := make([]*racer, 0, maxCars)
	for _, d := range r.order {
		if d.finishMS == 0 {
			active = append(active, d)
		}
	}
	if len(active) == 0 {
		return true
	}
	elapsed := r.tick - greenTick
	switch r.event {
	case potato:
		var holder *racer
		for _, d := range active {
			if d.Job != 0 {
				holder = d
			}
		}
		if holder != nil && r.tick >= holder.Until && len(active) > 1 {
			r.retire(holder)
			holder = nil
		}
		if holder == nil {
			for _, d := range active {
				if d.finishMS == 0 {
					d.Job = 1
					d.Until = r.tick + 18*60
					break
				}
			}
		}
	case arena:
		// Two parked cars may both fit inside the last two metres. At
		// the horn, closest to the center wins, then stable grid order.
		if r.timeMS() >= r.deadlineMS {
			winner := active[0]
			for _, d := range active[1:] {
				if d.pos.length() < winner.pos.length() {
					winner = d
				}
			}
			for _, d := range active {
				if d == winner {
					r.win(d)
				} else {
					r.retire(d)
				}
			}
			return true
		}
	case lava:
		front := (float64(elapsed)/60. - 16.) / float64(lapTimeMS/1000) * 1.7
		for _, d := range active {
			if d.progress < front {
				r.retire(d)
			}
		}
	case cops, seek, infection:
		var pursuers, runners []*racer
		for _, d := range active {
			hunter := d.Job == 1
			if r.event == cops {
				hunter = d.Job == 2
			}
			if hunter {
				pursuers = append(pursuers, d)
			} else {
				runners = append(runners, d)
			}
		}
		if (r.event == cops && elapsed > 3*60) || (r.event == seek && elapsed > hideTicks) {
			for _, d := range runners {
				for _, p := range pursuers {
					if p.pos.sub(d.pos).length() > 4.6 || math.Abs(p.y-d.y) > 2.8 {
						continue
					}
					if r.event == seek {
						d.Meter = 100
					} else if d.vel.length() < 5 {
						d.pin++
						d.Meter += d.pin % 2
					}
				}
				if d.Meter >= 100 {
					r.retire(d)
				}
			}
		}
		escaped := false
		for _, d := range r.order {
			if d.finishMS > 0 {
				escaped = true
			}
		}
		caught := true
		for _, d := range runners {
			if d.finishMS == 0 {
				caught = false
			}
		}
		if escaped || caught || len(pursuers) == 0 || r.timeMS() >= r.deadlineMS {
			for _, d := range active {
				if d.finishMS != 0 {
					continue
				}
				hunter := d.Job == 1
				if r.event == cops {
					hunter = d.Job == 2
				}
				if hunter == caught && !escaped || (!hunter && escaped) {
					r.win(d)
				} else {
					r.retire(d)
				}
			}
			return true
		}
	case tandem:
		done := r.timeMS() >= r.deadlineMS
		for _, d := range r.order {
			if d.finishMS > 0 {
				done = true
			}
			if d.finishMS != 0 || d.drifting < .1 {
				continue
			}
			for _, b := range r.order {
				if b.Job != d.Job || b.slot <= d.slot || b.finishMS != 0 || b.drifting < .1 || math.Abs(b.y-d.y) > 2 {
					continue
				}
				dist := d.pos.sub(b.pos).length()
				if dist < 16 {
					points := 1 + int((16.-dist)*.24)
					b.Meter += points
					d.Meter += points
				}
			}
		}
		if done {
			for _, d := range active {
				r.win(d)
			}
			return true
		}
	}
	if (r.event == arena || r.event == potato || r.event == lava) && len(r.order) > 1 {
		for _, d := range r.order {
			// A finisher is already safe. Keep the last trailing car racing.
			if d.finishMS > 0 {
				return false
			}
		}
		var survivor *racer
		for _, d := range active {
			if d.finishMS != 0 {
				continue
			}
			if survivor != nil {
				return false
			}
			survivor = d
		}
		if survivor != nil {
			r.win(survivor)
		}
		return true
	}
	return false
}

// A baton passes every two checkpoints. An absent driver is skipped until
// the next change; no stale throttle or brake crosses a handoff.
func (d *racer) handoff() {
	if !d.relay {
		return
	}
	next := 0
	for i := 0; i < len(d.crew); i++ {
		p := d.crew[(max(0, d.gates-1)/2+i)%len(d.crew)]
		if p.seat.owner != nil {
			next = p.seat.id
			break
		}
	}
	for _, p := range d.crew {
		if next != d.Job {
			p.input = controls{}
			p.tune = 0
		}
		p.mask = 0
		if p.seat.id == next {
			p.mask = allActions
		}
	}
	d.Job = next
}
func needsRivals(name string) bool {
	switch name {
	case "", delivery, relay, lava, kiri, haunted, sabotage, double, boss, journey:
		return false
	}
	return true
}

func (r *race) chaser(d *racer) bool {
	return (r.event == cops && d.Job == 2) || (r.event == infection && d.Job == 1) ||
		(r.event == convoy && d.Job != 1)
}
