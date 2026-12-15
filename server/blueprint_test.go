package main

import (
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"math"
	"strings"
	"testing"
)

const demoWorkshop = "SD6030404040404040447220e6122126e30586e581458620f455a0c02"

func roadCheck(c *circuit) string {
	h := sha256.New()
	for _, p := range c.Points {
		fmt.Fprintf(h, "%d,%d,%d;", int(math.Round(p[0]*1000)), int(math.Round(p[1]*1000)), int(math.Round(p[2]*1000)))
	}
	return hex.EncodeToString(h.Sum(nil))
}

func TestWorkshopRoom(t *testing.T) {
	settings, err := decode(fmt.Appendf(nil, `{"v":%d,"type":"settings","track":"%s","laps":1}`, version, demoWorkshop))
	if err != "" || settings.workshop == nil {
		t.Fatal("Workshop code did not decode", err)
	}
	l := newLobby(1, 10)
	r := l.newRoom()
	r.seats[0] = &seat{id: 1, team: 1, name: "Ace", car: cars[defaultCar], room: r, owner: newPeer(), controls: allActions}
	r.host = 1
	r.options.Bots = 1
	r.options.Mods = reverseCircuit
	s := r.seats[0]
	if err := r.action(s, settings); err != "" {
		t.Fatal(err)
	}
	for _, back := range []bool{false, true} {
		c := r.course(back)
		if len(c.Points) != 312 || len(c.Ramps) != 1 || (!back && c.Ramps[0] != 166) || (back && c.Ramps[0] != 145) {
			t.Fatal("track sampling mismatch", c.Ramps)
		}
		want := "7328ccb887d3dc0363355a91d8f81dc97188bad67ac12ba257614bc1adbe5af1"
		if back {
			want = "ccd843ff4bce7ba05a0cc46f92e14a5442099f4b14e4f9f68a77ddeded362ad6"
		}
		if roadCheck(c) != want {
			t.Fatal("workshop road differs from Godot fixture", roadCheck(c))
		}
		if math.Abs(c.nearest(c.grid(10).pos).offset) > 3 {
			t.Fatal("grid off road")
		}
	}
	if tracks[demoWorkshop] != nil {
		t.Fatal("user course escaped the room")
	}
	s.ready = true
	if err := r.start(); err != "" || r.race.track != settings.workshop.reverse {
		t.Fatal(err)
	}
}

func TestWorkshopInsideEdge(t *testing.T) {
	// Moving the first pin to Z=-72 m makes the inside lane fold over
	// itself on normal and wide pavement. A narrow layout still fits.
	for i, code := range []string{
		"SD60004040404040404472e0e6122126e30586e581458620f455a0cb1",
		"SD60304040404040404472e0e6122126e30586e581458620f455a0c0e",
		"SD60604040404040404472e0e6122126e30586e581458620f455a0c6b",
	} {
		if (parseWorkshop(code) != nil) != (i == 0) {
			t.Fatalf("unexpected road clearance for width %d", i)
		}
	}
}

func TestWorkshopLaunch(t *testing.T) {
	// Same plans with a short and a long gap on the outgoing third pin.
	for _, code := range []string{
		demoWorkshop, "SD6030404040404040447220e6122126e30986e581458620f455a0cc2",
		"SD6050604040404040447220e5a13126e30586e581458620f455a0c2a",
		"SD6050604040404040447220e5a13126e30986e581458620f455a0cea",
	} {
		pair := parseWorkshop(code)
		if pair == nil {
			t.Fatal("rejected jump", code)
		}
		for _, track := range []*circuit{pair.forward, pair.reverse} {
			lip, bank := track.Ramps[0], track.Landings[0]
			ramp := track.segments[lip]
			if math.Abs(ramp.height-track.segments[bank].height-4.696) > .000001 {
				t.Fatal("wrong lip elevation", code, lip)
			}
			for i := track.RampStarts[0]; i < lip; i++ {
				if s := track.segments[i]; s.slope <= 0 || s.slope > .500001 || s.roadAccel != 0 {
					t.Fatal("invalid ramp grade", code, i, s.slope)
				}
			}
			span := track.segments[bank].start.sub(ramp.start).length()
			for id, car := range cars {
				// Accelerate across the lip at the HUD's minimum green speed.
				kmh := math.Ceil(3.6 * max(8, span+.4-rampBoost(span, car.Mass, 0)))
				b := approach(ramp, kmh/3.6)
				for i := 0; i < 120; i++ {
					b.drive(car, controls{throttle: 1})
					b.surface(track, track.nearest(b.pos))
					if b.air == 0 || b.fall > 0 {
						break
					}
				}
				if b.fall > 0 || b.air > 0 || track.nearest(b.pos).segment < bank {
					t.Fatalf("%s %s lip %d missed at %.0f km/h", code, id, lip, kmh)
				}
			}
		}
	}
}

func TestWorkshopLimits(t *testing.T) {
	// A gentle natural rise can still leave too little approach for the lip.
	// Reject this placement without partially raising the next candidate.
	var points [11][3]float64
	for i := range points {
		points[i] = [3]float64{2.5 * float64(i), 12 + .2*float64(i), 0}
	}
	original := points
	if raiseWorkshopRamp(points[:], 6, 10) || points != original {
		t.Fatal("steep ramp accepted or changed the road")
	}
	for _, id := range []string{"", "../tide", "SD6", "SD6" + strings.Repeat("0", 300), demoWorkshop[:len(demoWorkshop)-1], demoWorkshop + "0", strings.ToUpper(demoWorkshop), demoWorkshop[:len(demoWorkshop)-1] + "a"} {
		if parseWorkshop(id) != nil {
			t.Fatalf("accepted %q", id)
		}
	}
	for _, edit := range [][2]byte{{0, 9}, {1, 9}, {9, 125}, {10, 2}, {11, 71}, {10, 240}} {
		b, _ := hex.DecodeString(demoWorkshop[3:])
		b[edit[0]] = edit[1]
		check := byte(61)
		for _, v := range b[:len(b)-1] {
			check = check*31 + v
		}
		b[len(b)-1] = check
		if parseWorkshop("SD6"+hex.EncodeToString(b)) != nil {
			t.Fatalf("accepted invalid pin %v", edit)
		}
	}
}

func FuzzWorkshop(f *testing.F) {
	raw, _ := hex.DecodeString(demoWorkshop[3 : len(demoWorkshop)-2])
	f.Add(raw)
	f.Fuzz(func(t *testing.T, b []byte) {
		if len(b) > 62 {
			return
		}
		check := byte(61)
		for _, v := range b {
			check = check*31 + v
		}
		id := "SD6" + hex.EncodeToString(append(b, check))
		if p := parseWorkshop(id); p != nil && (p.forward.ID != id || p.reverse.ID != id) {
			t.Fatal("ID mismatch")
		}
	})
}
