package main

import "math"

// Keep the fixed-step model in sync with client/driving/drive_model.gd.
// Coordinates are XZ meters. Godot's positive Y rotation turns left.
const (
	dt              = 1.0 / 60
	axle            = 1.35 // meters from the center of mass to each axle
	radius          = 1.05
	shoulder        = 2.6
	gravity         = 20.0
	roadGravity     = 2.0 // Reduced so every car can still climb.
	fallTime        = 1.35
	iceGrip         = .23
	brake           = 13.0 // m/s² before drag
	handbrakeDrag   = 4.2  // m/s² at the rear wheels, including at low speed
	tinyScale       = .62
	weatherTicks    = 15 * 60
	transitionTicks = 5 * 60
)

type vec struct{ x, z float64 }

func (v vec) add(w vec) vec           { return vec{v.x + w.x, v.z + w.z} }
func (v vec) sub(w vec) vec           { return vec{v.x - w.x, v.z - w.z} }
func (v vec) mul(f float64) vec       { return vec{v.x * f, v.z * f} }
func (v vec) dot(w vec) float64       { return v.x*w.x + v.z*w.z }
func (v vec) right() vec              { return vec{-v.z, v.x} }
func (v vec) length() float64         { return math.Sqrt(v.dot(v)) }
func forward(yaw float64) vec         { return vec{-math.Sin(yaw), -math.Cos(yaw)} }
func clamp(x, lo, hi float64) float64 { return min(hi, max(lo, x)) }
func wrap(x, period float64) float64  { return x - period*math.Floor(x/period) }

// The simulation tracks horizontal speed. Project gravity down the road
// and then onto XZ, with slope = tan(angle).
func gradeAcceleration(slope float64) float64 {
	return -roadGravity * slope / (1 + slope*slope)
}

type controls struct {
	throttle  float64
	steer     float64
	handbrake bool
}

type body struct {
	VehicleState
	tune                       int
	fridge                     bool
	pos, vel                   vec
	lastPos                    vec
	lastY                      float64
	y, vy, pitch, air, fall    float64
	offroad                    bool
	yaw, yawRate, steer        float64
	rear                       float64 // independent rear steering rack in Double Trouble
	mass                       float64
	capsule                    [2]float64
	spin, stun, protect, crash float64
	drifting                   float64
	braking                    bool
	hits                       int
	mods, elapsed              int
	contacts, victims          int
	victimTicks                int
	dirt, draft                int
	timeline                   int
	patch                      byte
	forklift, hazards          bool
}

// Weather uses ticks since the green light. One deterministic clock
// keeps prediction, bots, replays and effects aligned without another
// stream of weather events.
func weather(tick int) int {
	return (max(0, tick)/weatherTicks + 1) % 5
}

func wind(tick int) vec {
	t := float64(tick) * dt
	return vec{1.14 * math.Sin(t*1.25), .84 * math.Cos(t*.9)}
}

func weatherBlend(tick int) float64 {
	t := min(1., float64(max(0, tick)%weatherTicks)/transitionTicks)
	return t * t * (3 - 2*t)
}

// Fade both grip and crosswind on the visual weather clock. The first
// shower arrives gradually after the green light, starting from clear.
func weatherForces(tick int) (loss, windFactor float64) {
	return forecastForces(tick, 0)
}

func forecastForces(tick, timeline int) (loss, windFactor float64) {
	stage := weather(tick)
	prev := (stage + 4) % 5
	if timeline != 0 {
		// Each 15-second window stores a three-bit climate. A repeated
		// stage keeps its full strength, including consecutive wind.
		step := max(0, tick) / weatherTicks
		stage = timeline >> (3 * (step % 5)) & 7
		prev = 0
		if step > 0 {
			prev = timeline >> (3 * ((step - 1) % 5)) & 7
		}
	}
	blend := weatherBlend(tick)
	reductions := [...]float64{0, .15, .32, 0, 0}
	loss = reductions[prev]*(1-blend) + reductions[stage]*blend
	if stage == 4 {
		windFactor = blend
	}
	if prev == 4 {
		windFactor += 1 - blend
	}
	return
}

func (b *body) drive(car *carSpec, in controls) {
	b.Tune = b.tune
	b.fridge = car.ID == "fridge"
	b.mass = car.Mass
	b.capsule = car.Capsule
	b.forklift = car.ID == "fork"
	rearTurn := b.rear
	if b.mods&randomSteering != 0 && inverted(b.elapsed) {
		in.steer *= -1
		rearTurn *= -1
	}
	if b.mods&noBrakes != 0 {
		in.handbrake = false
	}
	b.lastPos = b.pos
	b.lastY = b.y
	b.mechanics(car, in.throttle)
	b.victimTicks = max(0, b.victimTicks-1)
	b.protect = max(0, b.protect-dt)
	b.stun = max(0, b.stun-dt)
	if b.protect < .2 {
		b.crash = max(0, b.crash-3.5*dt)
	}
	if b.air > 0 {
		// Allow only a little attitude control in flight. Tire forces and
		// throttle cannot change the trajectory once the wheels leave.
		turn := (rearTurn - in.steer) * .45
		if b.fall > 0 {
			turn = 0
		}
		b.yawRate += (turn - b.yawRate) * (1 - math.Exp(-4*dt))
		b.yaw = wrap(b.yaw+(b.yawRate+b.spin)*dt+math.Pi, 2*math.Pi) - math.Pi
		b.pos = b.pos.add(b.vel.mul(dt))
		b.drifting, b.braking = 0, false
		return
	}
	if b.stun > 0 {
		in.throttle *= .2
		in.steer *= .2
		rearTurn *= .2
		in.handbrake = false
	}
	response := 13.0
	if math.Abs(in.steer) < .01 {
		response = 19
	}
	b.steer += (clamp(in.steer+b.Pull, -1, 1) - b.steer) * (1 - math.Exp(-response*dt))

	f := forward(b.yaw)
	// Lock all four wheels on the service pad. At walking pace this
	// stops a cross-slope slide from dragging a stationary car away.
	if b.Pit > 0 && in.handbrake && in.throttle == 0 {
		b.vel = b.vel.mul(.76)
		if b.vel.dot(b.vel) < .04*.04 {
			b.vel = vec{}
		}
	}
	longitudinal, lateral := b.vel.dot(f), b.vel.dot(f.right())
	// Keep reverse available from rest, never as a substitute brake.
	if b.mods&noBrakes != 0 && in.throttle*longitudinal < 0 && math.Abs(longitudinal) > .25 {
		in.throttle = 0
	}
	if b.offroad || b.patch == mudPatch {
		b.dirt = dirtTicks
	} else {
		b.dirt = max(0, b.dirt-1)
	}
	omega := -b.yawRate // positive when steering right
	speed := math.Abs(longitudinal)
	motion := math.Sqrt(longitudinal*longitudinal + lateral*lateral)
	sliding := in.handbrake && motion > 4
	opposite := in.throttle*longitudinal < 0
	b.braking = in.handbrake || opposite
	drive := in.throttle * car.Accel
	if opposite {
		drive = brake * in.throttle
	} else if in.throttle < 0 {
		drive *= .60
	} else if b.Tune%6 != 0 || b.mods&(damageMask|fastBlowouts) != 0 {
		drive *= b.torque(motion, car.Speed)
	}
	if b.mods&fuelStops != 0 {
		// The reserve keeps a stranded player able to reach a service
		// pad. Braking and momentum are unchanged.
		b.Fuel = gauge(b.Fuel - .016*math.Abs(in.throttle))
		if b.Fuel <= 0 && !opposite {
			drive *= .34 * clamp((9-motion)*.5, 0, 1)
		}
	}
	if b.mods&fastBlowouts != 0 && b.Flat == 0 && b.Lost == 0 {
		if motion >= .75*car.Speed && (math.Abs(lateral) > 6 || sliding) {
			b.Burst = min(120, b.Burst+1)
			if b.Burst == 120 {
				b.Flat = 3
				if lateral > 0 {
					b.Flat = 4
				}
				b.spin += math.Copysign(1.9, lateral)
				longitudinal *= .84
				lateral *= .84
				b.crash = max(b.crash, .72)
			}
		} else {
			b.Burst = max(0, b.Burst-1)
		}
	}
	// Locking the rear tires costs more drive on RWD than on FWD or AWD.
	// Reduce engine thrust and its speed limiter together. When the car
	// is skating broadside there's less bite for either brake along the car.
	power := in.throttle
	lock := 0.
	if in.handbrake {
		bite := 1 - .5*clamp((math.Abs(lateral)-1)/7, 0, 1)
		lock = handbrakeDrag * bite
		if opposite {
			drive *= bite
		} else {
			traction := [3]float64{.45, .65, .55}[car.Layout]
			drive *= traction
			power *= traction
		}
	}
	drag := car.Accel * math.Pow(motion/car.Speed, 3) * (.1 + .9*max(0, power))
	if longitudinal <= 0 {
		// The reverse gear limits thrust. A car spun around at speed can
		// still slide backwards faster than its powered reverse speed.
		reverse := min(1, math.Pow(motion/12, 3))
		drag = -car.Accel * (.60*max(0, -power)*reverse + .02*speed/12)
	}
	thrust := drive - clamp(drag, -40, 40)
	surfaceLoss := 0.
	if b.patch != dryPatch {
		resistance, loss := roadResistance(b.patch, b.elapsed, b.mass, motion)
		thrust -= longitudinal * resistance
		surfaceLoss = loss
	}
	if b.draft > 0 && in.throttle > 0 && !opposite && !b.offroad {
		thrust += in.throttle * 1.65 * float64(b.draft) / draftTicks
	}
	if b.offroad {
		if !opposite {
			thrust -= drive * .45
		}
		thrust -= longitudinal * .43
	}
	// Include the lock in weight transfer, without braking through zero.
	next := longitudinal + thrust*dt
	if in.handbrake {
		next -= clamp(next, -lock*dt, lock*dt)
		thrust = (next - longitudinal) / dt
	}
	transfer := 0.0
	if longitudinal != 0 {
		transfer = clamp(-thrust*math.Copysign(1, longitudinal)*[3]float64{.0018, .0058, .0008}[b.Tune/18], -.085, .105)
	}

	// Single-track tire forces from front and rear slip angles. The steering
	// rack limits wheel angle at speed. Braking transfers weight to the front.
	rolling := max(5, speed)
	rack := car.Turn * 2 * axle / max(8, speed) / (1 + .40*math.Pow(speed/car.Speed, 2))
	wheel := b.steer * min(.58, rack)
	backWheel := rearTurn * min(.58, rack)
	frontSlip := math.Atan2(lateral+axle*omega-wheel*longitudinal, rolling)
	rearSlip := math.Atan2(lateral-axle*omega-backWheel*longitudinal, rolling)
	grip := car.Grip * iceGrip * (1 - surfaceLoss)
	// Slow to recover steering through a hairpin. By 16 m/s the
	// tires are skating with only 18% of their usual grip on black ice.
	slip := clamp((motion-9)/7, 0, 1)
	if b.mods&blackIce != 0 {
		grip *= 1 - .82*slip
	}
	if b.Slime > 0 {
		grip *= 1 - .84*clamp(motion/8, 0, 1)*min(1, float64(b.Slime)/45)
	}
	if b.dirt > 0 && !b.offroad {
		// Mud sticks to the tires on the way back onto the road. Keep
		// a little bite at walking pace so an uphill hairpin is recoverable.
		grip *= 1 - .24*slip*float64(b.dirt)/dirtTicks
	}
	windFactor := 0.0
	if b.mods&stormForce != 0 {
		grip *= 1 - .24*slip
		windFactor = 1.7
	} else if b.timeline != 0 || b.mods&unstableWeather != 0 {
		loss, gust := forecastForces(b.elapsed, b.timeline)
		grip *= 1 - loss*slip
		windFactor = gust
	}
	if b.stun > 0 {
		grip *= .18
	}
	if opposite {
		grip *= 1.25
	}
	if b.offroad {
		grip *= 1.5
	}
	frontGrip, rearGrip := b.axleGrip(car.Layout, in.throttle, lateral, transfer)
	front := -grip * clamp(frontSlip*rolling, -9, 9) * frontGrip
	rear := -grip * clamp(rearSlip*rolling, -9, 9) * rearGrip
	target := (wheel - backWheel) * longitudinal / (2 * axle)
	if b.mods&missingWheel != 0 {
		// Less side bite at the rear and a small tug toward the bare
		// right axle when the driver gets back on the power.
		rear *= .52
		target += .085 * max(0, in.throttle) * clamp(longitudinal/12, -1, 1)
	}
	assist := [3]float64{1.35, 0, 2.7}[b.Tune/6%3]
	if sliding {
		// Locked rear wheels allow full rotations even as the chassis
		// swings past sideways and longitudinal speed changes sign.
		front *= .68
		rear *= .05
		assist = 0
		target = b.steer * car.Turn * 1.40 * min(1, motion/12)
	}
	ratio := clamp(lateral/rolling, -1.2, 1.2)
	counter := ratio * math.Abs(ratio) * assist
	omega += dt * ((front-rear)*.19 + (target-omega)*6.8 + counter)
	b.yawRate = -omega
	b.yaw = wrap(b.yaw+(b.yawRate+b.spin)*dt+math.Pi, 2*math.Pi) - math.Pi
	b.spin *= math.Exp(-5 * dt)
	// Opposing throttle brakes to a stop. Only engine power can start
	// driving the other way, even during a spin with a large side speed.
	longitudinal = next
	if opposite && longitudinal*in.throttle > 0 {
		longitudinal = 0
	}
	losses := math.Abs(front*wheel) * .18
	if b.mods&noBrakes != 0 && in.throttle == 0 {
		// Lower gearing lets every driver lift before a corner. Even at speed
		// this sheds only a fraction of the usual 13 m/s² braking force.
		losses += 1.6 * min(1, motion/6)
	}
	if math.Abs(in.throttle) < .01 {
		losses += .18
	}
	longitudinal -= clamp(longitudinal, -losses*dt, losses*dt)
	sideEnergy := lateral * lateral
	lateral += dt * (front + rear) * .5
	if in.throttle > 0 && longitudinal > 0 && !b.offroad {
		retained := .45
		if sliding {
			retained = .72
		}
		longitudinal = math.Sqrt(longitudinal*longitudinal + retained*max(0, sideEnergy-lateral*lateral))
	}
	b.vel = f.mul(longitudinal).add(f.right().mul(lateral))
	if b.mods&crosswinds != 0 {
		pulse := clamp(float64(b.elapsed%600-300)/300, 0, 1)
		windFactor += 3.6 * math.Pow(math.Sin(math.Pi*pulse), 2) / max(.7, b.mass)
	}
	if windFactor > 0 {
		b.vel = b.vel.add(wind(b.elapsed).mul(dt * windFactor * clamp((motion-4)/8, 0, 1)))
	}
	b.pos = b.pos.add(b.vel.mul(dt))
	b.drifting = 0
	// Count a broadside slide even when forward speed passes through zero.
	if b.vel.length() > 6 && b.stun == 0 {
		slip := math.Atan2(math.Abs(lateral), max(1, math.Abs(longitudinal)))
		b.drifting = clamp((slip-.11)/.45, 0, 1)
	}
	if b.drifting > .12 {
		b.Streak++
	} else {
		b.Streak = 0
	}
}

func (b *body) combo() float64 { return float64(1 + min(4, b.Streak/90)) }

func (b *body) impact(power, spin, stun float64) {
	b.crash, b.spin, b.stun, b.protect = power, spin, stun, .50
	b.damage(power, spin)
	b.Streak = 0
}

func (b *body) beginFall(offset float64) {
	if b.victimTicks > 0 {
		b.victims++
		b.victimTicks = 0
	}
	b.air = max(b.air, dt)
	b.fall, b.offroad, b.crash = dt, false, 1
	b.spin = 7.5
	if offset < -.01 {
		b.spin = -7.5
	}
	b.vy = min(2.5, b.vy)
}

// Test the wheels at the instant they cross the bank. Clearing the edge
// and touching down within the same tick is a valid landing. A lower car
// hits the vertical face and tumbles back into the gap.
func (b *body) hitBank(edge segment, normal vec, offset float64) bool {
	before := b.lastPos.sub(edge.start).dot(normal)
	after := b.pos.sub(edge.start).dot(normal)
	if before >= 0 || after < 0 || b.lastY+(b.y-b.lastY)*(-before/(after-before)) >= edge.height {
		return false
	}
	if b.fall == 0 {
		b.beginFall(offset)
	}
	b.pos = b.pos.sub(normal.mul(1.25 * after))
	b.vel = b.vel.sub(normal.mul(1.25 * b.vel.dot(normal)))
	return true
}

// At minimum lift the car has about a second to reach the far bank.
// Assist short approaches once at the lip. Keep stronger runs unchanged.
func rampBoost(span, mass, along float64) float64 {
	limit := 1.5 + 3*clamp(mass-1, 0, .4)
	return clamp(span+.4-along, 0, limit)
}

// The centerline continues through a gap for navigation. Its intermediate
// heights have no physical surface, including across both grass shoulders.
func (b *body) rampContact(track *circuit, near projection, along float64) bool {
	for j, k := range track.Ramps {
		bank := k
		if len(track.Landings) > 0 {
			bank = track.Landings[j]
		}
		if near.segment < k-1 || near.segment > bank {
			continue
		}
		lip := track.segments[k]
		before := b.lastPos.sub(lip.start).dot(lip.tangent)
		after := b.pos.sub(lip.start).dot(lip.tangent)
		if b.air == 0 && along >= 8 && math.Abs(near.offset) <= b.laneWidth(track) &&
			before <= 0 && after >= 0 && after > before {
			if bank != k {
				span := track.segments[bank].start.sub(lip.start).length()
				boost := rampBoost(span, b.mass, along)
				b.vel = b.vel.add(lip.tangent.mul(boost))
				along += boost
			}
			b.air, b.y, b.vy = dt, lip.height, clamp(along*.28, 5.5, 9)
			if track.bidirectional {
				// Equal opposing lips need the whole second of lift previously
				// supplied in part by the lower landing bank.
				b.vy = 10.2
			}
			b.offroad = false
			b.pitch = math.Atan2(b.vy, along)
			return true
		}
		if bank == k {
			continue
		}
		landing := track.segments[bank]
		if b.air > 0 && math.Abs(near.offset) <= track.HalfWidth+shoulder &&
			(b.hitBank(landing, landing.tangent, near.offset) || b.hitBank(lip, lip.tangent.mul(-1), near.offset)) {
			return true
		}
		if after < 0 || b.pos.sub(landing.start).dot(landing.tangent) >= 0 {
			continue
		}
		if b.fall == 0 {
			if b.air == 0 || b.y <= landing.height {
				b.beginFall(near.offset)
			} else {
				b.pitch = math.Atan2(b.vy, max(8, b.vel.length()))
			}
		}
		return true
	}
	return false
}

func (b *body) surface(track *circuit, near projection) {
	b.patch = dryPatch
	along := b.vel.dot(near.tangent)
	offset := math.Abs(near.offset)
	if b.air > 0 {
		b.air += dt
		down := gravity
		if b.mods&lowGravity != 0 {
			down = 11
		} else if b.hazards && track.ID == "orbit" && b.elapsed%720 >= 360 {
			down = 15
		}
		b.vy -= down * dt
		b.y += b.vy * dt
		if b.fall > 0 {
			b.fall += dt
			b.pitch = wrap(b.pitch-5.5*dt+math.Pi, 2*math.Pi) - math.Pi
		}
	}
	if (b.hazards || track.workshop) && !near.shortcut && b.fall == 0 && b.hazardContact(track, near, along) {
		return
	}
	if !near.shortcut && b.rampContact(track, near, along) || b.fall > 0 {
		return
	}
	if b.air > 0 && b.y > near.height {
		b.pitch = math.Atan2(b.vy, max(8, b.vel.length()))
		return
	}
	// Grass gives drivers a short chance to recover. Beyond it they
	// tumble under gravity until the race restores their saved gate.
	if !near.shortcut && b.mods&encounters != 0 && b.crossingContact(track, near) {
		return
	}
	if offset > track.HalfWidth+shoulder {
		b.beginFall(near.offset)
		return
	}
	b.repair(track, near)
	if !near.shortcut && b.air == 0 && offset <= track.HalfWidth && (b.hazards || b.mods&surfaceMods != 0) {
		b.patch = track.patchAt(near.segment, b.mods, b.hazards)
	}
	// Use the road tangent even in reverse and sideways. Fade below walking
	// pace so a stopped car stays put at a checkpoint.
	if accel := track.segments[near.segment].roadAccel; !near.shortcut && b.air == 0 && accel != 0 {
		change := accel * min(1, b.vel.length()/2) * dt
		b.vel = b.vel.add(near.tangent.mul(change))
		along += change
	}
	if b.mods&noBrakes != 0 && b.air > 0 && b.vy < -4 {
		// A hard touchdown scrubs speed after a mandatory fast jump.
		b.vel = b.vel.mul(max(.5, 1+.045*b.vy))
		along = b.vel.dot(near.tangent)
	}
	if b.mods&bouncySuspension != 0 && b.air > 0 && b.vy-along*near.slope < -4 {
		// Rebound relative to the moving contact patch. Never exceed
		// the incoming energy or endlessly pogo on a flat road.
		restitution := [3]float64{.46, .36, .56}[b.Tune/18]
		b.y, b.air = near.height, dt
		b.vy = min(6., (along*near.slope-b.vy)*restitution)
		b.pitch = math.Atan2(b.vy, max(8, b.vel.length()))
		return
	}
	b.air, b.y, b.vy = 0, near.height, along*near.slope
	b.pitch = math.Atan(near.slope * forward(b.yaw).dot(near.tangent))
	// The mint service area is paved, even though it's on the shoulder.
	b.offroad = b.Pit == 0 && offset > b.laneWidth(track)
}

func (b *body) laneWidth(track *circuit) float64 {
	return track.HalfWidth * (1 - .11*float64(b.Narrow))
}

// The stock car is a 4.1 m capsule with a two-metre spine. A microcar
// should not get hit in empty space or disappear inside a bus. Scale
// the rounded ends and the spine together for Tiny and Growing Cars.
func (b *body) dimensions(scale float64) (spine, bumper float64) {
	if b.capsule[0] == 0 {
		return scale, radius * scale
	}
	spine, bumper = (b.capsule[0]-b.capsule[1])*scale, b.capsule[1]*scale
	if b.fridge && b.drifting > .35 {
		// The fridge's swinging door can catch the next lane.
		bumper += .55 * scale
	}
	return
}

func collide(a, b *body) {
	sizeA, sizeB := a.scale(), b.scale()
	if a.fall > 0 || b.fall > 0 || a.protect > .5 || b.protect > .5 || math.Abs(a.y-b.y) > 1.55*max(sizeA, sizeB) {
		return
	}
	delta := b.pos.sub(a.pos)
	spineA, bumperA := a.dimensions(sizeA)
	spineB, bumperB := b.dimensions(sizeB)
	reach := spineA + spineB + bumperA + bumperB
	if delta.dot(delta) > reach*reach {
		return
	}
	fa, fb := forward(a.yaw), forward(b.yaw)
	closest := delta
	for _, end := range []float64{-1, 1} {
		offset := delta.sub(fa.mul(end * spineA))
		candidate := offset.sub(fb.mul(clamp(fb.dot(offset), -spineB, spineB)))
		if candidate.dot(candidate) < closest.dot(closest) {
			closest = candidate
		}
		offset = delta.add(fb.mul(end * spineB))
		candidate = offset.sub(fa.mul(clamp(fa.dot(offset), -spineA, spineA)))
		if candidate.dot(candidate) < closest.dot(closest) {
			closest = candidate
		}
	}
	overlap := bumperA + bumperB - closest.length()
	if overlap <= 0 {
		return
	}
	if closest.dot(closest) <= .000001 {
		closest = delta
	}
	n := vec{1, 0}
	if length := closest.length(); length > 0 {
		n = closest.mul(1 / length)
	}
	share := b.mass / (a.mass + b.mass)
	a.pos = a.pos.sub(n.mul(overlap * share))
	b.pos = b.pos.add(n.mul(overlap * (1 - share)))
	approachA, approachB := a.vel.dot(n), -b.vel.dot(n)
	closing := approachA + approachB
	if closing <= 0 {
		return
	}
	// Use a softer impulse during the recovery window to prevent stun chains.
	power := 0.0
	if closing >= 3 && a.protect == 0 && b.protect == 0 {
		power = clamp((closing-1.5)/13.5, .18, 1)
	}
	impulse := closing * (1.17 + .74*power)
	if power > 0 && a.mods&bumperCars != 0 {
		impulse *= 3
	}
	a.vel = a.vel.sub(n.mul(impulse * share))
	b.vel = b.vel.add(n.mul(impulse * (1 - share)))
	if power > 0 {
		if approachA*a.mass >= approachB*b.mass {
			ram(a, b, n, power)
		} else {
			ram(b, a, n.mul(-1), power)
		}
	}
	if a.mods&bumperCars != 0 {
		// Bound a chain of boosted hits even on a full ten-car grid.
		for _, car := range []*body{a, b} {
			if speed := car.vel.length(); speed > 65 {
				car.vel = car.vel.mul(65 / speed)
			}
		}
	}
}

func ram(attacker, victim *body, normal vec, power float64) {
	direction := 1.0
	if forward(victim.yaw).right().dot(normal) > 0 {
		direction = -1
	}
	shove := clamp(attacker.mass/victim.mass, .65, 1.65) * power
	if attacker.mods&bumperCars != 0 {
		shove *= 3
	}
	victim.vel = victim.vel.add(normal.right().mul(direction * 4.5 * shove))
	if attacker.forklift && forward(attacker.yaw).dot(normal) > .6 && victim.air == 0 {
		// A head-on fork engagement lifts the victim; a side swipe still
		// behaves like any other car. The normal flight model takes over.
		victim.air, victim.vy = dt, 4.5+5*power
	}
	attacker.hits++
	attacker.contacts++
	victim.contacts++
	victim.victimTicks = 150
	attacker.impact(.65*power, -direction*power, .045+.055*power)
	victim.impact(power, direction*min(8.2, 1.1+4.8*shove), .12+.22*power)
}
