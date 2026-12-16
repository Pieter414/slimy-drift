package main

import (
	"bytes"
	"testing"
	"time"
)

func TestDirectoryRequiresConsent(t *testing.T) {
	l, r, _ := lobbyPlayers(t, 2)
	l.region = "Test"
	if len(l.directory().Rooms) != 0 {
		t.Fatal("private room listed")
	}
	on := true
	cmd := command{Type: "listing", Listed: &on}
	if reason := r.action(r.seats[1], cmd); reason != "host_only" {
		t.Fatal(reason)
	}
	if reason := r.action(r.seats[0], cmd); reason != "" {
		t.Fatal(reason)
	}
	rows := l.directory().Rooms
	if len(rows) != 1 || rows[0].Code != r.code || rows[0].Occupied != 2 || rows[0].Capacity != maxCars || rows[0].Track != r.track {
		t.Fatalf("bad listing %+v", rows)
	}
	p := newPeer()
	if why := l.handle(p, command{Type: "rooms"}, time.Now()); why != "" {
		t.Fatal(why)
	}
	data := <-p.out
	for _, secret := range []string{r.seats[0].token, r.seats[1].token, "players", "name", "card", "token"} {
		if bytes.Contains(data, []byte(secret)) {
			t.Fatal("unexpected personal information in directory")
		}
	}
	if p.seat != nil || l.handle(p, command{Type: "rooms"}, time.Now()) == "" {
		t.Fatal("browser took seat or queried repeatedly")
	}
	readyAll(r)
	if why := r.start(); why != "" {
		t.Fatal(why)
	}
	if len(l.directory().Rooms) > 0 {
		t.Fatal("race listed as joinable lobby")
	}
}

func TestDirectoryFollowsCourseChanges(t *testing.T) {
	l, r, _ := lobbyPlayers(t, 1)
	r.listed = true
	r.track, r.workshop = demoWorkshop, parseWorkshop(demoWorkshop)
	if len(l.directory().Rooms) != 1 || l.directory().Rooms[0].Track != "workshop" {
		t.Fatal("custom route code exposed")
	}
	// A scheduled round may reuse the same room without clearing its
	// cached Workshop route. The advertised circuit must follow the vote.
	r.track = "tide"
	if got := l.directory().Rooms[0].Track; got != r.track {
		t.Fatalf("advertised %s after selecting %s", got, r.track)
	}
}

func TestAtomicPresetAndSocialDecode(t *testing.T) {
	_, r, _ := lobbyPlayers(t, 2)
	readyAll(r)
	cmd, reason := decode([]byte(`{"v":8,"type":"preset","mode":"guided","adaptive":false,"track":"port","laps":4,"mods":0,"rounds":3,"schedule":["port","tide","port"],"bots":2,"swap":false,"level":1,"event":"potato","revision":1}`))
	if reason != "" {
		t.Fatal(reason)
	}
	before := r.revision
	cmd.Revision = &before
	cmd.Event = "relay"
	if why := r.action(r.seats[0], cmd); why != "invalid_options" || r.mode != classic || r.revision != before || !r.seats[1].ready {
		t.Fatal("partial update", why)
	}
	cmd.Event = "potato"
	if why := r.action(r.seats[1], cmd); why != "host_only" {
		t.Fatal(why)
	}
	if why := r.action(r.seats[0], cmd); why != "" {
		t.Fatal(why)
	}
	if r.revision != before+1 || r.track != "port" || r.laps != 4 || r.mode != guidedPairs || r.options.Event != "potato" || len(r.schedule) != 3 || r.seats[1].ready || r.adaptive || !r.validCrew(roster(r)) {
		t.Fatal("bad preset")
	}
	if why := r.action(r.seats[0], cmd); why != "settings_changed" {
		t.Fatal("stale preset overwrote host", why)
	}
	for _, bad := range []string{`{"v":8,"type":"listing"}`, `{"v":8,"type":"preset","revision":0}`, `{"v":8,"type":"rooms","listed":true}`, `{"v":8,"type":"react","cue":"custom text"}`, `{"v":8,"type":"react","cue":"nice","seq":2}`} {
		if _, why := decode([]byte(bad)); why != "invalid_message" {
			t.Fatal("bad command allowed", bad, why)
		}
	}
}
