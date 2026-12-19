package main

import (
	"cmp"
	"math"
)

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
	Director    *directorState  `json:"director,omitempty"`
	Tick        int             `json:"tick"`
	TimeMS      int             `json:"time_ms"`
	RemainingMS int             `json:"remaining_ms"`
	Acks        [maxPlayers]int `json:"acks"`
	Cars        []carState      `json:"cars"`
}

type carState struct {
	AutoDrive bool `json:"auto_drive,omitempty"`
	VehicleState
	EventState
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
	RemoteView int     `json:"view,omitempty"`
	Cooling    int     `json:"cool,omitempty"`
	Service    int     `json:"service,omitempty"`
	SwapTick   int     `json:"swap_tick,omitempty"`
	Dirt       int     `json:"dirt,omitempty"`
	Draft      int     `json:"draft,omitempty"`
	BlastTick  int     `json:"blast_tick,omitempty"`
	*AwardStats
}

// Only the final results need these fields. Avoid adding six counters
// per car to every 20 Hz frame.
type AwardStats struct {
	DistanceM   int                           `json:"distance_m"`
	RaceMS      int                           `json:"race_ms"`
	Impacts     [maxPlayers + maxBots + 1]int `json:"impacts"`
	AirDistance int                           `json:"air_distance"`
	LongestFall int                           `json:"longest_fall"`
	Contacts    int                           `json:"contacts"`
	AirtimeMS   int                           `json:"airtime_ms"`
	Victims     int                           `json:"victims"`
	Honks       int                           `json:"honks"`
	DriftMS     int                           `json:"drift_ms"`
	Comeback    int                           `json:"comeback"`
}

type race struct {
	startRules                 StartRules
	director                   *directorState
	court                      *incident
	event                      string
	other                      *circuit
	cooldown                   int
	stalled                    int
	bossDelay                  int
	practice                   bool
	track                      *circuit
	laps                       int
	phase                      string
	adaptive                   bool
	mods                       int
	swap, changedHands, scored bool
	grid                       []botInfo
	order                      []*racer // stable grid, including crews that finish or disconnect
	draw                       []string
	tick, deadlineMS           int
	drivers                    [maxPlayers]driver           // starting roster, stable even after someone leaves
	cars                       [maxPlayers + maxBots]*racer // one car per team, indexed by captain or bot ID
}

type racer struct {
	standIn      *pilot
	missingTicks int
	crewState
	// Event-only state. Secret assignments never enter a public car snapshot.
	haunt                 *lapHistory
	mission, claim        int
	twin, scoreByMeter    bool
	guided, relay, tandem bool
	pin                   int
	EventState
	body
	seat                                          *seat // captain, whose car and paint the crew shares
	spec                                          *carSpec
	paint                                         int
	bot                                           *pilot
	slot, startPlace, blastTick                   int
	impacts                                       [maxPlayers + maxBots + 1]int
	distanceM                                     float64
	raceTicks                                     int
	airDistance, fallPeak, longestFall            float64
	crew                                          []*driver
	input                                         controls
	held                                          int
	assist                                        float64
	nextReset, nextShield, swapTick               int
	gates                                         int
	worst, airTicks, driftTicks, bestDrift, honks int
	retiredTick                                   int
	previous, progress, points                    float64
	recoveries, finishMS                          int
	finishTick                                    float64 // exact crossing time in ticks since green
	chainTick                                     float64 // exact last arrival of a completed chain
}

func (d *racer) model() *carSpec {
	if d.spec != nil {
		return d.spec
	}
	return d.seat.car
}

func (r *race) addCar(s *seat, position int) *racer {
	d := &racer{seat: s, spec: s.car, paint: s.paint, startPlace: position, worst: position}
	d.slot = len(r.order)
	r.order = append(r.order, d)
	if len(r.draw) != 0 {
		d.spec = cars[r.draw[d.slot%len(r.draw)]]
		d.paint = d.spec.Paint
	}
	if s.id <= maxPlayers {
		d.special, d.gear = r.mods&crewExtras, 1
	}
	d.tandem = r.event == tandem
	d.scoreByMeter = r.event == crown || r.event == bounty || r.event == kiri
	d.twin = r.event == double
	d.relay = r.event == relay
	r.placeGrid(d)
	d.mass = d.spec.Mass
	if r.mods&fuelStops != 0 {
		d.Fuel = 100
	}
	r.cars[s.id-1] = d
	return d
}

// A host can adjust the roster between rounds. Check every remaining event
// before committing to this grid, without reimposing requirements from past legs.
func (room *room) gridProblem(participants, cars int) string {
	needsPairs := room.options.Event == double
	needsRelay := room.options.Event == relay
	needsOpponent := needsRivals(room.options.Event) || room.options.Mods&rivalModifiers != 0
	for i, event := range room.playlist {
		if i < room.cup.round {
			continue // current leg is already in options.Event
		}
		needsPairs = needsPairs || event == double
		needsRelay = needsRelay || event == relay
		needsOpponent = needsOpponent || needsRivals(event)
	}
	if needsPairs && (room.mode != pairs || participants < 2 || participants%2 != 0 || room.options.Swap) {
		return "pairs_needed"
	}
	if needsRelay && ((room.mode != pairs && room.mode != trios) || participants < 2) {
		return "relay_needed"
	}
	if needsOpponent && cars < 2 {
		return "rivals_needed"
	}
	return ""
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
	grid := room.botGrid()
	if guided(room.mode) && participants < 2 {
		return "guide_needed"
	}
	if room.options.Mods&brokenTelephone != 0 && (participants < 3 || participants%3 != 0 || room.mode != guidedTrios) {
		return "trios_needed"
	}
	if participants < 2 && (room.options.Swap || room.options.Mods&(blindDriver|crewExtras) != 0) {
		return "crew_needed"
	}
	if participants == 0 || participants+len(grid) < 2 {
		return "players_needed"
	}
	if participants > room.capacity(room.mode) {
		return "too_many_players"
	}
	if !ready {
		return "not_ready"
	}
	if why := room.gridProblem(participants, room.humanCars()+len(grid)); why != "" {
		return why
	}
	r := &race{track: room.course(false), laps: room.laps, phase: "intro", adaptive: room.adaptive,
		mods: room.options.Mods, swap: room.options.Swap && !guided(room.mode), grid: grid, startRules: room.options.StartRules}
	if r.mods&reverseCircuit != 0 {
		r.track = room.course(true)
		if r.track == nil {
			return "invalid_track"
		}
	}
	if r.track == nil {
		return "invalid_track"
	}
	if r.mods&raceDirector != 0 {
		r.director = newDirector()
	}
	r.event = room.options.Event
	r.adaptive = r.adaptive && !r.platform()
	if !r.prepareEvent() {
		return "invalid_track"
	}
	if r.event == relay {
		r.swap = false
	}
	if r.laps < room.minimumLaps() || (r.event == journey && (room.options.Rounds < 3 || r.mods&damageMask == 0)) {
		return "invalid_options"
	}
	if r.mods&randomGarage != 0 {
		r.draw = randomGrid()
	}
	positions := room.gridPositions(grid)
	for _, s := range room.seats {
		if s != nil && s.id == s.team {
			r.addCar(s, positions[s.id])
		}
	}
	for i, bot := range r.grid {
		d := r.addCar(&seat{id: bot.ID, name: bot.Name, car: cars[bot.Car], paint: bot.Paint}, positions[bot.ID])
		d.bot = newPilot(d.slot+1, room.options.Level)
		d.bot.setGrid(i, len(r.grid))
		r.grid[i].Car, r.grid[i].Paint = d.spec.ID, d.paint
	}
	for i, s := range room.seats {
		if s != nil {
			r.drivers[i].seat = s
			d := r.cars[s.team-1]
			d.guided = guided(room.mode)
			// The chosen captain takes the first Blind or Relay leg.
			// Ordinary crews retain seat order for disconnect redistribution.
			if (d.relay || d.guided) && s.id == s.team {
				d.crew = append([]*driver{&r.drivers[i]}, d.crew...)
			} else {
				d.crew = append(d.crew, &r.drivers[i])
			}
		}
	}
	if (r.event == tandem || r.event == chained) && len(r.order)%2 == 1 {
		r.order[len(r.order)-1].Job--
	}
	r.initChallenges(room)
	room.clearVotes()
	room.race = r
	room.snapshot()
	return ""
}

func (r *race) timeMS() int {
	return (r.tick - greenTick) * 1000 / 60
}

func (r *race) startGrace() {
	if grace := cmp.Or(r.startRules.Grace, 30); grace > 0 {
		r.deadlineMS = min(r.deadlineMS, r.timeMS()+grace*1000)
	}
}

func (r *race) reset(d *racer) {
	if r.platform() || r.phase != "racing" || r.tick < d.nextReset || d.finishMS != 0 {
		return
	}
	r.recover(d)
}

// Recover only to an already validated ring. The start remains ahead of
// drivers who have yet to cross it. A brief phase-in protects the spawn.
func (r *race) recover(d *racer) {
	cleared := max(0, d.gates-1)
	c := r.courseFor(d)
	segment := c.segments[cleared%gateCount*(len(c.segments)/gateCount)]
	position := segment.start
	if d.gates == 0 {
		position = position.sub(segment.tangent.mul(5))
	}
	near := c.nearest(position)
	d.body = body{pos: position, y: near.height, lastPos: position, lastY: near.height, yaw: math.Atan2(-near.tangent.x, -near.tangent.z),
		VehicleState: d.VehicleState, mods: d.mods, tune: d.tune, protect: 1.25,
		mass: d.mass, hits: d.hits, contacts: d.contacts, victims: d.victims}
	d.afterRecover()
	if r.event == delivery {
		d.Meter = max(0, d.Meter-40)
		if d.Meter == 0 {
			d.Until = r.tick + 90
		}
	}
	d.driftTicks = 0
	d.previous = near.progress
	d.progress = float64(cleared) / gateCount
	d.recoveries++
	d.nextReset = r.tick + 120
}

func (r *race) step() {
	r.tick++
	r.changedHands = false
	for _, d := range r.cars {
		if d != nil && d.bot == nil {
			if d.prepareSwap(r.tick) {
				r.changedHands = true
			}
			d.merge(r.tick)
			r.updateStandIn(d)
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
	r.director.advance(r.tick)
	effects := r.director.effects(r.tick, r.mods)
	r.updateBalance()
	if !r.platform() {
		r.botInputs()
	}
	r.eventInputs()
	r.interactions()
	for _, d := range r.cars {
		if d == nil || d.finishMS != 0 {
			continue
		}
		if !d.active() {
			d.vel = d.vel.mul(.94)
		}
		if d.air > 0 && d.fall == 0 {
			d.airTicks++
			d.airDistance += d.vel.length() * dt
		}
		d.mods, d.elapsed = effects, r.tick-greenTick
		d.hazards = len(r.order) > 1
		d.timeline = r.track.timeline
		d.raceTicks++
		if d.fall == 0 {
			d.distanceM += d.vel.length() * dt
		}
		d.drive(tunedCar(r.model(d), d.assist), d.input)
		d.points += d.drifting * d.vel.length() * 10 * dt * d.combo()
		if d.drifting > 0 {
			d.driftTicks++
			d.bestDrift = max(d.bestDrift, d.driftTicks)
		} else {
			d.driftTicks = 0
		}
	}
	for i, a := range r.cars {
		if a == nil || a.finishMS != 0 || !a.active() {
			continue
		}
		for _, b := range r.cars[i+1:] {
			if b != nil && b.finishMS == 0 && b.active() {
				contacts := a.contacts
				relative := a.vel.sub(b.vel)
				collide(&a.body, &b.body)
				if a.contacts > contacts {
					r.nominate(a, b, relative.length())
					r.eventHit(a, b)
					a.impacts[b.seat.id]++
					b.impacts[a.seat.id]++
				}
			}
		}
	}
	if r.event == haunted {
		r.hauntedLaps()
	}
	elapsed, allDone := r.timeMS(), true
	for _, d := range r.cars {
		if d == nil || d.finishMS != 0 {
			continue
		}
		if r.platform() {
			r.platformSurface(d)
			if d.finishMS == 0 {
				allDone = false
			}
			continue
		}
		c := r.courseFor(d)
		near := c.roadProject(d.pos, d.previous)
		if d.fall == 0 {
			d.fallPeak = d.y
		}
		d.surface(c, near)
		if d.fall > 0 {
			d.fallPeak = max(d.fallPeak, d.y)
			d.longestFall = max(d.longestFall, d.fallPeak-d.y)
		}
		if d.fall >= fallTime {
			r.recover(d)
			near = c.nearest(d.pos)
		}
		if r.practice {
			if d.fall == 0 && r.cross(d, near) {
				d.gates, d.progress, d.finishTick = 1, 0, 0
			}
			allDone = false
			continue
		}
		if d.fall == 0 && r.cross(d, near) && !r.chaser(d) {
			d.finish(max(1, int(math.Round(d.finishTick*(1000.0/60.0)))))
			if r.event != chained && r.event != boss && r.event != journey {
				r.startGrace()
			}
		} else if elapsed >= r.deadlineMS && !r.contestDeadline() {
			if r.mods&suddenDeath != 0 {
				d.retiredTick = r.tick
			}
			d.finish(-1)
		} else {
			allDone = false
		}
	}
	if r.eventStep() {
		allDone = true
	}
	if r.mods&suddenDeath != 0 && (r.tick-greenTick)%(cmp.Or(r.startRules.Interval, 30)*60) == 0 {
		allDone = r.eliminate() || allDone
	}
	for _, d := range r.cars {
		if d != nil && d.finishMS == 0 {
			d.worst = max(d.worst, r.place(d))
		}
	}
	if allDone {
		r.phase = "results"
	}
}

// A clean finish line crossing always ends elimination first.
func (r *race) eliminate() bool {
	var first, last *racer
	active, total := 0, 0
	for _, d := range r.cars {
		if d == nil {
			continue
		}
		total++
		if d.finishMS > 0 {
			return false
		}
		if d.finishMS == 0 {
			if first == nil || d.aheadOf(first) {
				first = d
			}
			if last == nil || last.aheadOf(d) {
				last = d
			}
			active++
		}
	}
	if total <= 1 || active == 0 {
		return false
	}
	if active > 1 {
		last.retiredTick = r.tick
		last.finish(-1)
		active--
	}
	if active == 1 {
		first.finishTick = float64(r.tick - greenTick)
		first.finish(r.timeMS())
		return true
	}
	return false
}

func (d *racer) finish(timeMS int) {
	d.finishMS = timeMS
	d.swapTick = 0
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
		segments := r.courseFor(d).segments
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
			if r.event == delivery && d.Meter == 0 && d.gates == r.laps*gateCount {
				// Momentum can carry a broken load across the last ring.
				// Reload at the last checkpoint before attempting delivery.
				r.recover(d)
				return false
			}
			if r.event == kiri || r.event == sabotage {
				r.eventGate(d)
			}
			d.gates++
			if d.relay {
				old := d.Job
				d.handoff()
				if old != d.Job {
					r.changedHands = true
					d.merge(r.tick)
				}
			}
			// Crossing the grid starts the first leg. A chaser wrapping
			// around the line is still racing, so it gets a new driver too.
			if d.gates > 1 && (d.gates <= r.laps*gateCount || r.chaser(d)) && d.passBlindWheel(r.tick) {
				r.changedHands = true
			}
			if d.gates == r.laps*gateCount+1 && r.chaser(d) {
				d.gates = 1
			}
			if d.gates == r.laps*gateCount+1 {
				// Interpolate within this tick. Never charge extra time for
				// recovery or rank two close finishes by rounding to milliseconds.
				d.finishTick = float64(r.tick-greenTick-1) + t
			} else if r.swap && d.gates > 1 && d.gates%gateCount == 1 && len(d.crew) > 1 {
				d.swapTick = r.tick + 180
			}
			if r.other != nil && r.mods&doubleBack != 0 && d.gates > 1 && d.gates%gateCount == 1 && d.gates < r.laps*gateCount+1 {
				d.Opposite = !d.Opposite
				d.turnAround()
				return false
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
	if (d.tandem || d.scoreByMeter) && d.Meter != other.Meter {
		return d.Meter > other.Meter
	}
	if d.finishMS < 0 && d.retiredTick != other.retiredTick {
		return d.retiredTick > other.retiredTick
	}
	if d.finishMS > 0 || other.finishMS > 0 {
		if d.finishMS != other.finishMS {
			return d.finishMS > 0 && (other.finishMS <= 0 || d.finishMS < other.finishMS)
		}
		// Resolve sub-millisecond team times first, then use each driver's
		// own crossing to settle a duel between two members of the chain.
		if a, b := max(d.chainTick, d.finishTick), max(other.chainTick, other.finishTick); a != b {
			return a < b
		}
		if d.finishTick != other.finishTick {
			return d.finishTick < other.finishTick
		}
	}
	if d.progress != other.progress {
		return d.progress > other.progress
	}
	if d.finishMS == 0 && other.finishMS == 0 && (d.gates == 0 || other.gates == 0) {
		if d.gates != other.gates {
			return d.gates > other.gates
		}
		if d.startPlace != other.startPlace {
			return d.startPlace < other.startPlace
		}
	}
	return d.seat.id < other.seat.id
}

func (r *race) place(d *racer) int {
	place := 1
	for _, other := range r.cars {
		if other != nil && other.aheadOf(d) {
			place++
		}
	}
	return place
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
	frame := &RaceFrame{Director: r.director, Tick: r.tick, TimeMS: t, RemainingMS: remaining, Cars: make([]carState, 0, maxCars)}
	for i, p := range r.drivers {
		frame.Acks[i] = p.seq
	}
	for _, d := range r.cars {
		if d == nil {
			continue
		}
		place := r.place(d)
		seq := 0
		if d.bot == nil {
			seq = frame.Acks[d.seat.id-1]
		}
		var stats *AwardStats
		if r.phase == "results" {
			stats = &AwardStats{DistanceM: int(math.Round(d.distanceM)), RaceMS: d.raceTicks * 1000 / 60,
				Contacts: d.contacts, Victims: d.victims, Honks: d.honks,
				Impacts: d.impacts, AirDistance: int(math.Round(d.airDistance)), LongestFall: int(math.Round(d.longestFall)),
				AirtimeMS: d.airTicks * 1000 / 60, DriftMS: d.bestDrift * 1000 / 60, Comeback: max(0, d.worst-place)}
		}
		cleared := max(0, d.gates-1)
		frame.Cars = append(frame.Cars, carState{
			AutoDrive: d.standIn != nil, ID: d.seat.id, Seq: seq, X: rounded(d.pos.x), Z: rounded(d.pos.z),
			RemoteView: d.view, Cooling: max(0, d.nextCool-r.tick), Service: max(0, d.nextRepair-r.tick),
			EventState: d.EventState, VehicleState: d.VehicleState, SwapTick: d.swapTick, AwardStats: stats, Dirt: d.dirt, Draft: d.draft, BlastTick: d.blastTick,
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
		if room.practice != nil {
			room.practice.step()
			if room.practice.tick%3 == 0 {
				room.practiceSnapshot()
			}
		}
		r := room.race
		if r == nil || r.phase == "results" {
			continue
		}
		room.chooseDirector()
		prev := r.phase
		r.step()
		if r.phase != prev || r.changedHands {
			room.snapshot()
		} else if r.tick%3 == 0 {
			room.broadcast(r.snapshot())
		}
	}
}
