package main

import (
	"math/bits"
	"testing"
	"time"
)

func challengeRoom(t *testing.T, n int, mode string, role int) (*lobby, *room, []*peer) {
	t.Helper()
	l, r, people := lobbyPlayers(t, 1)
	host := r.seats[0]
	if why := r.action(host, propose(r, mode, false)); why != "" {
		t.Fatal(why)
	}
	for len(people) < n {
		p := newPeer()
		if why := l.handle(p, command{Type: "join", Name: "Friend", Code: r.code}, time.Now()); why != "" {
			t.Fatal(why)
		}
		people = append(people, p)
		drainPeers(people...)
	}
	if why := r.action(host, configure(r, Options{Rounds: 1, Mods: role})); why != "" {
		t.Fatal(why)
	}
	readyAll(r)
	if why := r.start(); why != "" {
		t.Fatal(why)
	}
	drainPeers(people...)
	r.race.phase, r.race.tick = "racing", greenTick
	return l, r, people
}

func TestTrustDrawsKeepEqualAuthority(t *testing.T) {
	for _, n := range []int{2, 3, 5, 20} {
		_, r, _ := challengeRoom(t, n, pairs, trustFall)
		for _, d := range r.race.order {
			for redraw := 1; redraw <= 200; redraw++ {
				at := greenTick + redraw*trustPeriod
				if d.prepareSwap(at-180) || d.swapTick != at {
					t.Fatal("warning must precede the handoff")
				}
				var before []int
				for _, p := range d.crew {
					p.input = controls{1, 1, true}
					before = append(before, p.mask)
				}
				if !d.prepareSwap(at) {
					t.Fatal("handoff skipped")
				}
				seen := 0
				for i, p := range d.crew {
					if before[i] == p.mask || p.input != (controls{}) || bits.OnesCount(uint(p.mask)) != 6/len(d.crew) || p.mask&seen != 0 {
						t.Fatalf("bad redraw %+v", p)
					}
					seen |= p.mask
				}
				if seen != allActions {
					t.Fatal("missing action")
				}
			}
		}
	}
}

func TestTelephoneRoutesCallsAndVoice(t *testing.T) {
	l, r, p := challengeRoom(t, 3, guidedTrios, brokenTelephone)
	for _, v := range p {
		v.voice.mode = 2
	}
	r.drive(p[2].seat, command{Type: "call", Cue: "left"})
	if len(p[0].out) != 0 || len(p[1].out) != 1 {
		t.Fatal("driver heard the end navigator")
	}
	r.drive(p[1].seat, command{Type: "call", Cue: "left"})
	if len(p[0].out) != 1 {
		t.Fatal("middle call lost")
	}
	if problem := l.relay(p[2], make([]byte, voiceBytes)); problem != "" {
		t.Fatal(problem)
	}
	if len(p[0].voice.out) != 0 || len(p[1].voice.out) != 1 {
		t.Fatal("voice bypassed messenger")
	}
	l.detach(p[1], time.Now())
	if r.race.order[0].hears(1, 3) {
		t.Fatal("direct channel opened")
	}
	_, r, _ = lobbyPlayers(t, 4)
	r.mode = guidedTrios
	r.regroup()
	r.options.Mods = brokenTelephone
	readyAll(r)
	if r.start() != "trios_needed" {
		t.Fatal("partial trio admitted")
	}
}

func TestTelephoneRotatesAtEachGate(t *testing.T) {
	l, room, peers := challengeRoom(t, 3, guidedTrios, brokenTelephone)
	for _, p := range peers {
		p.seat.blindSwap = true
		p.voice.mode = 2
	}
	r, d := room.race, room.race.order[0]
	for gate := 0; gate <= 3; gate++ {
		crossBlindGate(r, d, gate, 0)
		driver, middle, guide := peers[gate%3], peers[(gate+1)%3], peers[(gate+2)%3]
		if d.seat.info().BlindDriver != driver.seat.id || d.relaySeat() != middle.seat.id {
			t.Fatal("wrong telephone roles")
		}
		r.tick += 60
		room.drive(guide.seat, command{Type: "call", Cue: "go"})
		room.drive(guide.seat, command{Type: "horn"})
		if why := l.relay(guide, make([]byte, voiceBytes)); why != "" {
			t.Fatal(why)
		}
		if len(driver.out) != 0 || len(driver.voice.out) != 0 || len(middle.out) != 2 || len(middle.voice.out) != 1 {
			t.Fatal("call, horn or voice missed the new messenger")
		}
		<-middle.voice.out
		drainPeers(peers...)
	}
}

func TestTelephonePublicCuesRespectRelay(t *testing.T) {
	l, r, peers := challengeRoom(t, 6, guidedTrios, brokenTelephone)
	now := time.Now()
	for _, sender := range []int{0, 1, 2} {
		for _, cmd := range []command{{Type: "horn"}, {Type: "react", Cue: "nice"}} {
			if why := l.handle(peers[sender], cmd, now); why != "" {
				t.Fatal(why)
			}
			for receiver, peer := range peers {
				blocked := sender == 0 && receiver == 2 || sender == 2 && receiver == 0
				if (len(peer.out) > 0) == blocked {
					t.Errorf("wrong %s route from %d to %d", cmd.Type, sender, receiver)
				}
			}
			drainPeers(peers...)
		}
	}
	if r.race.order[0].honks != 3 {
		t.Fatal("a driver lost access to the horn")
	}
	r.race.order[0].finishMS = 1
	for _, cmd := range []command{{Type: "wave"}, {Type: "react", Cue: "nice"}} {
		l.handle(peers[0], cmd, now.Add(3*time.Second))
		if len(peers[4].out) != 0 {
			t.Fatal("finished spectator sent a race cue")
		}
	}
}

func TestCrewHelpersTakeControlOnlyOnDisconnect(t *testing.T) {
	for _, role := range []int{backseatCamera, remoteMechanic | arcadeDamage} {
		l, r, p := challengeRoom(t, 2, pairs, role)
		d := r.race.order[0]
		d.Lost, d.Heat = 1, 92
		one := 1.
		drift := true
		r.drive(p[1].seat, command{Type: "input", Throttle: &one, Steer: &one, Handbrake: &drift, Seq: 1})
		r.drive(p[1].seat, command{Type: "call", Cue: "right"})
		d.merge(r.race.tick)
		if d.input != (controls{}) || d.crew[0].mask != allActions || d.crew[1].mask != 0 {
			t.Fatal("helper drove")
		}
		if role == backseatCamera {
			if d.view != -1 {
				t.Fatal("camera stuck")
			}
			d.merge(r.race.tick + 240)
			if d.view != 0 {
				t.Fatal("camera timeout")
			}
		} else {
			if d.tune%6 != 2 {
				t.Fatal("mechanic could not shift")
			}
			r.race.tick += 15
			r.drive(p[1].seat, command{Type: "call", Cue: "brake"})
			r.race.tick += 15
			r.drive(p[1].seat, command{Type: "call", Cue: "go"})
			if d.Lost != 0 || d.Heat != 52 {
				t.Fatal("repair failed")
			}
			r.race.tick += 15
			r.drive(p[1].seat, command{Type: "call", Cue: "go"})
			if d.Heat != 52 {
				t.Fatal("cooldown not honored")
			}
		}
		l.detach(p[0], time.Now())
		if d.crew[1].mask != allActions || d.input != (controls{}) {
			t.Fatal("takeover or input flush failed")
		}
	}
}
