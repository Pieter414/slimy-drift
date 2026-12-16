package main

import "math"

// Chained Together links a team all the way to the line. Unlike the
// Shared Fate modifier, this spring stays taut during a fall. It damps
// relative speed along the 3D rope, preserving horizontal momentum.
const (
	chainSlack     = 8.
	recallDistance = 44.
)

func pullChain(a, b *body) float64 {
	delta := b.pos.sub(a.pos)
	rise := b.y - a.y
	length := math.Sqrt(delta.dot(delta) + rise*rise)
	if length <= chainSlack || a.protect > .5 || b.protect > .5 {
		return 0
	}
	normal := delta.mul(1 / length)
	speed := normal.dot(b.vel.sub(a.vel)) + rise*(b.vy-a.vy)/length
	pull := clamp(2.4*(length-chainSlack)+1.45*speed, 0, 16)
	impulse := normal.mul(pull * dt)
	a.vel = a.vel.add(impulse.mul(1 / a.mass))
	b.vel = b.vel.sub(impulse.mul(1 / b.mass))
	if a.air > 0 {
		a.vy += rise / length * pull * dt / a.mass
	}
	if b.air > 0 {
		b.vy -= rise / length * pull * dt / b.mass
	}
	return pull / 16
}

func (r *race) linkedInputs() {
	for _, d := range r.order {
		d.Meter = 0
	}
	for i, b := range r.order[1:] {
		a := r.order[i]
		if a.Job != b.Job || a.finishMS != 0 || b.finishMS != 0 || !a.active() || !b.active() {
			continue
		}
		// Never pull a friend through an entire mountain after a long reset.
		// Return to the earliest cleared ring. No team ever gains distance.
		if a.pos.sub(b.pos).length() > recallDistance && a.protect < .5 && b.protect < .5 {
			gates := min(a.gates, b.gates)
			count := 0
			for _, d := range r.order {
				if d.Job == a.Job && d.finishMS == 0 {
					gates = min(gates, d.gates)
					count++
				}
			}
			lane := 0
			for _, d := range r.order {
				if d.Job == a.Job && d.finishMS == 0 {
					d.gates, d.Meter, d.Until = gates, 0, r.tick+150
					r.recover(d)
					// Give teammates separate lanes, even on an odd grid.
					span := min(2.13, r.track.HalfWidth-.9)
					offset := span * float64(2*lane+1-count) / float64(count-1)
					side := r.track.nearest(d.pos).tangent.right()
					d.pos = d.pos.add(side.mul(offset))
					d.lastPos = d.pos
					lane++
				}
			}
			continue
		}
		load := int(math.Round(100 * pullChain(&a.body, &b.body)))
		a.Meter, b.Meter = max(a.Meter, load), max(b.Meter, load)
	}
}

// A partner who already crossed can spectate. Only a full team's
// arrival starts the grace clock. Every member shares that finish time.
func (r *race) chainResults() {
	for i := 0; i < len(r.order); {
		j := i + 1
		for j < len(r.order) && r.order[j].Job == r.order[i].Job {
			j++
		}
		members := r.order[i:j]
		last := members[0]
		complete, failed := true, false
		for _, d := range members {
			if d.finishMS == 0 {
				complete = false
			}
			if d.finishMS < 0 {
				failed = true
			}
			if d.finishTick > last.finishTick {
				last = d
			}
		}
		if complete && !failed {
			for _, d := range members {
				d.finishMS, d.chainTick = last.finishMS, last.finishTick
			}
			r.deadlineMS = min(r.deadlineMS, r.timeMS()+30000)
		} else if failed {
			for _, d := range members {
				if d.finishMS >= 0 {
					r.retire(d)
				}
			}
		}
		i = j
	}
}
