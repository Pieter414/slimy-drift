package main

import "math"

// Same constants and clock as client/game/rules.gd. Charge, dirt and
// cooldowns use ticks to survive prediction, reconnects and slow devices.
const (
	dirtTicks     = 150
	draftTicks    = 90
	blastCooldown = 5 * 60
	flipCycle     = 18 * 60
	flipLength    = 3 * 60
)

func inverted(elapsed int) bool {
	elapsed = max(0, elapsed)
	block := elapsed / flipCycle
	start := 8*60 + (block*block*71+block*241+137)%360
	since := elapsed%flipCycle - start
	return since >= 0 && since < flipLength
}

func (b *body) scale() float64 {
	size := 1.
	if b.mods&tinyTrouble != 0 {
		size = tinyScale
	}
	if b.mods&growingCars != 0 {
		size *= 1 + .1*float64(min(b.hits, 5))
	}
	return size
}

// Start each lap in the next team's original model. Use starting order,
// including finished and disconnected crews. Neither the car reservation
// nor its identity, checkpoint count, paint or record of contacts changes.
func (r *race) model(d *racer) *carSpec {
	if r.mods&musicalCars == 0 || len(r.order) < 2 {
		return d.model()
	}
	lap := max(0, min(r.laps-1, max(0, d.gates-1)/gateCount))
	return r.order[(d.slot+lap)%len(r.order)].model()
}

func (r *race) draftBehind(d *racer) bool {
	speed2 := d.vel.dot(d.vel)
	if speed2 < 8*8 || d.air > 0 || d.offroad || d.protect > .5 {
		return false
	}
	for _, other := range r.order {
		if other == d || other.finishMS != 0 || other.air > 0 || other.offroad ||
			other.protect > .5 || math.Abs(other.y-d.y) > 5 || !other.active() {
			continue
		}
		diff := other.pos.sub(d.pos)
		if diff.dot(diff) > 22*22 {
			continue
		}
		v2 := other.vel.dot(other.vel)
		dot := d.vel.dot(other.vel)
		if v2 < 11*11 || dot <= 0 || dot*dot < .90*.90*v2*speed2 {
			continue
		}
		// Follow the velocity of a drifting car, not where its nose points.
		direction := other.vel.mul(1 / math.Sqrt(v2))
		ahead := direction.dot(diff)
		if ahead > 2 && math.Abs(direction.right().dot(diff)) < 1.35+.045*ahead {
			return true
		}
	}
	return false
}

// Pair grid neighbors. In an odd-sized lobby the last three share a chain.
// A rope has eight metres of slack and releases gradually before it could
// drag someone across the valley after a wipeout or checkpoint recovery.
func tether(a, b *body) {
	if a.fall > 0 || b.fall > 0 || a.protect > .5 || b.protect > .5 || math.Abs(a.y-b.y) > 9 {
		return
	}
	diff := b.pos.sub(a.pos)
	distance := diff.length()
	if distance <= 8 || distance >= 40 {
		return
	}
	n := diff.mul(1 / distance)
	separating := n.dot(b.vel.sub(a.vel))
	force := clamp(1.4*(distance-8)+.85*separating, 0, 8) * min(1, (40-distance)/8)
	delta := n.mul(dt * force)
	a.vel = a.vel.add(delta.mul(1 / a.mass))
	b.vel = b.vel.sub(delta.mul(1 / b.mass))
}

// Take a simultaneous wake sample before applying any rope impulses.
func (r *race) interactions() {
	if r.mods&towAssist != 0 {
		for _, d := range r.order {
			r.tow(d)
		}
	}
	if r.mods&shrinkingRoad != 0 {
		// The leader shrinks the same road for everyone, including racers
		// a lap behind, without ever changing the shared track asset.
		stage := 0
		for _, d := range r.order {
			stage = max(stage, min(r.laps-1, (d.gates-1)/gateCount))
		}
		for _, d := range r.order {
			d.Narrow = min(4, stage)
		}
	}
	if len(r.order) < 2 {
		if len(r.order) == 1 {
			// A second driver may return to the lobby during free drive.
			r.order[0].draft = 0
		}
		return
	}
	for _, d := range r.order {
		if d.finishMS == 0 && d.active() && r.draftBehind(d) {
			d.draft = min(draftTicks, d.draft+3)
		} else {
			d.draft = max(0, d.draft-1)
		}
	}
	if r.mods&(slipperySlime|looseCargo|damageMask|magnetCars|repulsion) != 0 {
		for i, a := range r.order {
			if a.finishMS != 0 || !a.active() {
				continue
			}
			for _, c := range r.order[i+1:] {
				if c.finishMS != 0 || !c.active() {
					continue
				}
				b := &c.body
				if r.mods&(magnetCars|repulsion) != 0 {
					magnet(&a.body, b, r.mods)
				}
				a.dodge(b)
				b.dodge(&a.body)
			}
		}
	}
	if r.mods&sharedFate == 0 {
		return
	}
	for i, b := range r.order[1:] {
		if i%2 != 0 && i != len(r.order)-2 {
			continue
		}
		a := r.order[i]
		if a.finishMS == 0 && b.finishMS == 0 && a.active() && b.active() {
			tether(&a.body, &b.body)
		}
	}
}

func magnet(a, b *body, mods int) {
	if a.fall > 0 || b.fall > 0 || a.protect > .5 || b.protect > .5 || math.Abs(a.y-b.y) > 3 {
		return
	}
	diff := b.pos.sub(a.pos)
	d2 := diff.dot(diff)
	if d2 < .01 || d2 > 18*18 {
		return
	}
	d := math.Sqrt(d2)
	force := 0.
	if mods&magnetCars != 0 {
		force += 4.5 * (1 - d/18)
	}
	if mods&repulsion != 0 {
		force -= 11 * max(0, 1-d/9)
	}
	// Do not move stationary grid cars or interrupt the two-second
	// service countdown. Ramp to full strength at a jog.
	force *= min(1, min(a.vel.length(), b.vel.length())/4)
	impulse := diff.mul(force * dt / d)
	a.vel = a.vel.add(impulse.mul(1 / a.mass))
	b.vel = b.vel.sub(impulse.mul(1 / b.mass))
}

// Each car owns one streak and one physical obstacle. Age and replace
// them in-place, giving a strict cap even in a crowded indefinite race.
func (b *body) dodge(owner *body) {
	if b.air > 0 || b.protect > .5 {
		return
	}
	t := owner.Trail
	if t[5] > 0 && math.Abs(b.y-t[1]) < 2 {
		diff := b.pos.sub(vec{t[0], t[2]})
		line := vec{t[3], t[4]}
		along := diff.dot(line)
		if along >= -1 && along <= 7 && math.Abs(diff.dot(line.right())) <= 1.1 {
			b.Slime = slipperyTicks
		}
	}
	item := owner.Debris
	if item[4] == 0 || b.protect > 0 || math.Abs(b.y-item[2]) >= 1.6 {
		return
	}
	diff := b.pos.sub(vec{item[1], item[3]})
	if diff.dot(diff) > 1.55*1.55 || b.vel.dot(b.vel) < 9 {
		return
	}
	side := 1.
	if diff.dot(forward(b.yaw).right()) < 0 {
		side = -1
	}
	b.vel = b.vel.mul(.76).add(forward(b.yaw).right().mul(side * 2))
	b.impact(.33, -side*1.55, .12)
	owner.Debris = [5]float64{}
}

// Ordinary honks keep their one-second per-seat interval. The wave is
// shared by the whole car and survives a reset, so swapping seats, spamming
// Recover or reconnecting cannot buy a second shot.
func (r *race) blast(d *racer) {
	if r.mods&explosiveHorn == 0 || r.phase != "racing" || d.finishMS != 0 ||
		d.fall > 0 || d.protect > .5 || (d.blastTick > 0 && r.tick < d.blastTick+blastCooldown) {
		return
	}
	d.blastTick = r.tick
	for _, other := range r.order {
		if other != d && other.finishMS == 0 && other.active() {
			shockwave(&d.body, &other.body)
		}
	}
}

func shockwave(origin, target *body) {
	if target.fall > 0 || target.protect > 0 || math.Abs(target.y-origin.y) > 4 {
		return
	}
	diff := target.pos.sub(origin.pos)
	distance := diff.length()
	if distance <= .001 || distance >= 14 {
		return
	}
	power := 1 - distance/14
	n := diff.mul(1 / distance)
	target.vel = target.vel.add(n.mul(11 * power / target.mass))
	if speed := target.vel.length(); speed > 65 {
		target.vel = target.vel.mul(65 / speed)
	}
	turn := forward(target.yaw).right().dot(n)
	target.impact(.76*power, -3.5*turn*power, .13*power)
	target.victimTicks = 150
}
