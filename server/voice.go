package main

import "golang.org/x/time/rate"

// One independently decodable packet carries 40 ms of 8 kHz mono
// companded samples. Only the relay can stamp the sending seat.
const (
	voiceBytes  = 322 // seat, rolling sequence, 320 samples
	voiceRadius = 60.0
)

type voiceChannel struct {
	mode    int // 0 off, 1 listen, 2 push to talk. Reset at every connection.
	mutes   uint32
	out     chan []byte
	limit   *rate.Limiter
	forward *rate.Limiter
}

func newChannel() voiceChannel {
	// Three full-rate talkers worth of audio. Never backlog the simulation.
	return voiceChannel{out: make(chan []byte, 6), limit: rate.NewLimiter(75, 9), forward: rate.NewLimiter(26, 8)}
}

func (s *seat) voiceCar() *racer {
	if s.watching() {
		return nil
	}
	if s.practicing() {
		return s.room.practice.cars[s.id-1]
	}
	run := s.room.race
	if run == nil || (run.phase != "countdown" && run.phase != "racing") {
		return nil
	}
	car := run.cars[s.team-1]
	if car == nil || car.finishMS != 0 {
		return nil
	}
	return car
}

func (l *lobby) relay(p *peer, packet []byte) string {
	if len(packet) != voiceBytes || packet[0] != 0 {
		return "invalid_message"
	}
	l.mu.Lock()
	defer l.mu.Unlock()
	s := p.seat
	if s == nil || s.owner != p || p.voice.mode != 2 {
		return "invalid_message"
	}
	from := s.voiceCar()
	if from == nil {
		return "" // A final audio packet can race a pit stop or finish.
	}
	if !p.voice.forward.Allow() {
		return ""
	}
	packet[0] = byte(s.id)
	for _, seat := range s.room.seats {
		if seat == nil || seat == s || seat.owner == nil {
			continue
		}
		channel := &seat.owner.voice
		if channel.mode == 0 || channel.mutes&(1<<(s.id-1)) != 0 {
			continue
		}
		to := seat.voiceCar()
		if to == nil || (from == to && !from.hears(s.id, seat.id)) {
			continue
		}
		d, dy := from.pos.sub(to.pos), from.y-to.y
		if d.dot(d)+dy*dy >= voiceRadius*voiceRadius || !channel.limit.Allow() {
			continue
		}
		select {
		case channel.out <- packet:
		default: // Discard speech first on congested sockets.
		}
	}
	return ""
}
