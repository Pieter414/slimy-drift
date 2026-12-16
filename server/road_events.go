package main

import (
	"math"
	"math/rand/v2"
)

// The winning condition in these events belongs to eventStep. Let it
// settle the whole field before retiring anyone at the flag.
func (r *race) contestDeadline() bool {
	switch r.event {
	case infection, cops, tandem, crown, bounty, convoy, boss:
		return true
	}
	return false
}

func (r *race) initChallenges(room *room) {
	switch r.event {
	case boss:
		for _, d := range r.order {
			d.Job = min(5, 2+len(r.order))
			d.Meter = bossOrigin
		}
	case bounty:
		// A randomly shuffled cycle gives each car exactly one pursuer,
		// regardless of crew size or whether the other cars are bots.
		wheel := rand.Perm(len(r.order))
		for i, slot := range wheel {
			r.order[slot].mission = r.order[wheel[(i+1)%len(wheel)]].seat.id
		}
	case journey:
		for _, d := range r.order {
			d.Job, d.Meter = room.cup.round, room.options.Rounds
			d.VehicleState = room.cup.condition[d.seat.id]
		}
	}
}

// Carry wear with every member of the car, including a new captain
// chosen from the same crew. Keep moving parts and debris on the old map.
func (r *room) saveCondition() {
	if r.cup.condition == nil {
		r.cup.condition = make(map[int]VehicleState)
	}
	for _, d := range r.race.order {
		condition := VehicleState{Temp: d.Temp, Heat: d.Heat, Wear: d.Wear, Pull: d.Pull, Flat: d.Flat, Lost: d.Lost}
		r.cup.condition[d.seat.id] = condition
		for _, p := range d.crew {
			r.cup.condition[p.seat.id] = condition
		}
	}
}

// The captain and connected co-drivers receive their own target or
// planned trap. Never attach it to the public race or to a saved replay.
func (d *racer) sendMission() {
	if len(d.crew) == 0 {
		return
	}
	message := event{Type: "mission", ID: d.mission}.encode()
	for _, p := range d.crew {
		if p.seat.owner != nil {
			p.seat.owner.send(message)
		}
	}
}

const busLimit = 32. / 3.6

func (r *race) eventGate(d *racer) {
	gate := d.gates % gateCount
	switch r.event {
	case kiri:
		// A passenger's ride spans two gates. Job 2 and 3 keep a short
		// missed-stop / paid-fare notice on screen, both leave an empty bus.
		if gate%2 == 0 {
			return
		}
		slow := d.vel.length() <= busLimit
		if gate%4 == 1 {
			d.Job = 2
			if slow {
				d.Job = 1
			}
		} else if d.Job == 1 {
			d.Job = 2
			if slow {
				d.Job = 3
				d.Meter++
			}
		} else {
			d.Job = 0
		}
		d.Until = r.tick + 135
	case sabotage:
		if gate != 0 || d.gates == 0 || d.gates >= r.laps*gateCount {
			return
		}
		// One replacement trap per lap. Missed the horn? The crew
		// chooses a ring. The trap does not exist until the line is crossed.
		if d.mission == 0 {
			d.mission = 1 + (d.slot*5+d.gates/gateCount*3)%14
		}
		d.Job, d.Meter, d.Until = (d.mission+1)/2, 2-d.mission%2, 0
		d.mission = 0
		d.sendMission()
	}
}

func (r *race) selectTrap(d *racer) {
	if d.gates > (r.laps-1)*gateCount {
		return
	}
	gate := max(1, d.gates%gateCount)
	near := r.track.roadProject(d.pos, d.previous)
	d.mission = gate*2 - 1
	if near.offset >= 0 {
		d.mission++
	}
	d.sendMission()
}

func (r *race) springTraps() {
	for _, owner := range r.order {
		if owner.Job == 0 || owner.Until > r.tick {
			continue
		}
		seg := r.track.segments[owner.Job*(len(r.track.segments)/gateCount)]
		side := float64(owner.Meter*2 - 3)
		normal := seg.tangent.right().mul(side)
		point := seg.start.add(normal.mul(r.track.HalfWidth * .46))
		for _, d := range r.order {
			if d.finishMS != 0 || d.fall > 0 || d.protect > 0 || !d.active() ||
				math.Abs(d.y-seg.height) > 1.5 || d.pos.sub(point).length() > 1.78 {
				continue
			}
			d.vel = d.vel.add(normal.mul(8.5 / d.mass))
			d.impact(.68, side*4.2, .25)
			owner.Until = r.tick + 180
			break
		}
	}
}

// The crown moves one lap every four minutes until someone catches it.
// Compare horizontal and vertical positions separately on stacked roads.
func (r *race) looseCrown() (vec, float64) {
	n := len(r.track.segments)
	at := wrap(.015+float64(r.tick-greenTick)/(60*240), 1) * float64(n)
	segment := r.track.segments[int(at)%n]
	t := at - math.Floor(at)
	return segment.start.add(segment.delta.mul(t)), segment.height + t*segment.rise
}

func (r *race) crownStep() {
	var holder, leader *racer
	for _, d := range r.order {
		if d.Job == 1 {
			holder = d
		}
		if d.finishMS == 0 && d.active() && (leader == nil || d.progress > leader.progress) {
			leader = d
		}
	}
	if holder == nil {
		p, y := r.looseCrown()
		best := 4.2
		for _, d := range r.order {
			if d.finishMS != 0 || !d.active() || d.fall > 0 || math.Abs(d.y-y) > 2.8 {
				continue
			}
			if gap := d.pos.sub(p).length(); gap < best {
				holder, best = d, gap
			}
		}
		if holder == nil {
			return
		}
		holder.Job, r.cooldown = 1, r.tick+75
	}
	if holder.finishMS >= 0 && holder.active() && holder.fall == 0 && holder.vel.length() > 3 {
		holder.Meter++
		r.stalled = 0
	} else {
		r.stalled++
	}
	// Parking off the racing line cannot bank points or freeze the crown.
	if leader != nil && (r.stalled >= 180 || holder.finishMS < 0) {
		holder.Job, r.stalled = 0, 0
		leader.Job, r.cooldown = 1, r.tick+75
	}
}

func (r *race) bountyStep() {
	for _, d := range r.order {
		if d.finishMS < 0 || d.mission == 0 {
			continue
		}
		target := r.cars[d.mission-1]
		if d.claim >= r.tick && (target.offroad || target.fall > 0) {
			d.Meter++
			d.Until = r.tick + 120
		} else if target.finishMS >= 0 {
			continue
		}
		// Keep the previous opponent only if there isn't another live target.
		d.claim, d.mission = 0, 0
		for i := 1; i <= len(r.order); i++ {
			next := r.order[(target.slot+i)%len(r.order)]
			if next != d && next.finishMS == 0 {
				d.mission = next.seat.id
				break
			}
		}
		d.sendMission()
	}
}

func (r *race) timedContest() bool {
	if r.event == crown {
		r.crownStep()
	} else {
		r.bountyStep()
	}
	done := r.timeMS() >= r.deadlineMS
	count := 0
	for _, d := range r.order {
		if d.finishMS > 0 {
			done = true
		}
		if d.finishMS == 0 {
			count++
		}
	}
	if !done && count > 1 {
		return false
	}
	for _, d := range r.order {
		if d.finishMS == 0 {
			r.win(d)
		}
	}
	return true
}

func (r *race) truckRun() bool {
	truck := r.order[0]
	defenders := false
	for _, d := range r.order[1:] {
		if d.finishMS != 0 || !d.active() {
			continue
		}
		if d.Job == 3 && truck.Meter > 0 && truck.vel.length() > 2 &&
			d.pos.sub(truck.pos).length() < 12 && math.Abs(truck.y-d.y) < 3 {
			defenders = true
		}
	}
	if defenders && r.tick >= truck.Until+105 && r.tick%30 == 0 {
		truck.Meter = min(100, truck.Meter+1)
	}
	attackers := false
	for _, d := range r.order[1:] {
		d.Meter = truck.Meter
		if d.Job == 2 && d.finishMS == 0 {
			attackers = true
		}
	}
	if truck.finishMS == 0 && truck.Meter > 0 && attackers && r.timeMS() < r.deadlineMS {
		return false
	}
	delivered := truck.Meter > 0 && (truck.finishMS > 0 || (!attackers && truck.finishMS == 0))
	for _, d := range r.order {
		if d.finishMS < 0 {
			continue
		}
		if delivered == (d.Job != 2) {
			if d.finishMS == 0 {
				r.win(d)
			}
		} else {
			r.retire(d)
		}
	}
	return true
}

const bossOrigin = 50000
const bossPace = 155 // Seconds per lap before the team slows the slime.

func (r *race) slimeChase() bool {
	hearts := r.order[0].Job
	gates, racing, retired := 0, 0, false
	for _, d := range r.order {
		if d.finishMS < 0 {
			retired = true
			continue
		}
		gates += max(0, d.gates-1)
		if d.finishMS == 0 {
			racing++
		}
	}
	// Each ring buys a pause instead of teleporting the boss backwards.
	// A team clearing a whole section always earns three seconds.
	r.bossDelay = min(r.bossDelay+1, gates*180/len(r.order))
	delay := 16. + float64(r.bossDelay)/60. + float64(min(5, 2+len(r.order))-hearts)*14
	front := (float64(r.tick-greenTick)/60. - delay) / bossPace
	if front >= 0 {
		for _, d := range r.order {
			if d.finishMS == 0 && d.progress <= front {
				hearts--
				front -= 14. / bossPace
				for _, other := range r.order {
					other.Until = r.tick + 150
				}
				break
			}
		}
	}
	for _, d := range r.order {
		d.Job = hearts
		d.Meter = bossOrigin + int(math.Round(front*100000))
	}
	if hearts > 0 && racing > 0 && !retired && r.timeMS() < r.deadlineMS {
		return false
	}
	if hearts == 0 || racing > 0 || retired {
		for _, d := range r.order {
			if d.finishMS >= 0 {
				r.retire(d)
			}
		}
	}
	return true
}
