package main

// Test-only overlay for the release film. This file is loaded into the room
// server package by tools/capture_crew.py, outside the shipping binary.
// Each take runs two staffed cars. No network or live players are involved.
import (
	"encoding/json"
	"os"
	"path/filepath"
	"testing"
)

type filmCall struct {
	frame, sender int
	cue           string
}

type filmShot struct {
	name, track, mode, model, rival string
	seats, mods, lens               int
	speed, lane, gap                float64
	calls                           []filmCall
}

func TestCaptureCrew(t *testing.T) {
	telephone := []filmCall{{5, 3, "go"}, {24, 2, "go"}, {52, 3, "right"}, {71, 2, "right"}}
	shots := []filmShot{
		{"Trust Fall", "bolivia", pairs, "odong", "rover", 2, trustFall, 1, 22., -1.8, 4., nil},
		{"Broken Telephone - Navigator", "puncak", guidedTrios, "avanzo", "brio", 3, brokenTelephone, 3, 22., -1.8, 4., telephone},
		{"Broken Telephone - Messenger", "puncak", guidedTrios, "avanzo", "brio", 3, brokenTelephone, 2, 22., -1.8, 4., telephone},
		{"Broken Telephone - Blind driver", "puncak", guidedTrios, "avanzo", "brio", 3, brokenTelephone, 1, 22., -1.8, 4., telephone},
		{"Remote Mechanic", "sakura", pairs, "fort", "oleng", 2, remoteMechanic | arcadeDamage, 2, 16., 1.7, 6., []filmCall{{14, 2, "brake"}, {38, 2, "go"}, {64, 2, "right"}}},
		{"Backseat Camera", "venice", pairs, "xania", "rice", 2, backseatCamera, 2, 19., -1.7, -5., []filmCall{{8, 2, "right"}, {30, 2, "brake"}, {56, 2, "left"}, {75, 2, "go"}}},
	}
	dir := filepath.Join("..", "build", "crew8")
	if err := os.MkdirAll(dir, 0755); err != nil {
		t.Fatal(err)
	}
	var output []any
	for _, shot := range shots {
		output = append(output, captureCrewTake(t, shot))
	}
	data, err := json.Marshal(output)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "takes.json"), data, 0644); err != nil {
		t.Fatal(err)
	}
}

func captureCrewTake(t *testing.T, shot filmShot) any {
	t.Helper()
	_, room, peers := lobbyPlayers(t, shot.seats*2)
	room.mode, room.track, room.laps = shot.mode, shot.track, 2
	room.regroup()
	room.options.Mods = shot.mods
	names := []string{"Mochi", "Boba", "Fizz", "Pudding", "Miso", "Nori"}
	for i, peer := range peers {
		s := peer.seat
		s.name, s.car, s.paint = names[i], cars[shot.model], 1
		if i >= shot.seats {
			s.car, s.paint = cars[shot.rival], 2
		}
		if s.car == nil {
			t.Fatal("missing model", shot.model, shot.rival)
		}
		if shot.mods != brokenTelephone {
			s.paint = s.car.Paint
		}
	}
	readyAll(room)
	if why := room.start(); why != "" {
		t.Fatal(why)
	}
	drainPeers(peers...)
	run := room.race
	run.phase, run.tick = "racing", greenTick+240
	first, rival := run.order[0], run.order[1]
	// Rolling entry on the first straight. All subsequent motion, damage,
	// steering permissions and role changes are computed by the game server.
	first.pos, first.vel, first.gates = vec{shot.lane, -9}, vec{0, -shot.speed}, 1
	rival.pos, rival.vel, rival.gates = vec{-shot.lane, -9 - shot.gap}, vec{0, -shot.speed + .8}, 1
	for _, d := range run.order {
		near := run.track.nearest(d.pos)
		d.previous, d.y = near.progress, near.height
		if d.special == trustFall {
			run.tick = greenTick + trustPeriod - 96
			d.prepareSwap(greenTick + trustPeriod - 180)
		}
	}
	if first.special == remoteMechanic {
		first.Lost, first.Heat, first.Wear, first.Temp = 1, 96, 85, 88
	}
	var frames []any
	for frame := 0; frame < 90; frame++ {
		for _, when := range shot.calls {
			if frame == when.frame {
				room.drive(peers[when.sender-1].seat, command{Type: "call", Cue: when.cue})
			}
		}
		for step := 0; step < 2; step++ {
			for i, peer := range peers {
				throttle, turn := 0.88, 0.
				if shot.mods == brokenTelephone && frame > 72 && i < shot.seats {
					turn = .48
				}
				if shot.mods == backseatCamera && i >= shot.seats {
					throttle = .45
				}
				pushInput(room, peer.seat, run.tick+1, throttle, turn, false)
			}
			run.step()
		}
		var players []playerInfo
		for _, peer := range peers {
			players = append(players, peer.seat.info())
		}
		view := peers[shot.lens-1]
		var calls []json.RawMessage
		for len(view.out) > 0 {
			calls = append(calls, <-view.out)
		}
		drainPeers(peers...)
		frames = append(frames, map[string]any{"roster": players, "calls": calls, "frame": run.snapshot()})
	}
	if first.special == remoteMechanic && (first.Lost != 0 || first.nextCool == 0 || first.nextRepair == 0) {
		t.Fatal("missed mechanical work")
	}
	if first.special == trustFall && first.crew[0].assigned() == first.seat.controls {
		t.Fatal("missed transfer")
	}
	return []any{shot.name, shot.track, shot.mode, shot.mods, shot.lens, frames}
}
