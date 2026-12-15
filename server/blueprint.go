package main

// The client sends a bounded blueprint, never a mesh or simulation state.
// Keep the millimetre sampling in sync with client/game/blueprint.gd.
import (
	"encoding/hex"
	"math"
	"slices"
	"sort"
	"strings"
)

const workshopSteps = 24
const workshopDropMM = 4696

var rampWeights = [...]int{1, 3, 6, 9, 12, 15}

type pin struct{ x, y, z, jump int }
type blueprint struct {
	width   float64
	shifts  [7]int
	line    []pin
	lengths []int
	spans   [][3]int
	length  int
}

type workshopPair struct {
	forward, reverse *circuit
}

func parseWorkshop(id string) *workshopPair {
	if len(id) < 45 || len(id) > 129 || (len(id)-21)%6 != 0 || !strings.HasPrefix(id, "SD6") {
		return nil
	}
	b, err := hex.DecodeString(id[3:])
	if err != nil || hex.EncodeToString(b) != id[3:] || b[0] >= 9 {
		return nil
	}
	check := byte(61)
	for _, c := range b[:len(b)-1] {
		check = check*31 + c
	}
	if b[len(b)-1] != check {
		return nil
	}
	plan := blueprint{width: [3]float64{4.6, 5.5, 6.4}[b[0]/3]}
	for i := range 7 {
		if b[i+1] > 8 {
			return nil
		}
		plan.shifts[i] = int(b[i+1]) - 4
	}
	pins := []pin{{y: 12}, {z: -56, y: 12}}
	for i := 8; i < len(b)-1; i += 3 {
		p := pin{(int(b[i]) - 64) * 4, int(b[i+2] & 63), (int(b[i+1]) - 64) * 4, int(b[i+2] >> 6)}
		if p.x < -220 || p.x > 220 || p.z < -220 || p.z > 220 || p.y < 6 || p.y > 48 || p.jump > 2 {
			return nil
		}
		pins = append(pins, p)
	}
	pins = append(pins, pin{z: 56, y: 12}, pins[0])
	if !plan.sample(pins) {
		return nil
	}
	f := plan.build(id, false)
	r := plan.build(id, true)
	if f == nil || r == nil {
		return nil
	}
	pairDirections(f, r)
	return &workshopPair{f, r}
}

// Use 64 bits even on a 32-bit host. All divisions round towards zero.
func spline(a, b, c, d, step int) int {
	const u = workshopSteps
	term := 2*b*u*u*u + (-a+c)*step*u*u + (2*a-5*b+4*c-d)*step*step*u + (-a+3*b-3*c+d)*step*step*step
	return int(int64(term) * 1000 / (2 * u * u * u))
}

func (p *blueprint) sample(pins []pin) bool {
	for i := 1; i < len(pins); i++ {
		b, c := pins[i-1], pins[i]
		a, d := pin{z: 56, y: 12}, pin{z: -56, y: 12}
		if i >= 2 {
			a = pins[i-2]
		}
		if i+1 < len(pins) {
			d = pins[i+1]
		}
		switch i {
		case 1:
			d = pin{z: -112, y: 12}
		case len(pins) - 1:
			a = pin{z: 112, y: 12}
		case 2:
			a = pin{x: c.x, y: c.y, z: c.z + 112}
		case len(pins) - 2:
			d = pin{x: b.x, y: b.y, z: b.z - 112}
		}
		if (b.x-c.x)*(b.x-c.x)+(b.z-c.z)*(b.z-c.z) < 32*32 {
			return false
		}
		start := p.length
		for step := 0; step <= workshopSteps; step++ {
			if i != 1 && step == 0 {
				continue
			}
			q := pin{x: spline(a.x, b.x, c.x, d.x, step), y: spline(a.y, b.y, c.y, d.y, step), z: spline(a.z, b.z, c.z, d.z, step)}
			if len(p.line) > 0 {
				prev := p.line[len(p.line)-1]
				dx, dz := float64(q.x-prev.x), float64(q.z-prev.z)
				span := int(math.Round(math.Sqrt(dx*dx + dz*dz)))
				if span < 100 || 2*max(q.y-prev.y, prev.y-q.y) > span {
					return false
				}
				p.length += span
			}
			p.line = append(p.line, q)
			p.lengths = append(p.lengths, p.length)
		}
		if b.jump != 0 {
			p.spans = append(p.spans, [3]int{start, p.length, b.jump})
		}
	}
	return p.length >= 350000 && p.length <= 2100000
}

func (p *blueprint) at(distance int) [3]float64 {
	j := max(1, sort.SearchInts(p.lengths, distance))
	left, right := p.line[j-1], p.line[j]
	lerp := func(a, b int) float64 {
		mm := int64(a) + int64(b-a)*int64(distance-p.lengths[j-1])/int64(p.lengths[j]-p.lengths[j-1])
		return float64(mm) * .001
	}
	return [3]float64{lerp(left.x, right.x), lerp(left.y, right.y), lerp(left.z, right.z)}
}

// A low-speed launch needs about a second above the landing. Anchor the
// lip to the far bank, ease into the climb and reject grades above 50%.
// A rejected candidate must not change the next candidate's approach.
func raiseWorkshopRamp(points [][3]float64, lip, bank int) bool {
	start := lip - len(rampWeights)
	base := int(math.Round(points[start][1] * 1000))
	landing := int(math.Round(points[bank][1] * 1000))
	rise := landing + workshopDropMM - base
	if rise <= 0 || math.Abs(math.Round(points[lip][1]*1000)-float64(landing)) > 2000 {
		return false
	}
	heights := [len(rampWeights) + 1]int{base}
	for j, weight := range rampWeights {
		a, b := points[start+j], points[start+j+1]
		dx := int(math.Round((b[0] - a[0]) * 1000))
		dz := int(math.Round((b[2] - a[2]) * 1000))
		heights[j+1] = base + (rise*weight+7)/15
		dy := heights[j+1] - heights[j]
		if 4*dy*dy > dx*dx+dz*dz {
			return false
		}
	}
	for j := 1; j < len(heights); j++ {
		points[start+j][1] = float64(heights[j]) * .001
	}
	for j := lip + 1; j < bank; j++ {
		points[j][1] = points[bank][1]
	}
	return true
}

// Both edges of each paved quad must project forward onto the endpoint
// tangents. Use integer millimeters and 1 cm of clearance as in blueprint.gd.
func edgesAdvance(prev, a, b, after [3]float64, widthMM int64) bool {
	delta := func(a, b [3]float64) (int64, int64) {
		return int64(math.Round((b[0] - a[0]) * 1000)), int64(math.Round((b[2] - a[2]) * 1000))
	}
	dx, dz := delta(a, b)
	ax, az := delta(prev, b)
	bx, bz := delta(a, after)
	cross := ax*bz - az*bx
	offset := (widthMM + 10) * max(cross, -cross)
	return (dx*ax+dz*az)*int64(math.Round(math.Sqrt(float64(bx*bx+bz*bz)))) > offset &&
		(dx*bx+dz*bz)*int64(math.Round(math.Sqrt(float64(ax*ax+az*az)))) > offset
}

func (p *blueprint) build(id string, reverse bool) *circuit {
	section := (p.length + 10000) / 20000
	count := section * 8
	path := circuit{ID: id, HalfWidth: p.width, Points: make([][3]float64, count)}
	lengths := make([]int, count)
	gates := [9]int{8: p.length}
	for i, s := range p.shifts {
		if reverse {
			s = -p.shifts[6-i]
		}
		gates[i+1] = p.length*(i+1)/8 + s*2000
	}
	type cell struct{ x, z int }
	cells := make(map[cell][]int)
	for i := range count {
		g := i / section
		d := gates[g] + (gates[g+1]-gates[g])*(i%section)/section
		lengths[i] = d
		if reverse {
			d = p.length - d
		}
		q := p.at(d)
		if i > 0 && path.Points[i-1][0] == q[0] && path.Points[i-1][2] == q[2] {
			return nil
		}
		key := cell{int(math.Floor(q[0] / 16)), int(math.Floor(q[2] / 16))}
		for x := key.x - 1; x <= key.x+1; x++ {
			for z := key.z - 1; z <= key.z+1; z++ {
				for _, j := range cells[cell{x, z}] {
					a := path.Points[j]
					dx, dz := float64(float32(q[0])-float32(a[0])), float64(float32(q[2])-float32(a[2]))
					if min(i-j, count-(i-j)) >= 10 && float32(dx*dx)+float32(dz*dz) < 225 {
						return nil
					}
				}
			}
		}
		cells[key] = append(cells[key], i)
		path.Points[i] = q
	}
	// Content supplied by a player must meet catalog preconditions, even
	// for an adversarial bend that doubles back within a single sample.
	widthMM := int64(math.Round(p.width * 1000))
	for i, a := range path.Points {
		b := path.Points[(i+1)%count]
		if math.Hypot(a[0]-b[0], a[2]-b[2]) < 1 ||
			!edgesAdvance(path.Points[(i+count-1)%count], a, b, path.Points[(i+2)%count], widthMM) {
			return nil
		}
	}
	for _, span := range p.spans {
		first, last := span[0], span[1]
		if reverse {
			first, last = p.length-last, p.length-first
		}
		gap := 4
		if span[2] == 2 {
			gap = 6
		}
		middle := sort.SearchInts(lengths, (first+last)/2) - gap/2
		best := -1
		for distance := 0; distance < 22 && best < 0; distance++ {
			for _, sign := range []int{1, -1} {
				lip := middle + distance*sign
				if lip < 15 || lip+gap+13 >= count || lengths[lip] < first+29000 || lengths[lip+gap] > last-23000 ||
					lip%section < 10 || lip%section+gap+6 >= section ||
					!raiseWorkshopRamp(path.Points, lip, lip+gap) {
					continue
				}
				best = lip
				break
			}
		}
		if best < 0 {
			return nil
		}
		path.RampStarts = append(path.RampStarts, best-len(rampWeights))
		path.Ramps = append(path.Ramps, best)
		path.Landings = append(path.Landings, best+gap)
	}
	if reverse {
		slices.Reverse(path.RampStarts)
		slices.Reverse(path.Ramps)
		slices.Reverse(path.Landings)
	}
	return circuits([]circuit{path})[id]
}

func (r *room) course(reverse bool) *circuit {
	if r.workshop != nil && r.workshop.forward.ID == r.track {
		if reverse {
			return r.workshop.reverse
		}
		return r.workshop.forward
	}
	if reverse {
		return reverseTracks[r.track]
	}
	return tracks[r.track]
}
