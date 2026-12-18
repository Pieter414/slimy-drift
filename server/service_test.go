package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"
)

func testConfig() config {
	return config{maxConnections: 32, maxRooms: 2, capacity: 2}
}

func testServer(t *testing.T) string {
	t.Helper()
	_, url := testService(t, testConfig())
	return url
}

func testService(t *testing.T, cfg config) (*service, string) {
	t.Helper()
	s := newService(cfg)
	h := httptest.NewServer(s.handler())
	t.Cleanup(func() {
		s.shutdown()
		h.Close()
		select {
		case <-s.drained:
		case <-time.After(3 * time.Second):
			t.Error("connection leaked")
		}
	})
	return s, "ws" + strings.TrimPrefix(h.URL, "http") + "/ws"
}

type client struct {
	*websocket.Conn
	t *testing.T
}

func dial(t *testing.T, url string) client {
	t.Helper()
	ctx, cancel := context.WithTimeout(t.Context(), 3*time.Second)
	defer cancel()
	conn, _, err := websocket.Dial(ctx, url, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { conn.CloseNow() })
	return client{conn, t}
}

func (c client) send(raw string) {
	c.t.Helper()
	ctx, cancel := context.WithTimeout(c.t.Context(), 3*time.Second)
	defer cancel()
	if err := c.Write(ctx, websocket.MessageText, []byte(raw)); err != nil {
		c.t.Fatal(err)
	}
}

func (c client) receive(kind string) event {
	c.t.Helper()
	ctx, cancel := context.WithTimeout(c.t.Context(), 3*time.Second)
	defer cancel()
	typ, raw, err := c.Read(ctx)
	if err != nil {
		c.t.Fatal(err)
	}
	var msg event
	if typ != websocket.MessageText || json.Unmarshal(raw, &msg) != nil || msg.Version != version || msg.Type != kind {
		c.t.Fatalf("expected v%d %s, got v%d %q", version, kind, msg.Version, msg.Type)
	}
	if kind != "welcome" && strings.Contains(string(raw), `"token"`) {
		c.t.Fatal("credential leaked")
	}
	return msg
}

func (c client) closed(code websocket.StatusCode, reason string) {
	c.t.Helper()
	ctx, cancel := context.WithTimeout(c.t.Context(), 3*time.Second)
	defer cancel()
	_, _, err := c.Read(ctx)
	var closeErr websocket.CloseError
	if !errors.As(err, &closeErr) || closeErr.Code != code || closeErr.Reason != reason {
		c.t.Fatalf("expected close %d %q, got %v", code, reason, err)
	}
}

func (c client) rejected(reason string) {
	c.t.Helper()
	if msg := c.receive("error"); msg.Code != reason {
		c.t.Fatalf("expected %s, got %s", reason, msg.Code)
	}
	c.closed(websocket.StatusPolicyViolation, reason)
}

func TestMultiplayer(t *testing.T) {
	url := testServer(t)
	a, b, other := dial(t, url), dial(t, url), dial(t, url)
	other.send(`{"v":8,"type":"create","name":"Separate"}`)
	other.receive("welcome")
	other.receive("room")
	a.send(`{"v":8,"type":"create","name":"Nia"}`)
	host := a.receive("welcome")
	room := a.receive("room")
	if room.Capacity != 2 || len(room.Players) != 1 || host.ID != 1 || len(host.Token) < 20 {
		t.Fatal("bad creator state")
	}
	join := `{"v":8,"type":"join","name":"Kai","code":"` + room.Code + `"}`
	b.send(join)
	guest := b.receive("welcome")
	for _, c := range []client{a, b} {
		state := c.receive("room")
		if len(state.Players) != 2 || state.Players[1].Name != "Kai" ||
			state.Players[1].ID != guest.ID || !state.Players[1].Online || guest.Token == host.Token {
			t.Fatal("bad join state")
		}
	}
	full := dial(t, url)
	full.send(join)
	full.rejected("room_full")
	const ready = `{"v":8,"type":"ready","ready":true,"track":"tide","laps":3}`
	b.send(`{"v":8,"type":"ready","ready":true,"track":"grove","laps":3}`)
	if msg := b.receive("notice"); msg.Code != "settings_changed" {
		t.Fatal("expected a private stale settings notice")
	}
	b.send(ready)
	for _, c := range []client{a, b} {
		if state := c.receive("room"); !state.Players[1].Ready || state.Players[0].Ready {
			t.Fatal("incorrect ready state")
		}
	}
	a.send(`{"v":8,"type":"wave"}`)
	for _, c := range []client{a, b} {
		if wave := c.receive("wave"); wave.ID != host.ID {
			t.Fatal("wave attributed to wrong user")
		}
	}
	b.CloseNow()
	if p := a.receive("room").Players[1]; p.Online || p.Ready {
		t.Fatal("disconnected guest remained online or ready")
	}
	resume := `{"v":8,"type":"resume","token":"` + guest.Token + `"}`
	b = dial(t, url)
	b.send(resume)
	if got := b.receive("welcome"); got.ID != guest.ID {
		t.Fatal("resume changed seat")
	}
	for _, c := range []client{a, b} {
		if p := c.receive("room").Players[1]; !p.Online || p.Ready {
			t.Fatal("resume must return unready")
		}
	}
	b.send(ready)
	a.receive("room")
	b.receive("room")
	replacement := dial(t, url)
	replacement.send(resume)
	replacement.receive("welcome")
	if replacement.receive("room").Players[1].Ready {
		t.Fatal("live takeover inherited readiness")
	}
	a.receive("room")
	b.closed(4001, "session_replaced")
	replacement.send(`{"v":8,"type":"leave"}`)
	replacement.closed(websocket.StatusNormalClosure, "")
	if len(a.receive("room").Players) != 1 {
		t.Fatal("leave did not free seat")
	}
	expired := dial(t, url)
	expired.send(resume)
	expired.rejected("session_expired")
	a.send(`{"v":8,"type":"leave"}`)
	a.closed(websocket.StatusNormalClosure, "")
	missing := dial(t, url)
	missing.send(join)
	missing.rejected("room_not_found")
	other.send(ready)
	if state := other.receive("room"); len(state.Players) != 1 || !state.Players[0].Ready {
		t.Fatal("cross-room event")
	}
}

func TestInputBurstKeepsSeat(t *testing.T) {
	s, url := testService(t, testConfig())
	c := dial(t, url)
	c.send(`{"v":8,"type":"create","name":"Nia"}`)
	c.receive("welcome")
	c.receive("room")
	c.send(`{"v":8,"type":"practice"}`)
	c.receive("room")
	c.receive("practice")

	// Three seconds of the normal 20 Hz stream arrive in a single burst.
	// A pong marks the point at which the server has read the last input.
	for seq := 1; seq <= 60; seq++ {
		c.send(fmt.Sprintf(`{"v":8,"type":"input","seq":%d,"throttle":1,"steer":-0.5,"handbrake":false}`, seq))
	}
	c.send(`{"v":8,"type":"ping","seq":1}`)
	c.receive("pong")
	for range 3 {
		s.lobby.advance()
	}
	frame := c.receive("practice")
	if frame.Acks[0] != 60 || len(frame.Cars) != 1 || frame.Cars[0].Steering != -0.5 {
		t.Fatal("delayed input did not reach the practicing driver")
	}
}

func TestCommandBurstKeepsSeat(t *testing.T) {
	s, url := testService(t, testConfig())
	c := dial(t, url)
	c.send(`{"v":8,"type":"create","name":"Kai"}`)
	c.receive("welcome")
	c.receive("room")
	c.send(`{"v":8,"type":"practice"}`)
	c.receive("room")
	c.receive("practice")

	// The simulation is paused between ticks. Only the first horn can
	// sound, and excess cues must not consume the driver's input budget.
	for range 80 {
		c.send(`{"v":8,"type":"horn"}`)
	}
	c.receive("horn")
	c.send(`{"v":8,"type":"input","seq":1,"throttle":0,"steer":1,"handbrake":false}`)
	for range 10 {
		c.send(`{"v":8,"type":"voice","channel":0}`)
	}
	if notice := c.receive("notice"); notice.Code != "rate_limited" {
		t.Fatalf("unexpected notice %q", notice.Code)
	}
	for range 3 {
		s.lobby.advance()
	}
	if frame := c.receive("practice"); frame.Acks[0] != 1 {
		t.Fatal("command throttle blocked steering")
	}
	c.send(`{"v":8,"type":"leave"}`)
	c.closed(websocket.StatusNormalClosure, "")
}

func TestSustainedInputFloodClosesSocket(t *testing.T) {
	c := dial(t, testServer(t))
	c.send(`{"v":8,"type":"create","name":"Kai"}`)
	c.receive("welcome")
	c.receive("room")
	// The burst allowance is bounded even for valid, duplicate inputs.
	ctx, cancel := context.WithTimeout(t.Context(), 3*time.Second)
	defer cancel()
	packet := []byte(`{"v":8,"type":"input","seq":1,"throttle":0,"steer":0,"handbrake":false}`)
	for range 480 {
		if err := c.Write(ctx, websocket.MessageText, packet); err != nil {
			break // The server can close before the final write completes.
		}
	}
	c.rejected("rate_limited")
}

func TestRejectedMessages(t *testing.T) {
	url := testServer(t)
	for raw, code := range map[string]string{
		`{"v":4,"type":"create","name":"X"}`:  "version_mismatch",
		`{"v":8,"type":"ready","ready":true}`: "invalid_message",
		`{"v":8,"type":"create","name":" "}`:  "invalid_name",
	} {
		c := dial(t, url)
		c.send(raw)
		c.rejected(code)
	}
	large := dial(t, url)
	large.send(strings.Repeat("x", 1025))
	ctx, cancel := context.WithTimeout(t.Context(), 3*time.Second)
	defer cancel()
	if _, _, err := large.Read(ctx); websocket.CloseStatus(err) != websocket.StatusMessageTooBig {
		t.Fatalf("expected oversized frame rejection, got %v", err)
	}
}

func TestGracefulShutdown(t *testing.T) {
	l, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	ctx, stop := context.WithCancel(t.Context())
	defer stop()
	result := make(chan error, 1)
	go func() { result <- serve(ctx, testConfig(), l) }()
	addr := l.Addr().String()
	if err := healthcheck(addr); err != nil {
		t.Fatal(err)
	}
	c := dial(t, "ws://"+addr+"/ws")
	c.send(`{"v":8,"type":"create","name":"Rin"}`)
	c.receive("welcome")
	c.receive("room")
	stop()
	c.closed(websocket.StatusServiceRestart, "server_restart")
	select {
	case err := <-result:
		if err != nil {
			t.Fatal(err)
		}
	case <-time.After(3 * time.Second):
		t.Fatal("shutdown did not drain")
	}
}

func TestHealthAndOrigins(t *testing.T) {
	cfg := testConfig()
	cfg.origins = map[string]bool{"https://play.example.test": true}
	s := newService(cfg)
	h := s.handler()
	check := func(path, origin string, expected int) {
		t.Helper()
		r := httptest.NewRequest(http.MethodGet, "http://localhost"+path, nil)
		if origin != "" {
			r.Header.Set("Origin", origin)
		}
		w := httptest.NewRecorder()
		h.ServeHTTP(w, r)
		if w.Code != expected {
			t.Errorf("%s, %s: status %d want %d", path, origin, w.Code, expected)
		}
	}
	check("/healthz", "", 200)
	check("/readyz", "", 200)
	check("/ws", "https://play.example.test", 426)
	check("/ws", "http://localhost", 403)
	check("/ws", "http://play.example.test", 403)
	check("/ws", "https://play.example.test.evil", 403)
	check("/ws", "null", 403)
	s.shutdown()
	check("/readyz", "", 503)
	check("/healthz", "", 200)
	check("/ws", "", 503)
}
