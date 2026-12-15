package main

import (
	"fmt"
	"math"
	"os"
	"testing"
)

// Exercise the most sensitive lines in routine test runs. A slow drift
// coupe needs to carry speed between the turns on Dino, but the cart
// needs its braking margin on the steep descent in Bathroom Breakdown.
func TestExpertPilotPace(t *testing.T) {
	for _, trial := range []struct {
		course *circuit
		model  string
		lane   int
	}{
		{tracks["dino"], "tofu", 1},
		{tracks["dino"], "bus", 1},
		{tracks["bath"], "cart", 1},
		{reverseTracks["shibuya"], "bull", 2},
	} {
		t.Run(trial.course.ID+"_"+trial.model, func(t *testing.T) {
			mods := 0
			if trial.course.backwards {
				mods = reverseCircuit
			}
			if ms := runPilotLap(t, trial.course, trial.model, trial.lane, mods); ms >= 285_000 {
				t.Fatalf("lap took %d ms, above the expert time trial budget", ms)
			}
		})
	}
}

// Run outside the ordinary test and race-detector jobs. Drive the production
// server pilot through the entire catalog with its actual 60 Hz input loop.
// Keep the independent 20 Hz driver in drive_test.go as a separate check.
func TestBotMatrix(t *testing.T) {
	if os.Getenv("SLIMMY_BOT_MATRIX") != "1" {
		t.Skip("set SLIMMY_BOT_MATRIX=1 for the full driving suite")
	}
	if len(tracks) < 28 || len(reverseTracks) != len(tracks) || len(cars) < 40 {
		t.Fatalf("unexpected catalog sizes: %d courses, %d reverse, %d cars", len(tracks), len(reverseTracks), len(cars))
	}
	for name, track := range allRoutes() {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			direction := 0
			if reverseTracks[track.ID] == track {
				direction = reverseCircuit
			}
			for _, id := range garageIDs {
				for position := 1; position <= 2; position++ {
					t.Run(fmt.Sprintf("%s/lane%d", id, position), func(t *testing.T) {
						runPilotLap(t, track, id, position, direction)
					})
				}
			}
			// Sample heavy, light and unconventional cars in the worst traction
			// and longest airtime settings, including every reverse jump lip.
			const chaos = blackIce | lowGravity | unstableWeather
			for _, id := range []string{"grt", "bison", "tofu", "skiff"} {
				for position := 1; position <= 2; position++ {
					t.Run(fmt.Sprintf("chaos/%s/lane%d", id, position), func(t *testing.T) {
						runPilotLap(t, track, id, position, direction|chaos)
					})
				}
			}
			for _, id := range []string{"grt", "tofu", "cart", "skiff"} {
				for position := 1; position <= 2; position++ {
					t.Run(fmt.Sprintf("coast/%s/lane%d", id, position), func(t *testing.T) {
						runPilotLap(t, track, id, position, direction|noBrakes)
					})
				}
			}
			t.Run("traffic", func(t *testing.T) {
				runBotTraffic(t, track, direction|chaos|bumperCars|tinyTrouble)
			})
		})
	}
}

func runPilotLap(t *testing.T, track *circuit, id string, position, mods int) int {
	const botID = maxPlayers + 1
	r := race{
		track: track, grid: []botInfo{{ID: botID}}, laps: 1, phase: "racing",
		tick: greenTick, deadlineMS: lapTimeMS, mods: mods,
	}
	d := r.addCar(&seat{id: botID, car: cars[id]}, position)
	d.bot = newPilot(position, 1)
	jumps := 0
	for r.phase == "racing" && r.tick < greenTick+lapTimeMS*60/1000 {
		r.step()
		if d.air == dt && d.fall == 0 {
			jumps++
		}
		if math.Abs(d.input.steer) > 1 || math.Abs(d.input.throttle) > 1 || math.IsNaN(d.pos.length()) {
			t.Fatalf("invalid pilot input or pose at tick %d", r.tick)
		}
	}
	if d.finishMS <= 0 || d.progress != 1 || d.gates != gateCount+1 || r.phase != "results" || jumps < len(track.Ramps) {
		t.Fatalf("time %dms, progress %.4f, gates %d, jumps %d/%d, recoveries %d",
			d.finishMS, d.progress, d.gates, jumps, len(track.Ramps), d.recoveries)
	}
	if mods&^reverseCircuit == 0 && d.recoveries != 0 {
		t.Fatalf("unopposed pilot needed %d recoveries on a standard lap", d.recoveries)
	}
	return d.finishMS
}

func runBotTraffic(t *testing.T, track *circuit, mods int) {
	_, room, _ := lobbyPlayers(t, 1)
	room.track, room.laps = track.ID, 1
	room.options = Options{Rounds: 1, Bots: maxBots, Level: 2, Mods: mods}
	readyAll(room)
	if reason := room.start(); reason != "" {
		t.Fatal(reason)
	}
	r := room.race
	if r.track != track {
		t.Fatal("race loaded the wrong direction")
	}
	// The idle human can be passed or hit. Use the normal race deadline
	// including the 30 s post-finish window instead of extending the race.
	for r.phase != "results" && r.tick < greenTick+lapTimeMS*60/1000 {
		r.step()
	}
	seen := [maxCars + 1]bool{}
	count, finishers := 0, 0
	for _, d := range r.cars {
		if d == nil {
			continue
		}
		count++
		place := r.place(d)
		if place < 1 || place > maxCars || seen[place] || d.finishMS == 0 {
			t.Fatalf("invalid final rank %d for car %d at tick %d", place, d.seat.id, r.tick)
		}
		seen[place] = true
		if d.finishMS > 0 && d.bot != nil {
			finishers++
		}
	}
	if r.phase != "results" || count != maxCars || finishers == 0 {
		t.Fatalf("got %d cars with %d bot finishers at tick %d", count, finishers, r.tick)
	}
}
