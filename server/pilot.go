package main

import "math"

// Keep enough in reserve to reach the next pad if traffic or a tight
// switchback prevents this stop. Mirrors Pilot.FUEL_RESERVE.
const pilotFuelReserve = 45
const pilotAdverse = blackIce | unstableWeather | noBrakes | lowGravity

// Like client/driving/pilot.gd, a rival chooses inputs only. It shares
// the same tires, checkpoint rules, recovery cooldown and adaptive model.
type pilot struct {
	level, stuck, cooldown, attack int
	gate, recoveries, retries      int
	parking                        int
	pullIn                         bool
	lane, home, caution            float64
	rival                          *racer
}

func newPilot(position, level int) *pilot {
	home := -1.35
	if position%2 == 0 {
		home = 1.35
	}
	return &pilot{level: level, lane: home, home: home}
}

// Assign by rival order, independent of human seats and their crew sizes.
// Each trio mixes a pro, a rookie and a midfield driver. Keep the neutral
// pilot for stand-ins and course validation. Mirrors Pilot.set_grid.
func (p *pilot) setGrid(index, count int) {
	p.caution = [maxBots]float64{.15, 1, .5, .38, 0, .84, .74, .24, .61}[index]
	if count == 1 {
		p.caution = .5
	}
	switch p.level {
	case 0:
		p.caution = .12 + .88*p.caution
	case 2:
		p.caution *= .85
	}
}

func (v vec) angleTo(w vec) float64 {
	return math.Atan2(w.dot(v.right()), v.dot(w))
}

// Work backwards from corners and jump lips. Allow extra distance for
// braking downhill, and leave the tires off the road for each jump.
// All rooms on this direction of this circuit share the immutable plan.
func (c *circuit) speedPlan() []float64 {
	n := len(c.segments)
	step := c.spacing
	limits := make([]float64, n)
	turnIn := int(math.Round(14 / step))
	for i, s := range c.segments {
		a := s.start.sub(c.segments[(i+n-3)%n].start)
		b := c.segments[(i+3)%n].start.sub(s.start)
		bend := math.Abs(a.angleTo(b)) / (3 * step)
		corner := 2.05 - .55*max(0, s.roadAccel)
		limits[(i+n-turnIn%n)%n] = corner / max(.001, bend)
	}
	for j := 2*n - 1; j >= 0; j-- {
		i := j % n
		decel := 9.6 - max(0, c.segments[i].roadAccel)
		next := limits[(i+1)%n] + 2*decel*step
		for k, lip := range c.Ramps {
			if lip == i {
				span := c.segments[c.Landings[k]].start.sub(c.segments[i].start).length()
				next = max((span+1.8)*(span+1.8), min(26*26, limits[(i+8)%n]))
			}
		}
		limits[i] = min(limits[i], next)
	}
	for i := range limits {
		limits[i] = math.Sqrt(limits[i])
	}
	return limits
}

// Only an empty, disconnected car needs a stand-in. Connected teammates
// already receive the missing actions, and a blind crew must wait for its
// driver. Keep the player's identity, car, timers and control mask intact.
// A driver must return for the last leg. An AI cannot win on their behalf.
func (r *race) updateStandIn(d *racer) {
	if r.phase != "racing" || r.practice || r.platform() || d.guided || r.mods&blindDriver != 0 ||
		d.finishMS != 0 || d.online() || d.gates >= r.laps*gateCount {
		d.standIn, d.missingTicks = nil, 0
		return
	}
	d.missingTicks++
	if d.missingTicks >= 60 && d.standIn == nil {
		d.standIn = newPilot(d.slot+1, 1)
		d.protect = max(.65, d.protect)
	}
}

func (d *racer) active() bool { return d.standIn != nil || d.online() }

func (r *race) botInputs() {
	if len(r.grid) == 0 {
		needed := false
		for _, d := range r.order {
			if d.standIn != nil {
				needed = true
				break
			}
		}
		if !needed {
			return
		}
	}
	// Read every pose before moving any car, so the choice of lane
	// doesn't depend on who happens to have the lower ID.
	var traffic [maxPlayers + maxBots]projection
	for i, d := range r.cars {
		if d != nil && d.finishMS == 0 {
			traffic[i] = r.courseFor(d).roadProject(d.pos, d.previous)
		}
	}
	for _, d := range r.order {
		ai := d.bot
		if ai == nil {
			ai = d.standIn
		}
		if d.finishMS != 0 || ai == nil {
			continue
		}
		d.input = ai.inputFor(r, d, &traffic)
		if r.mods&randomSteering != 0 && inverted(r.tick-greenTick-12) {
			// A short reaction delay before the pilot catches an inversion.
			d.input.steer *= -1
		}
		d.held = d.input.pressed()
	}
}

func (p *pilot) inputFor(r *race, d *racer, traffic *[maxPlayers + maxBots]projection) controls {
	if d.fall > 0 {
		p.rival = nil
		return controls{}
	}
	track := r.courseFor(d)
	near := traffic[d.seat.id-1]
	n := len(track.segments)
	speed := d.vel.length()
	front := forward(d.yaw)
	reach := 3.4 + speed*1.43
	targetAt := near.progress*float64(n) + reach/track.spacing
	targetSegment := track.segments[int(targetAt)%n]
	target := targetSegment.start.add(targetSegment.delta.mul(targetAt - math.Floor(targetAt)))
	bend := math.Abs(near.tangent.angleTo(targetSegment.tangent)) / reach
	i := near.segment
	t := near.progress * float64(n)
	t -= math.Floor(t)
	goal := track.limits[i] + (track.limits[(i+1)%n]-track.limits[i])*t
	goal *= 1 + .07*max(0, d.assist)
	// A looser rear end needs more room to unwind in hairpins. Keep
	// full acceleration on the straights leading up to each jump.
	model := r.model(d)
	grip := model.Grip * (1 + .09*min(0, d.assist))
	margin := clamp((1.4-grip)*.5, 0, .08)
	if r.mods&(blackIce|unstableWeather) != 0 {
		margin = max(.05, margin)
	}
	// On the six-jump circuits a string of hairpins leaves little room
	// to regain speed. Carry up to 10% more through the gentler sections.
	// Check the grade at turn-in and 14 m ahead, so a steep descent still
	// gets the full braking margin. The launch plan above 18 m/s is fixed.
	corner := -margin
	technical := len(track.Ramps) >= 6 && !track.bidirectional
	if technical && r.mods&pilotAdverse == 0 {
		slope := max(track.segments[i].roadAccel, track.segments[(i+5)%n].roadAccel)
		pace := clamp((.48-slope)*4, 0, 1)
		corner += pace * (.1 + .9*margin)
	}
	// Rookies lift earlier for bends. Taper the extra lift below 8 m/s so
	// low-grip cars can still rotate out of the tightest uphill hairpins.
	if d.gates > 0 && d.gates != p.gate && p.caution > 0 {
		lift := .16
		if technical {
			lift = .11
		}
		if r.mods&pilotAdverse != 0 {
			lift *= .5
		}
		// Learn the route so a first-lap gap doesn't compound over five laps.
		lap := 1 + (d.gates-1)/gateCount
		corner -= p.caution * lift * clamp((goal-5)/3, 0, 1) / float64(lap*lap)
	}
	goal *= 1 + corner*clamp((18-goal)/6, 0, 1)
	if r.mods&noBrakes != 0 {
		// Lift up to 70 m early at 1.12 m/s², leaving room for downhill
		// acceleration. A jump still needs the full run-up.
		coast := goal * goal
		for k := 1; k <= 25; k++ {
			v := track.limits[(i+k)%n]
			coast = min(coast, v*v+float64(k)*2*1.12*track.spacing)
		}
		goal = math.Sqrt(coast)
		for _, lip := range track.Ramps {
			if i >= lip-18 && i <= lip {
				goal = max(goal, 22)
			}
		}
	}
	if r.mods&lowGravity != 0 {
		// Longer airtime needs a slower launch. Start braking up to
		// fifty metres before the lip, without sacrificing the approach.
		for _, lip := range track.Ramps {
			if i >= lip-18 && i <= lip {
				goal = min(goal, 16)
			}
		}
	}
	needsFuel := r.mods&fuelStops != 0 && d.Fuel < pilotFuelReserve && d.air == 0 && d.gates > 0
	if !needsFuel || p.gate != d.gates {
		p.parking = 0
	}
	if p.recoveries != d.recoveries {
		p.parking, p.pullIn = 0, false
		if needsFuel && speed < .05 && d.protect > 1 {
			// Bound the manoeuvre if traffic blocks the pad.
			p.parking = 20 * 60
		}
		if d.gates != p.gate {
			p.retries = 0
		}
		p.gate, p.recoveries = d.gates, d.recoveries
		p.retries++
		p.rival = nil
	}
	goal = min(goal, p.laneSpeed(r, d, traffic, speed, bend))
	line := p.lane
	// Maximize runoff in tight turns unless passing or trying a new line.
	if r.mods&noBrakes != 0 && line == p.home {
		line = 0
	}
	if p.retries > 0 && d.gates == p.gate {
		// After missing a gate, try a new line instead of repeatedly
		// following the exact same path from a standing start.
		line = [...]float64{1.35, 0, -.6, .6, -1.35}[p.retries%5]
	}
	line *= 1 - 2*margin
	pitApproach := false
	if needsFuel && (d.gates < r.laps*gateCount || p.parking > 0) {
		if d.Pit > 0 {
			p.stuck = 0
			return controls{handbrake: true}
		}
		if p.parking > 0 {
			if input, ok := p.recoveryStop(track, d, near, front, speed); ok {
				return input
			}
		}
		length := float64(n) * track.spacing
		// Both halves of the pad count, including the six metres past
		// the hoop. After recovery, aim for the pad at this gate first.
		stage := d.gates
		left := wrap(float64(stage%gateCount)/gateCount-near.progress+.5, 1)*length - .5*length
		if stage > 1 && left > length/gateCount-6 {
			left -= length / gateCount
			stage--
		}
		if left > -6 && left < 52 && !(p.retries > 0 && d.gates == p.gate) {
			p.rival = nil
			goal = min(goal, math.Sqrt(3.3*max(0, left-8)))
			index := stage % gateCount * (n / gateCount)
			gate := track.segments[index]
			// Let momentum carry us to the outer pad. On a descent,
			// aim inside to leave room for the extra sideways slide.
			side := math.Copysign(1, p.home)
			turn := track.segments[(index+n-6)%n].tangent.angleTo(gate.tangent)
			if math.Abs(turn) > .15 {
				side = -math.Copysign(1, turn)
				if track.segments[(index+n-4)%n].roadAccel > .05 {
					side = -side
				}
			}
			if left < 24 {
				// Follow the road's curvature all the way onto the shoulder.
				// Only brake to a stop inside the actual service rectangle.
				pitApproach = true
				wide := track.HalfWidth + .7 + clamp((5-left)*.25, 0, 1.6) - clamp((left-12)*.16, 0, 2)
				line = wide * side
				// The last seconds of outward slide can carry the car right
				// over a narrow pad. Leave space for that lateral motion.
				if left > 5 {
					outward := d.vel.dot(near.tangent.right()) * side
					line -= side * clamp(near.offset*side+outward*1.5-track.HalfWidth, 0, 2.4)
				}
				if grip < 1.4 && math.Abs(turn) > .15 && track.segments[(index+n-4)%n].roadAccel > .05 {
					goal = min(goal, 3.2)
				}
				if left < 10 {
					goal = 2.4
					if math.Abs(d.pos.sub(gate.start).dot(gate.tangent)) < 5.9 && math.Abs(near.offset) >= track.HalfWidth-.2 {
						goal = 0
					}
				}
			} else {
				line += side * 1.2
			}
		}
	}
	target = target.add(targetSegment.tangent.right().mul(line))

	// Aim the velocity, not the nose. A sideways car can still use
	// the engine to push through a bend, especially on the way uphill.
	delta := target.sub(d.pos)
	moving := front
	if speed > 3 {
		moving = d.vel.mul(1 / speed)
	}
	errorAngle := moving.angleTo(delta)
	curve := 2 * math.Sin(errorAngle) / max(3, delta.length())
	grade := track.segments[i].roadAccel
	if grade > 0 {
		goal = min(goal, math.Sqrt(1.4/max(.001, math.Abs(curve)*grade)))
	}
	lateral := curve*speed*speed - moving.right().dot(near.tangent)*grade
	desired := clamp(lateral/1.94, -1.32, 1.32)
	slide := moving.angleTo(front)
	rate := clamp(curve*speed, -1.1, 1.1)
	push := max(0, lateral*math.Sin(slide)*.87) - moving.dot(near.tangent)*grade
	response := .2
	if pitApproach {
		// Don't add power for a drift on the way into a stop.
		response = .4
		push = min(push, max(0, -grade))
	}
	if d.assist < 0 && grade > 0 && goal < speed && r.mods&(blackIce|unstableWeather) != 0 {
		// The leading car has less front grip. Brake harder before
		// committing to a long drift down an icy grade.
		response += .15 * -d.assist * min(1, grade*2)
	}
	if r.mods&noBrakes != 0 && p.retries%2 == 1 && p.gate == d.gates && goal < 14 {
		// Try a sharper lift on alternate attempts through a hairpin.
		response = .4
	}
	throttle := clamp((goal-speed)*response+min(push/model.Accel, .95), -1, 1)
	if r.mods&noBrakes != 0 {
		throttle = max(0, throttle)
	}
	desired *= 1 + 1.33*min(0, throttle)
	steer := clamp((desired-slide)*4.4+rate*2-d.steer*.16, -1, 1)
	if speed < 4 {
		steer = clamp(front.angleTo(delta)*2.1, -1, 1)
	}
	if p.rival != nil {
		across := traffic[p.rival.seat.id-1].offset - near.offset
		return controls{steer: clamp(steer+clamp(across*.32, -.83, .83), -1, 1), throttle: clamp(throttle+.32, 0, 1)}
	}
	if speed < 1.4 || math.Abs(errorAngle) > 1.6 {
		p.stuck++
		if p.stuck > 156 {
			r.reset(d)
			p.stuck = 0
			return controls{}
		}
	} else {
		p.stuck = 0
	}
	return controls{steer: steer, throttle: throttle}
}

// A recovery places the car at the last gate, a few metres from a
// working pad. A depleted tank cannot clear the next jump. Take a short
// uphill run, then turn downhill onto the shoulder, using normal inputs.
// Only the ordinary service check can start the two-second handbrake hold.
func (p *pilot) recoveryStop(track *circuit, d *racer, near projection, front vec, speed float64) (controls, bool) {
	n := len(track.segments)
	index := (d.gates - 1) % gateCount * (n / gateCount)
	gate := track.segments[index]
	delta := d.pos.sub(gate.start)
	along := delta.dot(gate.tangent)
	// A sharp exit can throw us off the road from a standing start
	// on the shoulder. Pass it if we still have a sector in reserve.
	if d.Fuel >= 26 && math.Abs(gate.tangent.angleTo(track.segments[(index+6)%n].tangent)) > .35 {
		p.parking = 0
		return controls{}, false
	}
	if math.Abs(along) >= 7.5 || delta.dot(delta) >= 100 || speed > 4 {
		// Another car knocked us out of the service area.
		p.parking = 0
		return controls{}, false
	}

	p.parking--
	p.rival, p.stuck = nil, 0
	gear := 1.
	if gate.roadAccel < -.002 {
		gear = -1
	}
	side := math.Copysign(1, p.home)
	turn := gate.tangent.angleTo(track.segments[(index+n+int(gear)*3)%n].tangent) * gear
	if math.Abs(turn) > .01 {
		side = -math.Copysign(1, turn)
	}
	rolling := d.vel.dot(front)
	if !p.pullIn && along*gear > -4.8 {
		return controls{steer: -side, throttle: clamp((-gear*1.8-rolling)*.75, -1, 1)}, true
	}
	p.pullIn = true
	if math.Abs(near.offset) >= track.HalfWidth-.2 {
		return controls{throttle: clamp(-rolling*.7, -1, 1)}, true
	}
	// Limit the turn to one radian so there is room to straighten up.
	angle := gate.tangent.angleTo(front)
	steer := clamp((side-angle*gear)*4, -1, 1)
	throttle := clamp((gear*1.6-math.Copysign(speed, rolling))*.85, -1, 1)
	return controls{steer: steer, throttle: throttle}, true
}

func (p *pilot) laneSpeed(r *race, d *racer, traffic *[maxPlayers + maxBots]projection, speed, bend float64) float64 {
	p.cooldown = max(0, p.cooldown-1)
	p.attack--
	near := traffic[d.seat.id-1]
	grounded := d.air == 0 && d.stun == 0
	if p.rival != nil {
		// Break off on contact, at a jump, or on the way into a hairpin.
		if p.attack > 0 && grounded && bend < .028 && d.protect == 0 && p.rival.protect == 0 && p.rival.finishMS == 0 && p.rival.active() && p.rival.fall == 0 {
			return math.Inf(1)
		}
		p.rival = nil
	}
	attack := (d.gates != p.gate || p.retries == 0) &&
		p.level == 2 && p.cooldown == 0 && grounded && d.protect == 0 && speed > 7 && bend < .016 &&
		math.Abs(near.offset) < 3.8 && forward(d.yaw).dot(near.tangent) > .88
	var obstacle *racer
	best, gap := math.Inf(1), 18.0
	for i, other := range r.cars {
		if other == nil || other == d || other.finishMS != 0 || !other.active() || other.fall > 0 || math.Abs(other.y-d.y) > 1.55 {
			continue
		}
		dist := other.pos.sub(d.pos)
		d2 := dist.dot(dist)
		if d2 > 18*18 {
			continue
		}
		ahead, side := near.tangent.dot(dist), math.Abs(near.tangent.right().dot(dist))
		pace := near.tangent.dot(other.vel)
		closing := speed - pace
		if ahead >= -.5 && ahead < gap && side < 2.9 && (closing > .5 || ahead < 4.8) {
			obstacle, gap = other, ahead
		}
		if !attack || other.protect > 0 || math.Abs(traffic[i].offset) > 3.8 || pace < 7 {
			continue
		}
		beside := side >= 1.9 && side < 5.5 && math.Abs(ahead-closing*.33) < 2.3
		behind := side < 1.9 && ahead > 3.5 && ahead < 10 && closing > 3
		if (beside || behind) && d2 < best {
			p.rival, best = other, d2
		}
	}
	if p.rival != nil {
		p.attack = 35
		p.cooldown = 180 + 11*(d.seat.id-maxPlayers)
		p.lane = traffic[p.rival.seat.id-1].offset
		return math.Inf(1)
	}
	// With less braking or grip available, commit to the escape lane
	// immediately. Hesitation here can trap a whole queue behind a spin.
	hesitation := p.caution
	if r.mods&pilotAdverse != 0 {
		hesitation = 0
	}
	line, limit := p.home, math.Inf(1)
	if obstacle != nil {
		offset := traffic[obstacle.seat.id-1].offset
		if near.tangent.dot(traffic[obstacle.seat.id-1].tangent) < 0 {
			offset = -offset
		}
		side := -3.2
		if near.offset > offset {
			side = 3.2
		}
		line = clamp(offset+side, -3.7, 3.7)
		if math.Abs(line-offset) < 2.8 {
			line = clamp(offset-side, -3.7, 3.7)
		}
		lift, space, slow := 9., 5., 7.
		if p.level == 0 {
			lift, space, slow = 16, 9, 1.8
		}
		// A less confident driver waits for a bigger opening to pass.
		lift = min(18, lift+5*hesitation)
		space += 1.8 * hesitation
		if gap > 1 && gap < lift {
			limit = max(slow, obstacle.vel.dot(near.tangent)+(gap-space)*.8)
		}
	}
	change := dt * (6.5 - 2*hesitation)
	p.lane += clamp(line-p.lane, -change, change)
	return limit
}
