package main

import (
	"fmt"
	"math"
	"slices"
	"testing"
	"time"
)

func configure(r *room, opt Options) command {
	revision := r.revision
	return command{Type: "options", Revision: &revision, Mods: &opt.Mods, Bots: &opt.Bots, Swap: &opt.Swap, Rounds: &opt.Rounds, Level: &opt.Level}
}

func drainPeers(players ...*peer) {
	for _, p := range players {
		for len(p.out) > 0 {
			<-p.out
		}
	}
}

func TestOptionWire(t *testing.T) {
	for _, raw := range []string{
		`{"v":6,"type":"options","revision":2,"mods":255,"bots":9,"level":2,"swap":true,"rounds":10}`,
		`{"v":6,"type":"vote","track":"random"}`,
		`{"v":6,"type":"join","code":"ABCD23","name":"Watcher","watch":true,"style":0}`,
		`{"v":6,"type":"call","cue":"brake"}`,
		`{"v":6,"type":"roll","revision":2}`,
		`{"v":6,"type":"restart","revision":1}`,
	} {
		if _, code := decode([]byte(raw)); code != "" {
			t.Errorf("%s returned %s", raw, code)
		}
	}
	for _, raw := range []string{
		`{"v":6,"type":"options","revision":2,"mods":255,"bots":9,"rounds":10}`,
		`{"v":6,"type":"vote","laps":2}`,
		`{"v":6,"type":"create","name":"Watcher","watch":true}`,
		`{"v":6,"type":"wave","style":1}`,
		`{"v":6,"type":"wave","cue":"go"}`,
		`{"v":6,"type":"call","cue":"message"}`,
		`{"v":6,"type":"roll","mods":1,"revision":2}`,
		`{"v":6,"type":"tally"}`,
		`{"v":6,"type":"restart","bots":5,"revision":1}`,
	} {
		if _, code := decode([]byte(raw)); code != "invalid_message" {
			t.Errorf("accepted %s", raw)
		}
	}
}

func TestRoomOptionsAndBallots(t *testing.T) {
	_, r, peers := lobbyPlayers(t, 3)
	a, b, c := r.seats[0], r.seats[1], r.seats[2]
	for _, opt := range []Options{{Bots: 10, Rounds: 1}, {Bots: -1, Rounds: 3}, {Mods: allMods + 1, Rounds: 1}, {Mods: -1, Rounds: 1}, {Rounds: 2}, {Level: 3, Rounds: 5}} {
		if reason := r.action(a, configure(r, opt)); reason != "invalid_options" {
			t.Fatalf("options %+v were accepted", opt)
		}
	}
	readyAll(r)
	setup := configure(r, Options{Bots: 9, Level: 2, Mods: allMods, Rounds: 5, Swap: true})
	if r.action(c, setup) != "host_only" || r.action(a, setup) != "" || r.action(a, setup) != "settings_changed" {
		t.Fatal("host or revision bypassed")
	}
	if a.ready || b.ready || c.ready || r.revision != 1 || len(r.botGrid()) != 7 {
		t.Fatal("rules failed to request fresh readiness or honor the ten-car cap")
	}
	if r.action(a, command{Type: "tally", Revision: &r.revision}) != "no_votes" ||
		r.action(b, command{Type: "vote", Track: "missing"}) != "invalid_track" {
		t.Fatal("invalid ballot")
	}
	readyAll(r)
	for _, s := range []*seat{a, b, c} {
		track := "caldera"
		if s == a {
			track = "aurora"
		}
		if r.action(s, command{Type: "vote", Track: track}) != "" {
			t.Fatal("vote rejected")
		}
	}
	if r.action(b, command{Type: "tally", Revision: &r.revision}) != "host_only" || !b.ready ||
		r.action(a, command{Type: "tally", Revision: &r.revision}) != "" || r.track != "caldera" ||
		c.vote != "" || b.ready || r.revision != 2 {
		t.Fatal("majority vote did not change the track")
	}
	r.cup.played = []string{"caldera"}
	if r.action(b, command{Type: "vote", Track: "random"}) != "" ||
		r.action(a, command{Type: "tally", Revision: &r.revision}) != "" || r.track == "caldera" || tracks[r.track] == nil {
		t.Fatal("random ballot did not choose an unplayed course")
	}
	if r.action(a, command{Type: "roll", Revision: &r.revision}) != "" || r.options.Mods <= 0 ||
		r.options.Mods >= allMods || r.options.Mods&blindDriver != 0 {
		t.Fatal("roll should choose a fresh set of rules")
	}
	for _, style := range []int{-1, maxStyle + 1} {
		if r.action(a, command{Type: "car", Car: "grt", Style: &style}) != "invalid_car" {
			t.Fatal("invalid cosmetic flags accepted")
		}
	}
	drainPeers(peers...)
	style := maxStyle
	r.action(a, command{Type: "car", Car: "grt", Style: &style})
	if msg := readQueued(t, peers[2]); msg.Players[0].Style != maxStyle || msg.Grid[0].ID != 21 || msg.Grid[6].ID != 27 {
		t.Fatal("lobby did not include the chosen looks or bot grid")
	}
}

func TestGrandPrixAndRandomGarage(t *testing.T) {
	_, room, peers := lobbyPlayers(t, 4)
	host := room.seats[0]
	original := host.car
	if room.action(host, propose(room, pairs, true)) != "" ||
		room.action(host, configure(room, Options{Rounds: 3, Bots: 9, Level: 1, Mods: randomGarage | reverseCircuit})) != "" {
		t.Fatal("could not configure series")
	}
	seen := []string{}
	for round := 1; round <= 3; round++ {
		if slices.Contains(seen, room.track) || room.cup.round != round {
			t.Fatal("course repeated or round skipped")
		}
		seen = append(seen, room.track)
		drainPeers(peers...)
		readyAll(room)
		if reason := room.start(); reason != "" {
			t.Fatal(reason)
		}
		r := room.race
		state, frame := readQueued(t, peers[0]), readQueued(t, peers[0])
		if len(state.Grid) != 8 || len(frame.Cars) != 10 || r.track != reverseTracks[room.track] || state.Round != round {
			t.Fatal("wrong course, round or grid size")
		}
		models := map[string]bool{}
		for i, car := range frame.Cars {
			d := r.cars[car.ID-1]
			key := d.model().ID
			if models[key] || car.Mass != cars[key].Mass || d.paint != cars[key].Paint {
				t.Fatal("bad random garage draw")
			}
			models[key] = true
			if i < 2 {
				if state.Players[car.ID-1].Car != key {
					t.Fatal("server exposed wrong model")
				}
			} else if state.Grid[i-2].Car != key || car.Seq != 0 {
				t.Fatal("bot model or ack mismatch")
			}
			d.finish(1000 + i*100)
		}
		r.cars[28-1].finish(-1)
		r.phase = "results"
		room.snapshot()
		results := readQueued(t, peers[0])
		if len(results.Standings) != 12 || !slices.Equal(results.Played, seen) ||
			results.Standings[0].ID != 1 || results.Standings[1].ID != 2 || results.Standings[2].ID != 3 ||
			results.Standings[1].Points != 25*round || results.Standings[1].Wins != round ||
			results.Standings[4].Points != 15*round || results.Standings[11].Points != 0 {
			t.Fatalf("unexpected standings %+v", results.Standings)
		}
		room.snapshot()
		if !slices.Equal(room.cup.table(), results.Standings) {
			t.Fatal("reconnect added the points twice")
		}
		if room.action(host, command{Type: "rematch"}) != "" || host.car != original || host.ready {
			t.Fatal("rematch lost the driver's original selection")
		}
	}
	if room.cup.round != 1 || room.cup.scores != nil || len(room.cup.played) != 0 {
		t.Fatal("completed series did not reset")
	}
	room.cup.round = 2
	if room.action(host, command{Type: "restart", Revision: &room.revision}) != "" || room.cup.round != 1 {
		t.Fatal("host restart failed")
	}
}

func TestReserveAndPromoteSpectator(t *testing.T) {
	l, r, peers := lobbyPlayers(t, 2)
	readyAll(r)
	if r.start() != "" {
		t.Fatal("race failed to start")
	}
	r.race.tick, r.race.phase = greenTick, "racing"
	now := time.Now()
	watch := true
	join := command{Type: "join", Code: r.code, Name: "Viewer", Watch: &watch}
	if l.handle(peers[1], command{Type: "leave"}, now) != "" {
		t.Fatal("leave")
	}
	viewer := newPeer()
	if reason := l.handle(viewer, join, now); reason != "" {
		t.Fatal(reason)
	}
	welcome, state, frame := readQueued(t, viewer), readQueued(t, viewer), readQueued(t, viewer)
	if welcome.ID != 3 || len(state.Watchers) != 1 || state.Watchers[0].Ready || len(state.Players) != 2 ||
		state.Players[1].Online || frame.Cars[1].FinishMS != -1 {
		t.Fatal("overwrote the retired driver's place")
	}
	pushInput(r, viewer.seat, 2, 1, 1, true)
	r.drive(viewer.seat, command{Type: "reset"})
	r.drive(viewer.seat, command{Type: "horn"})
	if len(viewer.out) != 0 || r.race.snapshot().Acks[2] != 0 {
		t.Fatal("spectator input entered simulation")
	}
	l.detach(viewer, now)
	back := newPeer()
	if reason := l.handle(back, command{Type: "resume", Token: welcome.Token}, now); reason != "" || !back.seat.watching() {
		t.Fatal("spectator could not resume")
	}
	l.detach(peers[0], now)
	if r.host != 3 {
		t.Fatal("spectator could not rescue abandoned room")
	}
	r.race.cars[0].finish(200)
	r.race.step()
	if r.action(back.seat, command{Type: "rematch"}) != "" || back.seat.watching() || back.seat.ready || r.occupancy() != 2 {
		t.Fatal("viewer was not promoted to a driver on rematch")
	}
}

func TestHotSwapAndPrivateCalls(t *testing.T) {
	l, room, peers := lobbyPlayers(t, 6)
	a, b, c := room.seats[0], room.seats[1], room.seats[2]
	room.action(a, propose(room, trios, true))
	room.options.Swap = true
	original := roster(room)
	readyAll(room)
	if room.start() != "" {
		t.Fatal("race failed to start")
	}
	drainPeers(peers...)
	r := room.race
	r.tick, r.phase = greenTick, "racing"
	room.drive(a, command{Type: "call", Cue: "left"})
	room.drive(a, command{Type: "call", Cue: "right"})
	for i, p := range peers {
		if i < 3 {
			msg := readQueued(t, p)
			if msg.Type != "call" || msg.ID != 1 || msg.Cue != "left" {
				t.Fatal("incorrect cue")
			}
		}
		if len(p.out) > 0 {
			t.Fatal("crew calls leaked or spam limit ineffective")
		}
	}
	d := r.cars[0]
	d.gates, d.previous = gateCount, .9999
	d.pos.z, d.vel.z = .05, -12
	r.step()
	if d.swapTick != r.tick+180 || r.snapshot().Cars[0].SwapTick != d.swapTick {
		t.Fatal("no three second warning")
	}
	r.tick = d.swapTick - 2
	pushInput(room, a, 3, 1, 0, false)
	pushInput(room, b, 1, 0, .5, false)
	r.step()
	if d.input.throttle != 1 || d.input.steer != .5 {
		t.Fatal("changed hands too early")
	}
	l.advance()
	state := readQueued(t, peers[2])
	if state.Type != "room" || state.Players[0].Controls != 12 || state.Players[1].Controls != 18 ||
		state.Players[2].Controls != 33 || d.held != 0 || d.swapTick != 0 || !slices.Equal(original, roster(room)) {
		t.Fatal("rotation leaked input or changed lobby roles")
	}
	pushInput(room, a, 4, 1, -.6, true)
	pushInput(room, b, 2, 1, .9, true)
	pushInput(room, c, 1, .4, -.3, true)
	r.step()
	if d.input != (controls{throttle: .4, steer: -.6, handbrake: true}) {
		t.Fatal("former owner retained rights")
	}
	now := time.Now()
	l.detach(peers[0], now)
	if r.drivers[1].mask != (18|4) || r.drivers[2].mask != (33|8) {
		t.Fatal("rotated mask not redistributed")
	}
	if l.handle(newPeer(), command{Type: "resume", Token: a.token}, now) != "" || d.protect != 0 {
		t.Fatal("crewed return improperly granted protection")
	}
	d.rotate(r.tick)
	if r.drivers[0].mask != 18 || r.drivers[1].mask != 33 || r.drivers[2].mask != 12 {
		t.Fatal("second rotation")
	}
	r.phase = "results"
	if room.action(b, command{Type: "rematch"}) != "" || !slices.Equal(original, roster(room)) {
		t.Fatal("hot swap persisted into rematch")
	}
}

func TestRejoinShield(t *testing.T) {
	l, r, peers := lobbyPlayers(t, 2)
	readyAll(r)
	r.start()
	r.race.tick, r.race.phase = greenTick, "racing"
	d := r.race.cars[0]
	now := time.Now()
	resume := func(previous *peer, drop bool) *peer {
		t.Helper()
		next := newPeer()
		if drop {
			l.detach(previous, now)
		}
		if got := l.handle(next, command{Type: "resume", Token: previous.seat.token}, now); got != "" {
			t.Fatal(got)
		}
		return next
	}
	p := resume(peers[0], false)
	if d.protect != 0 {
		t.Fatal("takeover should not grant a shield")
	}
	p = resume(p, true)
	if d.protect != 1.25 {
		t.Fatal("no rejoin shield")
	}
	d.protect = 0
	p = resume(p, true)
	if d.protect != 0 {
		t.Fatal("rapid reconnect refreshed shield")
	}
	r.race.tick += 15 * 60
	resume(p, true)
	if d.protect != 1.25 {
		t.Fatal("shield cooldown failed")
	}
}

func TestSuddenDeathAndAwards(t *testing.T) {
	_, room, peers := lobbyPlayers(t, 3)
	room.options.Mods = suddenDeath
	readyAll(room)
	room.start()
	drainPeers(peers...)
	r := room.race
	r.phase = "racing"
	for i, d := range r.cars[:3] {
		d.gates, d.previous = i+1, float64(i)/8
		d.pos = r.track.segments[i*(len(r.track.segments)/8)].start
		d.y = r.track.nearest(d.pos).height
	}
	winner := r.cars[2]
	room.drive(winner.seat, command{Type: "horn"})
	drainPeers(peers...)
	if r.snapshot().Cars[2].AwardStats != nil {
		t.Fatal("sent result counters in every frame")
	}
	r.tick = greenTick + 1800 - 1
	r.step()
	if r.cars[0].finishMS != -1 || r.phase != "racing" {
		t.Fatal("first elimination did not retire trailer")
	}
	r.tick += 1799
	r.step()
	room.snapshot()
	readQueued(t, peers[1])
	msg := readQueued(t, peers[1])
	if msg.Phase != "results" || msg.Cars[0].Place != 3 || msg.Cars[1].Place != 2 || msg.Cars[2].Place != 1 ||
		msg.Cars[2].FinishMS != 60000 || msg.Cars[2].Honks != 1 || msg.Cars[2].Comeback != 2 {
		t.Fatalf("wrong last survivor or cumulative stats %+v", msg.Cars)
	}
	// If someone already crossed the line, allow the rest of the pack
	// their normal 30-second window to finish.
	r.cars[1].finishMS = 0
	if r.eliminate() || r.cars[1].finishMS != 0 {
		t.Fatal("eliminated a driver after a finish")
	}
}

func TestModifierPhysics(t *testing.T) {
	for stage, want := range []int{1, 2, 3, 4, 0, 1} {
		if weather(stage*weatherTicks) != want || weather((stage+1)*weatherTicks-1) != want {
			t.Fatal("weather clock mismatch")
		}
	}
	model := cars[defaultCar]
	residual := func(mods, tick int) float64 {
		b := body{vel: vec{10, -18}, mods: mods, elapsed: tick}
		b.drive(model, controls{})
		return b.vel.x
	}
	normal := residual(0, 0)
	rain, snow := residual(unstableWeather, transitionTicks), residual(unstableWeather, weatherTicks+transitionTicks)
	if !(normal < rain && rain < snow && snow < residual(blackIce, 0)) || normal != residual(unstableWeather, 2*weatherTicks+transitionTicks) ||
		normal == residual(unstableWeather, 3*weatherTicks+transitionTicks) {
		t.Fatal("visual-only weather or ice")
	}
	if atBoundary, halfway := residual(unstableWeather, weatherTicks), residual(unstableWeather, weatherTicks+transitionTicks/2); atBoundary != rain || halfway <= rain || halfway >= snow {
		t.Fatal("weather changed abruptly instead of fading between fronts")
	}
	b := body{mods: lowGravity, air: dt, y: 20, vy: 3}
	tr := tracks[defaultTrack]
	b.surface(tr, tr.nearest(b.pos))
	if math.Abs(b.vy-(3-11*dt)) > .00001 {
		t.Fatal("low gravity missing")
	}
	hit := func(z float64, mods int) (body, body) {
		a := body{mods: mods, mass: 1, pos: vec{0, z}, vel: vec{0, -15}}
		b := body{mods: mods, mass: 1, vel: vec{0, -7}}
		collide(&a, &b)
		return a, b
	}
	_, standard := hit(4, 0)
	_, boosted := hit(4, bumperCars)
	if math.Abs((boosted.vel.z+7)-3*(standard.vel.z+7)) > 1e-5 {
		t.Fatal("bumper impulse was not tripled")
	}
	if a, _ := hit(4, tinyTrouble); a.hits != 0 {
		t.Fatal("tiny collision used full-sized hull")
	}
	a, tiny := hit(2.5, tinyTrouble)
	if a.contacts != 1 || tiny.contacts != 1 || tiny.victims != 0 {
		t.Fatal("bad impact counters")
	}
	tiny.beginFall(1)
	if tiny.victims != 1 {
		t.Fatal("missed a shove off the road")
	}
	r := race{track: tr}
	d := racer{body: tiny}
	r.recover(&d)
	d.beginFall(1)
	if d.victims != 1 || d.contacts != 1 {
		t.Fatal("recovery lost awards or double-counted a fall")
	}
}

func TestOnlineBotGrids(t *testing.T) {
	for level := 0; level <= 2; level++ {
		t.Run(fmt.Sprint(level), func(t *testing.T) {
			_, room, _ := lobbyPlayers(t, 1)
			room.options = Options{Rounds: 1, Bots: 9, Level: level}
			room.laps = 1
			readyAll(room)
			if reason := room.start(); reason != "" {
				t.Fatal(reason)
			}
			r := room.race
			r.tick, r.phase = greenTick, "racing"
			for r.phase == "racing" && r.tick < greenTick+21600 {
				r.step()
			}
			winners := 0
			for _, d := range r.cars[maxPlayers:] {
				if d == nil || d.bot == nil || d.bot.level != level || d.gates < 6 {
					t.Fatal("a rival failed to navigate the circuit")
				}
				if d.finishMS > 0 {
					winners++
				}
			}
			if winners < 7 || r.cars[0].finishMS != -1 || r.phase != "results" {
				t.Fatalf("bot grid didn't finish a race against an idle host (%d)", winners)
			}
		})
	}
}
