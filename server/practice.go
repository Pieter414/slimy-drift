package main

// A room can warm up on the selected course without locking the roster.
// Each practicing seat gets an independent car, including co-drivers.
// The real race always starts with a fresh simulation and input sequences.
func (s *seat) practicing() bool {
	return s.room.practice != nil && s.room.practice.cars[s.id-1] != nil
}

func (r *room) freeDrive(s *seat) string {
	if s.practicing() {
		return ""
	}
	if r.practice == nil {
		track := r.course(r.options.Mods&reverseCircuit != 0)
		if track == nil {
			return "invalid_track"
		}
		r.practice = &race{track: track, practice: true, phase: "racing", tick: greenTick,
			laps: 5, deadlineMS: 5 * lapTimeMS, mods: r.options.Mods & reverseCircuit}
	}
	run := r.practice
	if len(run.order) >= maxCars {
		return "practice_full"
	}
	s.ready, s.loading = false, false
	// Protect rolling traffic when someone drops into an occupied grid box.
	d := run.addCar(s, len(run.order)+1)
	d.protect = 1.25
	p := &run.drivers[s.id-1]
	*p = driver{seat: s, mask: allActions}
	d.crew = []*driver{p}
	r.snapshot()
	return ""
}

func (r *room) pit(s *seat) {
	if !s.practicing() {
		return
	}
	run := r.practice
	d := run.cars[s.id-1]
	run.cars[s.id-1] = nil
	run.drivers[s.id-1] = driver{}
	run.order = append(run.order[:d.slot], run.order[d.slot+1:]...)
	for i, car := range run.order {
		car.slot = i
	}
	if len(run.order) == 0 {
		r.practice = nil
	}
}

func (r *room) practiceBroadcast(e event) {
	data := e.encode()
	for _, d := range r.practice.order {
		if p := d.seat.owner; p != nil {
			p.send(data)
		}
	}
}

func (r *room) practiceSnapshot() {
	e := r.practice.snapshot()
	e.Type = "practice"
	// No countdown or forced result. Five laps wrap back to the first
	// checkpoint. Keep the session clock bounded on a long-lived lobby.
	e.TimeMS %= 5 * lapTimeMS
	e.RemainingMS = 5 * lapTimeMS
	r.practiceBroadcast(e)
}

func (r *room) practiceDrive(s *seat, cmd command) {
	if !s.practicing() {
		return
	}
	run := r.practice
	p := &run.drivers[s.id-1]
	d := run.cars[s.id-1]
	switch cmd.Type {
	case "horn":
		if run.tick >= p.nextHorn {
			p.nextHorn = run.tick + hornCooldown
			r.practiceBroadcast(event{Type: "horn", ID: s.id})
		}
	case "reset":
		run.reset(d)
	case "input":
		if cmd.Seq > p.seq {
			p.seq, p.lastInput = cmd.Seq, run.tick
			p.tune = cmd.Tune
			p.input = controls{*cmd.Throttle, *cmd.Steer, *cmd.Handbrake}
		}
	}
}
