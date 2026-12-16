package main

import "time"

// One ephemeral sheet per room. The code is a bounded blueprint, never
// arbitrary text or meshes. An unfinished drawing can be synchronized but
// cannot change the selected circuit until a host stages a validated test.
type drawing struct {
	Revision int    `json:"revision"`
	Author   int    `json:"author"`
	Track    string `json:"track"`
}

func workshopCommand(cmd *command) bool {
	switch cmd.Cue {
	case "open", "change":
		plan, _ := decodeWorkshop(cmd.Track)
		return plan != nil && (*cmd.Revision == 0) == (cmd.Cue == "open")
	case "test":
		// An unfinished drawing is a recoverable layout error. Keep the
		// room open and report invalid_track through editTrack.
		plan, _ := decodeWorkshop(cmd.Track)
		if plan == nil || *cmd.Revision == 0 {
			return false
		}
		cmd.workshop = parseWorkshop(cmd.Track)
		return true
	case "close":
		return cmd.Track == "" && *cmd.Revision != 0
	}
	return false
}

func (r *room) editTrack(s *seat, cmd command, now time.Time) string {
	if r.race != nil || s.watching() || s.practicing() || s.ready || s.loading {
		return "wrong_phase"
	}
	if cmd.Cue != "change" && r.host != s.id {
		return "host_only"
	}
	// Compare the revision before accepting a new drawing. A client losing
	// this race receives the current sheet and can merge non-overlapping edits.
	if (r.sheet == nil && cmd.Cue != "open") || (r.sheet != nil && r.sheet.Revision != *cmd.Revision) {
		s.owner.send(event{Type: "sheet", Cue: "stale", Sheet: r.sheet}.encode())
		return ""
	}
	if now.Before(r.nextEdit) && cmd.Cue == "change" {
		s.owner.send(event{Type: "sheet", Cue: "busy", Sheet: r.sheet}.encode())
		return ""
	}
	switch cmd.Cue {
	case "close":
		r.sheet = nil
		r.snapshot()
	case "open", "change":
		r.editVersion = r.editVersion%2147483646 + 1
		r.sheet = &drawing{r.editVersion, s.id, cmd.Track}
		if cmd.Cue == "open" {
			r.snapshot()
		} else {
			// One short broadcast for a drag. Never reset readiness or
			// push the full roster on every pointer movement.
			r.nextEdit = now.Add(90 * time.Millisecond)
			r.broadcast(event{Type: "sheet", Cue: "change", Sheet: r.sheet})
		}
	case "test":
		if cmd.workshop == nil || cmd.Track != r.sheet.Track {
			return "invalid_track"
		}
		if len(r.schedule) > 0 {
			return "workshop_schedule"
		}
		if r.practice != nil && r.track != cmd.Track {
			return "workshop_pit"
		}
		if r.track != cmd.Track {
			r.track, r.workshop = cmd.Track, cmd.workshop
			r.clearVotes()
			r.revision++
			r.unready(0)
		}
		r.snapshot()
		// The practice opt-in lives on each client. Never move a driver
		// reading the lobby into a test without their own practice command.
		r.broadcast(event{Type: "sheet", Cue: "test", Sheet: r.sheet})
	default:
		return "invalid_message"
	}
	return ""
}
