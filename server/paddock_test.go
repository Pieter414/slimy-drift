package main

import (
	"bytes"
	"context"
	"fmt"
	"slices"
	"testing"
	"time"

	"github.com/coder/websocket"
)

func TestLoadingIsVisibleButCannotStartARace(t *testing.T) {
	l, r, peers := lobbyPlayers(t, 2)
	host, guest := peers[0], peers[1]
	service := &service{lobby: l}
	readyAll(r)
	drainPeers(peers...)
	wire := fmt.Sprintf(`{"v":8,"type":"ready","ready":false,"track":%q,"laps":%d,"revision":%d}`, r.track, r.laps, r.revision)
	begin, code := decode([]byte(wire))
	if code != "" || r.action(guest.seat, begin) != "" {
		t.Fatal("loading announcement rejected", code)
	}
	room := readQueued(t, host)
	if len(room.Players) != 2 || !room.Players[1].Loading || room.Players[1].Ready || r.start() != "not_ready" {
		t.Fatal("loading should be visible but must block Start")
	}
	if service.heartbeatTimeout(guest) != 45*time.Second || service.heartbeatTimeout(host) != 8*time.Second {
		t.Fatal("only a loading seat needs a longer pong deadline")
	}
	if r.action(guest.seat, begin) != "" || len(host.out) != 0 {
		t.Fatal("duplicate loading message rebroadcast")
	}
	stop := false
	if r.action(guest.seat, command{Type: "ready", Ready: &stop}) != "" || guest.seat.loading || guest.seat.ready || service.heartbeatTimeout(guest) != 8*time.Second {
		t.Fatal("cancel did not restore a waiting seat")
	}
	r.action(guest.seat, begin)
	r.action(host.seat, command{Type: "settings", Track: r.track, Laps: r.laps%5 + 1})
	if guest.seat.loading || r.action(guest.seat, begin) != "settings_changed" || guest.seat.loading {
		t.Fatal("host edit retained a stale load")
	}
	begin.Laps = r.laps
	r.action(guest.seat, begin)
	l.detach(guest, time.Now())
	if guest.seat.loading || service.heartbeatTimeout(guest) != 8*time.Second {
		t.Fatal("detached seat retained a loading allowance")
	}
	other := newPeer()
	if err := l.handle(other, command{Type: "resume", Token: guest.seat.token}, time.Now()); err != "" {
		t.Fatal(err)
	}
	r.action(other.seat, begin)
	if service.heartbeatTimeout(other) != 45*time.Second || service.heartbeatTimeout(guest) != 8*time.Second {
		t.Fatal("stale socket inherited loading grace")
	}
	finished := true
	begin.Ready = &finished
	if r.action(other.seat, begin) != "" || other.seat.loading || !other.seat.ready || service.heartbeatTimeout(other) != 8*time.Second {
		t.Fatal("readiness must restore the standard heartbeat")
	}
}

func TestPaddockLinksExpirePerConnection(t *testing.T) {
	l, r, peers := lobbyPlayers(t, 5)
	now := time.Now()
	peers[0].measured = now // A sub-millisecond round trip is still a valid sample.
	peers[1].measured, peers[1].latencyMS = now.Add(-5*time.Second), 22
	peers[2].measured, peers[2].latencyMS = now.Add(-4999*time.Millisecond), 10000
	peers[3].measured, peers[3].latencyMS = now, 16
	l.detach(peers[3], now)
	drainPeers(peers...)

	if err := l.handle(peers[4], command{Type: "ping", Seq: 791}, now); err != "" {
		t.Fatal(err)
	}
	reply := readQueued(t, peers[4])
	want := []linkSample{{ID: 1, MS: 0}, {ID: 3, MS: 9999}}
	if reply.Type != "pong" || reply.Seq != 791 || !slices.Equal(reply.Links, want) {
		t.Fatalf("unexpected lobby pong %+v", reply)
	}
	for _, other := range peers[:4] {
		if len(other.out) != 0 {
			t.Fatal("private pong reached another driver")
		}
	}
	if got := r.links(now.Add(time.Millisecond)); !slices.Equal(got, want[:1]) {
		t.Fatalf("stale sample still present %+v", got)
	}
	if err := l.handle(newPeer(), command{Type: "resume", Token: peers[0].seat.token}, now); err != "" {
		t.Fatal(err)
	}
	if got := r.links(now); !slices.Equal(got, want[1:]) {
		t.Fatalf("takeover inherited old socket latency %+v", got)
	}
	if err := l.handle(newPeer(), command{Type: "resume", Token: peers[3].seat.token}, now); err != "" {
		t.Fatal(err)
	}
	readyAll(r)
	if err := r.start(); err != "" || len(r.links(now)) != 0 {
		t.Fatalf("latency table should stop at the grid (%s)", err)
	}
}

func TestPaddockPracticeCapacityAndSeatIsolation(t *testing.T) {
	l, r, peers := lobbyPlayers(t, 1)
	host := peers[0].seat
	if err := r.action(host, propose(r, pairs, true)); err != "" {
		t.Fatal(err)
	}
	for len(peers) < maxPlayers {
		p := newPeer()
		if err := l.handle(p, command{Type: "join", Name: "Driver", Code: r.code}, time.Now()); err != "" {
			t.Fatal(err)
		}
		peers = append(peers, p)
	}
	setup := Options{Rounds: 3, Bots: 9, Swap: true, Mods: allMods &^ crewExtras}
	if err := r.action(host, configure(r, setup)); err != "invalid_options" {
		t.Fatal("No Brakes was accepted for split controls", err)
	}
	setup.Mods &^= noBrakes
	if err := r.action(host, configure(r, setup)); err != "" {
		t.Fatal(err)
	}
	roles := roster(r)
	readyAll(r)
	drainPeers(peers...)
	// Start with the highest seat, a co-driver, and join out of ID order.
	join := command{Type: "practice"}
	for i := maxPlayers - 1; i >= maxPlayers-maxCars; i-- {
		if err := r.action(r.seats[i], join); err != "" {
			t.Fatal(err)
		}
	}
	last := peers[maxPlayers-1]
	run := r.practice
	if run == nil || len(run.order) != maxCars || run.mods != reverseCircuit || run.track != reverseTracks[r.track] ||
		run.adaptive || run.swap || last.seat.ready || !slices.Equal(roles, roster(r)) {
		t.Fatal("free drive changed the crew or copied competitive rules")
	}
	ready := true
	if r.action(last.seat, join) != "" || r.action(host, join) != "practice_full" || !host.ready ||
		r.action(last.seat, command{Type: "car", Car: "sprint"}) != "wrong_phase" ||
		r.action(last.seat, command{Type: "ready", Ready: &ready}) != "wrong_phase" || r.start() != "not_ready" {
		t.Fatal("practice admission, readiness or garage guard failed")
	}
	drainPeers(peers...)
	throttle, steer, brake := 1.0, -0.5, true
	input := command{Type: "input", Seq: 12, Throttle: &throttle, Steer: &steer, Handbrake: &brake}
	for _, p := range []*peer{last, peers[0]} {
		if err := l.handle(p, input, time.Now()); err != "" {
			t.Fatal(err)
		}
	}
	for range 3 {
		l.advance()
	}
	frame := readQueued(t, last)
	if frame.Type != "practice" || frame.Phase != "racing" || len(frame.Cars) != maxCars ||
		frame.Acks[0] != 0 || frame.Acks[maxPlayers-1] != input.Seq || len(peers[0].out) != 0 {
		t.Fatal("practice frame or input escaped its seats")
	}
	if car := frame.Cars[maxCars-1]; car.ID != maxPlayers || car.Held != gas|left|drift || car.Protect <= 0 {
		t.Fatalf("co-driver lacked full independent control %+v", car)
	}
	middle := run.order[maxCars/2].seat
	if err := r.action(middle, command{Type: "pit"}); err != "" || r.action(host, join) != "" {
		t.Fatal("pit did not release a practice slot")
	}
	for i, d := range run.order {
		if d.slot != i || run.cars[d.seat.id-1] != d {
			t.Fatal("practice slot mismatch after replacing a middle driver")
		}
	}
	// Lap count can change without interrupting practice. Flipping the
	// course direction must return everyone to the lobby.
	if r.action(host, command{Type: "settings", Track: r.track, Laps: 1}) != "" || r.practice != run {
		t.Fatal("lap change discarded the practice session")
	}
	next := r.options
	next.Mods &^= reverseCircuit
	if r.action(host, configure(r, next)) != "" || r.practice != nil {
		t.Fatal("cars kept driving on the old route")
	}
	readyAll(r)
	if err := r.start(); err != "" || r.race.snapshot().Acks != [maxPlayers]int{} ||
		r.race.cars[maxPlayers-1] != nil || !slices.Equal(roles, roster(r)) {
		t.Fatal("practice state leaked into the shared starting grid")
	}
}

func TestPaddockWorkshopPracticeLapChange(t *testing.T) {
	_, r, _ := lobbyPlayers(t, 2)
	host, guest := r.seats[0], r.seats[1]
	settings := func(track string, laps int) {
		t.Helper()
		// Every settings packet decodes a fresh pair of Workshop circuits.
		raw := fmt.Appendf(nil, `{"v":%d,"type":"settings","track":"%s","laps":%d}`, version, track, laps)
		cmd, code := decode(raw)
		if code != "" {
			t.Fatal(code)
		}
		if code := r.action(host, cmd); code != "" {
			t.Fatal(code)
		}
	}
	settings(demoWorkshop, 1)
	if code := r.action(guest, command{Type: "practice"}); code != "" {
		t.Fatal(code)
	}
	host.ready = true
	run := r.practice
	run.step()
	settings(demoWorkshop, 2)
	if r.laps != 2 || host.ready || r.practice != run || !guest.practicing() || run.tick != greenTick+1 {
		t.Fatal("lap-only edit must reset readiness and keep free drive running")
	}
	settings("tide", 2)
	if r.practice != nil || guest.practicing() || r.course(false) != tracks["tide"] {
		t.Fatal("a real course change must end Workshop practice")
	}
}

func TestPaddockPracticeLoopsWithoutResults(t *testing.T) {
	l, r, peers := lobbyPlayers(t, 2)
	if err := r.action(r.seats[0], command{Type: "practice"}); err != "" {
		t.Fatal(err)
	}
	drainPeers(peers...)
	run := r.practice
	// Cross the final ring at the same instant as the 30-minute clock wrap.
	run.tick = greenTick + 5*lapTimeMS*60/1000 - 1
	car := run.cars[0]
	car.gates, car.previous = 5*gateCount, .9999
	car.pos.x, car.pos.z, car.vel.z = 0, .05, -12
	l.advance()
	frame := readQueued(t, peers[0])
	if frame.Type != "practice" || frame.Phase != "racing" || frame.TimeMS != 0 || frame.RemainingMS != 5*lapTimeMS ||
		car.gates != 1 || frame.Cars[0].Lap != 1 || frame.Cars[0].FinishMS != 0 || frame.Cars[0].AwardStats != nil {
		t.Fatalf("practice ended instead of looping %+v", frame.RaceFrame)
	}
	l.detach(peers[0], time.Now())
	if r.practice != nil || len(r.cup.played) != 0 || len(r.cup.scores) != 0 {
		t.Fatal("practice persisted or awarded points after final driver disconnected")
	}
}

// Exercise the binary WebSocket path in addition to the relay unit tests.
// A private pong confirms that the listener has subscribed.
func TestPaddockVoiceSocketTakeover(t *testing.T) {
	url := testServer(t)
	a, b := dial(t, url), dial(t, url)
	a.send(`{"v":8,"type":"create","name":"Driver"}`)
	welcome := a.receive("welcome")
	room := a.receive("room")
	b.send(fmt.Sprintf(`{"v":8,"type":"join","name":"Listener","code":"%s"}`, room.Code))
	b.receive("welcome")
	clients := []client{a, b}
	sharedEvent(t, clients, "room")
	a.send(`{"v":8,"type":"practice"}`)
	sharedEvent(t, clients, "room")
	a.receive("practice")
	b.send(`{"v":8,"type":"practice"}`)
	sharedEvent(t, clients, "room")
	sharedEvent(t, clients, "practice")
	b.send(`{"v":8,"type":"voice","channel":1}`)
	b.send(`{"v":8,"type":"ping","seq":13}`)
	b.receive("pong")
	a.send(`{"v":8,"type":"voice","channel":2}`)
	ctx, cancel := context.WithTimeout(t.Context(), 3*time.Second)
	defer cancel()
	packet := bytes.Repeat([]byte{0x67}, voiceBytes)
	packet[0], packet[1] = 0, 255
	if err := a.Write(ctx, websocket.MessageBinary, packet); err != nil {
		t.Fatal(err)
	}
	kind, got, err := b.Read(ctx)
	if err != nil || kind != websocket.MessageBinary || len(got) != voiceBytes ||
		int(got[0]) != welcome.ID || !bytes.Equal(got[1:], packet[1:]) {
		t.Fatalf("voice payload or sender changed unexpectedly (%v)", err)
	}

	back := dial(t, url)
	back.send(fmt.Sprintf(`{"v":8,"type":"resume","token":"%s"}`, welcome.Token))
	back.receive("welcome")
	state := sharedEvent(t, []client{back, b}, "room")
	warm := b.receive("practice")
	if state.Players[0].Practice || !state.Players[1].Practice || len(warm.Cars) != 1 || warm.Cars[0].ID != 2 {
		t.Fatal("takeover must remove only the returning practice car")
	}
	if err := back.Write(ctx, websocket.MessageBinary, packet); err != nil {
		t.Fatal(err)
	}
	back.rejected("invalid_message")
}

func TestPaddockLicenseBoundsAndWithdrawal(t *testing.T) {
	for _, fields := range []string{
		`"title":-1`, `"title":8`, `"color":-1`, `"color":5`, `"wins":-1`, `"races":4,"wins":5`,
		`"races":-1`, `"races":10000000`, `"rams":-1`, `"rams":10000000`, `"wins":0.25`, `"name":"other"`,
	} {
		raw := `{"v":8,"type":"create","name":"Pip","card":{` + fields + `}}`
		if _, code := decode([]byte(raw)); code != "invalid_message" {
			t.Errorf("accepted invalid card %s", fields)
		}
	}
	_, r, peers := lobbyPlayers(t, 2)
	host := r.seats[0]
	if err := r.action(host, propose(r, pairs, true)); err != "" {
		t.Fatal(err)
	}
	readyAll(r)
	rev := r.revision
	drainPeers(peers...)
	cmd, code := decode([]byte(`{"v":8,"type":"car","car":"grt","card":{"title":7,"color":4,"wins":9999999,"races":9999999,"rams":9999999}}`))
	if code != "" || cmd.Card == nil || r.action(host, cmd) != "" {
		t.Fatal("valid card rejected")
	}
	if shown := readQueued(t, peers[1]).Players[0].Card; shown == nil || *shown != *cmd.Card {
		t.Fatal("shared license missing")
	}
	if r.action(host, command{Type: "car", Car: "grt"}) != "" || readQueued(t, peers[1]).Players[0].Card != nil ||
		r.revision != rev || !host.ready || !r.seats[1].ready {
		t.Fatal("card withdrawal failed or disrupted ready crew")
	}
}

func TestPaddockRepeatedSchedule(t *testing.T) {
	_, r, peers := lobbyPlayers(t, 2)
	host := r.seats[0]
	plan := []string{"grove", "grove", "tide", "mesa", "tide"}
	set := configure(r, Options{Rounds: len(plan), Level: 1})
	for _, tc := range []struct {
		courses []string
		want    string
	}{
		{plan[:3], "invalid_options"},
		{[]string{"mesa", "grove", "random", "tide", "tide"}, "invalid_track"},
		{[]string{"mesa", "grove", demoWorkshop, "tide", "tide"}, "invalid_track"},
	} {
		set.Schedule = tc.courses
		if got := r.action(host, set); got != tc.want || r.revision != 0 || r.options.Rounds != 1 {
			t.Fatalf("invalid plan changed the series, got %q", got)
		}
	}
	set.Schedule = plan
	if r.action(r.seats[1], set) != "host_only" || r.action(host, set) != "" || r.action(host, set) != "settings_changed" {
		t.Fatal("schedule changed without host authority or current revision")
	}
	toPlay := slices.Clone(plan)
	for i, id := range plan {
		if r.track != id || r.cup.round != i+1 {
			t.Fatalf("round %d got %s, expected %s", i+1, r.track, id)
		}
		switch i {
		case 1:
			// Omit the schedule on an unrelated edit, even when the next
			// planned circuit is the same as the one just completed.
			opt := r.options
			opt.Level = 2
			if r.action(host, configure(r, opt)) != "" || r.options.Level != 2 || r.cup.round != 2 {
				t.Fatal("difficulty change restarted a planned series")
			}
		case 2:
			override, why := decode([]byte(fmt.Sprintf(`{"v":8,"type":"settings","track":"%s","laps":1}`, demoWorkshop)))
			if why != "" || r.action(host, override) != "" {
				t.Fatal("host could not override one stop")
			}
			toPlay[i] = demoWorkshop
		}
		readyAll(r)
		if err := r.start(); err != "" || r.race.track.ID != toPlay[i] {
			t.Fatalf("wrong race at stop %d (%s)", i+1, err)
		}
		drainPeers(peers...)
		r.race.cars[0].finish(1400)
		r.race.cars[1].finish(-1)
		r.race.phase = "results"
		r.snapshot()
		results := readQueued(t, peers[1])
		if !slices.Equal(results.Schedule, plan) || !slices.Equal(results.Played, toPlay[:i+1]) ||
			len(results.Standings) != 2 || results.Standings[0].Points != 25*(i+1) {
			t.Fatalf("schedule, history or points lost at stop %d", i+1)
		}
		if err := r.action(host, command{Type: "rematch"}); err != "" {
			t.Fatal(err)
		}
	}
	if r.cup.round != 1 || len(r.cup.played) != 0 || len(r.cup.scores) != 0 || r.track != plan[0] || !slices.Equal(r.schedule, plan) {
		t.Fatal("final rematch failed to restart the same itinerary")
	}
	clear, why := decode([]byte(fmt.Sprintf(`{"v":8,"type":"options","revision":%d,"bots":0,"mods":0,"swap":false,"rounds":5,"schedule":[]}`, r.revision)))
	if why != "" || r.action(host, clear) != "" || len(r.schedule) != 0 || r.options.Level != 2 {
		t.Fatal("explicit empty schedule did not return to random draws")
	}
}
