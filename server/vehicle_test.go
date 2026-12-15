package main

import (
	"math"
	"testing"
)

func TestVehicleDamageAndService(t *testing.T) {
	track := tracks[defaultTrack]
	for _, mods := range []int{0, arcadeDamage, hardcoreDamage} {
		b := body{mods: mods}
		b.Streak = 190
		b.impact(.95, -4, .3)
		if b.Streak != 0 {
			t.Fatal("impact retained drift chain")
		}
		if mods == 0 {
			if b.VehicleState != (VehicleState{}) {
				t.Fatal("cosmetic hit changed handling")
			}
			continue
		}
		if b.Heat <= 0 || b.Pull >= 0 || b.Wear <= 0 || b.Roll >= 0 || b.air == 0 || b.Debris[0] != 1 {
			t.Fatalf("hard hit did not bend, heat, roll and lose bodywork: %+v", b.VehicleState)
		}
		if mods == arcadeDamage && (b.Flat != 3 || b.Lost != 0) || mods == hardcoreDamage && (b.Flat != 0 || b.Lost != 3) {
			t.Fatalf("incorrect wheel condition for %d: %+v", mods, b.VehicleState)
		}
		for range 47 {
			b.mechanics(cars[defaultCar], 0)
		}
		if b.Roll != 0 {
			t.Fatal("barrel roll did not stop")
		}
		d := racer{body: b}
		r := race{track: track, mods: mods}
		r.recover(&d)
		if d.Roll != 0 || d.Pit != 0 || d.Wear == 0 || d.Lost+d.Flat != 3 || d.Pull >= 0 {
			t.Fatal("checkpoint recovery must leave damage for the pit crew")
		}
		road := track.segments[0]
		d.pos = road.start.add(road.tangent.right().mul(track.HalfWidth + 1))
		d.vel = vec{2, 0}
		near := track.nearest(d.pos)
		d.repair(track, near)
		if d.Pit != 0 {
			t.Fatal("drive-by repair")
		}
		d.vel = vec{}
		for range pitTicks - 1 {
			d.surface(track, near)
		}
		if d.Pit != pitTicks-1 || d.Wear == 0 {
			t.Fatalf("pit did not require two seconds beside a checkpoint: %+v", d.VehicleState)
		}
		d.surface(track, near)
		if d.Pit != pitTicks || d.offroad || d.Flat+d.Lost != 0 || d.Heat+d.Temp+d.Wear+math.Abs(d.Pull) != 0 {
			t.Fatal("service pad left physical damage behind")
		}
		d.pos = road.start
		d.surface(track, track.nearest(d.pos))
		if d.Pit != 0 {
			t.Fatal("service continued in traffic")
		}
	}
}

func TestVehicleTransmissionAndTires(t *testing.T) {
	model := cars[defaultCar]
	b := body{}
	if b.torque(0, model.Speed) != 1 {
		t.Fatal("automatic should retain its original launch")
	}
	b.Tune = 1
	if b.torque(0, model.Speed) <= 1 || b.torque(model.Speed*.45, model.Speed) != 0 {
		t.Fatal("manual first gear needs launch torque and a working redline")
	}
	b.Tune = 5
	if b.torque(0, model.Speed) >= .5 || b.torque(model.Speed*.95, model.Speed) < .99 {
		t.Fatal("manual fifth gear needs full torque near top speed")
	}
	frontR, rearR := b.axleGrip(0, 1, 14, 0)
	frontF, rearF := b.axleGrip(1, 1, 14, 0)
	frontA, rearA := b.axleGrip(2, 1, 14, 0)
	if rearR >= frontR || frontF >= rearF || frontA != rearA || rearA <= rearR {
		t.Fatal("driven axles did not trade side grip for thrust")
	}
	b.mods = hardcoreDamage
	b.vel = vec{0, -model.Speed}
	b.drifting = 1
	for range 60 * 90 {
		b.heatAndWear(model, 1)
	}
	if b.Heat < 95 || b.Temp != 100 || b.Flat == 0 || b.Wear != 100 || b.torque(model.Speed*.95, model.Speed) >= .7 {
		t.Fatalf("sustained abuse should overheat, wear and puncture: %+v", b.VehicleState)
	}
	b.vel, b.drifting = vec{}, 0
	for range 60 * 10 {
		b.heatAndWear(model, 0)
	}
	if b.Temp > 60 || b.Heat >= 85 || b.Flat == 0 {
		t.Fatal("lifting off should cool the car but should not repair a puncture")
	}
}

func TestVehicleInteractions(t *testing.T) {
	a := body{mass: 1, vel: vec{0, -10}}
	b := body{mass: 2, pos: vec{4, 0}, vel: vec{0, -10}}
	magnet(&a, &b, magnetCars)
	if a.vel.x <= 0 || math.Abs(a.vel.x+b.vel.x*2) > 1e-7 {
		t.Fatal("attraction lost momentum")
	}
	magnet(&a, &b, repulsion)
	if a.vel.x >= 0 {
		t.Fatal("repulsion failed at close range")
	}
	a.vel = vec{}
	magnet(&a, &b, repulsion)
	if a.vel != (vec{}) {
		t.Fatal("stationary cars must be able to pit")
	}
	model := cars[defaultCar]
	owner := body{mods: looseCargo | slipperySlime, vel: vec{0, -15}}
	owner.elapsed = 150 + (int(math.Round(model.Mass*1000))*23)%270
	owner.mechanics(model, 1)
	if owner.Debris[0] != 2 || owner.Trail[5] != 108 {
		t.Fatal("cargo and slime missing")
	}
	chaser := body{vel: vec{0, -11}, y: 4}
	chaser.dodge(&owner)
	if chaser.Slime != 0 || owner.Debris[0] == 0 {
		t.Fatal("litter hit a car on a different road level")
	}
	chaser.y = 0
	chaser.dodge(&owner)
	if chaser.Slime != slipperyTicks || chaser.crash == 0 || owner.Debris[0] != 0 || chaser.vel.length() >= 11 {
		t.Fatal("crate or slime collision lost")
	}
	owner.vel = vec{}
	for range slipperyTicks {
		chaser.mechanics(model, 0)
		owner.mechanics(model, 0)
	}
	if chaser.Slime != 0 || owner.Trail[5] != 0 {
		t.Fatal("expired slicks still active")
	}
}

func TestVehicleSharedRoad(t *testing.T) {
	r, front, rear, bot := chaosTraffic(t, shrinkingRoad|doubleBack)
	front.gates = 2*gateCount + 1
	r.interactions()
	if rear.Narrow != 2 || front.Narrow != 2 || bot.Narrow != 2 || rear.laneWidth(r.track) >= r.track.HalfWidth {
		t.Fatal("every driver should share the leader's road width")
	}
	front.vel, front.yaw = vec{0, -16}, 0
	front.turnAround()
	if front.vel.z != 16 || forward(front.yaw).z < .999 || front.gates != 2*gateCount+1 || front.protect == 0 {
		t.Fatal("lap reversal lost speed, progress or contact grace")
	}
	track := *r.track
	track.ID, track.Hazards = "orbit", nil
	vertical := func(tick, mods int, hazards bool) float64 {
		b := approach(track.segments[6], 12)
		b.elapsed, b.mods, b.hazards, b.air = tick, mods, hazards, dt
		b.y += 10
		b.surface(&track, track.nearest(b.pos))
		return b.vy
	}
	if vertical(360, 0, true) <= vertical(359, 0, true) || vertical(720, 0, true) != vertical(360, 0, false) ||
		vertical(360, lowGravity, true) <= vertical(360, 0, true) {
		t.Fatal("orbital gravity cycle or modifier priority changed")
	}
}
