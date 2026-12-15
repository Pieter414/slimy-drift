package main

import (
	"fmt"
	"math"
)

type shortcut struct {
	From, To int
}

type hazard struct {
	Kind                 string
	Index, Period, Phase int
	mirrored             bool
}

const shortcutWidth = 1.8 // metres either side, no grass shoulder

// These fields come from the embedded circuit generator. Custom tracks
// contain only validated editor geometry, never arbitrary hazard scripts.
func (c *circuit) checkFeatures() {
	n := len(c.segments)
	for _, route := range c.Shortcuts {
		if route.From < 0 || route.To >= n || route.To <= route.From+1 ||
			route.From/(n/gateCount) != route.To/(n/gateCount) ||
			c.segments[route.To].start.sub(c.segments[route.From].start).length() < 1 ||
			math.Abs(c.segments[route.To].height-c.segments[route.From].height) > .01 {
			panic(fmt.Sprintf("invalid shortcut on %s", c.ID))
		}
	}
	for _, h := range c.Hazards {
		switch h.Kind {
		case "train", "traffic", "rotor", "rock", "bridge", "crumble":
		default:
			panic(fmt.Sprintf("unknown hazard on %s", c.ID))
		}
		if h.Index < 2 || h.Index+4 >= n || h.Period < 1 || h.Phase < 0 {
			panic(fmt.Sprintf("invalid hazard on %s", c.ID))
		}
	}
}

// A shortcut is a straight, very narrow bridge across one corner. It
// interpolates progress through the same checkpoint leg as the main road.
// Pick the closer centerline where the roads overlap. Waiting until the
// shoulder would make a driver jump several places at the shortcut entry.
func (c *circuit) roadProject(pos vec, previous float64) projection {
	near := c.project(pos, previous)
	if len(c.Shortcuts) == 0 {
		return near
	}
	n := float64(len(c.segments))
	for _, route := range c.Shortcuts {
		if previous >= 0 && (previous*n < float64(route.From-4) || previous*n > float64(route.To+4)) {
			continue
		}
		start := c.segments[route.From]
		line := c.segments[route.To].start.sub(start.start)
		t := pos.sub(start.start).dot(line) / line.dot(line)
		if t <= 0 || t >= 1 {
			continue
		}
		point := start.start.add(line.mul(t))
		delta := pos.sub(point)
		roadDelta := pos.sub(near.point)
		if delta.dot(delta) > shortcutWidth*shortcutWidth || delta.dot(delta) >= roadDelta.dot(roadDelta) {
			continue
		}
		tangent := line.mul(1 / line.length())
		index := float64(route.From) + float64(route.To-route.From)*t
		return projection{point: point, tangent: tangent, offset: delta.dot(tangent.right()),
			progress: index / n, height: start.height, segment: int(index), shortcut: true}
	}
	return near
}

func (h hazard) clock(elapsed int) float64 {
	return float64((max(0, elapsed)+h.Phase)%h.Period) / float64(h.Period)
}

// Test a moving obstacle on its own road section. The same XZ coordinates
// can belong to an overpass or another route through an intersection.
func (b *body) hazardContact(c *circuit, near projection, along float64) bool {
	for _, h := range c.Hazards {
		if near.segment < h.Index-2 || near.segment > h.Index+4 {
			continue
		}
		clock := h.clock(b.elapsed)
		if h.Kind == "bridge" || h.Kind == "crumble" {
			if b.bridge(c, near, along, h.Index, clock) {
				return true
			}
			continue
		}
		if b.air > 0 || b.protect > 0 {
			continue
		}
		base := c.segments[h.Index]
		if h.mirrored {
			// Project into the same world-space crossing frame both ways.
			base.tangent = c.segments[h.Index-1].tangent.mul(-1)
		}
		relative := b.pos.sub(base.start)
		forward := base.tangent.dot(relative)
		if math.Abs(forward) > 3 {
			continue
		}
		side := base.tangent.right().dot(relative)
		center, direction, radius := (clock-.5)*40, 1., 2.
		count := 1
		switch h.Kind {
		case "train", "traffic":
			count = 3
			center += 6 // Track the middle carriage so both ends clear the shoulder.
		case "rotor":
			center = 4.5 * math.Cos(clock*2*math.Pi)
			radius = 1.9
			if clock < .5 {
				direction = -1
			}
		}
		radius += (b.scale() - 1) * .7
		for i := range count {
			across := side - (center - float64(i*6))
			if forward*forward+across*across > radius*radius {
				continue
			}
			power := clamp(.36+math.Abs(along)*.025, .36, 1)
			b.vel = b.vel.mul(.62).add(base.tangent.right().mul(direction * (3 + 3*power)))
			b.impact(power, -direction*3.5*power, .15*power)
			break
		}
	}
	return false
}

// A warning ramp rises over the final two segments before an opening
// bridge. Fast cars can clear the missing four segments; a car stopped on
// the deck when it gives way drops regardless of its approach direction.
func (b *body) bridge(c *circuit, near projection, along float64, index int, clock float64) bool {
	if clock < .28 || clock >= .72 {
		return false
	}
	edge := c.segments[index]
	after := b.pos.sub(edge.start).dot(edge.tangent)
	before := b.lastPos.sub(edge.start).dot(edge.tangent)
	if b.air == 0 && math.Abs(near.offset) <= c.HalfWidth {
		if after >= 0 && before <= 0 && after > before && along >= 8 {
			b.air, b.y, b.vy = dt, edge.height+1, 8.6
			b.offroad = false
			b.pitch = math.Atan2(b.vy, along)
			return true
		}
		if after < 0 {
			length := edge.start.sub(c.segments[index-2].start).length()
			t := clamp(1+after/length, 0, 1)
			b.y, b.vy = near.height+t, along/length
			b.pitch = math.Atan(forward(b.yaw).dot(edge.tangent) / length)
			b.offroad = false
			return true
		}
	}
	if clock < .35 || clock >= .65 || after < 0 {
		return false
	}
	bank := c.segments[index+4]
	if b.air > 0 && b.hitBank(bank, bank.tangent, near.offset) {
		return true
	}
	if b.pos.sub(bank.start).dot(bank.tangent) >= 0 {
		return false
	}
	if b.air == 0 || b.y <= bank.height {
		b.beginFall(near.offset)
	} else {
		b.pitch = math.Atan2(b.vy, max(8., b.vel.length()))
	}
	return true
}
