package main

import "math"

const (
	herdForce    = 1 << 45
	trafficForce = 1 << 46
	fridgeForce  = 1 << 47
	encounters   = breakawayRoad | bridgeForce | herdForce | trafficForce | fridgeForce
)

type crossing struct{ index, zone int }

// Use the safe stretches already reserved by the track builder rather than
// cutting a gap in a launch, landing, checkpoint, shortcut or start grid.
// Compute in the shared physical orientation on two-way courses.
func (c *circuit) prepareCrossings() {
	n := len(c.patches)
	c.incidentSpans = make([]crossing, n)
	for i := 0; i < n; {
		zone := int(c.patches[i])
		if zone == 0 {
			i++
			continue
		}
		end := i + 1
		for end < n && int(c.patches[end]) == zone {
			end++
		}
		mid := (i + end) / 2
		if c.bidirectional && c.backwards {
			mid = (i + end + 1) / 2
		}
		for k := mid - 2; k < mid+2; k++ {
			c.incidentSpans[k] = crossing{mid, zone}
		}
		i = end
	}
}

func (h crossing) broken(elapsed, mods int) bool {
	return mods&bridgeForce != 0 || (mods&breakawayRoad != 0 && elapsed >= 300 && (elapsed+h.zone*139)%900 >= 750)
}

func (b *body) crossingContact(c *circuit, near projection) bool {
	if near.segment >= len(c.incidentSpans) {
		return false
	}
	h := c.incidentSpans[near.segment]
	if h.zone == 0 {
		return false
	}
	if h.broken(b.elapsed, b.mods) && math.Abs(near.offset) <= c.HalfWidth {
		b.beginFall(near.offset)
		return true
	}
	if b.protect > 0 || b.air > 0 || b.stun > 0 || b.mods&(herdForce|trafficForce|fridgeForce) == 0 {
		return false
	}
	base := c.segments[h.index]
	if c.bidirectional && c.backwards {
		base.tangent = c.segments[h.index-1].tangent.mul(-1)
	}
	p := b.pos.sub(base.start)
	x, z := p.dot(base.tangent.right()), p.dot(base.tangent)
	if math.Abs(z) > 2.8 {
		return false
	}
	age := (b.elapsed + 37*h.zone) % 180
	phase := float64(age) / 180
	dir := 1.
	if h.zone%2 == 0 {
		dir = -1
	}
	radius := 2.1
	count := 3
	center := (phase-.5)*46 + 6
	if b.mods&fridgeForce != 0 {
		if age < 66 || age >= 145 {
			return false
		}
		center, radius, count = 1.8, 1.65, 1
	} else if b.mods&herdForce != 0 {
		center = (phase-.5)*40 + 3
		count = 2
	}
	for i := range count {
		location := dir * (center - 6*float64(i))
		if math.Abs(x-location) < radius+.7*(b.scale()-1) {
			if b.mods&fridgeForce != 0 {
				dir = math.Copysign(1, x-location)
				b.air, b.vy = dt, 5.8
			}
			b.vel = b.vel.mul(.55).add(base.tangent.right().mul(dir * 9))
			b.impact(.76, -dir*3.2, .38)
			return b.air > 0
		}
	}
	return false
}
