package main

import (
	"encoding/json"
	"math"
	"testing"
	"time"
)

func TestRaceInputValidation(t *testing.T) {
	valid := `{"v":7,"type":"input","seq":1,"steer":-0.35,"throttle":1,"handbrake":false}`
	if _, code := decode([]byte(valid)); code != "" {
		t.Fatal(code)
	}
	for _, invalid := range []string{
		`{"v":7,"type":"input","seq":0,"steer":0,"throttle":0,"handbrake":false}`,
		`{"v":7,"type":"input","seq":1,"steer":0,"throttle":-2,"handbrake":false}`,
		`{"v":7,"type":"input","seq":1,"steer":1.1,"throttle":0,"handbrake":false}`,
		`{"v":7,"type":"input","seq":1,"steer":0,"throttle":1,"handbrake":false,"x":50}`,
		`{"v":7,"type":"input","seq":1,"steer":0,"throttle":1}`,
		`{"v":7,"type":"start","car":"grt"}`,
		`{"v":7,"type":"reset","id":2}`,
	} {
		if _, code := decode([]byte(invalid)); code != "invalid_message" {
			t.Errorf("accepted %s", invalid)
		}
	}
}

func TestOrderedGates(t *testing.T) {
	r := race{track: tracks[defaultTrack], laps: 2}
	d := racer{previous: .99, body: r.track.grid(1)}
	cross := func(raw float64) bool {
		at := raw * float64(len(r.track.segments))
		part := r.track.segments[int(at)]
		d.lastPos, d.lastY = d.pos, d.y
		d.pos = part.start.add(part.delta.mul(at - float64(int(at))))
		d.y = part.height
		return r.cross(&d, projection{progress: raw})
	}
	cross(.001)
	for range 10 {
		cross(.998)
		cross(.001)
	}
	if d.gates != 1 || d.progress > .01 {
		t.Fatal("repeated start crossing counted as lap")
	}
	cross(.2)
	cross(.251)
	if d.gates != 1 {
		t.Fatal("skipped a checkpoint")
	}
	d.previous = .001
	for step := 1; step <= 2000; step++ {
		finished := cross(float64(step%1000) / 1000)
		if finished != (step == 2000) {
			t.Fatalf("bad finish on sample %d", step)
		}
	}
	if d.progress != 2 {
		t.Fatal("incorrect final distance")
	}
}

func TestGateRecovery(t *testing.T) {
	for id, track := range tracks {
		t.Run(id, func(t *testing.T) {
			r := race{track: track, laps: 2, phase: "racing"}
			d := racer{previous: .999, body: track.grid(1)}
			r.reset(&d)
			if d.gates != 0 || math.Abs(d.pos.z-5) > 1e-9 || d.recoveries != 1 {
				t.Fatal("recovery skipped the start")
			}
			steps := len(track.segments) / gateCount
			for gate := 0; gate < gateCount; gate++ {
				target := track.segments[gate*steps]
				raw := float64(gate) / gateCount
				crossing := projection{progress: raw + .0001}
				d.previous = wrap(raw-.0001, 1)
				d.y = target.height
				d.lastY = target.height
				d.lastPos = target.start.sub(target.tangent.mul(.5))
				d.pos = target.start.add(target.tangent.mul(.5))
				r.cross(&d, crossing)
				if d.gates != gate+1 {
					t.Fatalf("did not accept gate %d", gate)
				}
				for _, mode := range []string{"wide", "above", "manual"} {
					next := track.segments[((gate+1)%gateCount)*steps]
					rawNext := float64((gate+1)%gateCount) / gateCount
					d.previous = wrap(rawNext-.0001, 1)
					d.recoveries = 0
					// A sharp bend can put the outer edge of the hoop more
					// than half a metre from the outgoing segment's normal.
					d.pos = next.start.add(next.tangent.mul(1.5))
					d.lastPos = next.start.sub(next.tangent.mul(1.5))
					d.y, d.lastY = next.height, next.height
					switch mode {
					case "wide":
						wide := next.tangent.right().mul(track.HalfWidth + 1)
						d.pos = d.pos.add(wide)
						d.lastPos = d.lastPos.add(wide)
						r.cross(&d, projection{progress: rawNext + .0001})
					case "above":
						d.y += 10
						d.lastY += 10
						r.cross(&d, projection{progress: rawNext + .0001})
					case "manual":
						r.tick += 120
						r.reset(&d)
					}
					if d.gates != gate+1 || d.pos != target.start || d.y != target.height ||
						d.vel != (vec{}) || d.progress != raw || d.protect != 1.25 || d.recoveries != 1 {
						t.Fatalf("%s recovery expected gate %d, got %+v", mode, gate, d)
					}
				}
			}
		})
	}
}

func readQueued(t *testing.T, p *peer) event {
	t.Helper()
	select {
	case raw := <-p.out:
		var msg event
		if err := json.Unmarshal(raw, &msg); err != nil {
			t.Fatal(err)
		}
		return msg
	default:
		t.Fatal("missing queued message")
		return event{}
	}
}

func TestRaceLifecycle(t *testing.T) {
	now := time.Now()
	l := newLobby(1, 4)
	a, b := newPeer(), newPeer()
	request := func(p *peer, fields string) {
		t.Helper()
		cmd, code := decode([]byte(`{"v":7,` + fields + `}`))
		if code != "" {
			t.Fatal(code)
		}
		if code = l.handle(p, cmd, now); code != "" {
			t.Fatal(code)
		}
	}
	rejected := func(p *peer, fields, reason string) {
		t.Helper()
		for len(p.out) > 0 {
			<-p.out
		}
		request(p, fields)
		if msg := readQueued(t, p); msg.Type != "notice" || msg.Code != reason {
			t.Fatalf("expected %s, received %s %s", reason, msg.Type, msg.Code)
		}
	}
	request(a, `"type":"create","name":"Host","car":"bison","paint":6`)
	r := a.seat.room
	rejected(a, `"type":"start"`, "players_needed")
	join := command{Type: "join", Name: "Rival", Code: r.code}
	if code := l.handle(b, join, now); code != "" {
		t.Fatal(code)
	}
	if r.host != 1 || a.seat.paint != 6 || a.seat.car.ID != "bison" || b.seat.car.ID != defaultCar {
		t.Fatal("invalid initial setup")
	}
	rejected(b, `"type":"settings","track":"grove","laps":1`, "host_only")
	rejected(a, `"type":"settings","track":"grove","laps":0`, "invalid_track")
	rejected(a, `"type":"settings","track":"missing","laps":1`, "invalid_track")
	rejected(b, `"type":"car","car":"sprint","paint":9`, "invalid_car")
	rejected(b, `"type":"car","car":"missing","paint":0`, "invalid_car")
	rejected(a, `"type":"start"`, "not_ready")
	const oldReady = `"type":"ready","ready":true,"track":"tide","laps":3`
	request(a, oldReady)
	request(a, `"type":"settings","track":"grove","laps":1`)
	if a.seat.ready || r.track != "grove" || r.laps != 1 {
		t.Fatal("settings must reset ready flags")
	}
	rejected(a, oldReady, "settings_changed")
	rejected(b, `"type":"ready","ready":true,"track":"grove","laps":3`, "settings_changed")
	rejected(b, `"type":"ready","ready":true,"track":"tide","laps":1`, "settings_changed")
	rejected(b, `"type":"ready","ready":true`, "settings_changed")
	if a.seat.ready || b.seat.ready {
		t.Fatal("outdated readiness applied")
	}
	const ready = `"type":"ready","ready":true,"track":"grove","laps":1`
	request(a, ready)
	request(a, `"type":"ready","ready":false`)
	if a.seat.ready {
		t.Fatal("withdrawing readiness must remain unconditional")
	}
	request(a, ready)
	request(b, ready)
	request(b, `"type":"car","car":"comet","paint":0`)
	if !a.seat.ready || b.seat.ready || b.seat.paint != 0 {
		t.Fatal("car change affected wrong seat")
	}
	request(b, ready)
	rejected(b, `"type":"start"`, "host_only")
	request(a, `"type":"start"`)
	if msg := readQueued(t, b); msg.Type != "room" || msg.Phase != "intro" {
		t.Fatal("missing flyover")
	}
	if msg := readQueued(t, b); msg.Type != "race" || msg.TimeMS != -9000 || msg.RemainingMS != 9000 || len(msg.Cars) != 2 || msg.Cars[1].Mass != .75 {
		t.Fatal("bad grid")
	}
	if got := l.handle(newPeer(), join, now); got != "race_active" {
		t.Fatal("late join admitted")
	}
	rejected(a, `"type":"rematch"`, "wrong_phase")
	rejected(b, `"type":"car","car":"grt"`, "wrong_phase")

	// The flyover cannot be skipped or used to preload inputs on the server.
	request(a, `"type":"input","seq":10,"steer":0,"throttle":1,"handbrake":false`)
	request(a, `"type":"reset"`)
	if r.race.drivers[0].seq != 0 || r.race.cars[0].recoveries != 0 {
		t.Fatal("accepted input during intro")
	}
	// Observe a full shared six-second flyover and three-second countdown.
	for tick := 1; tick <= greenTick; tick++ {
		l.advance()
		for len(a.out) > 0 {
			<-a.out
		}
		if tick == 360 {
			if msg := readQueued(t, b); msg.Type != "room" || msg.Phase != "countdown" {
				t.Fatal("countdown not announced after six seconds")
			}
		}
		if tick == 540 {
			if msg := readQueued(t, b); msg.Type != "room" || msg.Phase != "racing" {
				t.Fatal("start not announced")
			}
		}
		if tick%3 == 0 {
			msg := readQueued(t, b)
			if msg.Type != "race" || msg.Tick != tick || msg.Cars[0].Z != 5 ||
				msg.TimeMS != tick*1000/60-9000 || tick < greenTick && msg.RemainingMS != -msg.TimeMS {
				t.Fatalf("bad frame at tick %d", tick)
			}
		} else if len(b.out) > 0 {
			t.Fatal("snapshot rate exceeded 20 Hz")
		}
	}

	request(a, `"type":"input","seq":2,"steer":0,"throttle":1,"handbrake":false`)
	request(a, `"type":"input","seq":1,"steer":1,"throttle":-1,"handbrake":false`)
	for range inputLifetime + 1 {
		l.advance()
	}
	d := r.race.cars[0]
	if r.race.drivers[0].seq != 2 || d.vel.z >= 0 || d.vel.x != 0 || d.input.throttle != 0 {
		t.Fatal("stale controls applied")
	}
	request(a, `"type":"reset"`)
	request(a, `"type":"reset"`)
	if d.recoveries != 1 || d.vel.length() != 0 || d.pos.x != 0 {
		t.Fatal("incorrect recovery count or cooldown")
	}

	l.detach(a, now)
	if r.host != 2 {
		t.Fatal("host failed to migrate")
	}
	back := newPeer()
	if code := l.handle(back, command{Type: "resume", Token: a.seat.token}, now); code != "" {
		t.Fatal(code)
	}
	if r.race.drivers[0].seq != 0 || d.recoveries != 1 || r.host != 2 || r.race.cars[0] != d {
		t.Fatal("reconnection lost race state or stole host")
	}
	for _, kind := range []string{"welcome", "room", "race"} {
		if got := readQueued(t, back).Type; got != kind {
			t.Fatalf("on resume expected %s, got %s", kind, got)
		}
	}

	// The driver who recovered still wins if they arrive first.
	for i, driver := range r.race.cars[:2] {
		driver.gates, driver.previous = gateCount, .9999
		driver.pos = vec{float64(driver.seat.id*5 - 7), .05 + float64(i)*.1}
		driver.vel = vec{0, -12}
	}
	l.advance()
	results := r.race.snapshot()
	if results.Phase != "results" || results.Cars[0].Place != 1 || results.Cars[1].Place != 2 ||
		results.Cars[0].Recoveries != 1 || results.Cars[1].Recoveries != 0 ||
		results.Cars[0].FinishMS >= results.Cars[1].FinishMS || results.Cars[1].FinishMS > results.TimeMS {
		t.Fatalf("rankings must use crossing time, got %+v", results.Cars)
	}
	rejected(back, `"type":"rematch"`, "host_only")
	request(b, `"type":"rematch"`)
	if r.race != nil || back.seat.ready || b.seat.ready || r.host != 2 || r.revision != 1 {
		t.Fatal("bad rematch")
	}
	rejected(back, ready, "settings_changed")
}

func TestRaceHorns(t *testing.T) {
	now := time.Now()
	l := newLobby(2, 2)
	a, b, other := newPeer(), newPeer(), newPeer()
	send := func(p *peer, cmd command) {
		t.Helper()
		if code := l.handle(p, cmd, now); code != "" {
			t.Fatal(code)
		}
	}
	drain := func() {
		for _, p := range []*peer{a, b, other} {
			for len(p.out) > 0 {
				if readQueued(t, p).Type == "horn" {
					t.Fatal("replayed a transient horn")
				}
			}
		}
	}
	horn := func(p *peer, audible bool) {
		t.Helper()
		send(p, command{Type: "horn"})
		for _, listener := range []*peer{a, b} {
			if audible {
				msg := readQueued(t, listener)
				if msg.Type != "horn" || msg.Version != version || msg.ID != p.seat.id || msg.RaceFrame != nil {
					t.Fatalf("incorrect horn event %+v", msg)
				}
			}
			if len(listener.out) != 0 || len(other.out) != 0 {
				t.Fatal("unexpected or cross-room horn")
			}
		}
	}
	send(a, command{Type: "create", Name: "A"})
	room := a.seat.room
	send(b, command{Type: "join", Name: "B", Code: room.code})
	send(other, command{Type: "create", Name: "Other"})
	drain()
	horn(a, false)
	a.seat.ready, b.seat.ready = true, true
	send(a, command{Type: "start"})
	drain()
	r := room.race
	horn(a, false)
	r.tick = introTicks - 1
	r.step()
	horn(a, true)
	horn(a, false)
	horn(b, true)
	r.tick += 59
	horn(a, false)
	r.tick++
	horn(a, true)

	r.tick = greenTick - 1
	horn(b, true)
	r.step()
	horn(b, false)
	if r.snapshot().RemainingMS != room.laps*lapTimeMS {
		t.Fatal("unexpected deadline at green")
	}
	horn(a, true)
	send(a, command{Type: "reset"})
	horn(a, false)
	token := a.seat.token
	l.detach(a, now)
	a = newPeer()
	send(a, command{Type: "resume", Token: token})
	drain()
	r.tick += 59
	horn(a, false)
	r.tick++
	horn(a, true)
	r.tick += 60
	r.cars[0].finish(1000)
	horn(a, false)
	horn(b, true)
	r.tick += 60
	r.phase = "results"
	horn(b, false)
}

func TestRaceTimeout(t *testing.T) {
	r := race{track: tracks[defaultTrack], phase: "racing", tick: greenTick + 60*lapTimeMS/1000 - 1, deadlineMS: lapTimeMS, laps: 1}
	s := seat{id: 1, owner: newPeer(), car: cars[defaultCar]}
	r.cars[0] = &racer{body: r.track.grid(1), seat: &s, previous: .99}
	r.step()
	if r.phase != "results" || r.cars[0].finishMS != -1 || r.snapshot().RemainingMS != 0 {
		t.Fatal("race did not time out")
	}
}

func TestPhotoFinish(t *testing.T) {
	for _, tc := range []struct {
		name   string
		z      float64
		winner int
	}{
		{"lower ID first", .051, 1},
		{"higher ID first", .049, 2},
		{"exact tie", .05, 1},
	} {
		t.Run(tc.name, func(t *testing.T) {
			_, room, _ := lobbyPlayers(t, 2)
			readyAll(room)
			if reason := room.start(); reason != "" {
				t.Fatal(reason)
			}
			r := room.race
			r.tick, r.phase = greenTick+600, "racing"
			for i, z := range []float64{.05, tc.z} {
				d := r.cars[i]
				d.gates, d.previous = gateCount*r.laps, .99999
				d.pos.z, d.vel.z = z, -12
			}
			r.cars[tc.winner-1].recoveries = 10
			r.step()
			results := r.snapshot()
			if results.Phase != "results" || results.Cars[0].FinishMS != 10_004 ||
				results.Cars[1].FinishMS != 10_004 || results.Cars[tc.winner-1].Place != 1 ||
				results.Cars[2-tc.winner].Place != 2 {
				t.Fatalf("a sub-millisecond finish was ranked incorrectly: %+v", results.Cars)
			}
		})
	}
}

func TestSpectatorResultsAndNextRace(t *testing.T) {
	now := time.Now()
	l, room, players := lobbyPlayers(t, 3)
	code := room.code
	readyAll(room)
	if reason := room.start(); reason != "" {
		t.Fatal(reason)
	}
	r := room.race
	r.tick, r.phase = greenTick+600+2, "racing"
	winner := r.cars[0]
	winner.gates, winner.previous = gateCount*r.laps, .9999
	winner.pos.z, winner.vel.z = .05, -12
	winner.assist, winner.steer = -.4, .05
	for _, p := range players {
		for len(p.out) > 0 {
			<-p.out
		}
	}
	l.advance()
	won := readQueued(t, players[0])
	if won.Phase != "racing" || won.RemainingMS != 30000 || won.Cars[0].FinishMS <= 0 ||
		won.Cars[0].Place != 1 || won.Cars[0].Assist != 0 || won.Cars[0].Steer != 0 || won.Cars[1].FinishMS != 0 {
		t.Fatal("first finish did not start the 30 second spectator window")
	}
	pushInput(room, winner.seat, 1, 1, 1, true)
	room.drive(winner.seat, command{Type: "reset"})
	room.drive(winner.seat, command{Type: "horn"})
	pushInput(room, r.cars[1].seat, 1, 1, 0, false)
	for range 3 {
		l.advance()
	}
	next := readQueued(t, players[0])
	if next.Type != "race" || next.Cars[0] != won.Cars[0] || next.Cars[1].Z >= won.Cars[1].Z ||
		next.Acks[0] != 0 || next.Acks[1] != 1 {
		t.Fatal("a finished driver moved, honked or missed the remaining race")
	}
	if room.action(winner.seat, command{Type: "rematch"}) != "wrong_phase" {
		t.Fatal("winner ended the race early")
	}
	resumeWinner := func(phase string) event {
		t.Helper()
		token := players[0].seat.token
		l.detach(players[0], now)
		players[0] = newPeer()
		if reason := l.handle(players[0], command{Type: "resume", Token: token}, now); reason != "" {
			t.Fatal(reason)
		}
		welcome, state, frame := readQueued(t, players[0]), readQueued(t, players[0]), readQueued(t, players[0])
		if welcome.ID != 1 || state.Host != 2 || state.Phase != phase || frame.Phase != phase ||
			len(state.Players) != 3 || state.Code != code || frame.Cars[0].FinishMS != won.Cars[0].FinishMS {
			t.Fatal("reconnect lost the winner, host or scoreboard")
		}
		return frame
	}
	resumeWinner("racing")

	// The second finisher does not extend the grace period. The final
	// active driver becomes a DNF at the original deadline.
	r.tick += 120
	second := r.cars[1]
	second.gates, second.previous = gateCount*r.laps, .9999
	second.pos.z, second.vel.z = .08, -14
	r.step()
	if second.finishMS <= winner.finishMS || r.deadlineMS != won.TimeMS+30_000 {
		t.Fatal("second finish moved the deadline or changed winner")
	}
	r.tick = won.Tick + 30*60 - 2
	r.step()
	if r.phase != "racing" || r.cars[2].finishMS != 0 {
		t.Fatal("timed out too early")
	}
	l.advance()
	if state := readQueued(t, players[0]); state.Phase != "results" {
		t.Fatal("results transition missing")
	}
	results := readQueued(t, players[0])
	if results.RemainingMS != 0 || results.Cars[0].Place != 1 || results.Cars[1].Place != 2 ||
		results.Cars[2].Place != 3 || results.Cars[2].FinishMS != -1 {
		t.Fatalf("wrong final standings: %+v", results.Cars)
	}
	for range 600 {
		l.advance()
	}
	if len(players[0].out) != 0 || room.race != r || room.code != code || r.tick != results.Tick {
		t.Fatal("scoreboard expired or sent redundant snapshots")
	}
	if final := resumeWinner("results"); final.Tick != results.Tick || final.Cars[2].FinishMS != -1 {
		t.Fatal("returning spectator lost the final leaderboard")
	}

	host := players[1].seat
	if room.action(host, command{Type: "rematch"}) != "" || len(l.sessions) != 3 ||
		room.race != nil || room.code != code || room.occupancy() != 3 {
		t.Fatal("rematch removed seats or changed rooms")
	}
	if room.action(host, command{Type: "settings", Track: "grove", Laps: 2}) != "" ||
		room.action(winner.seat, command{Type: "car", Car: "bison"}) != "" {
		t.Fatal("could not change course and car after the race")
	}
	readyAll(room)
	if room.start() != "" || room.race.phase != "intro" || room.race.tick != 0 ||
		room.race.track.ID != "grove" || room.race.laps != 2 || room.race.cars[0].seat.car.ID != "bison" ||
		room.race.cars[0].finishMS != 0 || room.race.drivers[1].seq != 0 {
		t.Fatal("new race did not use a fresh grid with the updated selections")
	}
}

func TestRaceDeparture(t *testing.T) {
	for _, mode := range []string{"leave", "expiry"} {
		t.Run(mode, func(t *testing.T) {
			now := time.Now()
			l := newLobby(1, 2)
			host, guest := newPeer(), newPeer()
			l.handle(host, command{Type: "create", Name: "Starter", Car: "bison"}, now)
			r := host.seat.room
			l.handle(guest, command{Type: "join", Name: "Returner", Code: r.code}, now)
			host.seat.ready, guest.seat.ready = true, true
			if code := r.start(); code != "" {
				t.Fatal(code)
			}
			r.race.tick = greenTick
			r.race.phase = "racing"
			driver := r.race.cars[0]
			driver.vel = vec{1, -30}
			driver.progress = .7
			token := host.seat.token
			if mode == "expiry" {
				l.detach(host, now)
				if driver.finishMS != 0 {
					t.Fatal("retired before grace expired")
				}
				now = now.Add(reconnectGrace)
				l.expire(now)
			} else {
				l.handle(host, command{Type: "leave"}, now)
			}
			if r.host != 2 || r.seats[0] != nil || l.sessions[token] != nil || driver.vel != (vec{}) {
				t.Fatal("retirement retained a live seat or its credentials")
			}
			l.detach(guest, now)
			back := newPeer()
			if code := l.handle(back, command{Type: "resume", Token: guest.seat.token}, now); code != "" {
				t.Fatal(code)
			}
			readQueued(t, back) // private welcome
			roster := readQueued(t, back)
			if roster.Host != 2 || len(roster.Players) != 2 || roster.Players[0].Online ||
				roster.Players[0].Name != "Starter" || roster.Players[0].Car != "bison" ||
				roster.Players[0].Paint != cars["bison"].Paint {
				t.Fatal("reconnect lost the retired player's identity")
			}
			frame := readQueued(t, back)
			if len(frame.Cars) != 2 || frame.Cars[0].FinishMS != -1 || frame.Cars[0].Place != 2 || frame.Cars[1].Place != 1 {
				t.Fatal("retired entrant ranked ahead of an active driver")
			}
			if mode == "expiry" {
				r.race.cars[1].finish(9000)
				l.advance()
				l.handle(back, command{Type: "rematch"}, now)
				var last event
				for len(back.out) > 0 {
					last = readQueued(t, back)
				}
				if last.Phase != "lobby" || len(last.Players) != 1 || last.Host != 2 {
					t.Fatal("retired player returned to lobby")
				}
			}
			l.handle(back, command{Type: "leave"}, now)
			if len(l.rooms) != 0 || len(l.sessions) != 0 {
				t.Fatal("retirement prevented cleanup")
			}
		})
	}
}
