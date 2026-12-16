package main

import "math"

// Sparse, bounded state for one car. A loose item and one slime streak
// can outlive a reset but each expires on the same simulation clock.
// Positions are world metres, timers are integer ticks. Keep wire limits
// and tuned gear ratios in sync with client/game/rules.gd.
type VehicleState struct {
	Fuel   float64 `json:"fuel,omitempty"`
	Burst  int     `json:"burst,omitempty"`
	Tow    int     `json:"tow,omitempty"`
	Towing int     `json:"towing,omitempty"`

	Tune   int        `json:"tune,omitempty"`
	Temp   float64    `json:"temp,omitempty"`
	Wear   float64    `json:"wear,omitempty"`
	Heat   float64    `json:"heat,omitempty"`
	Flat   int        `json:"flat,omitempty"`
	Lost   int        `json:"lost,omitempty"`
	Pull   float64    `json:"pull,omitempty"`
	Roll   float64    `json:"roll,omitempty"`
	Pit    int        `json:"pit,omitempty"`
	Slime  int        `json:"slime,omitempty"`
	Streak int        `json:"streak,omitempty"`
	Narrow int        `json:"narrow,omitempty"`
	Debris [5]float64 `json:"debris,omitzero"` // kind, x, y, z, ticks
	Trail  [6]float64 `json:"trail,omitzero"`  // x, y, z, dx, dz, ticks
}

const (
	pitTicks      = 2 * 60
	slipperyTicks = 150
	rollStep      = math.Pi / 24 // 0.8 s to complete a barrel roll
)

// A gear is absolute, so a dropped or repeated input cannot skip a gear.
// Zero retains the original automatic's torque curve, including reverse.
func (b *body) torque(speed, top float64) float64 {
	gear := b.Tune % 6
	factor := 1.
	if gear > 0 {
		limit := top * (.22 + .156*float64(gear))
		low := max(0, limit-top*.28)
		factor = clamp(.42+.58*speed/max(1, low), .42, 1)
		if gear == 1 {
			factor = 1
		}
		factor *= (1 + .025*float64(5-gear)) * clamp((limit*1.04-speed)/(.04*limit), 0, 1)
	}
	if b.mods&(damageMask|fastBlowouts) != 0 {
		if b.Lost != 0 {
			factor *= .73
		} else if b.Flat != 0 {
			factor *= .89
		}
		factor *= 1 - .38*clamp((b.Heat-85)/15, 0, 1)
	}
	return factor
}

// Combined lateral and longitudinal slip consumes the grip of the axle
// carrying engine torque. AWD spreads that load across both axles.
func (b *body) axleGrip(layout int, throttle, sideways, transfer float64) (front, rear float64) {
	// Keep the chassis' own grip in the linear range. The driven tires
	// saturate during a powered drift as side speed exceeds 8 m/s.
	load := clamp((math.Abs(sideways)-8)/6, 0, 1) * max(0, throttle)
	front, rear = 1+transfer, 1-transfer
	switch layout {
	case 0:
		rear *= 1 - .12*load
	case 1:
		front *= 1 - .12*load
	default:
		front *= 1 - .035*load
		rear *= 1 - .035*load
	}
	if b.mods&(damageMask|fastBlowouts) != 0 {
		grip := 1 - .15*b.Wear/100 - .12*clamp((b.Temp-75)/25, 0, 1)
		front, rear = front*grip, rear*grip
		wheel, retention := b.Flat, .78
		if b.Lost != 0 {
			wheel, retention = b.Lost, .48
		}
		if wheel > 2 {
			rear *= retention
		} else if wheel > 0 {
			front *= retention
		}
	}
	return
}

// Clip each gauge to a thousandth. Rejoining players can resume directly
// from a snapshot rather than re-running the whole lap of heat changes.
func gauge(value float64) float64 {
	return math.Round(clamp(value, 0, 100)*1000) / 1000
}

func (b *body) heatAndWear(car *carSpec, throttle float64) {
	speed := b.vel.length()
	if b.air > 0 {
		speed = 0
	}
	load := min(1, speed/car.Speed)
	revs := load
	if gear := b.Tune % 6; gear != 0 {
		revs = min(1.15, load/(.22+.156*float64(gear)))
	}
	rate := 1.
	if b.mods&hardcoreDamage != 0 {
		rate = 1.7
	}
	effort := max(0, throttle)*(.36+.64*revs) + .21*b.drifting
	b.Heat = gauge(b.Heat + dt*((2.6+rate)*effort-2.1-.014*b.Heat))
	b.Temp = gauge(b.Temp + dt*(3.7*load+13*b.drifting-.065*b.Temp))
	b.Wear = gauge(b.Wear + dt*rate*(.16*load+.53*b.drifting+.22*clamp((b.Temp-77)/23, 0, 1)))
	if b.Wear >= 100 && b.Flat == 0 && b.Lost == 0 {
		b.Flat = 4
	}
}

func (b *body) damage(power, spin float64) {
	if b.mods&damageMask == 0 || power < .36 {
		return
	}
	side := 1.
	if spin < 0 {
		side = -1
	}
	wheel := 1
	if side > 0 {
		wheel++
	}
	if math.Abs(spin) > 2 {
		wheel += 2
	}
	b.Heat = gauge(b.Heat + 13*power)
	b.Wear = gauge(b.Wear + 4*power)
	b.Pull = rounded(clamp(b.Pull+side*power*.068, -.18, .18))
	if power >= .56 && b.air == 0 {
		b.drop(1)
	}
	if power >= .72 && b.Lost == 0 {
		b.Flat = wheel
		if b.mods&hardcoreDamage != 0 && power >= .90 {
			b.Lost, b.Flat = wheel, 0
		}
	}
	if power >= .94 && math.Abs(spin) >= 3 && b.fall == 0 && b.Roll == 0 {
		// Use the same trajectory as a jump. Steering stays limited until
		// all four corners can carry weight again.
		b.Roll = side * rollStep
		b.air, b.vy = max(dt, b.air), max(8.4, b.vy)
		b.stun = max(.78, b.stun)
	}
}

func (b *body) drop(kind int) {
	if b.Debris[4] > 0 {
		return
	}
	b.Debris = [5]float64{float64(kind), rounded(b.pos.x), rounded(b.y), rounded(b.pos.z), 360}
}

func (b *body) mechanics(car *carSpec, throttle float64) {
	if b.Roll != 0 {
		b.Roll += math.Copysign(rollStep, b.Roll)
		if math.Abs(b.Roll) >= 2*math.Pi-.00001 {
			b.Roll = 0
		}
	}
	if b.mods&damageMask != 0 {
		b.heatAndWear(car, throttle)
	}
	if b.Slime > 0 {
		b.Slime--
	}
	if b.Debris[4] > 0 {
		b.Debris[4]--
		if b.Debris[4] == 0 {
			b.Debris = [5]float64{}
		}
	}
	if b.Trail[5] > 0 {
		b.Trail[5]--
		if b.Trail[5] == 0 {
			b.Trail = [6]float64{}
		}
	}
	if b.air > 0 {
		b.Streak, b.Pit = 0, 0
		return
	}
	if b.mods&quakeForce != 0 {
		t := float64(b.elapsed) * dt
		b.vel = b.vel.add(vec{10 * math.Sin(t*5), 9 * math.Sin(t*11)}.mul(dt))
		b.spin += .06 * math.Cos(t*7)
	} else if b.mods&earthquake != 0 {
		// Each shock lasts 2.5 s. A fixed race clock keeps every player
		// and a freshly joined spectator in phase.
		if offset := b.elapsed%1200 - 1050; offset >= 0 {
			t := float64(offset) * dt
			envelope := math.Sin(math.Pi * t / 2.5)
			b.vel = b.vel.add(vec{16 * math.Sin(t*9), 11 * math.Sin(t*17)}.mul(envelope * dt))
			b.spin += .12 * envelope * math.Cos(t*7)
		}
	}
	if b.offroad || b.protect > 0 || b.vel.dot(b.vel) < 6*6 {
		return
	}
	if b.mods&looseCargo != 0 && b.elapsed > 0 {
		// Deterministic but irregular intervals, staggered by chassis mass.
		block := b.elapsed / 600
		if b.elapsed%600 == 150+(block*79+int(math.Round(car.Mass*1000))*23)%270 {
			b.drop(2)
		}
	}
	if b.mods&slipperySlime != 0 && b.Trail[5] == 0 {
		drip := b.vel.mul(1 / b.vel.length())
		b.Trail = [6]float64{rounded(b.pos.x), rounded(b.y), rounded(b.pos.z), rounded(drip.x), rounded(drip.z), 108}
	}
}

// The two shoulders alongside every checkpoint are service pads. Test
// distance in metres instead of segment count so workshop lengths work too.
func (b *body) repair(track *circuit, near projection) {
	if b.mods&(damageMask|fastBlowouts|fuelStops) == 0 || len(track.segments) < gateCount || b.air > 0 || b.vel.dot(b.vel) > 1.5*1.5 || near.shortcut ||
		math.Abs(near.offset) < track.HalfWidth-.2 || math.Abs(near.offset) > track.HalfWidth+shoulder {
		b.Pit = 0
		return
	}
	count := len(track.segments)
	index := ((near.segment + count/(gateCount*2)) / (count / gateCount)) % gateCount
	center := track.segments[index*(count/gateCount)]
	if math.Abs(b.pos.sub(center.start).dot(center.tangent)) > 6 {
		b.Pit = 0
		return
	}
	b.Pit = min(pitTicks, b.Pit+1)
	if b.Pit == pitTicks {
		b.Burst = 0
		if b.mods&fuelStops != 0 {
			b.Fuel = 100
		}
		b.Heat, b.Temp, b.Wear, b.Pull = 0, 0, 0, 0
		b.Lost, b.Flat, b.Slime, b.dirt = 0, 0, 0, 0
	}
}

func (b *body) afterRecover() {
	b.Roll, b.Pit, b.Slime, b.Streak = 0, 0, 0, 0
	b.Tow, b.Towing = 0, 0
}

// Double Back crosses the same start plane in both directions. Preserve
// speed and every earned gate. Keep the instant pivot clear of a pileup.
func (d *racer) turnAround() {
	d.vel = d.vel.mul(-1)
	d.yaw = wrap(d.yaw, 2*math.Pi) - math.Pi
	d.spin, d.steer, d.yawRate = 0, 0, 0
	d.protect = max(d.protect, .85)
	d.previous = 0
	d.progress = float64(max(0, d.gates-1) / gateCount)
}
