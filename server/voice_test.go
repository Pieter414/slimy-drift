package main

import (
	"context"
	"testing"
	"time"

	"github.com/coder/websocket"
)

func TestSpeechBurstKeepsSeat(t *testing.T) {
	a := dial(t, testServer(t))
	a.send(`{"v":8,"type":"create","name":"Driver"}`)
	a.receive("welcome")
	a.receive("room")
	a.send(`{"v":8,"type":"practice"}`)
	a.receive("room")
	a.receive("practice")
	a.send(`{"v":8,"type":"voice","channel":2}`)
	ctx, cancel := context.WithTimeout(t.Context(), 3*time.Second)
	defer cancel()
	b := make([]byte, voiceBytes)
	// A mobile network can release several hundred milliseconds of
	// queued speech together. The next game command must still work.
	for i := range 20 {
		b[1] = byte(i)
		if err := a.Write(ctx, websocket.MessageBinary, b); err != nil {
			t.Fatal(err)
		}
	}
	a.send(`{"v":8,"type":"ping","seq":11}`)
	a.receive("pong")
}

func TestVoiceValidation(t *testing.T) {
	for _, raw := range []string{
		`{"v":8,"type":"voice"}`,
		`{"v":8,"type":"voice","channel":3}`,
		`{"v":8,"type":"voice","channel":-1}`,
		`{"v":8,"type":"voice","channel":1,"mutes":1048576}`,
		`{"v":8,"type":"wave","channel":2}`,
	} {
		if _, why := decode([]byte(raw)); why != "invalid_message" {
			t.Errorf("accepted %s", raw)
		}
	}
	if _, why := decode([]byte(`{"v":8,"type":"voice","channel":2,"mutes":1048575}`)); why != "" {
		t.Fatal(why)
	}
}

func TestVoiceIsolation(t *testing.T) {
	l := newLobby(2, 8)
	now := time.Now()
	handle := func(p *peer, c command) {
		t.Helper()
		if err := l.handle(p, c, now); err != "" {
			t.Fatal(err)
		}
	}
	user := func(name, code string) *peer {
		p := newPeer()
		action := "create"
		if code != "" {
			action = "join"
		}
		handle(p, command{Type: action, Name: name, Code: code})
		return p
	}
	alice := user("A", "")
	r := alice.seat.room
	bob := user("B", r.code)
	cam := user("C", "")
	dana := user("D", r.code)
	channel := func(p *peer, mode int, mutes uint32) {
		handle(p, command{Type: "voice", Channel: &mode, Mutes: mutes})
	}
	send := func(p *peer) string { return l.relay(p, make([]byte, voiceBytes)) }
	if send(alice) == "" {
		t.Fatal("sent before opt in")
	}
	channel(alice, 2, 0)
	channel(cam, 1, 0)
	channel(dana, 1, 0)
	handle(alice, command{Type: "practice"})
	handle(bob, command{Type: "practice"})
	handle(cam, command{Type: "practice"})
	if send(alice) != "" || len(bob.voice.out)+len(cam.voice.out)+len(dana.voice.out) != 0 {
		t.Fatal("leaked to another room, a nonlistener or a lobby player")
	}
	channel(bob, 1, 0)
	if send(bob) == "" || l.relay(alice, []byte{0}) == "" {
		t.Fatal("listen only sender or short frame accepted")
	}
	spoof := make([]byte, voiceBytes)
	spoof[0] = 2
	if l.relay(alice, spoof) == "" {
		t.Fatal("accepted a forged sender")
	}
	assert := func(want int) {
		t.Helper()
		if reason := send(alice); reason != "" || len(bob.voice.out) != want ||
			len(alice.voice.out)+len(cam.voice.out)+len(dana.voice.out) != 0 {
			t.Fatalf("wrong recipients, want %d for B, got %d (%s)", want, len(bob.voice.out), reason)
		}
		if want > 0 && int((<-bob.voice.out)[0]) != alice.seat.id {
			t.Fatal("sender missing")
		}
	}
	assert(1)
	channel(bob, 1, 1)
	assert(0)
	channel(bob, 1, 0)
	a := r.practice.cars[0]
	b := r.practice.cars[1]
	a.pos.x = b.pos.x + 61
	assert(0)
	a.pos = b.pos
	a.y = b.y + 61
	assert(0)
	a.y = b.y
	assert(1)
	handle(bob, command{Type: "pit"})
	assert(0)
	handle(alice, command{Type: "pit"})
	r.race = &race{phase: "countdown"}
	alice.seat.team, bob.seat.team = 1, 1
	r.race.cars[0] = a
	r.race.drivers[0].seat, r.race.drivers[1].seat = alice.seat, bob.seat
	assert(1) // Crew remains audible. D is watching.
	r.race.phase = "racing"
	a.finishMS = 32000
	assert(0)
	a.finishMS = 0
	for range 100 {
		send(alice)
	}
	if len(bob.voice.out) > 6 || len(bob.stop) != 0 {
		t.Fatal("audio backpressure affected the game")
	}
}
