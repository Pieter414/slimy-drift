package main

import (
	"context"
	"log/slog"
	"net/http"
	"net/netip"
	"sync"
	"sync/atomic"
	"time"

	"github.com/coder/websocket"
	"golang.org/x/time/rate"
)

// A full room on a single network can reconnect while its old sockets
// are still timing out. The global connection budget still applies.
const perNetwork = 2 * maxPlayers

type ipBudget struct {
	joins  *rate.Limiter
	active int
	last   time.Time
}

type service struct {
	friends                  *friendDirectory
	cloud                    *cloudStore
	rx, tx, voiceRX, voiceTX atomic.Uint64
	frames, skips            atomic.Uint64
	cfg                      config
	lobby                    *lobby
	stopping                 chan struct{}
	drained                  chan struct{}

	mu       sync.Mutex
	budgets  map[netip.Addr]*ipBudget
	active   int
	rejected uint64
}

func newService(c config) *service {
	rooms := newLobby(c.maxRooms, c.capacity)
	rooms.region = c.region
	cloud := newCloud(c.cloudDir, c.cloudLimit)
	return &service{
		cfg: c, lobby: rooms, cloud: cloud, friends: newFriends(cloud),
		stopping: make(chan struct{}), drained: make(chan struct{}),
		budgets: make(map[netip.Addr]*ipBudget),
	}
}

func (s *service) draining() bool {
	select {
	case <-s.stopping:
		return true
	default:
		return false
	}
}

// HTTP shutdown does not wait for upgraded sockets. Close admission before
// signaling the writers, then wait until each connection releases its slot.
func (s *service) shutdown() {
	s.mu.Lock()
	defer s.mu.Unlock()
	close(s.stopping)
	if s.active == 0 {
		close(s.drained)
	}
}

func (s *service) reserve(ip netip.Addr, now time.Time) (*ipBudget, int) {
	if ip.Is6() {
		ip = netip.PrefixFrom(ip, 64).Masked().Addr()
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.draining() || s.active >= s.cfg.maxConnections {
		s.rejected++
		return nil, http.StatusServiceUnavailable
	}
	b := s.budgets[ip]
	if b == nil {
		if len(s.budgets) >= max(256, s.cfg.maxConnections*4) {
			s.rejected++
			return nil, http.StatusServiceUnavailable
		}
		b = &ipBudget{joins: rate.NewLimiter(1, perNetwork)}
		s.budgets[ip] = b
	}
	b.last = now
	if b.active >= perNetwork || !b.joins.AllowN(now, 1) {
		s.rejected++
		return nil, http.StatusTooManyRequests
	}
	b.active++
	s.active++
	return b, 0
}

func (s *service) release(b *ipBudget) {
	s.mu.Lock()
	defer s.mu.Unlock()
	b.active--
	s.active--
	if s.active == 0 && s.draining() {
		close(s.drained)
	}
}

func (s *service) sweep(now time.Time) {
	s.lobby.expire(now)
	s.mu.Lock()
	defer s.mu.Unlock()
	for ip, b := range s.budgets {
		if b.active == 0 && now.Sub(b.last) > time.Minute {
			delete(s.budgets, ip)
		}
	}
}

func (s *service) logStats() {
	s.mu.Lock()
	active, rejected := s.active, s.rejected
	s.mu.Unlock()
	s.lobby.mu.Lock()
	rooms, seats := len(s.lobby.rooms), len(s.lobby.sessions)
	s.lobby.mu.Unlock()
	// Payload totals for the last reporting interval (normally one minute).
	// No room identifiers, addresses, driver details or credentials.
	slog.Info("lobby status", "connections", active, "rooms", rooms, "seats", seats,
		"rejected_upgrades_total", rejected, "ws_received_bytes", s.rx.Swap(0),
		"ws_sent_bytes", s.tx.Swap(0), "voice_received_bytes", s.voiceRX.Swap(0),
		"voice_sent_bytes", s.voiceTX.Swap(0), "simulation_steps", s.frames.Swap(0),
		"catchup_resets", s.skips.Swap(0))
}

func (s *service) handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /ws", s.upgrade)
	mux.HandleFunc("POST /api/sync", s.syncCloud)
	mux.HandleFunc("POST /api/social", s.friendsAPI)
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) {
		w.Write([]byte("ok\n"))
	})
	mux.HandleFunc("GET /readyz", func(w http.ResponseWriter, _ *http.Request) {
		if s.draining() {
			http.Error(w, "draining", http.StatusServiceUnavailable)
			return
		}
		w.Write([]byte("ready\n"))
	})
	return mux
}

func (s *service) upgrade(w http.ResponseWriter, r *http.Request) {
	ip, ok := s.cfg.client(r)
	if !ok {
		http.Error(w, "forbidden", http.StatusForbidden)
		return
	}
	budget, status := s.reserve(ip, time.Now())
	if status != 0 {
		http.Error(w, http.StatusText(status), status)
		return
	}
	defer s.release(budget)
	// config.client already enforced the exact allowlist including scheme.
	// The library's pattern matching would also allow the request host.
	conn, err := websocket.Accept(w, r, &websocket.AcceptOptions{InsecureSkipVerify: true})
	if err != nil {
		return
	}
	conn.SetReadLimit(1024)
	p := newPeer()
	done := make(chan struct{})
	var workers sync.WaitGroup
	workers.Go(func() {
		reason := s.read(conn, p)
		s.lobby.detach(p, time.Now())
		p.disconnect(reason)
	})
	workers.Go(func() { s.heartbeat(conn, p, done) })
	s.write(conn, p)
	close(done)
	conn.CloseNow()
	workers.Wait()
}

func (s *service) read(conn *websocket.Conn, p *peer) string {
	// TCP can deliver several seconds of queued controls at once. Allow the
	// normal 20 Hz stream to catch up within the heartbeat window, while
	// bounding total decoding work and expensive room broadcasts separately.
	textLimit := rate.NewLimiter(80, 240)
	commands := rate.NewLimiter(16, 48)
	notices := rate.NewLimiter(1, 1)
	// The relay still drops stale speech above 26 packets/s with a burst of 8.
	voiceLimit := rate.NewLimiter(32, 200)
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	for {
		kind, data, err := conn.Read(ctx)
		if err != nil {
			return ""
		}
		ctx = context.Background()
		s.rx.Add(uint64(len(data)))
		if kind == websocket.MessageBinary {
			s.voiceRX.Add(uint64(len(data)))
			if !voiceLimit.Allow() {
				return "rate_limited"
			}
			if reason := s.lobby.relay(p, data); reason != "" {
				return reason
			}
			continue
		}
		if !textLimit.Allow() {
			return "rate_limited"
		}
		if kind != websocket.MessageText {
			return "invalid_message"
		}
		cmd, reason := decode(data)
		if reason != "" {
			return reason
		}
		if cmd.Type != "input" && cmd.Type != "leave" && !commands.Allow() {
			// A burst of menu actions should never cost the player their seat.
			// Drop repeated cues quietly and report other rejected actions once.
			switch cmd.Type {
			case "horn", "wave", "react", "call", "reset":
			default:
				if notices.Allow() {
					p.send(event{Type: "notice", Code: "rate_limited"}.encode())
				}
			}
			continue
		}
		if reason = s.lobby.handle(p, cmd, time.Now()); reason != "" {
			return reason
		}
		if cmd.Type == "leave" {
			return ""
		}
	}
}

func writeText(conn *websocket.Conn, data []byte) error {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	return conn.Write(ctx, websocket.MessageText, data)
}

func (s *service) write(conn *websocket.Conn, p *peer) {
	for {
		// Skip expendable audio while any gameplay data is waiting.
		var speech <-chan []byte
		if len(p.out) == 0 {
			speech = p.voice.out
		}
		select {
		case data := <-speech:
			ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
			err := conn.Write(ctx, websocket.MessageBinary, data)
			cancel()
			if err != nil {
				return
			}
			s.tx.Add(uint64(len(data)))
			s.voiceTX.Add(uint64(len(data)))
		case <-s.stopping:
			conn.Close(websocket.StatusServiceRestart, "server_restart")
			return
		case reason := <-p.stop:
			switch reason {
			case "":
				conn.Close(websocket.StatusNormalClosure, "")
			case "session_replaced":
				conn.Close(4001, reason)
			case "slow_consumer":
				conn.Close(websocket.StatusTryAgainLater, reason)
			default:
				// Godot can discard pending text when the CLOSE frame arrives
				// in the same poll. Include the stable code in both frames.
				writeText(conn, event{Type: "error", Code: reason}.encode())
				conn.Close(websocket.StatusPolicyViolation, reason)
			}
			return
		case data := <-p.out:
			if writeText(conn, data) != nil {
				return
			}
			s.tx.Add(uint64(len(data)))
		}
	}
}

const heartbeatLimit = 8 * time.Second

// A cold graphics driver can block the first draw for tens of seconds.
// Only an attached, unready lobby seat preparing its grid gets more time.
func (s *service) heartbeatTimeout(p *peer) time.Duration {
	s.lobby.mu.Lock()
	defer s.lobby.mu.Unlock()
	if seat := p.seat; seat != nil && seat.owner == p && seat.loading && seat.room.race == nil {
		return 45 * time.Second
	}
	return heartbeatLimit
}

// Ping waits for a pong. Keep that round trip off the event writer so a
// high-latency mobile connection can still receive updates immediately.
func (s *service) heartbeat(conn *websocket.Conn, p *peer, done <-chan struct{}) {
	ping := time.NewTimer(200 * time.Millisecond)
	defer ping.Stop()
	for {
		select {
		case <-done:
			return
		case <-ping.C:
			timeout := s.heartbeatTimeout(p)
			sent := time.Now()
			ctx, cancel := context.WithTimeout(context.Background(), timeout)
			err := conn.Ping(ctx)
			cancel()
			if err != nil {
				conn.CloseNow()
				return
			}
			now := time.Now()
			s.lobby.mu.Lock()
			p.latencyMS = int(now.Sub(sent).Round(time.Millisecond).Milliseconds())
			p.measured = now
			if now.Sub(sent) >= heartbeatLimit {
				// Treat a suspended render loop as a missing latency sample.
				p.measured = time.Time{}
			}
			s.lobby.mu.Unlock()
			ping.Reset(2 * time.Second)
		}
	}
}
