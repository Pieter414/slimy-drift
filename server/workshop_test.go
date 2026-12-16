package main

import (
	"encoding/hex"
	"fmt"
	"math"
	"slices"
	"strings"
	"testing"
	"time"
)

// These are the examples displayed by client/ui/workshop.gd. Keeping the
// actual wire codes here lets the CI suite exercise code sharing directly.
const (
	crossTraffic     = "SD80304040404040404010000431f0c20004f1e0c030067570c800072540c010074330ca000692b0c000050620c400043640c000008"
	highRoad         = "SD80404040404040404034a86431f1220004f1e1f020067571f8000725418010074330ca000692b0c000050620c400043640c0000ce"
	stormTrain       = "SD8030404040404040402d18847220e210061221268036e305842006e5814800058620fe42b455a0c0000f6"
	brokenDrawbridge = "SD8050404040404040402000047220c210061220c10036e300c16106e580c800058620c182b455a0c000094"
)

func mutatePlan(t *testing.T, id string, patch func([]byte)) string {
	t.Helper()
	b, err := hex.DecodeString(id[3:])
	if err != nil {
		t.Fatal(err)
	}
	patch(b)
	check := byte(61)
	for _, c := range b[:len(b)-1] {
		check = check*31 + c
	}
	b[len(b)-1] = check
	return id[:3] + hex.EncodeToString(b)
}

func TestWorkshopExamples(t *testing.T) {
	for _, code := range []string{demoWorkshop, crossTraffic, highRoad, stormTrain, brokenDrawbridge} {
		pair := parseWorkshop(code)
		if pair == nil || !workshopFinishable(code) {
			t.Fatalf("both laps required for %s", code)
		}
		n := 312
		if code == crossTraffic || code == highRoad {
			n = 472
		}
		for _, c := range []*circuit{pair.forward, pair.reverse, pair.forward.twoWay(false), pair.reverse.twoWay(true)} {
			if !c.workshop || len(c.Points) != n || c.timeline != pair.forward.timeline {
				t.Fatal("lost custom layout in paired direction")
			}
			if c.bidirectional {
				for _, h := range c.Hazards {
					if h.Kind == "bridge" || h.Kind == "crumble" {
						t.Fatal("unsafe opposing deck", h)
					}
				}
			}
		}
	}
	pair := parseWorkshop(stormTrain)
	if pair.forward.timeline != 0x88d1 || !slices.Equal(pair.forward.Hazards, []hazard{
		{"traffic", 112, 360, 0, false}, {"train", 243, 360, 90, false},
	}) || !slices.Equal(pair.reverse.Hazards, []hazard{
		{"train", 70, 360, 90, false}, {"traffic", 201, 360, 0, false},
	}) {
		t.Fatal("SD8 marker timing differs from Godot")
	}
	bridge := parseWorkshop(highRoad).forward
	for _, i := range []int{143, 332} {
		p := bridge.segments[i].start
		near := bridge.roadProject(p, float64(i)/472)
		if math.Abs(near.height-bridge.Points[i][1]) > .001 {
			t.Fatal("switched levels at the flyover")
		}
	}
	// A single driver in a test lap should see real collision timing too.
	c := parseWorkshop(brokenDrawbridge).forward
	h := c.Hazards[1]
	edge := c.segments[h.Index]
	b := body{pos: edge.start.add(edge.tangent), lastPos: edge.start, y: edge.height}
	b.surface(c, c.nearest(b.pos))
	if b.fall == 0 {
		t.Fatal("test vehicle drove over missing bridge")
	}
}

func TestWorkshopForecast(t *testing.T) {
	pair := parseWorkshop(highRoad)
	for _, expect := range []struct {
		tick       int
		loss, wind float64
	}{
		{0, 0, 0}, {150, .16, 0}, {300, .32, 0}, {1050, .235, 0}, {1950, .15, 0}, {3000, 0, 0}, {4650, .16, 0},
	} {
		loss, wind := forecastForces(expect.tick, pair.forward.timeline)
		if math.Abs(loss-expect.loss) > 1e-10 || math.Abs(wind-expect.wind) > 1e-10 {
			t.Fatalf("tick %d: %f %f", expect.tick, loss, wind)
		}
	}
	_, wind := forecastForces(1020, 0x8000|4|4<<3)
	if wind != 1 {
		t.Fatal("wind faded mid-stage")
	}
	for tick := -100; tick < 6000; tick += 47 {
		a, b := forecastForces(tick, parseWorkshop(stormTrain).forward.timeline)
		c, d := weatherForces(tick)
		if a != c || b != d {
			t.Fatal("stock forecast diverged at", tick)
		}
	}
}

func TestWorkshopSD8Validation(t *testing.T) {
	for _, code := range []string{
		"SD8", "SD8" + strings.Repeat("0", 208), crossTraffic + "0", strings.ToUpper(highRoad),
		mutatePlan(t, stormTrain, func(b []byte) { b[8] = 4 }),             // unknown terrain
		mutatePlan(t, stormTrain, func(b []byte) { b[10] = 0 }),            // missing timeline flag
		mutatePlan(t, stormTrain, func(b []byte) { b[9] |= 7 }),            // unknown weather
		mutatePlan(t, stormTrain, func(b []byte) { b[14] |= 28 }),          // unknown obstacle
		mutatePlan(t, stormTrain, func(b []byte) { b[15] = 1 }),            // clock without obstacle
		mutatePlan(t, stormTrain, func(b []byte) { b[20] = 96 }),           // unknown placement
		mutatePlan(t, crossTraffic, func(b []byte) { b[19] = 0 }),          // accidental crossing
		mutatePlan(t, highRoad, func(b []byte) { b[18] = 22; b[23] = 22 }), // too little clearance
		mutatePlan(t, stormTrain, func(b []byte) { b[14] = 3 }),            // no intersection
		mutatePlan(t, stormTrain, func(b []byte) {
			b[8] = 0
			b[9] = 0
			b[10] = 0
			for i := 14; i < len(b)-1; i += 5 {
				b[i], b[i+1] = 0, 0
			}
		}), // SD6 alias
	} {
		if parseWorkshop(code) != nil || workshopFinishable(code) {
			t.Fatalf("unsafe edit accepted: %s", code)
		}
	}
}

func sheetCommand(t *testing.T, cue, code string, rev int) command {
	t.Helper()
	cmd, err := decode(fmt.Appendf(nil, `{"v":%d,"type":"workshop","track":"%s","cue":"%s","revision":%d}`, version, code, cue, rev))
	if err != "" {
		t.Fatal(cue, err)
	}
	return cmd
}

func TestWorkshopSharedEditing(t *testing.T) {
	l, r, p := lobbyPlayers(t, 3)
	host, friend, observer := p[0].seat, p[1].seat, p[2].seat
	now := time.Now()
	open := sheetCommand(t, "open", demoWorkshop, 0)
	if r.editTrack(friend, open, now) != "host_only" || r.sheet != nil {
		t.Fatal("guest opened editing")
	}
	if reason := l.handle(p[0], open, now); reason != "" || r.sheet == nil {
		t.Fatal("host failed to open", reason)
	}
	first := *r.sheet
	observer.ready = true
	// Moving a handle through another one temporarily invalidates geometry,
	// but the bytes are safe to share. This must not replace the active road.
	invalid := mutatePlan(t, stormTrain, func(b []byte) { copy(b[11:14], b[16:19]) })
	change := sheetCommand(t, "change", invalid, first.Revision)
	if reason := l.handle(p[1], change, now); reason != "" || r.sheet.Track != invalid || r.sheet.Author != friend.id || !observer.ready || r.track == invalid {
		t.Fatal("draft changed race setup", reason)
	}
	bad := sheetCommand(t, "test", invalid, r.sheet.Revision)
	if r.editTrack(host, bad, now) != "invalid_track" || r.track == invalid || r.sheet.Track != invalid || !observer.ready {
		t.Fatal("incomplete geometry must keep the drawing without changing the playable track")
	}
	for _, op := range []struct {
		cue, track string
		revision   int
	}{{"test", "SD8bad", 1}, {"test", stormTrain, 0}, {"change", stormTrain, 0}, {"open", highRoad, 5}, {"close", highRoad, 5}} {
		if _, err := decode(fmt.Appendf(nil, `{"v":%d,"type":"workshop","track":"%s","cue":"%s","revision":%d}`, version, op.track, op.cue, op.revision)); err != "invalid_message" {
			t.Fatal("accepted malformed Workshop command", op)
		}
	}
	after := *r.sheet
	update := sheetCommand(t, "change", highRoad, after.Revision)
	_ = r.editTrack(host, update, now)
	if *r.sheet != after {
		t.Fatal("rapid overwrite accepted")
	}
	_ = r.editTrack(host, update, now.Add(time.Second))
	if r.sheet.Track != highRoad {
		t.Fatal("next drag not committed")
	}
	_ = r.editTrack(friend, change, now.Add(2*time.Second))
	if r.sheet.Track != highRoad {
		t.Fatal("stale edit replaced the host's drawing")
	}
	test := sheetCommand(t, "test", highRoad, r.sheet.Revision)
	if r.editTrack(friend, test, now) != "host_only" {
		t.Fatal("non-host forced a test")
	}
	if reason := r.editTrack(host, test, now); reason != "" || r.track != highRoad || observer.ready || r.practice != nil {
		t.Fatal("bad test stage", reason)
	}
	if r.freeDrive(friend) != "" || r.practice.track != r.workshop.forward || observer.practicing() {
		t.Fatal("practice opt-in not honored")
	}
	if r.editTrack(friend, update, now) != "wrong_phase" {
		t.Fatal("editor still writing from a car")
	}
	r.pit(friend)
	l.detach(p[0], now)
	if r.host != friend.id {
		t.Fatal("failed host migration")
	}
	last := r.sheet.Revision
	if r.editTrack(friend, sheetCommand(t, "close", "", last), now) != "" || r.sheet != nil {
		t.Fatal("new host could not close drawing")
	}
	_ = r.editTrack(friend, open, now)
	if r.sheet == nil || r.sheet.Revision <= last {
		t.Fatal("a stale edit can target a reopened workshop")
	}
}
