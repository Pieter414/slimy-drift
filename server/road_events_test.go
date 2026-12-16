package main

import (
	"encoding/json"
	"math"
	"testing"
)

// Exercise room setup, assignment and permissions too. A bare race would
// miss redirects from the selected garage car to a required event vehicle.
func roadRoom(t *testing.T, name, mode string, count int) *room {
	t.Helper()
	_, r, _ := lobbyPlayers(t, count)
	if why := r.action(r.seats[0], propose(r, mode, true)); why != "" {
		t.Fatal(why)
	}
	r.options.Event = name
	if name == journey {
		r.options.Rounds, r.options.Mods = 3, arcadeDamage
	}
	r.laps = r.options.minimumLaps()
	readyAll(r)
	if why := r.start(); why != "" {
		t.Fatal(why)
	}
	r.race.phase, r.race.tick = "racing", greenTick+1
	return r
}

func TestChainedTogether(t *testing.T) {
	q := roadRoom(t, chained, classic, 5).race
	a, b, c := q.order[2], q.order[3], q.order[4]
	if a.Job != 2 || a.Job != b.Job || c.Job != b.Job {
		t.Fatal("odd final trio")
	}
	a.pos, b.pos = vec{0, 0}, vec{7.5, 0}
	a.y, b.y = 0, 0
	if pullChain(&a.body, &b.body) != 0 {
		t.Fatal("slack rope pulled")
	}
	a.air, b.air, b.y, a.mass, b.mass = 1, 1, 8, 2, 1
	if pullChain(&a.body, &b.body) <= 0 || a.vy <= 0 || b.vy >= 0 || math.Abs(a.vel.x*a.mass+b.vel.x*b.mass) > .00001 {
		t.Fatal("3D rope must pull back with equal opposing momentum")
	}
	a.gates, b.gates, c.gates = 5, 3, 4
	b.pos = vec{50, 0}
	q.linkedInputs()
	if a.gates != 3 || b.gates != 3 || c.gates != 3 || c.Until != q.tick+150 || a.pos == b.pos || b.pos == c.pos {
		t.Fatal("return the entire group to separate lanes on the last common ring")
	}
	a.finishTick, b.finishTick = 70, 90
	a.finish(1200)
	b.finish(1500)
	q.chainResults()
	if q.deadlineMS < lapTimeMS {
		t.Fatal("started grace without the third racer")
	}
	c.finishTick = 80
	c.finish(1333)
	q.chainResults()
	if a.finishMS != 1500 || c.chainTick != 90 || q.deadlineMS > 31000 {
		t.Fatal("last partner sets the whole team's time")
	}
	q.chainResults()
	if c.finishTick != 80 || !c.aheadOf(b) || !a.aheadOf(c) {
		t.Fatal("shared times lost the trio's individual arrival order")
	}
	q.order[0].finish(-1)
	q.chainResults()
	if q.order[1].finishMS >= 0 {
		t.Fatal("broken chain could win alone")
	}
}

func TestKiriBang(t *testing.T) {
	room := roadRoom(t, kiri, classic, 2)
	r := room.race
	a, b := r.order[0], r.order[1]
	if room.seats[0].info().Car != "angkot" || a.mass != cars["angkot"].Mass || b.spec.ID != "angkot" {
		t.Fatal("passenger shuttle did not replace garage selection")
	}
	for _, gate := range []int{1, 3, 5, 7} {
		a.gates, b.gates = gate, gate
		a.vel, b.vel = vec{busLimit, 0}, vec{busLimit + .001, 0}
		r.eventGate(a)
		r.eventGate(b)
	}
	if a.Meter != 2 || b.Meter != 0 || a.Job != 3 || a.Until <= r.tick {
		t.Fatal("pickup/drop cap or meter")
	}
	a.finish(2000)
	b.finish(1500)
	if !a.aheadOf(b) {
		t.Fatal("rank fulfilled trips before time")
	}
	a.finish(-1)
	if a.aheadOf(b) {
		t.Fatal("a retired driver collected a fare victory")
	}
}

func TestHauntedLap(t *testing.T) {
	r := roadRoom(t, haunted, classic, 2).race
	driver, owner := r.order[0], r.order[1]
	owner.haunt.laps[0] = []pose{{0, 1, 0, 0}, {.4, 1, 0, 0}, {200, 1, 0, 0}}
	owner.gates = gateCount + 1
	owner.pos = vec{20, 20}
	driver.pos, driver.y, driver.vel = vec{1, 0}, 1, vec{-8, 0}
	r.hauntedLaps()
	if owner.Echoes == nil || len(*owner.Echoes) != 1 || driver.contacts != 1 || driver.vel.x <= -8 {
		t.Fatal("previous lap should return as solid traffic")
	}
	pose, speed, ok := owner.haunt.echo(0, r.tick+9)
	if !ok || speed != (vec{}) || math.Abs(pose[0]-.4) > .001 {
		t.Fatal("a checkpoint recovery swept across intervening traffic")
	}
	if got := len(r.snapshot().encode()); got == 0 {
		t.Fatal("empty haunted snapshot")
	}
}

func TestRoadSabotage(t *testing.T) {
	room := roadRoom(t, sabotage, classic, 2)
	r := room.race
	a := r.order[0]
	a.gates = 3
	room.drive(a.seat, command{Type: "horn"})
	if a.mission != 5 && a.mission != 6 || a.Job != 0 {
		t.Fatalf("horn did not plan private trap: %d", a.mission)
	}
	a.gates = gateCount
	r.eventGate(a)
	if a.Job != 3 || a.mission != 0 {
		t.Fatal("next lap reveals trap")
	}
	side := float64(a.Meter*2 - 3)
	seg := r.track.segments[3*(len(r.track.segments)/gateCount)]
	a.pos = seg.start.add(seg.tangent.right().mul(side * r.track.HalfWidth * .46))
	a.y = seg.height
	r.springTraps()
	speed := a.vel
	r.springTraps()
	if a.Until != r.tick+180 || speed != a.vel || speed.dot(seg.tangent.right())*side <= 0 {
		t.Fatal("a trap can hit its owner once per cooldown")
	}
	a.gates = gateCount + 1
	r.selectTrap(a)
	if a.mission != 0 {
		t.Fatal("queued a trap after the final lap started")
	}
}

func TestDoubleTrouble(t *testing.T) {
	room := roadRoom(t, double, pairs, 2)
	r := room.race
	d := r.order[0]
	a, b := d.crew[0], d.crew[1]
	if a.mask != allActions&^drift || b.mask != allActions&^recoverCar {
		t.Fatal("axle masks")
	}
	one, minus := 1., -1.
	brake := true
	room.drive(a.seat, command{Type: "input", Seq: 1, Throttle: &one, Steer: &one, Handbrake: &brake, Tune: 53})
	room.drive(b.seat, command{Type: "input", Seq: 1, Throttle: &minus, Steer: &minus, Handbrake: &brake, Tune: 1})
	room.drive(b.seat, command{Type: "reset"})
	r.step()
	if d.input.steer != 1 || d.rear != -1 || d.input.throttle != -1 || !d.input.handbrake || d.tune != 53 || d.recoveries != 0 || d.Job != 0 || d.Meter != 0 || d.Until != 200 {
		t.Fatalf("axle merge: %+v rear %.2f tune %v", d.input, d.rear, d.tune)
	}
	peer := a.seat.owner
	a.seat.owner = nil
	d.reassign(r.tick)
	if b.mask != allActions || d.rear != 0 || d.held != 0 || d.tune != 0 {
		t.Fatal("rear takeover retained stale controls")
	}
	a.seat.owner = peer
	d.reassign(r.tick)
	if b.mask&recoverCar != 0 || d.input != (controls{}) {
		t.Fatal("reconnect did not return front steering")
	}
	_, odd, _ := lobbyPlayers(t, 3)
	if why := odd.action(odd.seats[0], propose(odd, pairs, true)); why != "" {
		t.Fatal(why)
	}
	odd.options.Event = double
	readyAll(odd)
	if odd.start() != "pairs_needed" {
		t.Fatal("three players in an axle car")
	}
}

func TestKingOfTheHill(t *testing.T) {
	r := roadRoom(t, crown, classic, 2).race
	a, b := r.order[0], r.order[1]
	a.pos, a.y = r.looseCrown()
	a.vel = vec{4, 0}
	r.crownStep()
	r.eventHit(a, b)
	if a.Job != 1 || a.Meter != 1 {
		t.Fatal("pickup must be protected briefly")
	}
	r.tick += 75
	r.eventHit(a, b)
	if b.Job != 1 {
		t.Fatal("hard contact did not steal the crown")
	}
	a.progress = .7
	for range 180 {
		r.tick++
		r.crownStep()
	}
	if b.Meter != 0 || a.Job != 1 {
		t.Fatal("parked car kept scoring")
	}
	b.Meter = 90
	r.tick = greenTick + 90*60
	if !r.timedContest() || r.place(b) != 1 || a.finishMS <= 0 {
		t.Fatal("end by time held")
	}
}

func TestTruckConvoy(t *testing.T) {
	r := roadRoom(t, convoy, classic, 3).race
	truck, raider, guard := r.order[0], r.order[1], r.order[2]
	if truck.model().ID != "oleng" || !r.chaser(raider) || !r.chaser(guard) {
		t.Fatal("wrong truck or support roles")
	}
	truck.crash = 1
	r.eventHit(guard, truck)
	r.eventHit(truck, raider)
	r.eventHit(raider, truck)
	if r.truckRun() || raider.Meter != 78 {
		t.Fatal("escort damage or repeated impact")
	}
	truck.vel = vec{4, 0}
	r.tick = greenTick + 210
	if r.truckRun() || truck.Meter != 79 {
		t.Fatal("escort did not repair a moving convoy")
	}
	truck.finish(5000)
	if !r.truckRun() || guard.finishMS <= 0 || raider.finishMS != -1 {
		t.Fatal("delivery must win as a team")
	}
	r = roadRoom(t, convoy, classic, 2).race
	r.order[0].Meter = 0
	if !r.truckRun() || r.order[1].finishMS <= 0 || r.order[0].finishMS != -1 {
		t.Fatal("raider victory")
	}
}

func TestBountyPrivacy(t *testing.T) {
	room := roadRoom(t, bounty, pairs, 6)
	r := room.race
	hunter := r.order[0]
	target := r.cars[hunter.mission-1]
	if hunter == target || target == nil {
		t.Fatal("missing bounty")
	}
	for _, d := range r.order {
		for _, driver := range d.crew {
			in := driver.seat.owner.out
			seen := 0
			for len(in) > 0 {
				var m event
				if err := json.Unmarshal(<-in, &m); err != nil {
					t.Fatal(err)
				}
				if m.Type == "mission" {
					seen++
					if m.ID != d.mission {
						t.Fatal("received another team's private mission")
					}
				}
			}
			if seen != 1 {
				t.Fatal("missing or repeated mission")
			}
		}
	}
	r.eventHit(hunter, target)
	r.tick += 241
	target.offroad = true
	r.bountyStep()
	if hunter.Meter != 0 {
		t.Fatal("expired hit awarded a point")
	}
	target.offroad = false
	r.eventHit(hunter, target)
	target.offroad = true
	r.bountyStep()
	r.bountyStep()
	if hunter.Meter != 1 || hunter.mission == target.seat.id || hunter.mission == hunter.seat.id {
		t.Fatal("one award and a fresh assignment")
	}
}

func TestBossRace(t *testing.T) {
	q := roadRoom(t, boss, classic, 2).race
	a, b := q.order[0], q.order[1]
	q.tick = greenTick + 15*60
	q.slimeChase()
	p := a.Meter
	a.gates = 2
	q.tick++
	q.slimeChase()
	if a.Meter != p {
		t.Fatal("a checkpoint should temporarily stop the boss")
	}
	for range 6 {
		q.tick += 60 * 16
		if q.slimeChase() {
			break
		}
	}
	if a.Job != 0 || b.Job != 0 || a.finishMS != -1 || b.finishMS != -1 {
		t.Fatal("crew did not lose together")
	}
	q = roadRoom(t, boss, classic, 2).race
	q.order[0].finish(500)
	if q.slimeChase() {
		t.Fatal("one finisher ended the cooperative race")
	}
	q.order[1].finish(800)
	if !q.slimeChase() || q.order[0].finishMS != 500 {
		t.Fatal("both should escape")
	}
}

func TestImpossibleJourney(t *testing.T) {
	room := roadRoom(t, journey, pairs, 2)
	d := room.race.order[0]
	d.Wear, d.Heat, d.Temp, d.Lost, d.Flat, d.Pull = 56, 34, 31, 1, 2, .09
	room.scoreRound()
	if room.cup.condition[d.crew[1].seat.id].Wear != 56 {
		t.Fatal("teammate condition lost")
	}
	room.nextRound()
	room.race = nil
	readyAll(room)
	if code := room.start(); code != "" {
		t.Fatal(code)
	}
	next := room.race.order[0]
	if next.Job != 2 || next.Meter != 3 || next.Lost != 1 || next.Heat != 34 || next.Flat != 2 || next.Pull != .09 {
		t.Fatal("wear not carried into next stage")
	}
	room.cup.round = 3
	room.nextRound()
	if len(room.cup.condition) > 0 {
		t.Fatal("new campaign inherited damage")
	}
}
