package main

import (
	"embed"
	"encoding/json"
	"fmt"
	"math"
)

// Godot imports these same files. A server binary includes its exact race data.
//
//go:embed data/*.json
var data embed.FS

const (
	defaultCar   = "grt"
	defaultTrack = "tide"
	defaultLaps  = 3
)

type carSpec struct {
	ID                             string
	Speed, Accel, Turn, Grip, Mass float64
	Paint                          int
	Layout                         int        `json:"layout"` // rear, front or all-wheel drive
	Capsule                        [2]float64 // optional half length and bumper radius in metres
}

type segment struct {
	start, delta, tangent vec
	lengthSquared         float64
	height, rise, slope   float64
	roadAccel             float64
}

type circuit struct {
	ID            string
	HalfWidth     float64 `json:"half_width"`
	Points        [][3]float64
	RampStarts    []int `json:"ramp_starts"`
	Ramps         []int
	Landings      []int
	Shortcuts     []shortcut
	Hazards       []hazard
	segments      []segment
	incidentSpans []crossing
	timeline      int    // five custom weather stages packed in SD8, or zero
	workshop      bool   // authored obstacles stay on in a one-driver test
	patches       []byte // surface zones, indexed by simulation segment
	spacing       float64
	limits        []float64
	bidirectional bool
	backwards     bool
	paired        *twoWayPair
}

type projection struct {
	point, tangent   vec
	offset, progress float64
	height, slope    float64
	segment          int
	shortcut         bool
}

var cars, tracks, reverseTracks = readCatalog()

func readCatalog() (map[string]*carSpec, map[string]*circuit, map[string]*circuit) {
	read := func(name string, target any) {
		raw, err := data.ReadFile("data/" + name + ".json")
		if err != nil {
			panic(err)
		}
		if err := json.Unmarshal(raw, target); err != nil {
			panic(err)
		}
	}
	var models []carSpec
	var paths, backwards []circuit
	read("cars", &models)
	read("tracks", &paths)
	read("reverse", &backwards)
	cars := make(map[string]*carSpec)
	for i := range models {
		m := &models[i]
		if m.Capsule != [2]float64{} && (m.Capsule[0] < m.Capsule[1] || m.Capsule[0] > 3 ||
			m.Capsule[1] < .5 || m.Capsule[1] > 1.5) {
			panic(fmt.Sprintf("invalid capsule on %q", m.ID))
		}
		if m.ID == "" || cars[m.ID] != nil || m.Accel <= 0 || m.Turn <= 0 || m.Speed <= 0 ||
			m.Grip <= 0 || m.Mass <= 0 || m.Paint < 0 || m.Paint > maxPaint || m.Layout < 0 || m.Layout > 2 {
			panic(fmt.Sprintf("invalid or duplicate car %q", m.ID))
		}
		cars[m.ID] = m
	}
	tracks, reverse := circuits(paths), circuits(backwards)
	if cars[defaultCar] == nil || tracks[defaultTrack] == nil {
		panic("catalog has no default car or circuit")
	}
	if len(tracks) != len(reverse) {
		panic("mismatched reverse course count")
	}
	for id := range tracks {
		if reverse[id] == nil {
			panic("missing reverse course " + id)
		}
		pairDirections(tracks[id], reverse[id])
	}
	return cars, tracks, reverse
}

func circuits(paths []circuit) map[string]*circuit {
	tracks := make(map[string]*circuit)
	for i := range paths {
		path := &paths[i]
		// Outermost grid slot (2.1) plus the largest radius (1.5) and .1 m clearance.
		if path.ID == "" || tracks[path.ID] != nil || path.HalfWidth < 3.7 ||
			len(path.Points) < gateCount || len(path.Points)%gateCount != 0 {
			panic(fmt.Sprintf("invalid or duplicate track %q", path.ID))
		}
		if len(path.RampStarts) != len(path.Ramps) || len(path.Landings) != len(path.Ramps) {
			panic(fmt.Sprintf("unpaired ramp on %s", path.ID))
		}
		for j, lip := range path.Ramps {
			if lip < 1 || lip >= len(path.Points)-1 {
				panic(fmt.Sprintf("invalid ramp index %d on %s", lip, path.ID))
			}
			start := path.RampStarts[j]
			if start < 0 || start >= lip || j > 0 && start < path.Landings[j-1] {
				panic(fmt.Sprintf("invalid ramp start %d on %s", start, path.ID))
			}
			bank := path.Landings[j]
			if bank <= lip || bank >= len(path.Points) {
				panic(fmt.Sprintf("invalid ramp gap %d to %d on %s", lip, bank, path.ID))
			}
			for k := lip; k < bank; k++ {
				if k%(len(path.Points)/gateCount) == 0 {
					panic(fmt.Sprintf("checkpoint %d inside gap on %s", k, path.ID))
				}
			}
		}
		for j, p := range path.Points {
			q := path.Points[(j+1)%len(path.Points)]
			start := vec{p[0], p[2]}
			delta := vec{q[0], q[2]}.sub(start)
			length := delta.length()
			if length < 0.001 {
				panic(fmt.Sprintf("zero length segment %d on %s", j, path.ID))
			}
			slope := (q[1] - p[1]) / length
			path.spacing += length
			path.segments = append(path.segments, segment{
				start: start, delta: delta, tangent: delta.mul(1 / length), lengthSquared: delta.dot(delta),
				height: p[1], rise: q[1] - p[1], slope: slope, roadAccel: gradeAcceleration(slope),
			})
		}
		// A raised ramp and the guide across its gap aren't natural hills.
		// Keep the geometric slope for pitch and the separate launch model.
		for j, start := range path.RampStarts {
			end := path.Landings[j]
			if path.bidirectional {
				// The far bank is another launch ramp facing us.
				end += 6
			}
			for k := start; k < end; k++ {
				path.segments[k].roadAccel = 0
			}
		}
		path.spacing /= float64(len(path.Points))
		path.checkFeatures()
		path.preparePatches()
		path.prepareCrossings()
		path.limits = path.speedPlan()
		tracks[path.ID] = path
	}
	return tracks
}

func (c *circuit) grid(id int) body {
	start := c.segments[0]
	side := -2.1
	if id%2 == 0 {
		side = 2.1
	}
	row := (id - 1) / 2
	pos := start.start.sub(start.tangent.mul(float64(5 + 6*row))).add(start.tangent.right().mul(side))
	return body{pos: pos, y: c.nearest(pos).height, yaw: math.Atan2(-start.tangent.x, -start.tangent.z)}
}

func (c *circuit) nearest(pos vec) projection {
	return c.project(pos, -1)
}

// A car moves much less than four samples per tick. Reuse the previous
// neighborhood, and search the full circuit at spawns or after a large jump.
func (c *circuit) project(pos vec, previous float64) projection {
	best := math.Inf(1)
	var near projection
	n := len(c.segments)
	start, count := 0, n
	if previous >= 0 {
		start, count = int(previous*float64(n))+n-4, 9
	}
	edge := false
	for j := range count {
		i := (start + j) % n
		s := c.segments[i]
		t := clamp(pos.sub(s.start).dot(s.delta)/s.lengthSquared, 0, 1)
		sample := s.start.add(s.delta.mul(t))
		delta := pos.sub(sample)
		if distance := delta.dot(delta); distance < best {
			best = distance
			edge = j == 0 || j == count-1
			near = projection{
				point: sample, tangent: s.tangent, offset: delta.dot(s.tangent.right()),
				progress: (float64(i) + t) / float64(len(c.segments)),
				height:   s.height + s.rise*t, slope: s.slope, segment: i,
			}
		}
	}
	if previous >= 0 && (edge || best > 144) {
		return c.nearest(pos)
	}
	if near.progress >= 1 {
		near.progress = 0
	}
	return near
}
