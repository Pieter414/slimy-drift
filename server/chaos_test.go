package main

import (
	"math"
	"testing"
)

// Synthetic traffic isolates interactions from track geometry. Include
// sparse human IDs and a bot in the same starting order as a real grid.
func chaosTraffic(t *testing.T, mods int) (*race, *racer, *racer, *racer) {
	t.Helper()
	r := &race{track: tracks[defaultTrack], phase: "racing", tick: greenTick, deadlineMS: lapTimeMS * 3, laps: 3, mods: mods}
	add := func(id int, model string) *racer {
		s := &seat{id: id, owner: newPeer(), car: cars[model]}
		d := r.addCar(s, len(r.order)+1)
		if id > maxPlayers {
			d.bot = newPilot(len(r.order), 1)
		}
		return d
	}
	return r, add(2, "grt"), add(19, "fork"), add(29, "bison")
}

func TestWakeAndDirt(t *testing.T) {
	r, tail, lead, opposite := chaosTraffic(t, 0)
	tail.pos, lead.pos, opposite.pos = vec{0, 10}, vec{}, vec{0, -8}
	tail.vel, lead.vel, opposite.vel = vec{0, -18}, vec{0, -20}, vec{0, 20}
	for range 30 {
		r.interactions()
	}
	if tail.draft != draftTicks || lead.draft != 0 || opposite.draft != 0 {
		t.Fatal("a crossing or oncoming driver was mistaken for a slipstream")
	}
	boosted, normal := tail.body, tail.body
	normal.draft = 0
	boosted.drive(cars["grt"], controls{throttle: 1})
	normal.drive(cars["grt"], controls{throttle: 1})
	if boosted.vel.z >= normal.vel.z {
		t.Fatal("draft failed to increase thrust")
	}
	lead.pos.x = 4
	for range draftTicks {
		r.interactions()
	}
	if tail.draft != 0 {
		t.Fatal("slipstream persisted outside the leader's wake")
	}
	lead.pos.x, lead.y = 0, 30
	r.interactions()
	if tail.draft != 0 {
		t.Fatal("draft crossed an overpass")
	}
	tail.offroad = true
	tail.drive(cars["grt"], controls{})
	if tail.dirt != dirtTicks {
		t.Fatal("grass didn't dirty the tires")
	}
	tail.offroad = false
	tail.vel = vec{6, -18}
	clean := tail.body
	clean.dirt = 0
	tail.drive(cars["grt"], controls{})
	clean.drive(cars["grt"], controls{})
	if tail.vel.x <= clean.vel.x || tail.dirt != dirtTicks-1 {
		t.Fatal("mud did not reduce grip back on the road")
	}
	for range dirtTicks - 1 {
		tail.drive(cars["grt"], controls{})
	}
	if tail.dirt != 0 {
		t.Fatal("mud should wear off after 2.5s")
	}
}

func TestSwitchesAndMissingWheel(t *testing.T) {
	if allMods != (1<<42-1)&^arcadeDamage || validMods(damageMask) || !validMods(allMods) {
		t.Fatalf("invalid options mask %d", allMods)
	}
	braking := body{vel: vec{0, -19}}
	coasting, disabled := braking, braking
	coasting.mods, disabled.mods = noBrakes, noBrakes
	coasting.drive(cars["grt"], controls{})
	in := controls{throttle: -1, handbrake: true}
	disabled.drive(cars["grt"], in)
	braking.drive(cars["grt"], in)
	if disabled.braking || disabled.vel != coasting.vel || disabled.vel.z >= braking.vel.z {
		t.Fatal("no brakes did not suppress both pedals")
	}
	disabled.vel = vec{}
	disabled.drive(cars["grt"], in)
	if disabled.vel.z <= 0 {
		t.Fatal("reverse must still work from rest")
	}
	missing := body{mods: missingWheel, vel: vec{0, -18}}
	missing.drive(cars["grt"], controls{throttle: 1})
	if missing.yawRate >= 0 {
		t.Fatal("missing right rear wheel did not pull to that side")
	}
	lastStart := -1
	for block := range 10 {
		start, count := -1, 0
		for i := range flipCycle {
			elapsed := block*flipCycle + i
			if inverted(elapsed) {
				if count == 0 {
					start = i
				}
				count++
			}
		}
		if start < 8*60 || start == lastStart || count != 180 {
			t.Fatalf("invalid steering window %d: %d..%d", block, start, start+count)
		}
		lastStart = start
		a := body{mods: randomSteering, elapsed: block*flipCycle + start, vel: vec{0, -12}}
		a.drive(cars["grt"], controls{steer: 1})
		if a.steer >= 0 {
			t.Fatal("steering was not inverted")
		}
	}
}

func TestElasticLinksAndHorn(t *testing.T) {
	r, first, middle, last := chaosTraffic(t, sharedFate|explosiveHorn)
	first.pos, middle.pos, last.pos = vec{-12, 0}, vec{}, vec{18, 0}
	r.interactions()
	momentum := first.mass*first.vel.x + middle.mass*middle.vel.x + last.mass*last.vel.x
	if first.vel.x <= 0 || last.vel.x >= 0 || math.Abs(momentum) > 1e-9 {
		t.Fatal("odd last crew was stranded or rope created momentum")
	}
	first.protect = 1
	last.beginFall(0)
	v := middle.vel
	r.interactions()
	if v != middle.vel {
		t.Fatal("rope dragged a driver through a recovery")
	}
	first.protect, first.pos, first.vel = 0, vec{-6, 0}, vec{}
	last.pos, last.vel = vec{5, 0}, vec{}
	r.blast(middle)
	if first.vel.x >= 0 || first.stun <= 0 || last.vel != (vec{}) || middle.blastTick != greenTick {
		t.Fatal("shockwave didn't push a live target or pushed a falling one")
	}
	if snapshot := r.snapshot(); snapshot.Cars[1].BlastTick != greenTick {
		t.Fatal("missing explosion on the wire")
	}
	first.protect = 0
	r.tick += 60
	v = first.vel
	r.blast(middle)
	if first.vel != v {
		t.Fatal("shared cooldown bypassed")
	}
	r.recover(middle)
	middle.protect, middle.pos = 0, vec{}
	r.tick += 60
	r.blast(middle)
	if first.vel != v || middle.blastTick != greenTick {
		t.Fatal("recovery bypassed the cooldown")
	}
	r.tick = greenTick + blastCooldown
	r.blast(middle)
	if first.vel == v || middle.blastTick != r.tick {
		t.Fatal("horn failed to recharge")
	}
}

func TestMusicalCarsAndForks(t *testing.T) {
	r, a, b, c := chaosTraffic(t, musicalCars|growingCars)
	a.gates = gateCount + 1
	if r.model(a) != b.seat.car || a.model() != a.seat.car || r.model(b) != b.seat.car {
		t.Fatal("lap did not switch only the active car")
	}
	c.finish(-1)
	a.gates = gateCount*2 + 1
	if r.model(a) != c.seat.car {
		t.Fatal("a disconnect changed the grid rotation")
	}
	a.gates = gateCount + 1
	a.pos, b.pos = vec{0, 4}, vec{}
	a.vel, b.vel = vec{0, -24}, vec{0, -6}
	r.step()
	if a.hits != 1 || math.Abs(a.scale()-1.1) > 1e-9 || b.air <= 0 || b.vy <= 4 {
		t.Fatal("front impact did not grow the attacker and launch the victim")
	}
	if a.impacts[b.seat.id] != 1 || b.impacts[a.seat.id] != 1 {
		t.Fatal("no symmetric rival record")
	}
	r.step()
	if a.impacts[b.seat.id] != 1 {
		t.Fatal("a single crash counted twice")
	}
	a.hits = 999
	if a.scale() != 1.5 {
		t.Fatal("no upper bound on the collision radius")
	}
	large := body{mass: 1, hits: 5, mods: growingCars, vel: vec{0, -17}, pos: vec{0, 5}}
	small := body{mass: 1, mods: growingCars}
	collide(&large, &small)
	if small.crash == 0 {
		t.Fatal("larger collision capsule missed a normal car")
	}
}

func TestCrewHornAndRecovery(t *testing.T) {
	_, room, _ := lobbyPlayers(t, 4)
	if reason := room.action(room.seats[0], propose(room, pairs, false)); reason != "" {
		t.Fatal(reason)
	}
	room.options.Mods = sharedFate | explosiveHorn | growingCars | musicalCars
	readyAll(room)
	if reason := room.start(); reason != "" {
		t.Fatal(reason)
	}
	r := room.race
	a, b := r.order[0], r.order[1]
	r.tick, r.phase = greenTick, "racing"
	a.hits = 5
	room.drive(room.seats[1], command{Type: "horn"})
	initial := b.vel
	b.protect = 0
	room.drive(room.seats[0], command{Type: "horn"})
	if initial == (vec{}) || b.vel != initial || a.honks != 2 || a.blastTick != r.tick {
		t.Fatal("crew members must honk independently while sharing one impulse")
	}
	r.recover(a)
	r.step()
	if a.scale() != 1.5 || a.blastTick != greenTick || a.protect < 1 || a.vel != (vec{}) {
		t.Fatal("respawn reset the active model, growth or cooldown, or received a rope impulse")
	}
}

func TestTowPrecedesExplosiveHorn(t *testing.T) {
	_, room, _ := lobbyPlayers(t, 2)
	room.options.Mods = towAssist | explosiveHorn
	readyAll(room)
	if reason := room.start(); reason != "" {
		t.Fatal(reason)
	}
	r := room.race
	r.tick, r.phase = greenTick, "racing"
	a, b := r.order[0], r.order[1]
	a.pos, b.pos = vec{}, vec{8, 0}
	a.y, b.y = 0, 0
	room.drive(a.seat, command{Type: "horn"})
	if b.Tow != a.seat.id || b.Towing != 240 || b.vel != (vec{}) || a.blastTick != 0 {
		t.Fatal("the horn should attach a cable without firing or consuming a blast")
	}
	r.tow(b)
	if b.vel.x >= 0 || b.Towing != 239 {
		t.Fatal("the cable should pull the stopped car toward the rescuer")
	}
	room.drive(b.seat, command{Type: "horn"})
	if b.Tow != 0 || b.Towing != 0 || b.blastTick != 0 {
		t.Fatal("the towed car should release the cable without firing a blast")
	}
	r.tick += hornCooldown
	b.vel = vec{8, 0}
	room.drive(a.seat, command{Type: "horn"})
	if b.Tow != 0 || b.vel.x <= 8 || a.blastTick != r.tick {
		t.Fatal("a moving rival outside rescue conditions should receive the blast")
	}
}

func TestMixedCapsules(t *testing.T) {
	for _, mods := range []int{0, tinyTrouble, growingCars, tinyTrouble | growingCars} {
		factor, growth := 1., 1.
		if mods&tinyTrouble != 0 {
			factor = tinyScale
		}
		if mods&growingCars != 0 {
			growth = 1.5
		}
		// Each model contributes its own length to a bumper collision and
		// only its width in a side impact. Swap the attacker's slot too.
		for _, side := range []bool{false, true} {
			axis, limit := vec{0, 1}, (2.5+growth*1.12)*factor
			if side {
				axis, limit = vec{1, 0}, (1.05+growth*.80)*factor
			}
			for _, reversed := range []bool{false, true} {
				for _, gap := range []float64{-.01, .01} {
					small, large := body{mods: mods, hits: 5}, body{mods: mods}
					small.drive(cars["chair"], controls{})
					large.drive(cars["bus"], controls{})
					small.pos = axis.mul(limit + gap)
					small.vel = axis.mul(-12)
					if reversed {
						collide(&large, &small)
					} else {
						collide(&small, &large)
					}
					if (small.hits == 6) != (gap < 0) || large.hits != 0 {
						t.Fatalf("incorrect contact for mask %d at %.2f m, side %t reversed %t", mods, limit+gap, side, reversed)
					}
				}
			}
		}
	}
}

func TestInsuranceStats(t *testing.T) {
	r, a, b, _ := chaosTraffic(t, 0)
	a.air, a.vy, a.vel = dt, 7, vec{0, -14}
	b.pos = vec{10, 0}
	for range 92 {
		r.step()
	}
	if b.recoveries != 1 || b.longestFall < 14 || a.airDistance < 8 {
		t.Fatalf("lost airtime or fall depth after recovery: %.2fm %.2fm, %d recoveries", a.airDistance, b.longestFall, b.recoveries)
	}
	if r.snapshot().Cars[0].AwardStats != nil {
		t.Fatal("insurance counters leaked onto the 20Hz stream")
	}
	r.phase = "results"
	frame := r.snapshot()
	if frame.Cars[0].AirDistance != int(math.Round(a.airDistance)) || frame.Cars[1].LongestFall != int(math.Round(b.longestFall)) {
		t.Fatal("insurance metrics missing from results")
	}
}

func TestHazardAndBridgeTiming(t *testing.T) {
	tr := *tracks[defaultTrack]
	const i = 6
	for _, kind := range []string{"rock", "train", "traffic", "rotor"} {
		phase := 300
		if kind == "rotor" {
			phase = 150
		}
		tr.Hazards = []hazard{{Kind: kind, Index: i, Period: 600, Phase: phase}}
		tr.checkFeatures()
		car := body{pos: tr.segments[i].start, mass: 1, vel: vec{0, -16}}
		near := tr.nearest(car.pos)
		car.surface(&tr, near)
		if car.crash > 0 {
			t.Fatalf("%s changed a fixed time trial", kind)
		}
		car.hazards = true
		car.surface(&tr, near)
		if car.crash <= 0 || car.vel.x == 0 {
			t.Fatalf("%s was visual only", kind)
		}
		previous := car.vel
		car.surface(&tr, near)
		if car.vel != previous {
			t.Fatalf("%s applied a duplicate impulse", kind)
		}
	}
	for _, kind := range []string{"bridge", "crumble"} {
		tr.Hazards = []hazard{{Kind: kind, Index: i, Period: 600, Phase: 300}}
		for _, speed := range []float64{4, 18} {
			car := approach(tr.segments[i], speed)
			car.hazards = true
			for tick := range 63 {
				car.elapsed = tick
				car.drive(cars["grt"], controls{})
				car.surface(&tr, tr.nearest(car.pos))
			}
			if (speed == 4 && car.fall == 0) || (speed == 18 && (car.air > 0 || car.pos.z >= tr.segments[i+4].start.z)) {
				t.Fatalf("%s failed at %.0f m/s (fall %.2fs, air %.2fs)", kind, speed, car.fall, car.air)
			}
		}
	}
}

func TestShortcutTraversals(t *testing.T) {
	// Follow the complete chord at 15 m/s in both directions. This covers
	// the two points at which the narrow deck merges into the wider road,
	// including any change in the nearest primary-road segment on a bend.
	for _, catalog := range []map[string]*circuit{tracks, reverseTracks} {
		for _, tr := range catalog {
			n := float64(len(tr.segments))
			for _, route := range tr.Shortcuts {
				start := tr.segments[route.From]
				line := tr.segments[route.To].start.sub(start.start)
				steps := int(math.Ceil(line.length() / (15 * dt)))
				previous := float64(route.From) / n
				onChord := false
				for i := 0; i <= steps; i++ {
					pos := start.start.add(line.mul(float64(i) / float64(steps)))
					near := tr.roadProject(pos, previous)
					b := body{pos: pos, y: start.height, hazards: true}
					b.surface(tr, near)
					if b.offroad || b.fall > 0 || math.Abs(b.y-start.height) > .1 {
						t.Fatalf("%s %d→%d at %d/%d: deck disconnected (y %.2f, expected %.2f)", tr.ID, route.From, route.To, i, steps, b.y, start.height)
					}
					if near.progress < previous-1.0/n || near.progress > previous+4.0/n {
						t.Fatalf("%s %d→%d at %d/%d: progress jumped %.2f→%.2f", tr.ID, route.From, route.To, i, steps, previous*n, near.progress*n)
					}
					previous = near.progress
					onChord = onChord || near.shortcut
				}
				if !onChord || math.Abs(previous*n-float64(route.To)) > .01 {
					t.Fatalf("%s %d→%d: chord not usable", tr.ID, route.From, route.To)
				}
			}
		}
	}
}
