package main

import (
	"crypto/rand"
	"sync"
	"time"
)

const reconnectGrace = 30 * time.Second

// The lobby serializes seat changes and queues snapshots in the same order.
// All socket I/O happens outside this lock, in one writer per client.
type lobby struct {
	mu       sync.Mutex
	rooms    map[string]*room
	sessions map[string]*seat
	maxRooms int
	capacity int
}

type room struct {
	code  string
	seats []*seat
	host  int
	track string
	laps  int
	race  *race
}

type seat struct {
	room    *room
	id      int
	token   string
	name    string
	car     *carSpec
	paint   int
	ready   bool
	owner   *peer
	expires time.Time
}

type peer struct {
	seat *seat // guarded by lobby.mu
	out  chan []byte
	stop chan string
}

func newLobby(maxRooms, capacity int) *lobby {
	return &lobby{
		rooms:    make(map[string]*room),
		sessions: make(map[string]*seat),
		maxRooms: maxRooms,
		capacity: capacity,
	}
}

func newPeer() *peer {
	return &peer{out: make(chan []byte, 32), stop: make(chan string, 1)}
}

func (p *peer) disconnect(reason string) {
	select {
	case p.stop <- reason:
	default: // The first reason wins.
	}
}

func (p *peer) send(data []byte) {
	select {
	case p.out <- data:
	default:
		p.disconnect("slow_consumer")
	}
}

func (r *room) broadcast(msg event) {
	data := msg.encode()
	for _, s := range r.seats {
		if s != nil && s.owner != nil {
			s.owner.send(data)
		}
	}
}

func (r *room) snapshot() {
	// Keep the current host until they leave or disconnect. A returning
	// player cannot silently reclaim authority from their successor.
	if r.host != 0 {
		if host := r.seats[r.host-1]; host == nil || host.owner == nil {
			r.host = 0
		}
	}
	msg := event{Type: "room", Code: r.code, Capacity: len(r.seats), Track: r.track, Laps: r.laps, Phase: "lobby"}
	for i, s := range r.seats {
		// A retired driver no longer occupies a real seat, but the race
		// keeps its starting roster so reconnects can label every result.
		if s == nil && r.race != nil && r.race.cars[i] != nil {
			s = r.race.cars[i].seat
		}
		if s != nil {
			if r.host == 0 && s.owner != nil {
				r.host = s.id
			}
			msg.Players = append(msg.Players, playerInfo{
				ID: s.id, Name: s.name, Ready: s.ready, Online: s.owner != nil,
				Car: s.car.ID, Paint: s.paint,
			})
		}
	}
	msg.Host = r.host
	if r.race != nil {
		msg.Phase = r.race.phase
	}
	r.broadcast(msg)
	if r.race != nil {
		r.broadcast(r.race.snapshot())
	}
}

func (l *lobby) newRoom() *room {
	for {
		var code [codeLength]byte
		rand.Read(code[:])
		for i, b := range code {
			code[i] = codeAlphabet[b&31] // 32 symbols, five uniform bits per character.
		}
		if l.rooms[string(code[:])] == nil {
			r := &room{code: string(code[:]), seats: make([]*seat, l.capacity), track: defaultTrack, laps: defaultLaps}
			l.rooms[r.code] = r
			return r
		}
	}
}

func (l *lobby) enter(p *peer, cmd command, now time.Time) string {
	if cmd.Car == "" {
		cmd.Car = defaultCar
	}
	car, paint, ok := selection(cmd)
	if !ok {
		return "invalid_car"
	}
	var r *room
	switch cmd.Type {
	case "resume":
		s := l.sessions[cmd.Token]
		if s == nil || (s.owner == nil && !now.Before(s.expires)) {
			return "session_expired"
		}
		// A mobile client may reconnect before the half-open socket times out.
		if s.owner != nil {
			s.owner.disconnect("session_replaced")
		}
		if s.room.race != nil {
			driver := s.room.race.cars[s.id-1]
			driver.seq, driver.input = 0, controls{}
		} else {
			// A live takeover can precede the old socket's detach.
			s.ready = false
		}
		p.seat = s
	case "create":
		if len(l.rooms) >= l.maxRooms {
			return "server_full"
		}
		r = l.newRoom()
	case "join":
		r = l.rooms[cmd.Code]
		if r == nil || l.expireRoom(r, now) {
			return "room_not_found"
		}
		if r.race != nil {
			return "race_active"
		}
	default:
		return "invalid_message"
	}
	if r != nil {
		for i, s := range r.seats {
			if s == nil {
				p.seat = &seat{room: r, id: i + 1, token: rand.Text(), name: cmd.Name, car: car, paint: paint}
				r.seats[i] = p.seat
				l.sessions[p.seat.token] = p.seat
				break
			}
		}
		if p.seat == nil {
			return "room_full"
		}
	}
	s := p.seat
	s.owner = p
	p.send(event{Type: "welcome", ID: s.id, Token: s.token}.encode())
	s.room.snapshot()
	return ""
}

func (l *lobby) handle(p *peer, cmd command, now time.Time) string {
	l.mu.Lock()
	defer l.mu.Unlock()
	s := p.seat
	if s == nil {
		return l.enter(p, cmd, now)
	}
	if s.owner != p {
		return "session_replaced"
	}
	switch cmd.Type {
	case "ready", "car", "settings", "start", "rematch", "input", "reset", "horn":
		if code := s.room.action(s, cmd); code != "" {
			p.send(event{Type: "notice", Code: code}.encode())
		}
	case "wave":
		s.room.broadcast(event{Type: "wave", ID: s.id})
	case "leave":
		s.owner = nil
		s.expires = now
		l.expireRoom(s.room, now)
	default:
		return "invalid_message"
	}
	return ""
}

func selection(cmd command) (*carSpec, int, bool) {
	car := cars[cmd.Car]
	if car == nil {
		return nil, 0, false
	}
	paint := car.Paint
	if cmd.Paint != nil {
		paint = *cmd.Paint
	}
	return car, paint, paint >= 0 && paint < 8
}

// Unlike malformed wire data, a valid action can lose a race with a phase
// transition or a host change. Its rejection never costs the player a seat.
func (r *room) action(s *seat, cmd command) string {
	if (cmd.Type == "start" || cmd.Type == "rematch" || cmd.Type == "settings") && s.id != r.host {
		return "host_only"
	}
	switch cmd.Type {
	case "input", "reset", "horn":
		// Ignore in-flight input after results instead of spamming notices.
		if r.race == nil || (r.race.phase != "countdown" && r.race.phase != "racing") {
			return ""
		}
		d := r.race.cars[s.id-1]
		if d.finishMS != 0 {
			return ""
		}
		switch cmd.Type {
		case "horn":
			if r.race.tick >= d.nextHorn {
				d.nextHorn = r.race.tick + hornCooldown
				r.broadcast(event{Type: "horn", ID: s.id})
			}
		case "reset":
			r.race.reset(d)
		case "input":
			if cmd.Seq > d.seq {
				d.seq, d.lastInput = cmd.Seq, r.race.tick
				d.input = controls{*cmd.Throttle, *cmd.Steer, *cmd.Handbrake}
			}
		}
		return ""
	case "rematch":
		if r.race == nil || r.race.phase != "results" {
			return "wrong_phase"
		}
		r.race = nil
	default:
		if r.race != nil {
			return "wrong_phase"
		}
	}
	switch cmd.Type {
	case "start":
		return r.start()
	case "ready":
		// Acknowledge the settings the driver actually saw. A host change
		// can overtake a ready command in transit on another connection.
		if *cmd.Ready && (cmd.Track != r.track || cmd.Laps != r.laps) {
			return "settings_changed"
		}
		if s.ready == *cmd.Ready {
			return ""
		}
		s.ready = *cmd.Ready
	case "car":
		car, paint, ok := selection(cmd)
		if !ok {
			return "invalid_car"
		}
		if s.car == car && s.paint == paint {
			return ""
		}
		s.car, s.paint, s.ready = car, paint, false
	case "settings":
		if tracks[cmd.Track] == nil || cmd.Laps < 1 || cmd.Laps > 5 {
			return "invalid_track"
		}
		if r.track == cmd.Track && r.laps == cmd.Laps {
			return ""
		}
		r.track, r.laps = cmd.Track, cmd.Laps
	}
	if cmd.Type == "settings" || cmd.Type == "rematch" {
		for _, player := range r.seats {
			if player != nil {
				player.ready = false
			}
		}
	}
	r.snapshot()
	return ""
}

func (l *lobby) detach(p *peer, now time.Time) {
	l.mu.Lock()
	defer l.mu.Unlock()
	if s := p.seat; s != nil && s.owner == p {
		s.owner = nil
		if s.room.race == nil {
			s.ready = false
		}
		s.expires = now.Add(reconnectGrace)
		s.room.snapshot()
	}
}

func (l *lobby) expire(now time.Time) {
	l.mu.Lock()
	defer l.mu.Unlock()
	for _, r := range l.rooms {
		l.expireRoom(r, now)
	}
}

// expireRoom frees reservations and returns true when the room was removed.
func (l *lobby) expireRoom(r *room, now time.Time) bool {
	changed, empty := false, true
	for i, s := range r.seats {
		if s == nil {
			continue
		}
		if s.owner == nil && !now.Before(s.expires) {
			delete(l.sessions, s.token)
			r.seats[i] = nil
			if r.race != nil {
				s.token = ""
				if d := r.race.cars[i]; d.finishMS == 0 {
					d.finish(-1)
				}
			}
			changed = true
		} else {
			empty = false
		}
	}
	if empty {
		delete(l.rooms, r.code)
	} else if changed {
		r.snapshot()
	}
	return empty
}
