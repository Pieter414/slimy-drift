package main

import "math"

// Start with the regular pilot's braking and jump strategy. Change only
// the controller inputs for specific objectives. No extra grip or speed.
func (r *race) eventPilot(d *racer) {
	if d.fall > 0 {
		return
	}
	var target *racer
	switch r.event {
	case kiri:
		if d.gates%2 == 1 && d.air == 0 {
			c := r.courseFor(d)
			ring := d.gates % gateCount
			remaining := (float64(ring)/gateCount - d.previous) * float64(len(c.segments)) * c.spacing
			if remaining >= 0 && remaining < 50 {
				// Leave room for downhill momentum. Keep rolling so that a
				// late braking maneuver can still make the stop.
				cap := math.Sqrt(6.4*6.4 + 2*7.2*max(0, remaining-4))
				if speed := d.vel.length(); speed > cap-.75 {
					d.input.throttle = min(d.input.throttle, clamp((cap-speed)*.8, -1, .25))
				}
			}
		}
	case sabotage:
		if d.mission == 0 && d.gates%gateCount == 1+(d.slot*3+d.gates/gateCount)%7 {
			r.selectTrap(d)
		}
	case bounty:
		if d.mission > 0 {
			target = r.cars[d.mission-1]
		}
	case crown:
		for _, other := range r.order {
			if other.Job == 1 {
				target = other
				break
			}
		}
	case convoy:
		if d.Job == 2 {
			target = r.order[0]
		}
		if d.Job == 3 {
			truck := r.order[0]
			if d.progress > truck.progress+.005 && d.vel.length() > 8 {
				d.input.throttle = min(d.input.throttle, -.4)
			}
			for _, other := range r.order {
				if other.Job == 2 && other.finishMS == 0 && other.pos.sub(truck.pos).length() < 10 {
					target = other
					break
				}
			}
		}
	case chained:
		if d.Meter >= 55 && d.air == 0 {
			for _, other := range r.order {
				if d.Job == other.Job && other.finishMS == 0 && d.progress > other.progress+.005 {
					d.input.throttle = min(d.input.throttle, .05)
				}
			}
		}
	}
	if target != nil && target != d && target.finishMS == 0 && target.active() &&
		d.protect == 0 && target.protect == 0 && math.Abs(d.y-target.y) < 2 {
		direction := target.pos.add(target.vel.mul(.25)).sub(d.pos)
		heading := forward(d.yaw)
		if direction.length() < 15 && heading.dot(direction) > 0 {
			d.input.steer = clamp(heading.angleTo(direction)*2, -1, 1)
			d.input.throttle = 1
		}
	}
	d.held = d.input.pressed()
}
