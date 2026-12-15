package main

import (
	"testing"
	"time"
)

func setupEvent(t *testing.T, name, mode string, count int) *room {
	t.Helper()
	_, r, _ := lobbyPlayers(t, count)
	if why := r.action(r.seats[0], propose(r, mode, true)); why != "" {
		t.Fatal(why)
	}
	r.options.Event = name
	readyAll(r)
	if why := r.start(); why != "" {
		t.Fatal(why)
	}
	r.race.phase = "racing"
	r.race.tick = greenTick
	return r
}

func TestBlindPairsAndTrios(t *testing.T) {
	for _, mode := range []string{guidedPairs, guidedTrios} {
		for _, n := range []int{2, 3, 5, 9, 10} {
			r := setupEvent(t, "", mode, n)
			if !r.validCrew(roster(r)) {
				t.Fatal("invalid guided grid")
			}
			bad := roster(r)
			bad[0].Controls, bad[1].Controls = 19, 44
			if r.validCrew(bad) {
				t.Fatal("ordinary split smuggled into guided room")
			}
			d := r.race.order[0]
			driver, nav := d.crew[0], d.crew[1]
			if driver.mask != allActions || nav.mask != 0 {
				t.Fatal("driver assignment")
			}
			axis := 1.
			brake := true
			cmd := command{Type: "input", Seq: 1, Throttle: &axis, Steer: &axis, Handbrake: &brake, Tune: 53}
			r.drive(nav.seat, cmd)
			r.drive(nav.seat, command{Type: "reset"})
			r.race.step()
			if d.held != 0 || d.tune != 0 || nav.tune != 0 || d.recoveries != 0 {
				t.Fatal("navigation seat moved car")
			}
			r.drive(driver.seat, cmd)
			r.race.step()
			if d.held != gas|right|drift || d.tune != 53 {
				t.Fatalf("driver lost controls: %+v", d)
			}
			r.drive(nav.seat, command{Type: "horn"})
			if d.honks != 1 {
				t.Fatal("navigation horn unavailable")
			}
			peer := driver.seat.owner
			driver.seat.owner = nil
			d.reassign(r.race.tick)
			if nav.mask != 0 || d.held != 0 || d.tune != 0 {
				t.Fatal("navigator inherited controls")
			}
			driver.seat.owner = peer
			d.reassign(r.race.tick)
			if driver.mask != allActions || nav.mask != 0 || d.held != 0 {
				t.Fatal("stale input after reconnect")
			}
		}
	}
	l, r, p := lobbyPlayers(t, 2)
	if why := r.action(r.seats[0], propose(r, guidedPairs, true)); why != "" {
		t.Fatal(why)
	}
	readyAll(r)
	if r.start() != "" {
		t.Fatal("could not start guided game")
	}
	now := time.Now()
	l.detach(p[0], now)
	l.expire(now.Add(reconnectGrace + time.Second))
	if r.race.order[0].finishMS != -1 {
		t.Fatal("navigator left waiting for expired captain")
	}
}

func TestRelayEditedCaptain(t *testing.T) {
	_, room, _ := lobbyPlayers(t, 2)
	if code := room.action(room.seats[0], propose(room, pairs, true)); code != "" {
		t.Fatal(code)
	}
	room.seats[0].team = 2
	room.seats[1].team = 2
	room.options.Event = relay
	readyAll(room)
	if why := room.start(); why != "" {
		t.Fatal(why)
	}
	car := room.race.order[0]
	car.handoff()
	if car.Job != 2 || car.crew[0].mask != allActions || car.crew[1].mask != 0 {
		t.Fatal("captain did not start the relay")
	}
	car.gates = 3
	car.handoff()
	if car.Job != 1 || car.crew[1].mask != allActions || car.crew[0].mask != 0 {
		t.Fatal("baton stayed with captain")
	}
}

func TestEventRules(t *testing.T) {
	for _, name := range []string{wrongWay, potato, arena, cops, infection, delivery, tandem, relay, lava, seek, teams} {
		mode := classic
		if name == relay {
			mode = pairs
		}
		room := setupEvent(t, name, mode, 4)
		r := room.race
		a, b := r.order[0], r.order[1]
		if !validEvent(name) || r.event != name {
			t.Fatal(name)
		}
		for range 8 {
			r.step()
		}
		switch name {
		case wrongWay:
			if !r.track.bidirectional || !b.Opposite || a.Opposite || forward(a.yaw).dot(forward(b.yaw)) > -.96 {
				t.Fatal("wrong-way start")
			}
			r.recover(b)
			if forward(a.yaw).dot(forward(b.yaw)) > -.96 {
				t.Fatal("recovered facing the wrong way")
			}
		case potato:
			r.eventHit(a, b)
			r.eventHit(b, a)
			if b.Job != 1 || a.Job != 0 {
				t.Fatal("no potato transfer cooldown")
			}
			r.tick += 18 * 60
			r.eventStep()
			if b.finishMS != -1 || a.Until <= r.tick {
				t.Fatal("potato expiry")
			}
		case infection:
			r.eventHit(a, b)
			if b.Job != 1 || r.eventStep() {
				t.Fatal("wrong number infected")
			}
			r.tick = r.deadlineMS*60/1000 + greenTick
			if !r.eventStep() || b.finishMS != -1 || r.order[3].finishMS <= 0 {
				t.Fatal("infection timeout")
			}
		case cops:
			for i := 0; i < 4; i++ {
				r.tick += 60
				r.eventHit(a, b)
			}
			r.eventStep()
			if a.finishMS != -1 || b.finishMS != 0 {
				t.Fatal("arrest")
			}
		case arena:
			b.pos = vec{50, 0}
			r.step()
			if b.finishMS != -1 || a.finishMS != 0 {
				t.Fatal("edge collapse")
			}
		case delivery:
			r.eventHit(a, b)
			if a.Meter != 75 || b.Meter != 75 {
				t.Fatal("damaged cargo")
			}
			r.recover(b)
			r.recover(b)
			if b.Meter != 0 {
				t.Fatal("recovery cost missing")
			}
			r.tick += 91
			r.eventInputs()
			if b.Meter != 100 {
				t.Fatal("cargo not replaced")
			}
		case tandem:
			a.drifting, b.drifting = 1, 1
			r.eventStep()
			if a.Meter <= 0 || a.Meter != b.Meter {
				t.Fatal("tandem")
			}
		case relay:
			old := a.Job
			a.gates = 3
			a.handoff()
			if a.Job == old || a.crew[0].mask != 0 || a.crew[1].mask != allActions {
				t.Fatal("baton did not pass")
			}
		case lava:
			a.progress = .6
			r.tick += 60 * 18
			if !r.eventStep() || a.finishMS <= 0 || b.finishMS != -1 {
				t.Fatal("lava survival")
			}
		case seek:
			if r.mods&tinyTrouble == 0 || room.options.Mods&tinyTrouble != 0 {
				t.Fatal("tiny hull must be specific to this search")
			}
			b.pos = a.pos
			if r.eventStep() || b.finishMS != 0 {
				t.Fatal("tag during hiding phase")
			}
			r.tick += hideTicks
			if r.eventStep() || b.finishMS != -1 {
				t.Fatal("seeker missed tag")
			}
		case teams:
			if a.Job != 1 || b.Job != 2 || r.order[2].Job != 1 {
				t.Fatal("unbalanced squad ids")
			}
		}
	}
	if validEvent("fake") {
		t.Fatal("unknown event accepted")
	}
}

func TestEventRestrictions(t *testing.T) {
	_, r, _ := lobbyPlayers(t, 1)
	s := r.seats[0]
	enabled := false
	n, m, rounds := 2, 0, 1
	cmd := command{Type: "options", Event: relay, Bots: &n, Mods: &m, Rounds: &rounds, Swap: &enabled}
	if r.action(s, cmd) != "invalid_options" {
		t.Fatal("single seat relay")
	}
	cmd.Event = arena
	m = doubleBack
	if r.action(s, cmd) != "invalid_options" {
		t.Fatal("arena with no laps accepted Double Back")
	}
	m = 0
	if r.action(s, cmd) != "" {
		t.Fatal("arena")
	}
	for range 30 {
		if r.action(s, command{Type: "roll"}) != "" || r.options.Mods&blockedMods(arena) != 0 {
			t.Fatal("incompatible roll")
		}
	}
	if r.action(s, propose(r, guidedTrios, true)) != "" {
		t.Fatal("trios choice")
	}
	readyAll(r)
	if r.start() != "guide_needed" {
		t.Fatal("bots counted as navigators")
	}
}

func TestCrewTeamScoreOncePerCar(t *testing.T) {
	r := setupEvent(t, teams, trios, 6)
	r.options.Rounds = 3
	r.race.phase = "results"
	if len(r.race.order) != 2 {
		t.Fatalf("got %d cars", len(r.race.order))
	}
	for i, d := range r.race.order {
		d.finishMS = 1000 + i*100
		d.finishTick = float64(60 + i*6)
	}
	r.scoreRound()
	r.scoreRound()
	if r.cup.teamScores != [2]int{25, 18} || len(r.cup.scores) != 6 {
		t.Fatalf("incorrect totals %v %+v", r.cup.teamScores, r.cup.scores)
	}
	r.nextRound()
	if r.cup.teamScores != [2]int{25, 18} {
		t.Fatal("lost points")
	}
}

func TestEventEdgeCases(t *testing.T) {
	r := setupEvent(t, arena, classic, 2).race
	a, b := r.order[0], r.order[1]
	a.pos, b.pos = vec{1.8, 0}, vec{0, .25}
	r.tick = greenTick + 90*60
	if !r.eventStep() || a.finishMS != -1 || b.finishMS != 90000 {
		t.Fatal("arena can hang at minimum radius")
	}
	r = setupEvent(t, cops, classic, 2).race
	a, b = r.order[0], r.order[1]
	b.pos = a.pos
	for range 180 {
		r.tick++
		r.eventStep()
	}
	if a.Meter > 0 || a.finishMS != 0 {
		t.Fatal("arrested on the grid")
	}
	for _, name := range []string{potato, lava} {
		r = setupEvent(t, name, classic, 2).race
		r.win(r.order[0])
		if r.eventStep() || r.order[1].finishMS != 0 {
			t.Fatal("last rival auto-finished without actually crossing the line", name)
		}
	}
}
