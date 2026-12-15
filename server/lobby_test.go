package main

import (
	"encoding/json"
	"strings"
	"sync"
	"testing"
	"time"
)

func TestDecode(t *testing.T) {
	cmd, errCode := decode([]byte(`{"v":6,"type":"join","name":"  ねこ Mia  ","code":" abcd23 "}`))
	if errCode != "" || cmd.Name != "ねこ Mia" || cmd.Code != "ABCD23" {
		t.Fatalf("unexpected normalization: %+v, %s", cmd, errCode)
	}
	for _, tc := range []struct{ raw, want string }{
		{`{"v":4,"type":"wave"}`, "version_mismatch"},
		{`{"v":6,"type":"ready"}`, "invalid_message"},
		{`{"v":6,"type":"ready","ready":null}`, "invalid_message"},
		{`{"v":6,"type":"ready","ready":false}`, ""},
		{`{"v":6,"type":"ready","ready":true,"id":2}`, "invalid_message"},
		{`{"v":6,"type":"wave","token":"abc"}`, "invalid_message"},
		{`{"v":6,"type":"horn"}`, ""},
		{`{"v":6,"type":"horn","id":2}`, "invalid_message"},
		{`{"v":6,"type":"horn","seq":3}`, "invalid_message"},
		{`{"v":6,"type":"create","name":" "}`, "invalid_name"},
		{`{"v":6,"type":"create","name":"a\nb"}`, "invalid_name"},
		{`{"v":6,"type":"create","name":"a\u202eb"}`, "invalid_name"},
		{`{"v":6,"type":"create","name":"abcdefghijklmnopq"}`, "invalid_name"},
		{`{"v":6,"type":"join","name":"a","code":"ABC01Z"}`, "invalid_code"},
		{`{"v":6,"type":"join","name":"a","code":"AA"}`, "invalid_code"},
		{`{"v":6,"type":"unknown"}`, "invalid_message"},
		{`{"v":6,"type":"wave"}{}`, "invalid_message"},
		{`{"v":6`, "invalid_message"},
		{"\xff", "invalid_message"},
	} {
		if _, got := decode([]byte(tc.raw)); got != tc.want {
			t.Errorf("%q: got %q, want %q", tc.raw, got, tc.want)
		}
	}
}

func TestReservationLifetime(t *testing.T) {
	now := time.Now()
	l := newLobby(1, 2)
	a, b, c := newPeer(), newPeer(), newPeer()
	if err := l.handle(a, command{Type: "create", Name: "A"}, now); err != "" {
		t.Fatal(err)
	}
	code := a.seat.room.code
	if len(codeAlphabet) != 32 || len(code) != codeLength || strings.Trim(code, codeAlphabet) != "" {
		t.Fatal("invalid invite code")
	}
	join := command{Type: "join", Code: code, Name: "B"}
	if err := l.handle(b, join, now); err != "" {
		t.Fatal(err)
	}
	l.detach(b, now)
	if err := l.handle(c, join, now.Add(reconnectGrace-time.Nanosecond)); err != "room_full" {
		t.Errorf("seat should be reserved: %s", err)
	}
	now = now.Add(reconnectGrace)
	if err := l.handle(c, command{Type: "resume", Token: b.seat.token}, now); err != "session_expired" {
		t.Errorf("expired session still available: %s", err)
	}
	if err := l.handle(c, join, now); err != "" || c.seat.id != b.seat.id || c.seat.token == b.seat.token {
		t.Fatal("expired seat was not recycled with fresh credentials")
	}
	l.detach(a, now)
	l.detach(c, now)
	l.expire(now.Add(reconnectGrace))
	if len(l.rooms) != 0 || len(l.sessions) != 0 {
		t.Fatal("empty room or sessions retained")
	}
}

func TestStaleSocketCannotMutateOrRemoveSeat(t *testing.T) {
	l := newLobby(1, 2)
	now := time.Now()
	old, current := newPeer(), newPeer()
	l.handle(old, command{Type: "create", Name: "A"}, now)
	if err := l.handle(current, command{Type: "resume", Token: old.seat.token}, now); err != "" {
		t.Fatal(err)
	}
	if err := l.handle(old, command{Type: "leave"}, now); err != "session_replaced" {
		t.Fatal("replaced connection still has authority")
	}
	l.detach(old, now)
	l.expire(now.Add(reconnectGrace))
	if l.sessions[old.seat.token] != current.seat || current.seat.owner != current {
		t.Fatal("old connection cleanup removed the active session")
	}
}

func TestConcurrentJoinsRespectCapacity(t *testing.T) {
	for _, mode := range []string{classic, pairs, trios} {
		t.Run(mode, func(t *testing.T) { checkConcurrentJoins(t, mode) })
	}
}

func checkConcurrentJoins(t *testing.T, mode string) {
	l := newLobby(1, maxPlayers)
	now := time.Now()
	host := newPeer()
	l.handle(host, command{Type: "create", Name: "Host"}, now)
	r := host.seat.room
	if reason := r.action(host.seat, propose(r, mode, true)); reason != "" {
		t.Fatal(reason)
	}
	if got := l.handle(newPeer(), command{Type: "create", Name: "Other"}, now); got != "server_full" {
		t.Fatal("room cap bypassed")
	}
	cmd := command{Type: "join", Code: host.seat.room.code, Name: "Guest"}
	var joins sync.WaitGroup
	accepted := make(chan int, 32)
	for range cap(accepted) {
		joins.Go(func() {
			p := newPeer()
			switch got := l.handle(p, cmd, now); got {
			case "":
				accepted <- p.seat.id
			case "room_full":
			default:
				t.Errorf("unexpected rejection: %s", got)
			}
		})
	}
	joins.Wait()
	close(accepted)
	seen := map[int]bool{host.seat.id: true}
	for id := range accepted {
		if seen[id] {
			t.Fatalf("seat %d allocated twice", id)
		}
		seen[id] = true
	}
	want := 20
	if mode == classic {
		want = 10
	}
	if len(seen) != want || len(l.sessions) != want || r.capacity(mode) != want {
		t.Fatal("incorrect room size")
	}
}

func TestBackpressureIsLocal(t *testing.T) {
	l := newLobby(1, 2)
	now := time.Now()
	slow, fast := newPeer(), newPeer()
	l.handle(slow, command{Type: "create", Name: "Slow"}, now)
	l.handle(fast, command{Type: "join", Code: slow.seat.room.code, Name: "Fast"}, now)
	for range cap(slow.out) + 2 {
		l.handle(fast, command{Type: "wave"}, now)
		select {
		case <-fast.out:
		default:
			t.Fatal("healthy peer got no event")
		}
	}
	select {
	case reason := <-slow.stop:
		if reason != "slow_consumer" {
			t.Fatalf("unexpected disconnect reason: %s", reason)
		}
	default:
		t.Fatal("slow peer should be disconnected")
	}
	var got event
	if len(fast.out) == 0 || json.Unmarshal(<-fast.out, &got) != nil || got.Type != "wave" || len(fast.stop) != 0 {
		t.Fatal("healthy peer interrupted by slow reader")
	}
}
