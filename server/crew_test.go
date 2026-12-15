package main

import (
	"encoding/json"
	"slices"
	"testing"
	"time"
)

func lobbyPlayers(t *testing.T, count int) (*lobby, *room, []*peer) {
	t.Helper()
	l := newLobby(1, maxPlayers)
	players := make([]*peer, count)
	cmd := command{Type: "create", Name: "Player"}
	for i := range players {
		players[i] = newPeer()
		if reason := l.handle(players[i], cmd, time.Now()); reason != "" {
			t.Fatal(reason)
		}
		cmd.Type, cmd.Code = "join", players[0].seat.room.code
	}
	return l, players[0].seat.room, players
}

func propose(r *room, mode string, adaptive bool) command {
	revision := r.revision
	return command{Type: "rules", Mode: mode, Adaptive: &adaptive, Revision: &revision}
}

func roster(r *room) []assignment {
	var roles []assignment
	for _, s := range r.seats {
		if s != nil {
			roles = append(roles, assignment{s.id, s.team, s.controls})
		}
	}
	return roles
}

func readyAll(r *room) {
	for _, s := range r.seats {
		if s != nil {
			s.ready = true
		}
	}
}

func TestCrewLayouts(t *testing.T) {
	layouts := map[string][]string{
		classic: {"1", "11", "111", "1111", "11111", "111111", "1111111", "11111111", "111111111", "1111111111"},
		pairs: {"1", "2", "3", "22", "23", "222", "223", "2222", "2223", "22222",
			"22223", "222222", "222223", "2222222", "2222223", "22222222", "22222223", "222222222", "222222223", "2222222222"},
		trios: {"1", "2", "3", "22", "23", "33", "223", "233", "333", "2233",
			"2333", "3333", "22333", "23333", "33333", "223333", "233333", "333333", "2233333", "2333333"},
	}
	masks := map[rune][]int{'1': {63}, '2': {19, 44}, '3': {33, 12, 18}}
	for mode, cases := range layouts {
		for i, groups := range cases {
			l, r, _ := lobbyPlayers(t, 1)
			if r.mode != classic || r.revision != 0 || !r.adaptive {
				t.Fatal("wrong defaults")
			}
			if reason := r.action(r.seats[0], propose(r, mode, true)); reason != "" {
				t.Fatal(reason)
			}
			for range i {
				if reason := l.handle(newPeer(), command{Type: "join", Name: "Player", Code: r.code}, time.Now()); reason != "" {
					t.Fatal(reason)
				}
			}
			var want []assignment
			for _, size := range groups {
				captain := len(want) + 1
				for _, mask := range masks[size] {
					want = append(want, assignment{len(want) + 1, captain, mask})
				}
			}
			got := roster(r)
			if !slices.Equal(got, want) || !r.validCrew(got) {
				t.Fatalf("%s %d players, got %v, expected %v", mode, i+1, got, want)
			}
			readyAll(r)
			reason := r.start()
			if i == 0 && reason == "players_needed" {
				continue
			}
			if reason != "" || len(r.race.snapshot().Cars) != len(groups) || !r.race.adaptive {
				t.Fatalf("incorrect grid for %s, %d participants, %q", mode, i+1, reason)
			}
		}
	}
}

func TestCrewValidation(t *testing.T) {
	_, r, _ := lobbyPlayers(t, 6)
	host, guest := r.seats[0], r.seats[1]
	rules := propose(r, pairs, true)
	if r.action(guest, rules) != "host_only" || r.action(host, propose(r, "unknown", false)) != "invalid_crew" {
		t.Fatal("invalid rules accepted")
	}
	if r.action(host, rules) != "" || r.action(host, rules) != "settings_changed" {
		t.Fatal("stale rules accepted")
	}
	before := roster(r)
	readyAll(r)
	rev := r.revision
	cmd := command{Type: "crew", Revision: &rev, Assignments: before}
	if r.action(guest, cmd) != "host_only" || r.action(host, cmd) != "" || r.revision != rev || !host.ready {
		t.Fatal("unauthorized or redundant edit changed lobby")
	}
	bad := [][]assignment{
		nil, before[1:], append(slices.Clone(before), before[0]),
		{{1, 1, 33}, {2, 1, 12}, {3, 1, 18}, {4, 4, 33}, {5, 4, 12}, {6, 4, 18}},
		{{1, 3, 19}, {2, 3, 44}, {3, 1, 19}, {4, 1, 44}, {5, 5, 19}, {6, 5, 44}},
		{{1, 1, 1}, {2, 1, 62}, {3, 3, 19}, {4, 3, 44}, {5, 5, 19}, {6, 5, 44}},
	}
	for _, a := range []assignment{{0, 1, 19}, {7, 1, 19}, {9, 1, 19}, {2, 1, 19}, {1, 0, 19}, {1, 7, 19},
		{1, 9, 19}, {1, 1, 0}, {1, 1, -1}, {1, 1, 83}, {1, 1, 44}, {1, 1, 3}} {
		bad = append(bad, append([]assignment{a}, before[1:]...))
	}
	for _, roles := range bad {
		cmd.Assignments = roles
		if r.action(host, cmd) != "invalid_crew" || !slices.Equal(roster(r), before) || !host.ready || r.revision != rev {
			t.Fatalf("invalid crew accepted or partially applied %v", roles)
		}
	}
}

func TestSharedReadinessAndRematch(t *testing.T) {
	l, r, players := lobbyPlayers(t, 4)
	host := r.seats[0]
	r.action(host, propose(r, pairs, true))
	readyAll(r)
	rev := r.revision
	manual := []assignment{{4, 4, 7}, {2, 2, 21}, {1, 4, 56}, {3, 2, 42}}
	crew := command{Type: "crew", Revision: &rev, Assignments: manual}
	if r.action(host, crew) != "" || r.action(host, crew) != "settings_changed" || host.ready || r.revision != rev+1 {
		t.Fatal("crew edits did not require fresh acknowledgments")
	}
	readyAll(r)
	roles := roster(r)
	r.action(host, propose(r, pairs, false))
	if r.adaptive || !slices.Equal(roster(r), roles) || host.ready || r.revision != rev+2 {
		t.Fatal("changing assistance lost custom teams or retained readiness")
	}
	ready := true
	ack := command{Type: "ready", Track: r.track, Laps: r.laps, Ready: &ready}
	if r.action(host, ack) != "settings_changed" {
		t.Fatal("accepted missing revision")
	}
	ack.Revision = &rev
	if r.action(host, ack) != "settings_changed" {
		t.Fatal("accepted stale revision")
	}
	rev = r.revision
	if r.action(host, ack) != "" || !host.ready {
		t.Fatal("current revision rejected")
	}
	readyAll(r)
	r.action(host, command{Type: "car", Car: "rocket"})
	if host.ready || !r.seats[3].ready || r.revision != rev {
		t.Fatal("passenger garage affected teammates")
	}
	readyAll(r)
	paint := 6
	r.action(r.seats[3], command{Type: "car", Car: "bison", Paint: &paint})
	if r.revision != rev+1 || host.ready || r.seats[3].ready || !r.seats[1].ready || !r.seats[2].ready {
		t.Fatal("captain selection changed the wrong ready flags")
	}
	readyAll(r)
	if r.start() != "" || r.race.adaptive || r.race.cars[0] != nil || r.race.cars[3].seat.paint != paint ||
		r.race.cars[3].mass != cars["bison"].Mass || r.action(host, propose(r, trios, true)) != "wrong_phase" {
		t.Fatal("race did not lock in the captain's car and rules")
	}
	r.race.phase = "results"
	r.action(host, command{Type: "rematch"})
	if !slices.Equal(roster(r), roles) || host.ready {
		t.Fatal("rematch lost assignments")
	}
	readyAll(r)
	rev = r.revision
	now := time.Now()
	l.detach(players[1], now)
	if r.revision != rev || !host.ready || r.seats[1].ready {
		t.Fatal("temporary disconnect regrouped players")
	}
	l.expire(now.Add(reconnectGrace))
	if r.revision != rev+1 || host.ready || !slices.Equal(roster(r), []assignment{{1, 1, 33}, {3, 1, 12}, {4, 1, 18}}) {
		t.Fatal("expiry missed sparse lobby regroup")
	}
	readyAll(r)
	l.handle(newPeer(), command{Type: "join", Code: r.code, Name: "New"}, now)
	if r.revision != rev+2 || host.ready || r.seats[1].team != 1 || r.seats[3].team != 3 {
		t.Fatal("new member inherited old assignments")
	}
}

func pushInput(r *room, s *seat, seq int, throttle, steer float64, handbrake bool) {
	r.drive(s, command{Type: "input", Seq: seq, Throttle: &throttle, Steer: &steer, Handbrake: &handbrake})
}

func TestSharedControls(t *testing.T) {
	_, r, peers := lobbyPlayers(t, 2)
	a, b := r.seats[0], r.seats[1]
	r.action(a, propose(r, pairs, false))
	rev := r.revision
	r.action(a, command{Type: "crew", Revision: &rev, Assignments: []assignment{{1, 2, 21}, {2, 2, 42}}})
	readyAll(r)
	if reason := r.start(); reason != "" {
		t.Fatal(reason)
	}
	race := r.race
	race.tick, race.phase = introTicks, "countdown"
	d := race.cars[1]
	if d == nil || len(race.snapshot().Cars) != 1 {
		t.Fatal("missing co-op time trial")
	}
	for _, p := range peers {
		for len(p.out) > 0 {
			<-p.out
		}
	}
	for _, s := range []*seat{a, b} {
		r.drive(s, command{Type: "horn"})
		r.drive(s, command{Type: "horn"})
	}
	for _, p := range peers {
		for _, id := range []int{1, 2} {
			if e := readQueued(t, p); e.Type != "horn" || e.ID != id {
				t.Fatal("wrong horn or shared cooldown")
			}
		}
		if len(p.out) != 0 {
			t.Fatal("duplicate horn")
		}
	}
	pushInput(r, a, 3, -1, 1, true)
	pushInput(r, b, 2, 1, -1, true)
	race.step()
	if d.input != (controls{handbrake: true}) || d.held != 16 {
		t.Fatal("unauthorized axis or sign applied")
	}
	pushInput(r, a, 4, .91, -.7, true)
	pushInput(r, b, 9, -.15, .2, true)
	pushInput(r, b, 8, 0, 0, false)
	race.step()
	frame := race.snapshot()
	car := frame.Cars[0]
	if frame.Acks != [maxPlayers]int{4, 9} || car.ID != 2 || car.Seq != 9 || car.Held != 31 ||
		car.Throttle != -.15 || car.Steering != 0 || !car.Handbrake || car.Assist != 0 {
		t.Fatalf("bad simultaneous inputs or acknowledgment %+v %+v", frame.Acks, car)
	}
	race.tick += 10
	pushInput(r, b, 10, -.2, .6, true)
	race.tick += inputLifetime - 10
	race.step()
	if d.input != (controls{throttle: -.2, steer: .6}) || d.held != 10 {
		t.Fatal("wrong seat expired")
	}
	race.tick, race.phase = greenTick, "racing"
	r.drive(a, command{Type: "reset"})
	if d.recoveries != 0 {
		t.Fatal("non-owner recovered the car")
	}
	r.drive(b, command{Type: "reset"})
	if d.recoveries != 1 {
		t.Fatal("recover owner could not reset the car")
	}
	race.step()
	if d.input != (controls{}) || d.held != 0 {
		t.Fatal("countdown inputs stayed active")
	}
	data := race.snapshot().encode()
	var raw struct {
		Acks []int
		Cars []map[string]any
	}
	if json.Unmarshal(data, &raw) != nil || len(raw.Acks) != maxPlayers || len(raw.Cars) != 1 {
		t.Fatal("missing wire acknowledgments or cars")
	}
	for _, name := range []string{"throttle", "steering", "handbrake", "held", "assist"} {
		if _, ok := raw.Cars[0][name]; !ok {
			t.Fatalf("missing zero-valued field %s", name)
		}
	}
}

func TestCrewReconnectAndHandoff(t *testing.T) {
	now := time.Now()
	l, r, peers := lobbyPlayers(t, 3)
	a, b, c := r.seats[0], r.seats[1], r.seats[2]
	r.action(a, propose(r, trios, true))
	readyAll(r)
	if reason := r.start(); reason != "" {
		t.Fatal(reason)
	}
	race := r.race
	race.tick, race.phase = greenTick, "racing"
	d := race.cars[0]
	checkMasks := func(want [3]int) {
		t.Helper()
		for i, mask := range want {
			got := race.drivers[i].mask
			if got != mask {
				t.Fatalf("seat %d mask %d, expected %d", i+1, got, mask)
			}
		}
		if a.controls != 33 || b.controls != 12 || c.controls != 18 {
			t.Fatal("handoff rewrote starting roles")
		}
	}
	resume := func(s *seat) *peer {
		t.Helper()
		p := newPeer()
		if reason := l.handle(p, command{Type: "resume", Token: s.token}, now); reason != "" {
			t.Fatal(reason)
		}
		return p
	}
	checkMasks([3]int{33, 12, 18})
	pushInput(r, a, 1, 1, 0, false)
	pushInput(r, b, 2, 1, -.4, true) // Only steering belongs to B.
	pushInput(r, c, 3, 0, 0, false)
	race.step()
	l.detach(peers[0], now)
	checkMasks([3]int{0, 13, 50})
	if !d.online() || d.input != (controls{steer: -.4}) || r.host != b.id {
		t.Fatal("captain disconnect kept old throttle or released teammate's steering")
	}
	r.drive(c, command{Type: "reset"})
	if d.recoveries != 1 {
		t.Fatal("recovery handoff failed")
	}
	pushInput(r, b, 4, 1, .6, false)
	race.step()
	if d.vel.length() == 0 || d.input.throttle != 1 {
		t.Fatal("teammate could not drive without captain")
	}
	peers[0] = resume(a)
	checkMasks([3]int{33, 12, 18})
	if d.input != (controls{steer: .6}) || race.snapshot().Acks != [maxPlayers]int{0, 4, 3} || r.host != b.id {
		t.Fatal("returning captain kept a borrowed input, stole host or cleared other acknowledgments")
	}
	l.detach(peers[1], now)
	checkMasks([3]int{37, 0, 26})
	l.detach(peers[2], now)
	checkMasks([3]int{63, 0, 0})
	pushInput(r, a, 7, .4, 1, true)
	race.step()
	if d.held != 25 {
		t.Fatal("last teammate did not receive every action")
	}
	peers[1] = resume(b)
	checkMasks([3]int{35, 28, 0})
	if d.input != (controls{throttle: .4}) {
		t.Fatal("stale steering or drift survived reassignment")
	}
	peers[2] = resume(c)
	old := peers[0]
	peers[0] = resume(a)
	l.detach(old, now)
	checkMasks([3]int{33, 12, 18})
	if d.held != 0 || race.snapshot().Acks != [maxPlayers]int{} || a.owner != peers[0] {
		t.Fatal("live takeover retained controls or detached the new socket")
	}
	if got := l.handle(old, command{Type: "reset"}, now); got != "session_replaced" {
		t.Fatal("replaced connection still controls the car")
	}
}

func TestCrewRetirement(t *testing.T) {
	now := time.Now()
	l, r, peers := lobbyPlayers(t, 4)
	r.action(r.seats[0], propose(r, pairs, false))
	readyAll(r)
	if reason := r.start(); reason != "" {
		t.Fatal(reason)
	}
	race := r.race
	race.tick, race.phase = greenTick, "racing"
	d := race.cars[0]
	rev := r.revision
	l.handle(peers[0], command{Type: "leave"}, now)
	if r.host != 2 || d.finishMS != 0 || !d.online() || race.drivers[1].mask != 63 {
		t.Fatal("captain leaving retired a staffed car")
	}
	for len(peers[1].out) > 0 {
		<-peers[1].out
	}
	l.detach(peers[1], now)
	d.vel = vec{0, -20}
	race.step()
	if d.online() || d.vel.length() > 19 || d.finishMS != 0 {
		t.Fatal("reserved car should coast to a stop")
	}
	back := newPeer()
	token := peers[1].seat.token
	if reason := l.handle(back, command{Type: "resume", Token: token}, now); reason != "" {
		t.Fatal(reason)
	}
	readQueued(t, back)
	state, frame := readQueued(t, back), readQueued(t, back)
	if len(state.Players) != 4 || state.Players[0].Online || state.Players[0].Team != 1 ||
		state.Players[1].Team != 1 || len(frame.Cars) != 2 || frame.Cars[0].ID != 1 {
		t.Fatal("reconnect lost a departed captain or changed car identity")
	}
	l.detach(back, now)
	l.expire(now.Add(reconnectGrace - time.Nanosecond))
	if d.finishMS != 0 {
		t.Fatal("car retired before final reservation expired")
	}
	l.expire(now.Add(reconnectGrace))
	if d.finishMS != -1 || l.sessions[token] != nil || r.host != 3 || r.revision != rev {
		t.Fatal("last departure did not retire car or changed in-race assignments")
	}
	race.cars[2].finish(5000)
	race.step()
	if r.action(r.seats[2], command{Type: "rematch"}) != "" || r.race != nil || r.revision != rev+1 ||
		!slices.Equal(roster(r), []assignment{{3, 3, 19}, {4, 3, 44}}) || r.seats[2].ready {
		t.Fatal("rematch kept departed seats or stale roles")
	}
	l.handle(peers[2], command{Type: "leave"}, now)
	l.handle(peers[3], command{Type: "leave"}, now)
	if len(l.rooms) != 0 || len(l.sessions) != 0 {
		t.Fatal("shared lobby leaked sessions")
	}
}

func TestCrewWireValidation(t *testing.T) {
	for _, invalid := range []string{
		`{"v":7,"type":"rules","mode":"pairs","adaptive":true}`,
		`{"v":7,"type":"rules","mode":"pairs","revision":0}`,
		`{"v":7,"type":"crew","revision":-1,"assignments":[]}`,
		`{"v":7,"type":"crew","revision":0,"assignments":[{"id":1,"owner":true}]}`,
		`{"v":7,"type":"ping","seq":0}`,
		`{"v":7,"type":"ping","seq":2147483648}`,
		`{"v":7,"type":"ping","seq":1,"throttle":0}`,
		`{"v":7,"type":"wave","assignments":[]}`,
		`{"v":7,"type":"wave","adaptive":false}`,
		`{"v":7,"type":"wave","revision":0}`,
	} {
		if _, code := decode([]byte(invalid)); code != "invalid_message" {
			t.Errorf("accepted %s", invalid)
		}
	}
}

func TestCrewWebSockets(t *testing.T) {
	url := testServer(t)
	a, b := dial(t, url), dial(t, url)
	a.send(`{"v":7,"type":"create","name":"Pilot"}`)
	a.receive("welcome")
	state := a.receive("room")
	if state.Mode != classic || state.Revision != 0 || !state.Adaptive || state.Players[0].Controls != 63 {
		t.Fatal("invalid lobby defaults")
	}
	b.send(`{"v":7,"type":"join","code":"` + state.Code + `","name":"Copilot"}`)
	b.receive("welcome")
	a.receive("room")
	b.receive("room")
	b.send(`{"v":7,"type":"ping","seq":2147483647}`)
	if reply := b.receive("pong"); reply.Seq != 2147483647 || reply.RoomRules != nil {
		t.Fatal("ping echo changed or exposed unrelated data")
	}
	const rules = `{"v":7,"type":"rules","mode":"pairs","adaptive":false,"revision":0}`
	b.send(rules)
	if b.receive("notice").Code != "host_only" {
		t.Fatal("non-host set rules")
	}
	a.send(rules)
	for _, p := range []client{a, b} {
		s := p.receive("room")
		if s.Mode != pairs || s.Adaptive || s.Revision != 1 || s.Players[1].Team != 1 {
			t.Fatal("bad shared rules")
		}
	}
	a.send(`{"v":7,"type":"crew","revision":1,"assignments":[{"id":2,"team":2,"controls":44},{"id":1,"team":2,"controls":19}]}`)
	for _, p := range []client{a, b} {
		if p.receive("room").Revision != 2 {
			t.Fatal("missing role revision")
		}
	}
	const ready = `{"v":7,"type":"ready","track":"tide","laps":3,"revision":2,"ready":true}`
	for _, p := range []client{a, b} {
		p.send(ready)
		a.receive("room")
		b.receive("room")
	}
	a.send(`{"v":7,"type":"start"}`)
	for _, p := range []client{a, b} {
		p.receive("room")
		frame := p.receive("race")
		if frame.Phase != "intro" || len(frame.Cars) != 1 || frame.Cars[0].ID != 2 {
			t.Fatal("expected a single shared car")
		}
	}
}
