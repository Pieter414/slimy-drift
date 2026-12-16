package main

import "math"

// The pair's stored six-way division stays in the lobby for rematches.
// During Double Trouble the first player steers the front and owns
// recovery and gears. The second steers the rear and holds the handbrake.
// Both have pedals. A seated partner can continue alone after a disconnect.
func (d *racer) axleAssignments() {
	both := len(d.crew) == 2 && d.crew[0].seat.owner != nil && d.crew[1].seat.owner != nil
	for _, p := range d.crew {
		next := 0
		if p.seat.owner != nil {
			next = allActions
			if both {
				if p.seat.id == d.seat.id {
					next &^= drift
				} else {
					next &^= recoverCar
				}
			}
		}
		if p.mask != next {
			p.input, p.tune = controls{}, 0
		}
		p.mask = next
	}
}

func (d *racer) mergeAxles(tick int) {
	front, back := controls{}, controls{}
	for _, p := range d.crew {
		if p.seat.owner == nil || tick-p.lastInput > inputLifetime {
			p.input, p.tune = controls{}, 0
			continue
		}
		if p.mask&recoverCar != 0 {
			front, d.tune = p.input, p.tune
		} else {
			back = p.input
		}
	}
	gasPedal := max(front.throttle, back.throttle)
	if brakePedal := min(front.throttle, back.throttle); brakePedal < 0 {
		gasPedal = brakePedal
	}
	d.input = controls{throttle: gasPedal, steer: front.steer, handbrake: front.handbrake || back.handbrake}
	d.held = d.input.pressed()
	// Send the two pedals so each seat can predict using its partner's
	// last input, even when simultaneous braking hides a held throttle.
	d.Job = 10 + int(math.Round(10*back.steer))
	d.rear = float64(d.Job-10) / 10
	d.Meter = 100 + int(math.Round(100*back.throttle))
	d.Until = 100 + int(math.Round(100*front.throttle))
}

func (in controls) pressed() int {
	bits := 0
	if in.throttle > 0 {
		bits |= gas
	} else if in.throttle < 0 {
		bits |= stop
	}
	if in.steer > 0 {
		bits |= right
	} else if in.steer < 0 {
		bits |= left
	}
	if in.handbrake {
		bits |= drift
	}
	return bits
}
