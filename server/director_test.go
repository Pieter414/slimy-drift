package main

import (
	"math"
	"testing"
)

func TestDirectorCoolDownAndScope(t *testing.T) {
	for _, h := range disasters {
		state := newDirector()
		state.Points = 100
		tick := state.Ready
		if state.call(tick-1, h.name) || !state.call(tick, h.name) || state.Points != 100-h.cost || state.call(tick, h.name) ||
			state.active(tick+warningTicks-1) != "" || state.active(tick+warningTicks) != h.name ||
			state.effects(state.End-1, 0) != h.flags || state.effects(state.End, 0) != 0 || state.call(state.End, h.name) {
			t.Fatal(h.name)
		}
	}
	if newDirector().call(2000, "unknown") || newDirector().call(2000, "quake") {
		t.Fatal("invalid or too costly")
	}
	state := newDirector()
	calls := map[string]bool{}
	for tick := greenTick; tick < greenTick+60*60*15; tick++ {
		state.advance(tick)
		if tick == state.Start {
			calls[state.Hazard] = true
		}
		if state.Points < 0 || state.Points > 100 {
			t.Fatal("point bounds")
		}
	}
	if len(calls) != len(disasters) {
		t.Fatalf("automated rotation missed a disaster: %v", calls)
	}
}

func TestCrossingsAndRescue(t *testing.T) {
	for _, group := range []map[string]*circuit{tracks, reverseTracks} {
		for id, c := range group {
			n := 0
			for i, h := range c.incidentSpans {
				if h.zone == 0 || h.index != i {
					continue
				}
				n++
				seg := c.segments[i]
				b := body{mods: bridgeForce, pos: seg.start}
				near := projection{segment: i}
				if !b.crossingContact(c, near) || b.fall <= 0 {
					t.Fatal("not falling", id, i)
				}
				near.offset = c.HalfWidth + 1
				b = body{mods: bridgeForce, pos: seg.start}
				if b.crossingContact(c, near) {
					t.Fatal("shoulder", id, i)
				}
				for _, flags := range []int{fridgeForce, herdForce, trafficForce} {
					b = body{mods: flags, elapsed: 90 + 360 - h.zone*37, pos: seg.start}
					if flags == fridgeForce {
						side := 1.
						if h.zone%2 == 0 {
							side = -1
						}
						b.pos = seg.start.add(seg.tangent.right().mul(1.8 * side))
					}
					if flags == herdForce {
						b.elapsed += 14
					}
					b.crossingContact(c, projection{segment: i})
					if b.crash == 0 || b.stun == 0 {
						t.Fatal("missing hazard", id, i, flags)
					}
				}
			}
			if n == 0 {
				t.Error("no crossings", id)
			}
		}
	}
	r := race{track: tracks[defaultTrack], mods: towAssist, phase: "racing"}
	a := r.addCar(&seat{id: 1, car: cars[defaultCar], owner: newPeer()}, 1)
	b := r.addCar(&seat{id: 2, car: cars[defaultCar], owner: newPeer()}, 2)
	a.pos, b.pos = vec{0, 0}, vec{8, 0}
	a.y, b.y = 0, 0
	a.protect, b.protect = 0, 0
	if !r.attachTow(a) || b.Tow != 1 || b.Towing != 240 {
		t.Fatal("no line")
	}
	r.tow(b)
	if b.vel.x >= 0 {
		t.Fatal("no pull")
	}
	if !r.attachTow(b) || b.Tow != 0 || b.Towing != 0 {
		t.Fatal("release")
	}
	b.y = 12
	if r.attachTow(a) {
		t.Fatal("tow through decks")
	}
}

func TestFuelStopsBlowoutsAndGusts(t *testing.T) {
	c := tracks[defaultTrack]
	car := cars[defaultCar]
	b := body{mods: fuelStops | fastBlowouts}
	b.Fuel, b.Burst = 50, 119
	b.vel = vec{7, -car.Speed}
	b.drive(car, controls{throttle: 1, handbrake: true})
	if b.Flat == 0 || b.Burst != 120 || math.Abs(b.Fuel-49.984) > .0001 {
		t.Fatal(b.VehicleState)
	}
	s := c.segments[0]
	b.pos, b.vel = s.start.add(s.tangent.right().mul(c.HalfWidth+1)), vec{}
	for range pitTicks {
		b.repair(c, c.nearest(b.pos))
	}
	if b.Fuel != 100 || b.Burst != 0 || b.Flat != 0 {
		t.Fatal("cosmetic damage prevented service")
	}
	b.drive(car, controls{})
	if b.Fuel != 100 {
		t.Fatal("coasting consumed fuel")
	}
	gust := func(mass float64) float64 {
		model := *car
		model.Mass = mass
		b := body{mods: crosswinds, elapsed: 450, vel: vec{0, -15}}
		b.drive(&model, controls{})
		return math.Abs(b.vel.x)
	}
	if gust(.8) <= gust(1.8) || gust(1.8) == 0 {
		t.Fatal("wind mass response")
	}
}

func TestPredictionSettlesOnce(t *testing.T) {
	r := &race{phase: "racing", track: tracks[defaultTrack], tick: greenTick + 1200, director: newDirector()}
	room := &room{race: r}
	a := r.addCar(&seat{id: 1, car: cars[defaultCar]}, 1)
	b := r.addCar(&seat{id: 2, car: cars[defaultCar]}, 2)
	s := seat{room: room, id: 3, points: 100, owner: newPeer()}
	r.director.ID = 3
	s.predict(1, 50)
	if s.pick != nil {
		t.Fatal("director predicted")
	}
	r.director.ID = 0
	s.predict(1, 25)
	s.predict(2, 50)
	if s.points != 75 || s.pick.Car != 1 {
		t.Fatal("pick lock")
	}
	a.finish(20000)
	b.finish(21000)
	r.phase = "results"
	s.predictionUpdate()
	s.predictionUpdate()
	if s.points != 125 || !s.pick.Settled {
		t.Fatal("score not idempotent")
	}
}
