package main

import (
	"bytes"
	"fmt"
	"math"
	"testing"
	"time"
)

func TestStartRulesWire(t *testing.T) {
	const options = `{"v":8,"type":"options","revision":%d,"bots":1,"mods":0,"rounds":1,"swap":false`
	const preset = `{"v":8,"type":"preset","revision":%d,"bots":1,"mods":0,"rounds":1,"swap":false,"level":1,"mode":"classic","adaptive":true,"track":"port","laps":2,"schedule":[]`
	const rules = `,"start_rules":{"order":"custom","slots":"9876543210","limit":1800,"duration":30,"grace":-1,"interval":120,"countdown":5}`
	l, r, peers := lobbyPlayers(t, 1)
	r.listed = true
	drainPeers(peers...)
	r.snapshot()
	for _, data := range [][]byte{<-peers[0].out, l.directory().encode()} {
		if !bytes.Contains(data, []byte(`"start_rules":{}`)) {
			t.Fatalf("missing capability: %s", data)
		}
	}
	apply := func(raw string, want StartRules) {
		t.Helper()
		cmd, why := decode([]byte(fmt.Sprintf(raw+"}", r.revision)))
		if why != "" {
			t.Fatal(why, raw)
		}
		if why := r.action(r.seats[0], cmd); why != "" || r.options.StartRules != want {
			t.Fatalf("%s: %s %+v", raw, why, r.options.StartRules)
		}
	}
	custom := StartRules{Order: "custom", Slots: "9876543210", Limit: 1800, Duration: 30, Grace: -1, Interval: 120, Countdown: 5}
	apply(options+rules, custom)
	apply(options, custom)
	apply(options+`,"start_rules":{}`, StartRules{})
	apply(preset+rules, custom)
	apply(preset, StartRules{})
	for _, field := range []string{
		`null`, `[]`, `{"name":"x"}`, `{"ORDER":"reverse"}`, `{"grace":null}`, `{"limit":30.5}`,
		`{"order":"first"}`, `{"slots":"01"}`, `{"order":"random","slots":"01"}`, `{"order":"custom"}`,
		`{"order":"custom","slots":"0"}`, `{"order":"custom","slots":"02"}`, `{"order":"custom","slots":"11"}`,
		`{"order":"custom","slots":"0a"}`, `{"order":"custom","slots":"01234567890"}`,
		`{"limit":29}`, `{"limit":1801}`, `{"duration":-1}`, `{"duration":1801}`, `{"grace":-2}`, `{"grace":4}`,
		`{"grace":121}`, `{"interval":4}`, `{"interval":121}`, `{"countdown":2}`,
	} {
		if _, why := decode([]byte(fmt.Sprintf(options, 0) + `,"start_rules":` + field + `}`)); why == "" {
			t.Error("accepted", field)
		}
	}
	if _, why := decode([]byte(`{"v":8,"type":"start","start_rules":{}}`)); why == "" {
		t.Error("accepted start_rules on start")
	}
	cmd := configure(r, r.options)
	cmd.Start.StartRules = &StartRules{Order: "custom", Slots: "00"}
	if _, why := r.parseOptions(cmd, classic); why != "invalid_options" {
		t.Error("direct parse accepted duplicate slots")
	}
}

func startWithRules(t *testing.T, r *room, rules StartRules) *race {
	t.Helper()
	cmd := configure(r, r.options)
	cmd.Start.StartRules = &rules
	if why := r.action(r.seats[0], cmd); why != "" {
		t.Fatal(why)
	}
	readyAll(r)
	if why := r.start(); why != "" {
		t.Fatal(why)
	}
	return r.race
}

func TestStartRulesGrid(t *testing.T) {
	for _, tc := range []struct {
		rules  StartRules
		places []int
	}{
		{StartRules{}, []int{1, 2, 3, 4}},
		{StartRules{Order: "humans_last"}, []int{3, 4, 1, 2}},
		{StartRules{Order: "custom", Slots: "201"}, []int{2, 3, 1, 4}},
		{StartRules{Order: "custom", Slots: "345210"}, []int{4, 3, 2, 1}},
		{StartRules{Order: "random"}, nil},
	} {
		_, room, _ := lobbyPlayers(t, 3)
		room.seats[1] = nil
		room.options.Event, room.options.Bots = chained, 2
		r := startWithRules(t, room, tc.rules)
		frame := r.snapshot()
		used := map[int]bool{}
		for i, id := range []int{1, 3, maxPlayers + 1, maxPlayers + 2} {
			d, state := r.order[i], frame.Cars[i]
			p := state.Place
			if state.ID != id || state.Job != 1+i/2 || d.slot != i || d.seat.id != id {
				t.Fatalf("changed partners or ID: %+v", state)
			}
			if used[p] || (tc.places != nil && p != tc.places[i]) || d.worst != p || d.pos != r.track.grid(p).pos {
				t.Fatalf("%+v car %d: inconsistent start at %d", tc.rules, id, p)
			}
			used[p] = true
		}
		r.order[0].gates, r.order[1].gates = 1, 1
		if r.place(r.order[0]) != 1 {
			t.Error("grid order survived start line")
		}
	}
}

func TestStartRulesEventRoles(t *testing.T) {
	for _, event := range []string{seek, wrongWay, convoy, potato, infection} {
		_, room, _ := lobbyPlayers(t, 2)
		room.options.Event, room.options.Bots = event, 8
		r := startWithRules(t, room, StartRules{Order: "custom", Slots: "9876543210"})
		for i, d := range r.order {
			if event == wrongWay {
				if d.Opposite != (i%2 == 0) {
					t.Error("direction did not follow spawn")
				}
			} else if (d.Job == 1) != (i == 0) {
				t.Errorf("%s: changed first role", event)
			}
			if event == seek && math.Abs(d.yaw-float64(9-i)*math.Pi/5) > 1e-6 {
				t.Error("platform angle stayed with roster")
			}
			for _, other := range r.order[:i] {
				if d.pos.sub(other.pos).length() < 3 {
					t.Errorf("%s: cars %d and %d overlap", event, d.seat.id, other.seat.id)
				}
			}
		}
	}
}

func TestStartRulesReverseCup(t *testing.T) {
	l, room, peers := lobbyPlayers(t, 3)
	room.options.Bots = 1
	room.options.Rounds = 3
	rules := StartRules{Order: "reverse"}
	r := startWithRules(t, room, rules)
	for i := range r.order {
		if r.place(r.order[i]) != i+1 {
			t.Fatal("first round not in roster order")
		}
	}
	for i, ms := range []int{200, 400, 100, 300} {
		r.order[i].finish(ms)
	}
	r.phase = "results"
	if why := room.action(room.seats[0], command{Type: "rematch"}); why != "" {
		t.Fatal(why)
	}
	now := time.Now()
	l.detach(peers[1], now)
	l.expire(now.Add(reconnectGrace + time.Second))
	if why := l.handle(newPeer(), command{Type: "join", Code: room.code, Name: "Fresh"}, now.Add(reconnectGrace+time.Second)); why != "" {
		t.Fatal(why)
	}
	room.options.Bots++
	r = startWithRules(t, room, rules)
	for i, want := range []int{2, 4, 3, 1, 5} {
		if got := r.place(r.order[i]); got != want {
			t.Errorf("round two car %d: got %d want %d", i, got, want)
		}
	}
}

func TestStartRulesClocks(t *testing.T) {
	for _, event := range []string{"", arena, seek, crown, bounty, tandem, infection} {
		_, room, _ := lobbyPlayers(t, 2)
		room.options.Event, room.laps = event, 5
		r := startWithRules(t, room, StartRules{Limit: 60, Duration: 30, Countdown: 5})
		seconds := 30
		if event == "" {
			seconds = 60
		}
		if r.snapshot().TimeMS != -9000 {
			t.Fatal("intro clock changed")
		}
		r.tick = introTicks - 1
		r.step()
		if r.phase != "countdown" || r.timeMS() != -3000 {
			t.Fatal("presentation changed server countdown")
		}
		r.tick = greenTick - 1
		r.step()
		if r.phase != "racing" || r.snapshot().RemainingMS != seconds*1000 {
			t.Fatalf("%s: wrong deadline %d", event, r.deadlineMS)
		}
		if event == arena {
			r.order[1].pos = vec{}
		}
		r.tick = greenTick + seconds*60 - 2
		r.step()
		if r.phase != "racing" {
			t.Fatal(event, "early timeout")
		}
		r.step()
		if r.phase != "results" || r.snapshot().RemainingMS != 0 {
			t.Fatal(event, "missed deadline")
		}
		a, b := r.order[0].finishMS, r.order[1].finishMS
		switch event {
		case "":
			if a != -1 || b != -1 {
				t.Fatal("ordinary race awarded a finish")
			}
		case arena, seek, infection:
			if a != -1 || b != 30000 {
				t.Fatalf("%s: wrong winner %d %d", event, a, b)
			}
		default:
			if a != 30000 || b != 30000 {
				t.Fatal(event, "did not score contestants")
			}
		}
	}
}

func TestStartRulesGrace(t *testing.T) {
	for _, tc := range []struct {
		event            string
		grace, remaining int
	}{
		{"", 0, 30000}, {"", 5, 5000}, {"", -1, 49984}, {"", 120, 49984},
		{chained, 5, 5000}, {chained, -1, 49967},
		{boss, 5, 49984}, {journey, 5, 49984},
	} {
		_, room, _ := lobbyPlayers(t, 4)
		room.options.Event = tc.event
		if tc.event == journey {
			room.options.Rounds, room.options.Mods = 3, arcadeDamage
		}
		r := startWithRules(t, room, StartRules{Limit: 60, Grace: tc.grace})
		r.phase, r.tick = "racing", greenTick+600
		cross := func(d *racer) {
			d.gates, d.previous = gateCount*r.laps, .99999
			d.pos.z, d.vel.z = .05, -12
			r.step()
			if d.finishMS <= 0 {
				t.Fatal("missed crossing")
			}
		}
		cross(r.order[0])
		if tc.event == chained {
			if r.deadlineMS != 60000 {
				t.Error("incomplete chain shortened race")
			}
			cross(r.order[1])
		}
		if got := r.snapshot().RemainingMS; got != tc.remaining {
			t.Errorf("%+v: remaining %d", tc, got)
		}
	}
}

func TestStartRulesElimination(t *testing.T) {
	for _, interval := range []int{0, 5, 120} {
		_, room, _ := lobbyPlayers(t, 2)
		room.options.Mods = suddenDeath
		r := startWithRules(t, room, StartRules{Interval: interval, Order: "custom", Slots: "10"})
		if interval == 0 {
			interval = 30
		}
		r.phase, r.tick = "racing", greenTick+interval*60-2
		r.step()
		if r.phase != "racing" {
			t.Fatal("early elimination")
		}
		r.step()
		if r.phase != "results" || r.order[0].finishMS != -1 || r.order[1].finishMS != interval*1000 {
			t.Fatalf("wrong elimination at %ds", interval)
		}
	}
}
