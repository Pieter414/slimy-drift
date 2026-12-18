package main

import (
	"testing"
	"time"
)

// Drive the actual gate intersection, including the seam and rejected hoops.
func crossBlindGate(r *race, d *racer, gate int, height float64) bool {
	c := r.courseFor(d)
	target := c.segments[(gate%gateCount)*(len(c.segments)/gateCount)]
	raw := float64(gate%gateCount) / gateCount
	d.previous = wrap(raw-.0001, 1)
	d.lastPos = target.start.sub(target.tangent.mul(.5))
	d.pos = target.start.add(target.tangent.mul(.5))
	d.y, d.lastY = target.height+height, target.height+height
	r.tick++
	r.changedHands = false
	return r.cross(d, projection{progress: raw + .0001})
}

func blindGrid(t *testing.T, count, captain, legacy int) (*lobby, *room, []*peer) {
	t.Helper()
	l, room, peers := lobbyPlayers(t, count)
	mode := guidedPairs
	if count == 3 {
		mode = guidedTrios
	}
	if why := room.action(room.seats[0], propose(room, mode, false)); why != "" {
		t.Fatal(why)
	}
	if captain != 1 {
		seats := roster(room)
		for i := range seats {
			seats[i].Team, seats[i].Controls = captain, 0
		}
		seats[captain-1].Controls = allActions
		if why := room.action(room.seats[0], command{Type: "crew", Assignments: seats, Revision: &room.revision}); why != "" {
			t.Fatal(why)
		}
	}
	for _, p := range peers {
		if got := room.seats[p.seat.team-1].info().BlindDriver; got != p.seat.team {
			t.Fatal("missing lobby offer")
		}
		ready := true
		cmd := command{Type: "ready", Ready: &ready, Track: room.track, Laps: room.laps,
			Revision: &room.revision, BlindSwap: p.seat.id != legacy}
		if why := room.action(p.seat, cmd); why != "" {
			t.Fatal(why)
		}
	}
	if why := room.start(); why != "" {
		t.Fatal(why)
	}
	drainPeers(peers...)
	room.race.phase, room.race.tick = "racing", greenTick
	return l, room, peers
}

func TestBlindCheckpointRotation(t *testing.T) {
	for _, order := range [][]int{{1, 2}, {3, 1, 2}} {
		_, room, _ := blindGrid(t, len(order), order[0], 0)
		r := room.race
		r.laps = 2
		d := r.order[0]
		axis, brake := 1., true
		input := command{Type: "input", Throttle: &axis, Steer: &axis, Handbrake: &brake, Tune: 53}
		crossBlindGate(r, d, 0, 0)
		if r.changedHands || d.gates != 1 || d.seat.info().BlindDriver != order[0] {
			t.Fatal("starting line took the wheel away")
		}
		for _, gate := range []int{0, 2, 1} {
			height := 0.
			if gate == 1 {
				height = 20 // Miss the ordered hoop and recover.
			}
			crossBlindGate(r, d, gate, height)
			if r.changedHands || d.gates != 1 || d.seat.info().BlindDriver != order[0] {
				t.Fatal("repeated, skipped or missed gate swapped the driver")
			}
		}
		for gate := 1; gate < gateCount*r.laps; gate++ {
			before, after := order[(gate-1)%len(order)], order[gate%len(order)]
			input.Seq++
			room.drive(room.seats[before-1], input)
			d.merge(r.tick)
			if d.held != gas|right|drift || d.tune != 53 {
				t.Fatalf("driver %d couldn't drive before gate %d", before, gate)
			}
			if crossBlindGate(r, d, gate, 0) || !r.changedHands || d.seat.info().BlindDriver != after {
				t.Fatalf("expected driver %d at checkpoint %d", after, gate)
			}
			if d.input != (controls{}) || d.held != 0 || d.tune != 0 {
				t.Fatal("held input crossed a handoff")
			}
			for _, p := range d.crew {
				if (p.mask == allActions) != (p.seat.id == after) || p.input != (controls{}) || p.tune != 0 {
					t.Fatal("incorrect post-gate controls")
				}
				if p.seat.team != order[0] || p.seat.info().Controls != p.seat.controls {
					t.Fatal("handoff changed the car or the lobby split")
				}
			}
			// Even a packet already in flight from the last driver is harmless.
			input.Seq++
			room.drive(room.seats[before-1], input)
			r.tick += 121
			recoveries := d.recoveries
			room.drive(room.seats[before-1], command{Type: "reset"})
			d.merge(r.tick)
			if d.held != 0 || d.tune != 0 || d.recoveries != recoveries {
				t.Fatal("outgoing driver kept authority")
			}
			room.drive(room.seats[after-1], command{Type: "reset"})
			if d.recoveries != recoveries+1 || d.seat.info().BlindDriver != after {
				t.Fatal("new driver could not recover or recovery changed roles")
			}
		}
		last := d.seat.info().BlindDriver
		if !crossBlindGate(r, d, 0, 0) || r.changedHands || d.seat.info().BlindDriver != last {
			t.Fatal("finish should end the last leg without another turn")
		}
		r.phase = "results"
		if why := room.action(room.seats[0], command{Type: "rematch"}); why != "" || d.seat.info().BlindDriver != order[0] {
			t.Fatalf("rematch didn't restore the opening driver: %s", why)
		}
	}
}

func TestBlindDisconnectAfterGate(t *testing.T) {
	l, room, peers := blindGrid(t, 3, 1, 0)
	r, d := room.race, room.race.order[0]
	now := time.Now()
	l.detach(peers[1], now)
	crossBlindGate(r, d, 0, 0)
	crossBlindGate(r, d, 1, 0)
	if d.seat.info().BlindDriver != 3 || d.crew[2].mask != allActions {
		t.Fatal("absent navigator wasn't skipped")
	}
	for _, i := range []int{1, 2} {
		l.detach(peers[i], now)
		if i == 2 && (d.crew[0].mask|d.crew[1].mask|d.crew[2].mask) != 0 {
			t.Fatal("disconnect gave a navigator control before the next gate")
		}
		peers[i] = newPeer()
		if why := l.handle(peers[i], command{Type: "resume", Token: room.seats[i].token}, now); why != "" {
			t.Fatal(why)
		}
		if d.seat.info().BlindDriver != 3 || d.crew[2].mask != allActions {
			t.Fatal("resuming changed the current leg")
		}
	}
	l.detach(peers[0], now)
	l.expire(now.Add(reconnectGrace))
	if d.finishMS != 0 {
		t.Fatal("losing the original captain retired a car with an active driver")
	}
	crossBlindGate(r, d, 2, 0)
	if d.seat.info().BlindDriver != 2 {
		t.Fatal("returning navigator missed their next turn")
	}
	l.detach(peers[1], now)
	l.expire(now.Add(reconnectGrace))
	if d.finishMS != -1 {
		t.Fatal("expired current driver did not retire their car")
	}
}

func TestBlindMixedClients(t *testing.T) {
	if _, why := decode([]byte(`{"v":8,"type":"ready","ready":true,"blind_swap":true}`)); why != "" {
		t.Fatal(why)
	}
	for _, raw := range []string{`{"v":8,"type":"start","blind_swap":true}`, `{"v":8,"type":"ready","ready":false,"blind_swap":true}`} {
		if _, why := decode([]byte(raw)); why != "invalid_message" {
			t.Fatal("invalid capability announcement accepted")
		}
	}
	_, room, _ := blindGrid(t, 4, 1, 2)
	r := room.race
	for _, d := range r.order {
		crossBlindGate(r, d, 0, 0)
		crossBlindGate(r, d, 1, 0)
	}
	if room.seats[0].info().BlindDriver != 0 || r.drivers[0].mask != allActions || r.drivers[1].mask != 0 {
		t.Fatal("mixed-version crew lost its fixed driver")
	}
	if room.seats[2].info().BlindDriver != 4 || r.drivers[3].mask != allActions {
		t.Fatal("one older client disabled rotation on another car")
	}
}
