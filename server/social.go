package main

import "slices"

// This deliberately includes no driver names, license cards, tokens, private
// courses or other player data. A room is unlisted unless a host opts in.
type listing struct {
	Code     string `json:"code"`
	Track    string `json:"track"`
	Mode     string `json:"mode"`
	Laps     int    `json:"laps"`
	Occupied int    `json:"occupied"`
	Capacity int    `json:"capacity"`
	Adaptive bool   `json:"adaptive"`
	Options
}

func (l *lobby) directory() event {
	result := event{Type: "rooms", Region: l.region}
	for _, r := range l.rooms {
		if !r.listed || r.race != nil || r.host == 0 || r.occupancy() >= r.capacity(r.mode) {
			continue
		}
		name := r.track
		if r.workshop != nil && r.workshop.forward.ID == r.track {
			name = "workshop"
		}
		result.Rooms = append(result.Rooms, listing{Code: r.code, Track: name, Laps: r.laps, Mode: r.mode, Occupied: r.occupancy(), Capacity: r.capacity(r.mode), Adaptive: r.adaptive, Options: r.options})
		if len(result.Rooms) == 32 {
			break
		}
	}
	return result
}

// A single revision-bound command restores a host's favorite setup. Never
// include listing consent, membership, readiness or a private invite in it.
func (r *room) applyPreset(cmd command) string {
	if cmd.Mode != classic && cmd.Mode != pairs && cmd.Mode != trios && !guided(cmd.Mode) {
		return "invalid_crew"
	}
	if r.occupancy() > r.capacity(cmd.Mode) {
		return "too_many_players"
	}
	if (tracks[cmd.Track] == nil && cmd.workshop == nil) || cmd.Laps < 1 || cmd.Laps > 5 {
		return "invalid_track"
	}
	next, reason := r.parseOptions(cmd, cmd.Mode)
	if reason != "" {
		return reason
	}
	if len(cmd.Schedule) > 0 && cmd.Schedule[0] != cmd.Track {
		return "invalid_options"
	}
	if r.mode != cmd.Mode {
		r.mode = cmd.Mode
		r.regroup()
	}
	r.adaptive = *cmd.Adaptive
	if r.track != cmd.Track {
		r.track, r.workshop = cmd.Track, cmd.workshop
	}
	r.options = next
	r.schedule = slices.Clone(cmd.Schedule)
	r.playlist = slices.Clone(cmd.Playlist)
	r.restartCup()
	r.laps = max(cmd.Laps, r.minimumLaps())
	r.clearVotes()
	r.revision++
	r.unready(0)
	r.snapshot()
	return ""
}
