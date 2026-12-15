package main

import (
	"encoding/json"
	"fmt"
	"reflect"
	"slices"
	"testing"
	"time"
)

// Every connected participant, including spectators, gets the same roster
// and the same standings. Reading each event also detects unexpected ones.
func sharedEvent(t *testing.T, clients []client, kind string) event {
	t.Helper()
	first := clients[0].receive(kind)
	for i, c := range clients[1:] {
		if got := c.receive(kind); !reflect.DeepEqual(got, first) {
			t.Fatalf("seat %d received a different %s", i+2, kind)
		}
	}
	return first
}

func TestFullRoomOverWebSockets(t *testing.T) {
	cfg := testConfig()
	cfg.capacity = maxPlayers
	s, url := testService(t, cfg)
	host := dial(t, url)
	host.send(`{"v":7,"type":"create","name":"Host"}`)
	host.receive("welcome")
	clients := []client{host}
	state := host.receive("room")
	code := state.Code
	join := `{"v":7,"type":"join","code":"` + code + `","name":"Player","paint":8}`
	addPlayers := func(limit int) {
		t.Helper()
		if state.Capacity != limit {
			t.Fatalf("expected %d slots in %s, got %d", limit, state.Mode, state.Capacity)
		}
		for len(clients) < limit {
			c := dial(t, url)
			c.send(join)
			c.receive("welcome")
			clients = append(clients, c)
			state = sharedEvent(t, clients, "room")
			if len(state.Players) != len(clients) || state.Players[len(clients)-1].Paint != 8 {
				t.Fatal("roster or ninth paint lost during join")
			}
		}
		extra := dial(t, url)
		extra.send(join)
		extra.rejected("room_full")
	}
	addPlayers(10)
	host.send(`{"v":7,"type":"rules","mode":"pairs","adaptive":true,"revision":0}`)
	state = sharedEvent(t, clients, "room")
	addPlayers(20)
	host.send(fmt.Sprintf(`{"v":7,"type":"rules","mode":"classic","adaptive":false,"revision":%d}`, state.Revision))
	if host.receive("notice").Code != "too_many_players" {
		t.Fatal("changing modes could silently evict teammates")
	}

	// Use all seats, including seat 20 as a captain. The whole proposal
	// must still fit the server's bounded command length.
	var roles []assignment
	for i := 1; i <= len(clients); i += 2 {
		roles = append(roles, assignment{i, i + 1, 44}, assignment{i + 1, i + 1, 19})
	}
	raw, err := json.Marshal(roles)
	if err != nil {
		t.Fatal(err)
	}
	host.send(fmt.Sprintf(`{"v":7,"type":"crew","revision":%d,"assignments":%s}`, state.Revision, raw))
	state = sharedEvent(t, clients, "room")
	ready := fmt.Sprintf(`{"v":7,"type":"ready","track":"tide","laps":3,"revision":%d,"ready":true}`, state.Revision)
	for _, c := range clients {
		c.send(ready)
	}
	for range clients {
		state = sharedEvent(t, clients, "room")
	}
	for i, p := range state.Players {
		if !p.Ready || p.assignment != roles[i] {
			t.Fatalf("invalid seat or readiness at %d", p.ID)
		}
	}
	host.send(`{"v":7,"type":"start"}`)

	// The test server has no background simulation ticker. Advance it to
	// each transition explicitly so the test needs no wall-clock sleeps.
	for _, stage := range []struct {
		phase string
		tick  int
		ms    int
	}{{"intro", 0, -9000}, {"countdown", 360, -3000}, {"racing", 540, 0}} {
		if stage.tick > 0 {
			s.lobby.mu.Lock()
			s.lobby.rooms[code].race.tick = stage.tick - 1
			s.lobby.mu.Unlock()
			s.lobby.advance()
		}
		state = sharedEvent(t, clients, "room")
		frame := sharedEvent(t, clients, "race")
		if state.Phase != stage.phase || frame.Phase != stage.phase || frame.Tick != stage.tick ||
			frame.TimeMS != stage.ms || len(frame.Cars) != 10 || frame.Cars[9].ID != 20 {
			t.Fatalf("unexpected %s transition", stage.phase)
		}
	}
	for i, c := range clients {
		c.send(fmt.Sprintf(`{"v":7,"type":"input","seq":%d,"throttle":0.75,"steer":-0.5,"handbrake":true}`, i+1))
		// A private pong acknowledges all earlier commands on this socket.
		c.send(`{"v":7,"type":"ping","seq":1}`)
	}
	// Each private ping can straddle a new latency sample.
	for _, c := range clients {
		if reply := c.receive("pong"); reply.Seq != 1 || len(reply.Links) > maxPlayers {
			t.Fatal("invalid private ping response")
		}
	}
	for range 3 {
		s.lobby.advance()
	}
	frame := sharedEvent(t, clients, "race")
	for i, seq := range frame.Acks {
		if seq != i+1 {
			t.Fatalf("seat %d acknowledgment %d", i+1, seq)
		}
	}
	for i, car := range frame.Cars {
		if car.ID != (i+1)*2 || car.Seq != car.ID || car.Throttle != .75 || car.Steering != -.5 || !car.Handbrake {
			t.Fatalf("bad merged controls for car %d", car.ID)
		}
	}
	clients[19].send(`{"v":7,"type":"horn"}`)
	if got := sharedEvent(t, clients, "horn"); got.ID != 20 {
		t.Fatal("horn attributed to the wrong seat")
	}

	// A wave of disconnects cannot overflow the last peer's bounded queue.
	for _, c := range clients[1:] {
		c.CloseNow()
	}
	for range len(clients) - 1 {
		state = host.receive("room")
		frame = host.receive("race")
	}
	if len(state.Players) != 20 || !state.Players[0].Online || len(frame.Cars) != 10 ||
		frame.Cars[0].Throttle != 0 || frame.Cars[0].Steering != -.5 {
		t.Fatal("disconnect wave lost a reservation or a live input")
	}
	for _, p := range state.Players[1:] {
		if p.Online {
			t.Fatal("stale live peer after disconnect")
		}
	}
	host.send(`{"v":7,"type":"ping","seq":2}`)
	if host.receive("pong").Seq != 2 {
		t.Fatal("last player disconnected")
	}
}

func TestClassicAfterSharedRoomShrinks(t *testing.T) {
	l, r, players := lobbyPlayers(t, 1)
	if code := r.action(players[0].seat, propose(r, trios, true)); code != "" {
		t.Fatal(code)
	}
	join := command{Type: "join", Name: "Seat", Code: r.code}
	for len(players) < maxPlayers {
		p := newPeer()
		if code := l.handle(p, join, time.Now()); code != "" {
			t.Fatal(code)
		}
		players = append(players, p)
	}
	before := roster(r)
	rev := r.revision
	readyAll(r)
	// A reservation still occupies a seat while its owner reconnects.
	now := time.Now()
	for _, p := range players[:10] {
		l.detach(p, now)
	}
	host := players[10].seat
	if r.host != 11 || r.action(host, propose(r, classic, false)) != "too_many_players" ||
		r.mode != trios || r.revision != rev || !r.adaptive || !host.ready || !slices.Equal(before, roster(r)) {
		t.Fatal("mode change discarded a reservation or changed rules on rejection")
	}
	l.expire(now.Add(reconnectGrace))
	if code := r.action(host, propose(r, classic, false)); code != "" {
		t.Fatal(code)
	}
	if len(l.sessions) != 10 || r.capacity(r.mode) != 10 || r.mode != classic || r.adaptive ||
		l.handle(newPeer(), join, now) != "room_full" {
		t.Fatal("mode switch broke the Classic capacity")
	}
	for i, p := range players[10:] {
		if p.seat.id != 11+i || p.seat.team != p.seat.id || p.seat.controls != allActions || p.seat.ready {
			t.Fatalf("seat identity or controls changed at %d", i)
		}
	}
	readyAll(r)
	if r.start() != "" {
		t.Fatal("sparse Classic grid failed to start")
	}
	cars := r.race.snapshot().Cars
	if len(cars) != 10 || cars[0].ID != 11 || cars[9].ID != 20 || cars[0].Place != 1 || cars[9].Place != 10 ||
		cars[0].Z != 5 || cars[9].Z != 29 {
		t.Fatal("grid slots must use car count, not seat number")
	}
}
