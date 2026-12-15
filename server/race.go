package main

import "math"

const (
	gateCount     = 8
	introTicks    = 6 * 60
	greenTick     = introTicks + 3*60
	inputLifetime = 18 // 300 ms at 60 Hz
	hornCooldown  = 60 // one second, including during countdown
	lapTimeMS     = 360_000
)

// RaceFrame is embedded in an event only on race updates, so zero-valued
// timer fields are still present on the exact start and finish ticks.
type RaceFrame struct {
	Tick        int             `json:"tick"`
	TimeMS      int             `json:"time_ms"`
	RemainingMS int             `json:"remaining_ms"`
	Acks        [maxPlayers]int `json:"acks"`
	Cars        []carState      `json:"cars"`
}

type carState struct {
	ID         int     `json:"id"`
	Seq        int     `json:"seq"`
	Throttle   float64 `json:"throttle"`
	Steering   float64 `json:"steering"`
	Handbrake  bool    `json:"handbrake"`
	Held       int     `json:"held"`
	Assist     float64 `json:"assist"`
	X          float64 `json:"x"`
	Y          float64 `json:"y"`
	Z          float64 `json:"z"`
	VX         float64 `json:"vx"`
	VY         float64 `json:"vy"`
	VZ         float64 `json:"vz"`
	Pitch      float64 `json:"pitch"`
	Air        float64 `json:"air"`
	Fall       float64 `json:"fall"`
	Offroad    bool    `json:"offroad"`
	Yaw        float64 `json:"yaw"`
	YawRate    float64 `json:"yaw_rate"`
	Steer      float64 `json:"steer"`
	Mass       float64 `json:"mass"`
	Spin       float64 `json:"spin"`
	Stun       float64 `json:"stun"`
	Protect    float64 `json:"protect"`
	Crash      float64 `json:"crash"`
	Drifting   float64 `json:"drifting"`
	Braking    bool    `json:"braking"`
	Hits       int     `json:"hits"`
	Drift      int     `json:"drift"`
	Lap        int     `json:"lap"`
	Checkpoint int     `json:"checkpoint"`
	Gate       int     `json:"gate"`
	Progress   float64 `json:"progress"`
	Place      int     `json:"place"`
	Recoveries int     `json:"recoveries"`
	FinishMS   int     `json:"finish_ms"`
}

type race struct {
	track            *circuit
	laps             int
	phase            string
	adaptive         bool
	tick, deadlineMS int
	drivers          [maxPlayers]driver // starting roster, stable even after someone leaves
	cars             [maxPlayers]*racer // one car per team, indexed by captain seat
}

type racer struct {
	body
	seat                       *seat // captain, whose car and paint the crew shares
	crew                       []*driver
	input                      controls
	held                       int
	assist                     float64
	nextReset                  int
	gates                      int
	previous, progress, points float64
	recoveries, finishMS       int
	finishTick                 float64 // exact crossing time in ticks since green
}

func (room *room) start() string {
	participants := 0
	ready := true
	for _, s := range room.seats {
		if s != nil {
			participants++
			ready = ready && s.owner != nil && s.ready
		}
	}
	if participants < 2 {
		return "players_needed"
	}
	if participants > room.capacity(room.mode) {
		return "too_many_players"
	}
	if !ready {
		return "not_ready"
	}
	r := &race{track: tracks[room.track], laps: room.laps, phase: "intro", adaptive: room.adaptive, deadlineMS: lapTimeMS * room.laps}
	position := 0
	for i, s := range room.seats {
		if s != nil && s.id == s.team {
			position++
			b := r.track.grid(position)
			b.mass = s.car.Mass
			r.cars[i] = &racer{body: b, seat: s, previous: r.track.nearest(b.pos).progress}
		}
	}
	for i, s := range room.seats {
		if s != nil {
			r.drivers[i].seat = s
			d := r.cars[s.team-1]
			d.crew = append(d.crew, &r.drivers[i])
		}
	}
	room.race = r
	room.snapshot()
	return ""
}

func (r *race) timeMS() int {
	return (r.tick - greenTick) * 1000 / 60
}

func (r *race) reset(d *racer) {
	if r.phase != "racing" || r.tick < d.nextReset || d.finishMS != 0 {
		return
	}
	r.recover(d)
}

// Recover only to an already validated ring. The start remains ahead of
// drivers who have yet to cross it. A brief phase-in protects the spawn.
func (r *race) recover(d *racer) {
	cleared := max(0, d.gates-1)
	segment := r.track.segments[cleared%gateCount*(len(r.track.segments)/gateCount)]
	position := segment.start
	if d.gates == 0 {
		position = position.sub(segment.tangent.mul(5))
	}
	near := r.track.nearest(position)
	d.body = body{pos: position, y: near.height, lastPos: position, lastY: near.height, yaw: math.Atan2(-near.tangent.x, -near.tangent.z),
		protect: 1.25, mass: d.mass, hits: d.hits}
	d.previous = near.progress
	d.progress = float64(cleared) / gateCount
	d.recoveries++
	d.nextReset = r.tick + 120
}

func (r *race) step() {
	r.tick++
	for _, d := range r.cars {
		if d != nil {
			d.merge(r.tick)
		}
	}
	if r.tick <= greenTick {
		switch r.tick {
		case introTicks:
			r.phase = "countdown"
		case greenTick:
			r.phase = "racing"
		}
		return
	}
	r.updateBalance()
	for _, d := range r.cars {
		if d == nil || d.finishMS != 0 {
			continue
		}
		if !d.online() {
			d.vel = d.vel.mul(.94)
		}
		d.drive(tunedCar(d.seat.car, d.assist), d.input)
		d.points += d.drifting * d.vel.length() * 10 * dt
	}
	for i, a := range r.cars {
		if a == nil || a.finishMS != 0 || !a.online() {
			continue
		}
		for _, b := range r.cars[i+1:] {
			if b != nil && b.finishMS == 0 && b.online() {
				collide(&a.body, &b.body)
			}
		}
	}
	elapsed, allDone := r.timeMS(), true
	for _, d := range r.cars {
		if d == nil || d.finishMS != 0 {
			continue
		}
		near := r.track.project(d.pos, d.previous)
		d.surface(r.track, near)
		if d.fall >= fallTime {
			r.recover(d)
			near = r.track.nearest(d.pos)
		}
		if d.fall == 0 && r.cross(d, near) {
			d.finish(max(1, int(math.Round(d.finishTick*(1000.0/60.0)))))
			r.deadlineMS = min(r.deadlineMS, elapsed+30000)
		} else if elapsed >= r.deadlineMS {
			d.finish(-1)
		} else {
			allDone = false
		}
	}
	if allDone {
		r.phase = "results"
	}
}

func (d *racer) finish(timeMS int) {
	d.finishMS = timeMS
	d.input, d.held = controls{}, 0
	d.assist, d.steer = 0, 0
	d.vel, d.vy, d.spin, d.yawRate, d.drifting = vec{}, 0, 0, 0, 0
	d.braking, d.crash, d.stun, d.protect = false, 0, 0, 0
}

// Crossing the grid starts the first lap. Only a small positive movement
// across the next ordered gate can advance the lap, including at the seam.
func (r *race) cross(d *racer, near projection) bool {
	raw := near.progress
	delta := wrap(raw-d.previous+.5, 1) - .5
	next := float64(d.gates%gateCount) / gateCount
	if math.Abs(delta) < .05 && math.Abs(wrap(raw-next+.5, 1)-.5) < .01 {
		// Match the visible hoop. Interpolate the car center through the
		// gate plane so an oblique approach cannot trigger an early reset.
		segments := r.track.segments
		n := len(segments)
		i := d.gates % gateCount * (n / gateCount)
		normal := segments[(i+1)%n].start.sub(segments[(i+n-1)%n].start)
		normal = normal.mul(1 / normal.length())
		start := d.lastPos.sub(segments[i].start)
		end := d.pos.sub(segments[i].start)
		a, b := start.dot(normal), end.dot(normal)
		if a < 0 && b >= 0 {
			t := -a / (b - a)
			side := start.add(end.sub(start).mul(t)).dot(normal.right())
			// Wheels to car center is 0.9 m. Ring center is 2.1 m up.
			height := d.lastY + (d.y-d.lastY)*t - segments[i].height - 1.2
			radius := r.track.HalfWidth + .5
			if side*side+height*height > radius*radius {
				r.recover(d)
				return false
			}
			d.gates++
			if d.gates == r.laps*gateCount+1 {
				// Interpolate within this tick. Never charge extra time for
				// recovery or rank two close finishes by rounding to milliseconds.
				d.finishTick = float64(r.tick-greenTick-1) + t
			}
		}
	}
	d.previous = raw
	cleared := max(0, d.gates-1)
	if d.gates > 0 {
		offset := wrap(raw-float64(cleared%gateCount)/gateCount+.5, 1) - .5
		d.progress = min(float64(r.laps), float64(cleared)/gateCount+clamp(offset, 0, 1.0/gateCount))
	}
	return cleared >= r.laps*gateCount
}

func (d *racer) aheadOf(other *racer) bool {
	if (d.finishMS < 0) != (other.finishMS < 0) {
		return d.finishMS >= 0
	}
	if d.finishMS > 0 || other.finishMS > 0 {
		if d.finishMS != other.finishMS {
			return d.finishMS > 0 && (other.finishMS <= 0 || d.finishMS < other.finishMS)
		}
		if d.finishTick != other.finishTick {
			return d.finishTick < other.finishTick
		}
	}
	if d.progress != other.progress {
		return d.progress > other.progress
	}
	return d.seat.id < other.seat.id
}

func rounded(x float64) float64 { return math.Round(x*10000) / 10000 }

func (r *race) snapshot() event {
	t := r.timeMS()
	remaining := r.deadlineMS - t
	if t < 0 {
		remaining = -t
	}
	if r.phase == "results" {
		remaining = 0
	}
	frame := &RaceFrame{Tick: r.tick, TimeMS: t, RemainingMS: remaining}
	for i, p := range r.drivers {
		frame.Acks[i] = p.seq
	}
	for _, d := range r.cars {
		if d == nil {
			continue
		}
		place := 1
		for _, other := range r.cars {
			if other != nil && other.aheadOf(d) {
				place++
			}
		}
		cleared := max(0, d.gates-1)
		frame.Cars = append(frame.Cars, carState{
			ID: d.seat.id, Seq: frame.Acks[d.seat.id-1], X: rounded(d.pos.x), Z: rounded(d.pos.z),
			Throttle: rounded(d.input.throttle), Steering: rounded(d.input.steer),
			Handbrake: d.input.handbrake, Held: d.held, Assist: rounded(d.assist),
			Y: rounded(d.y), VY: rounded(d.vy), Pitch: rounded(d.pitch),
			Air: rounded(d.air), Fall: rounded(d.fall), Offroad: d.offroad, Gate: d.gates % gateCount,
			VX: rounded(d.vel.x), VZ: rounded(d.vel.z), Yaw: rounded(d.yaw),
			YawRate: rounded(d.yawRate), Steer: rounded(d.steer), Mass: d.mass,
			Spin: rounded(d.spin), Stun: rounded(d.stun), Protect: rounded(d.protect),
			Crash: rounded(d.crash), Drifting: rounded(d.drifting), Braking: d.braking,
			Hits: d.hits, Drift: int(d.points), Lap: min(r.laps, cleared/gateCount+1),
			Checkpoint: cleared % gateCount, Progress: rounded(d.progress), Place: place,
			Recoveries: d.recoveries, FinishMS: d.finishMS,
		})
	}
	return event{Type: "race", Phase: r.phase, RaceFrame: frame}
}

// advance drives every room from one server clock. Socket I/O is asynchronous.
func (l *lobby) advance() {
	l.mu.Lock()
	defer l.mu.Unlock()
	for _, room := range l.rooms {
		r := room.race
		if r == nil || r.phase == "results" {
			continue
		}
		prev := r.phase
		r.step()
		if r.phase != prev {
			room.snapshot()
		} else if r.tick%3 == 0 {
			room.broadcast(r.snapshot())
		}
	}
}
