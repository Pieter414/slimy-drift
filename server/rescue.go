package main

import "math"

// One rope per pair, with no targets chosen by the client. The hook catches
// a stalled or sliding car on the same deck, never someone in the valley.
func (r *race) attachTow(source *racer) bool {
	if r.mods&towAssist == 0 || r.phase != "racing" || source.finishMS != 0 || source.air > 0 || source.protect > 0 {
		return false
	}
	if source.Tow != 0 {
		source.Tow, source.Towing = 0, 0
		return true
	}
	var target *racer
	best := 14.
	for _, d := range r.order {
		if d == source || !d.active() || d.finishMS != 0 || d.Tow != 0 || d.air > 0 || d.protect > 0 || math.Abs(d.y-source.y) > 3.5 {
			continue
		}
		if !d.offroad && d.stun == 0 && d.vel.length() > 3 {
			continue
		}
		gap := d.pos.sub(source.pos).length()
		if gap < best {
			best, target = gap, d
		}
	}
	if target == nil {
		return false
	}
	target.Tow, target.Towing = source.seat.id, 240
	return true
}

func (r *race) tow(d *racer) {
	if d.Tow == 0 {
		return
	}
	a := r.cars[d.Tow-1]
	if a == nil || !d.active() || !a.active() || d.finishMS != 0 || a.finishMS != 0 ||
		d.fall > 0 || a.fall > 0 || d.Towing <= 1 || math.Abs(a.y-d.y) > 5 || a.Tow != 0 {
		d.Tow, d.Towing = 0, 0
		return
	}
	d.Towing--
	diff := a.pos.sub(d.pos)
	gap := diff.length()
	if gap > 22 {
		d.Tow, d.Towing = 0, 0
		return
	}
	if gap <= 3.8 {
		return
	}
	dir := diff.mul(1 / gap)
	force := clamp(5*(gap-3.8)+1.8*a.vel.sub(d.vel).dot(dir), 0, 20)
	d.vel = d.vel.add(dir.mul(dt * force / max(.7, d.mass)))
}
