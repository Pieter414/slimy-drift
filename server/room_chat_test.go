package main

import (
	"encoding/json"
	"strings"
	"testing"
	"time"
)

func TestChatPrivateModeratedAndBounded(t *testing.T) {
	now := time.Unix(100, 0)
	l := newLobby(2, 3)
	host, guest, other := newPeer(), newPeer(), newPeer()
	for _, p := range []*peer{host, other} {
		if e := l.handle(p, command{Type: "create", Name: "Pit"}, now); e != "" {
			t.Fatal(e)
		}
	}
	if e := l.handle(guest, command{Type: "join", Name: "Buddy", Code: host.seat.room.code}, now); e != "" {
		t.Fatal(e)
	}
	pop := func(p *peer) []string {
		var lines []string
		for len(p.out) > 0 {
			var msg event
			if json.Unmarshal(<-p.out, &msg) != nil {
				t.Fatal("invalid event")
			}
			if msg.Type == "chat" {
				if msg.ID != guest.seat.id {
					t.Fatal("forged sender")
				}
				lines = append(lines, msg.Text)
			}
		}
		return lines
	}
	for _, p := range []*peer{host, guest, other} {
		pop(p)
	}
	send := func(text string) {
		t.Helper()
		if e := l.handle(guest, command{Type: "chat", Text: text}, now); e != "" {
			t.Fatal(e)
		}
	}
	send("hello")
	send("again")
	if strings.Join(pop(host), ",") != "hello" || strings.Join(pop(guest), ",") != "hello" || len(pop(other)) != 0 {
		t.Fatal("chat scope or throttle")
	}
	on := true
	pause := command{Type: "quiet", Target: host.seat.id, Quiet: &on}
	l.handle(guest, pause, now)
	if host.seat.quiet {
		t.Fatal("guest muted host")
	}
	pause.Target = guest.seat.id
	l.handle(host, pause, now)
	now = now.Add(2 * time.Second)
	send("paused")
	if !guest.seat.quiet || len(pop(host)) != 0 {
		t.Fatal("mute did not apply")
	}
	on = false
	l.handle(host, pause, now)
	send("F-" + strings.Repeat("A", 26))
	send("hi again")
	if strings.Join(pop(host), ",") != "hi again" {
		t.Fatal("permission or secret filtering")
	}
	now = now.Add(2 * time.Second)
	host.seat.room.race = &race{}
	send("racing")
	if len(pop(host)) != 0 {
		t.Fatal("bypassed race restrictions")
	}
	for _, text := range []string{"", "tom\norrow", "abc\u202e", strings.Repeat("え", 141)} {
		raw, _ := json.Marshal(map[string]any{"type": "chat", "v": version, "text": text})
		if _, code := decode(raw); code == "" {
			t.Error("bad chat accepted")
		}
	}
}
