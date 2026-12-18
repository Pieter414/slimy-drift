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
	region   string
	mu       sync.Mutex
	rooms    map[string]*room
	sessions map[string]*seat
	maxRooms int
	capacity int
}

type room struct {
	listed      bool
	practice    *race
	workshop    *workshopPair
	sheet       *drawing
	editVersion int
	nextEdit    time.Time
	playlist    []string
	schedule    []string
	code        string
	seats       []*seat
	host        int
	track       string
	laps        int
	mode        string
	adaptive    bool
	options     Options
	cup         championship
	revision    int
	race        *race
}

type seat struct {
	pick           *prediction
	points         int
	nextChat       time.Time
	quiet          bool
	nextReaction   time.Time
	room           *room
	id             int
	token          string
	name           string
	car            *carSpec
	paint          int
	card           *licenseCard
	style          int
	vote           string
	team, controls int
	ready, loading bool
	blindSwap      bool // This seat understands rotating Blind roles on this grid.
	owner          *peer
	expires        time.Time
}

type peer struct {
	browsed   bool
	measured  time.Time
	latencyMS int
	voice     voiceChannel
	seat      *seat // guarded by lobby.mu
	out       chan []byte
	stop      chan string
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
	// A single wave of 19 disconnects emits a room + race pair per
	// departure. Keep room for those and a second of live race frames.
	return &peer{out: make(chan []byte, 64), stop: make(chan string, 1), voice: newChannel()}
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

// Seat IDs survive mode changes, even when high numbered seats remain
// after several crews leave. Capacity limits occupancy, never identity.
func (r *room) capacity(mode string) int {
	if mode == classic {
		return min(maxCars, len(r.seats))
	}
	return len(r.seats)
}

func (r *room) occupancy() int {
	n := 0
	for i := range r.seats {
		if !r.vacant(i) {
			n++
		}
	}
	return n
}

// The race roster retains retired drivers. A spectator may only take
// a seat that wasn't already assigned when the grid formed.
func (r *room) vacant(i int) bool {
	return r.seats[i] == nil && (r.race == nil || r.race.drivers[i].seat == nil)
}

func (s *seat) watching() bool {
	return s.room.race != nil && s.room.race.drivers[s.id-1].seat == nil
}

func (s *seat) info() playerInfo {
	player := playerInfo{
		assignment: assignment{ID: s.id, Team: s.team, Controls: s.controls},
		Quiet:      s.quiet, Name: s.name, Ready: s.ready, Loading: s.loading, Online: s.owner != nil, Style: s.style,
		Car: s.car.ID, Paint: s.paint, Vote: s.vote, Card: s.card, Practice: s.practicing(),
	}
	if active := s.room.race; active != nil && !s.watching() {
		player.Controls = active.drivers[s.id-1].assigned()
		if s.team == s.id {
			car := active.cars[s.id-1]
			player.Car, player.Paint = car.model().ID, car.paint
			if car.rotatesBlind() {
				player.BlindDriver = car.crew[car.blindIndex].seat.id
			}
		}
	} else if active == nil && s.team == s.id && guided(s.room.mode) {
		// Advertise support before Ready. Older v8 servers reject unknown fields.
		player.BlindDriver = s.id
	}
	return player
}

// Report socket round trips, never client-supplied numbers. A missing
// sample is unknown, including after resume or a stalled heartbeat.
func (r *room) links(now time.Time) []linkSample {
	if r.race != nil {
		return nil
	}
	var links []linkSample
	for _, s := range r.seats {
		if s == nil || s.owner == nil {
			continue
		}
		p := s.owner
		if !p.measured.IsZero() && now.Sub(p.measured) < 5*time.Second {
			links = append(links, linkSample{ID: s.id, MS: min(9999, p.latencyMS)})
		}
	}
	return links
}

func (r *room) snapshot() {
	r.chooseDirector()
	if r.practice != nil && (r.race != nil || r.practice.track != r.course(r.options.Mods&reverseCircuit != 0)) {
		r.practice = nil
	}
	// Keep the current host until they leave or disconnect. A returning
	// player cannot silently reclaim authority from their successor.
	if r.host != 0 {
		if host := r.seats[r.host-1]; host == nil || host.owner == nil {
			r.host = 0
		}
	}
	msg := event{Type: "room", Code: r.code, Capacity: r.capacity(r.mode), Track: r.track, Laps: r.laps, Phase: "lobby"}
	if r.race != nil && r.race.phase == "results" {
		r.scoreRound()
		msg.Court = r.race.court
	}
	if r.race == nil {
		msg.Sheet = r.sheet
	}
	msg.Links = r.links(time.Now())
	msg.RoomRules = &RoomRules{
		Listed: r.listed, Mode: r.mode, Adaptive: r.adaptive, Revision: r.revision, Options: r.options,
		Round: r.cup.round, Schedule: r.schedule, Playlist: r.playlist, Played: r.cup.played, Standings: r.cup.table(), Grid: r.botGrid(),
	}
	if r.options.Knockout {
		value := r.cup.bracket
		msg.Bracket = &value
	}
	if len(r.playlist) == 0 && r.options.Event == teams && r.options.Rounds > 1 {
		msg.TeamScores = r.cup.teamScores[:]
	}
	watcher := 0
	for i, s := range r.seats {
		// A retired driver no longer occupies a real seat, but the race
		// keeps its starting roster so reconnects can label every result.
		if s == nil && r.race != nil {
			s = r.race.drivers[i].seat
		}
		if s != nil {
			if s.watching() {
				msg.Watchers = append(msg.Watchers, s.info())
				if watcher == 0 && s.owner != nil {
					watcher = s.id
				}
				continue
			}
			if r.host == 0 && s.owner != nil {
				r.host = s.id
			}
			msg.Players = append(msg.Players, s.info())
		}
	}
	if r.host == 0 {
		r.host = watcher
	}
	msg.Host = r.host
	if r.race != nil {
		msg.Phase = r.race.phase
	}
	r.broadcast(msg)
	if r.practice != nil {
		r.practiceSnapshot()
	}
	if r.race != nil {
		for _, d := range r.race.cars {
			if d != nil && d.bot == nil {
				d.reassign(r.race.tick)
				if r.race.event == bounty || r.race.event == sabotage {
					d.sendMission()
				}
			}
		}
		for _, s := range r.seats {
			if s != nil && s.watching() {
				s.predictionUpdate()
			}
		}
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
			r := &room{code: string(code[:]), seats: make([]*seat, l.capacity),
				track: defaultTrack, laps: defaultLaps, mode: classic, adaptive: true,
				options: Options{Rounds: 1, Level: 1}, cup: championship{round: 1}}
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
		if race := s.room.race; race != nil && !s.watching() {
			driver := &race.drivers[s.id-1]
			driver.seq, driver.input, driver.tune = 0, controls{}, 0
			// Phase through traffic on a genuine return. A connection
			// takeover or another teammate joining a live car grants no shield.
			d := race.cars[s.team-1]
			d.standIn, d.missingTicks = nil, 0
			if race.phase == "racing" && !d.online() && d.finishMS == 0 && race.tick >= d.nextShield {
				d.protect = max(d.protect, 1.25)
				d.nextShield = race.tick + 15*60
			}
		} else {
			// A live takeover can precede the old socket's detach.
			s.ready, s.loading = false, false
		}
		s.room.pit(s)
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
		if r.race != nil && (cmd.Watch == nil || !*cmd.Watch) {
			return "race_active"
		}
		if r.occupancy() >= r.capacity(r.mode) {
			return "room_full"
		}
	default:
		return "invalid_message"
	}
	if r != nil {
		for i := range r.seats {
			if r.vacant(i) {
				p.seat = &seat{room: r, points: 100, id: i + 1, token: rand.Text(), name: cmd.Name, car: car, card: cmd.Card, paint: paint, team: i + 1, controls: allActions}
				if cmd.Style != nil {
					p.seat.style = *cmd.Style
				}
				r.seats[i] = p.seat
				l.sessions[p.seat.token] = p.seat
				if r.race == nil {
					r.rosterChanged()
				}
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
		if cmd.Type == "rooms" && !p.browsed {
			p.browsed = true
			p.send(l.directory().encode())
			return ""
		}
		return l.enter(p, cmd, now)
	}
	if s.owner != p {
		return "session_replaced"
	}
	switch cmd.Type {
	case "listing", "preset", "practice", "pit", "ready", "car", "settings", "rules", "crew", "start", "rematch",
		"options", "roll", "vote", "tally", "restart":
		if code := s.room.action(s, cmd); code != "" {
			p.send(event{Type: "notice", Code: code}.encode())
		}
	case "workshop":
		if code := s.room.editTrack(s, cmd, now); code != "" {
			p.send(event{Type: "notice", Code: code}.encode())
		}
	case "input", "reset", "horn", "call":
		if s.room.race == nil {
			s.room.practiceDrive(s, cmd)
		} else {
			s.room.drive(s, cmd)
		}
	case "predict":
		s.predict(cmd.Target, cmd.Stake)
	case "direct":
		s.room.direct(s, cmd.Cue)
	case "chat", "quiet":
		s.room.chat(s, cmd, now)
	case "voice":
		p.voice.mode, p.voice.mutes = *cmd.Channel, cmd.Mutes
	case "ping":
		p.send(event{Type: "pong", Seq: cmd.Seq, Links: s.room.links(now)}.encode())
	case "judge":
		s.room.judge(s, cmd.Cue)
	case "react":
		if r := s.room.race; r != nil && (r.phase == "racing" || r.phase == "countdown") && !s.watching() && !now.Before(s.nextReaction) {
			s.nextReaction = now.Add(2 * time.Second)
			s.room.raceCue(s, event{Type: "react", ID: s.id, Cue: cmd.Cue})
		}
	case "wave":
		if s.room.race == nil {
			s.room.broadcast(event{Type: "wave", ID: s.id})
		}
	case "leave":
		s.room.pit(s)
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
	if car == nil || (cmd.Style != nil && (*cmd.Style < 0 || *cmd.Style > maxStyle)) {
		return nil, 0, false
	}
	paint := car.Paint
	if cmd.Paint != nil {
		paint = *cmd.Paint
	}
	return car, paint, paint >= 0 && paint <= maxPaint
}

func (r *room) unready(team int) {
	for _, s := range r.seats {
		if s == nil {
			continue
		}
		// Pending loads are tied to the old setup. Already prepared cars
		// outside a changed crew can keep their place on the grid.
		s.loading = false
		if team == 0 || s.team == team {
			s.ready = false
		}
	}
}

func (r *room) rosterChanged() {
	if r.mode != classic {
		r.regroup()
		r.revision++
		r.unready(0)
	}
}

// Unlike malformed wire data, a valid action can lose a race with a phase
// transition or a host change. Its rejection never costs the player a seat.
func (r *room) action(s *seat, cmd command) string {
	switch cmd.Type {
	case "listing", "preset", "start", "rematch", "settings", "rules", "crew", "options", "roll", "tally", "restart":
		if s.id != r.host {
			return "host_only"
		}
	}
	if cmd.Type == "rematch" {
		if r.race == nil || r.race.phase != "results" {
			return "wrong_phase"
		}
		r.scoreRound()
		r.nextRound()
		if r.mode != classic {
			for i, player := range r.seats {
				if r.race.drivers[i].seat != player {
					r.regroup()
					break
				}
			}
		}
		// Old ready commands cannot confirm a new race, even on the same track.
		r.revision++
		for _, member := range r.seats {
			if member != nil {
				member.pick = nil
			}
		}
		r.race = nil
	} else if r.race != nil {
		return "wrong_phase"
	}
	revision := 0
	if cmd.Revision != nil {
		revision = *cmd.Revision
	}
	if cmd.Type != "ready" && cmd.Revision != nil && revision != r.revision {
		return "settings_changed"
	}
	switch cmd.Type {
	case "listing":
		r.listed = *cmd.Listed
	case "preset":
		return r.applyPreset(cmd)
	case "practice":
		return r.freeDrive(s)
	case "pit":
		r.pit(s)
	case "start":
		return r.start()
	case "options", "roll", "tally", "restart":
		return r.changeOptions(cmd)
	case "vote":
		if cmd.Track != "" && cmd.Track != "random" && tracks[cmd.Track] == nil {
			return "invalid_track"
		}
		if s.vote == cmd.Track {
			return ""
		}
		s.vote = cmd.Track
	case "ready":
		if s.practicing() {
			return "wrong_phase"
		}
		// An unready seat can announce the exact grid it is loading.
		// A plain withdrawal always works, even after a host edit.
		loading := !*cmd.Ready && cmd.Track != "" && cmd.Laps > 0 && cmd.Revision != nil
		if (*cmd.Ready || loading) && (cmd.Track != r.track || cmd.Laps != r.laps || revision != r.revision) {
			return "settings_changed"
		}
		s.blindSwap = guided(r.mode) && cmd.BlindSwap
		if s.ready == *cmd.Ready && s.loading == loading {
			return ""
		}
		s.ready, s.loading = *cmd.Ready, loading
	case "car":
		if s.practicing() {
			return "wrong_phase"
		}
		car, paint, ok := selection(cmd)
		if !ok {
			return "invalid_car"
		}
		style := s.style
		if cmd.Style != nil {
			style = *cmd.Style
		}
		prior := s.card
		s.card = cmd.Card
		if s.car == car && s.paint == paint && s.style == style {
			if prior == s.card || (prior != nil && s.card != nil && *prior == *s.card) {
				return ""
			}
			break
		}
		s.car, s.paint, s.style = car, paint, style
		s.ready, s.loading = false, false
		if r.mode != classic && s.team == s.id {
			r.revision++
			r.unready(s.team)
		}
	case "rules":
		if cmd.Mode != classic && cmd.Mode != pairs && cmd.Mode != trios && !guided(cmd.Mode) {
			return "invalid_crew"
		}
		if r.occupancy() > r.capacity(cmd.Mode) {
			return "too_many_players"
		}
		if r.mode == cmd.Mode && r.adaptive == *cmd.Adaptive {
			return ""
		}
		if r.mode != cmd.Mode {
			r.mode = cmd.Mode
			if r.options.Event == double && r.mode != pairs {
				r.options.Event = ""
			}
			if guided(r.mode) || r.mode == classic {
				r.options.Swap = false
				if r.options.Event == relay {
					r.options.Event = ""
				}
			}
			r.options.Mods &^= blockedOptions(r.options.Event, r.mode)
			if !r.options.accepts(r.playlist, r.mode) {
				// The new crew size can invalidate later relay legs or a
				// one-seat knockout. Start a fresh single-event series.
				r.options.Knockout = false
				r.playlist = nil
				r.restartCup()
				r.clearVotes()
			}
			r.regroup()
		}
		r.adaptive = *cmd.Adaptive
		r.revision++
		r.unready(0)
	case "crew":
		if !r.validCrew(cmd.Assignments) {
			return "invalid_crew"
		}
		changed := false
		for _, a := range cmd.Assignments {
			p := r.seats[a.ID-1]
			if p.team != a.Team || p.controls != a.Controls {
				p.team, p.controls = a.Team, a.Controls
				changed = true
			}
		}
		if !changed {
			return ""
		}
		r.revision++
		r.unready(0)
	case "settings":
		if (tracks[cmd.Track] == nil && cmd.workshop == nil) || cmd.Laps < 1 || cmd.Laps > 5 {
			return "invalid_track"
		}
		cmd.Laps = max(cmd.Laps, r.minimumLaps())
		if r.track == cmd.Track && r.laps == cmd.Laps {
			return ""
		}
		if r.track != cmd.Track {
			r.clearVotes()
			// A lap-only edit decodes the same Workshop course into new
			// objects. Preserve the circuit used by active practice cars.
			r.track, r.workshop = cmd.Track, cmd.workshop
		}
		r.laps = cmd.Laps
	}
	if cmd.Type == "settings" || cmd.Type == "rematch" {
		r.unready(0)
	}
	r.snapshot()
	return ""
}

func (l *lobby) detach(p *peer, now time.Time) {
	l.mu.Lock()
	defer l.mu.Unlock()
	if s := p.seat; s != nil && s.owner == p {
		s.room.pit(s)
		s.owner = nil
		if s.room.race == nil {
			s.ready, s.loading = false, false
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
			s.token = ""
			if r.race == nil {
				r.cup.release(s.id)
			} else if !s.watching() {
				d := r.race.cars[s.team-1]
				if d.finishMS == 0 && (!d.hasSeats(r.seats) || (d.guided && s == d.crew[d.blindIndex].seat)) {
					if r.race.mods&suddenDeath != 0 {
						d.retiredTick = r.race.tick
					}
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
		if r.race == nil {
			r.rosterChanged()
		}
		r.snapshot()
	}
	return empty
}
