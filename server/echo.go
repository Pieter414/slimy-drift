package main

import "math"

// Sample at the same 10 Hz as the local replay tape. At most 18,000
// samples per car across all five laps. Rejoiners only need the four
// current poses. No client supplies historical positions or hit reports.
const echoPeriod = 6

type pose [4]float32
type lapHistory struct {
	laps    [5][]pose
	started int
	index   int
	drawn   [4][4]float64
	visible [][4]float64
}

func (h *lapHistory) sample(d *racer, tick int) {
	lap := min(4, max(0, d.gates-1)/gateCount)
	if h.index != lap {
		h.index = lap
		h.started = tick
	}
	if (tick-greenTick)%echoPeriod == 0 && tick-greenTick <= lapTimeMS*5*60/1000 {
		h.laps[lap] = append(h.laps[lap], pose{float32(d.pos.x), float32(d.y), float32(d.pos.z), float32(d.yaw)})
	}
}

func (h *lapHistory) echo(index, tick int) ([4]float64, vec, bool) {
	samples := h.laps[index]
	if len(samples) < 2 {
		return [4]float64{}, vec{}, false
	}
	elapsed := (tick - h.started) % (len(samples) * echoPeriod)
	step := elapsed / echoPeriod
	start := samples[step]
	end := samples[(step+1)%len(samples)]
	delta := vec{float64(end[0]) - float64(start[0]), float64(end[2]) - float64(start[2])}
	t := float64(elapsed%echoPeriod) / echoPeriod
	// A recovery or loop never sweeps across intervening traffic.
	if delta.dot(delta) > 64 || step+1 == len(samples) {
		t, delta = 0, vec{}
	}
	yaw := float64(start[3]) + t*(wrap(float64(end[3])-float64(start[3])+math.Pi, 2*math.Pi)-math.Pi)
	return [4]float64{
		rounded(float64(start[0]) + delta.x*t),
		rounded(float64(start[1]) + (float64(end[1])-float64(start[1]))*t),
		rounded(float64(start[2]) + delta.z*t), rounded(yaw),
	}, delta.mul(10), true
}

func (r *race) hauntedLaps() {
	for _, owner := range r.order {
		history := owner.haunt
		owner.Echoes = nil
		if owner.finishMS != 0 || history == nil {
			continue
		}
		history.sample(owner, r.tick)
		history.visible = history.drawn[:0]
		for i := 0; i < history.index; i++ {
			ghost, speed, ok := history.echo(i, r.tick)
			if !ok {
				continue
			}
			history.visible = append(history.visible, ghost)
			owner.Echoes = &history.visible
			p := vec{ghost[0], ghost[2]}
			for _, d := range r.order {
				gap := d.pos.sub(p)
				if d.finishMS != 0 || !d.active() || gap.dot(gap) > 49 || d.fall > 0 {
					continue
				}
				// Resolve against a fresh copy so one impact cannot
				// displace the ghost for another car in this tick.
				echo := body{pos: p, y: ghost[1], yaw: ghost[3], vel: speed, mass: owner.mass, capsule: owner.capsule, mods: r.mods}
				collide(&d.body, &echo)
			}
		}
	}
}
