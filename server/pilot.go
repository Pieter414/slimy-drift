package main

import "math"

// Like client/driving/pilot.gd, a rival chooses inputs only. It shares
// the same tires, checkpoint rules, recovery cooldown and adaptive model.
type pilot struct {
	level, stuck, cooldown, attack int
	gate, recoveries, retries      int
	lane, home                     float64
	rival                          *racer
}

func newPilot(position, level int) *pilot {
	home := -1.35
	if position%2 == 0 {
		home = 1.35
	}
	return &pilot{level: level, lane: home, home: home}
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

func (r *race) botInputs() {
	if len(r.grid) == 0 {
		return
	}
	// Read every pose before moving any car, so the choice of lane
	// doesn't depend on who happens to have the lower ID.
	var traffic [maxPlayers + maxBots]projection
	for i, d := range r.cars {
		if d != nil && d.finishMS == 0 {
			traffic[i] = r.courseFor(d).roadProject(d.pos, d.previous)
		}
	}
	for _, entry := range r.grid {
		d := r.cars[entry.ID-1]
		if d.finishMS != 0 {
			continue
		}
		d.input = d.bot.inputFor(r, d, &traffic)
		if r.mods&randomSteering != 0 && inverted(r.tick-greenTick-12) {
			// A short reaction delay before the pilot catches an inversion.
			d.input.steer *= -1
		}
		d.held = 0
		if d.input.throttle > 0 {
			d.held |= gas
		} else if d.input.throttle < 0 {
			d.held |= stop
		}
		if d.input.steer > 0 {
			d.held |= right
		} else if d.input.steer < 0 {
			d.held |= left
		}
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
	if len(track.Ramps) >= 6 && !track.bidirectional && r.mods&(blackIce|unstableWeather|noBrakes|lowGravity) == 0 {
		slope := max(track.segments[i].roadAccel, track.segments[(i+5)%n].roadAccel)
		pace := clamp((.48-slope)*4, 0, 1)
		corner += pace * (.1 + .9*margin)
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
	if p.recoveries != d.recoveries {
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
	target = target.add(targetSegment.tangent.right().mul(line * (1 - 2*margin)))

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
		return controls{steer: clamp(steer+clamp(across*.32, -.83, .83), -1, 1), throttle: 1}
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

func (p *pilot) laneSpeed(r *race, d *racer, traffic *[maxPlayers + maxBots]projection, speed, bend float64) float64 {
	p.cooldown = max(0, p.cooldown-1)
	p.attack--
	near := traffic[d.seat.id-1]
	if p.rival != nil {
		if p.attack > 0 && d.protect == 0 && p.rival.protect == 0 && p.rival.finishMS == 0 && p.rival.online() && p.rival.fall == 0 {
			return math.Inf(1)
		}
		p.rival = nil
	}
	attack := (d.gates != p.gate || p.retries == 0) &&
		p.level == 2 && p.cooldown == 0 && d.protect == 0 && speed > 7 && bend < .016 &&
		math.Abs(near.offset) < 3.8 && forward(d.yaw).dot(near.tangent) > .88
	var obstacle *racer
	best, gap := math.Inf(1), 18.0
	for i, other := range r.cars {
		if other == nil || other == d || other.finishMS != 0 || !other.online() || other.fall > 0 || math.Abs(other.y-d.y) > 1.55 {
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
		p.attack = 46
		p.cooldown = 180 + 11*(d.seat.id-maxPlayers)
		p.lane = traffic[p.rival.seat.id-1].offset
		return math.Inf(1)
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
		if gap > 1 && gap < lift {
			limit = max(slow, obstacle.vel.dot(near.tangent)+(gap-space)*.8)
		}
	}
	p.lane += clamp(line-p.lane, -dt*6.5, dt*6.5)
	return limit
}
