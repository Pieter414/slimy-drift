package main

import (
	"testing"
	"time"
)

func TestStandInRespectsOwnership(t *testing.T) {
	l, room, peers := lobbyPlayers(t, 2)
	readyAll(room)
	if why := room.start(); why != "" {
		t.Fatal(why)
	}
	r := room.race
	d := r.cars[0]
	r.phase, r.tick = "racing", greenTick
	now := time.Now()
	l.detach(peers[0], now)
	for range 59 {
		r.step()
	}
	if d.active() || d.standIn != nil {
		t.Fatal("started too early")
	}
	for range 95 {
		r.step()
	}
	if !d.active() || d.online() || d.standIn == nil || d.vel.length() < 1 || !r.snapshot().Cars[0].AutoDrive {
		t.Fatal("no pilot after connection loss")
	}
	if reason := l.handle(newPeer(), command{Type: "resume", Token: peers[0].seat.token}, now.Add(3*time.Second)); reason != "" {
		t.Fatal(reason)
	}
	if d.standIn != nil || !d.online() || d.input != (controls{}) || d.held != 0 || r.snapshot().Cars[0].AutoDrive {
		t.Fatal("stale controls on return")
	}
	d.seat.owner = nil
	d.missingTicks = 128
	d.guided = true
	r.updateStandIn(d)
	if d.standIn != nil {
		t.Fatal("blind car")
	}
	d.guided = false
	d.missingTicks = 128
	d.gates = r.laps * gateCount
	r.updateStandIn(d)
	if d.standIn != nil {
		t.Fatal("last sector")
	}
}

func TestPilotUsesFuelPad(t *testing.T) {
	for id, c := range allRoutes() {
		const botID = maxPlayers + 1
		mods := fuelStops
		if c.backwards {
			mods |= reverseCircuit
		}
		for lane := 1; lane <= 2; lane++ {
			r := race{
				track: c, grid: []botInfo{{ID: botID}}, laps: 2, phase: "racing",
				tick: greenTick, deadlineMS: lapTimeMS * 2, mods: mods,
			}
			d := r.addCar(&seat{id: botID, car: cars[defaultCar]}, lane)
			d.bot = newPilot(lane, 1)
			d.Fuel = 31
			for range 60 * 130 {
				r.step()
				// The client validates the held bits against the input.
				if d.input.handbrake != (d.held&drift != 0) {
					t.Fatalf("%s lane %d: inconsistent parking brake at tick %d", id, lane, r.tick)
				}
				if d.Fuel > 80 {
					break
				}
			}
			if d.Pit != pitTicks || !d.input.handbrake || d.Fuel != 100 || d.recoveries != 0 {
				t.Errorf("%s lane %d: pit %d, brake %t, fuel %.1f after %d gates and %d resets",
					id, lane, d.Pit, d.input.handbrake, d.Fuel, d.gates, d.recoveries)
			}
		}
	}
}

func TestPilotReentersFuelPadAfterRecovery(t *testing.T) {
	routes := allRoutes()
	// Empty tanks can't clear a jump. Drivers must leave the centre of
	// the ring and make a genuine service stop, even at the last gate.
	for _, tc := range []struct {
		route, model string
		lane, gates  int
	}{
		{"stomach", "bajaj", 1, 4},
		{"monaco", "cart", 1, 5},
		{"neon/reverse", "fridge", 2, 2},
		{"fuji/reverse", "tofu", 2, 8},
	} {
		const id = maxPlayers + 1
		c := routes[tc.route]
		r := race{track: c, grid: []botInfo{{ID: id}}, laps: 1, phase: "racing", tick: greenTick, deadlineMS: lapTimeMS, mods: fuelStops}
		if c.backwards {
			r.mods |= reverseCircuit
		}
		d := r.addCar(&seat{id: id, car: cars[tc.model]}, tc.lane)
		d.bot = newPilot(tc.lane, 1)
		d.gates, d.Fuel = tc.gates, 0
		r.recover(d)
		for range 60 * 22 {
			r.step()
			if d.Fuel == 100 {
				break
			}
		}
		if d.Fuel != 100 || d.Pit != pitTicks || !d.input.handbrake || d.held&drift == 0 || d.recoveries != 1 || d.gates != tc.gates {
			t.Errorf("%s %s: fuel %.1f, pit %d, recoveries %d, gates %d", tc.route, tc.model, d.Fuel, d.Pit, d.recoveries, d.gates)
		}
	}
}

func TestPilotCompletesFuelCircuits(t *testing.T) {
	routes := allRoutes()
	// Include real full-tank starts alongside low-fuel switchback probes.
	for _, tc := range []struct {
		route, model string
		lane         int
		fuel         float64
	}{
		{"mudik/reverse", "cart", 1, 100},
		{"puncak/reverse", "cart", 2, 100},
		{"wall/reverse", "tofu", 1, 100},
		{"bromo", "cart", 2, 100},
		{"neon/reverse", "fridge", 2, 31},
		{"fuji", "cart", 1, 31},
		{"bali/reverse", "tofu", 2, 31},
	} {
		const id = maxPlayers + 1
		c := routes[tc.route]
		r := race{track: c, grid: []botInfo{{ID: id}}, laps: 2, phase: "racing", tick: greenTick, deadlineMS: 2 * lapTimeMS, mods: fuelStops}
		if c.backwards {
			r.mods |= reverseCircuit
		}
		d := r.addCar(&seat{id: id, car: cars[tc.model]}, tc.lane)
		d.bot = newPilot(tc.lane, 1)
		d.Fuel = tc.fuel
		first := 0
		for r.phase == "racing" && r.tick < greenTick+2*lapTimeMS*60/1000 {
			r.step()
			if first == 0 && d.Pit == pitTicks && d.Fuel == 100 {
				first = r.tick - greenTick
			}
		}
		if d.finishMS <= 0 || first == 0 || tc.fuel == 31 && first > 130*60 {
			t.Errorf("%s %s: first service tick %d, finish %d, gates %d, fuel %.1f", tc.route, tc.model, first, d.finishMS, d.gates, d.Fuel)
		}
	}
}
