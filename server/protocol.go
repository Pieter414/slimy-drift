package main

import (
	"bytes"
	"encoding/json"
	"io"
	"strings"
	"unicode"
	"unicode/utf8"
)

const (
	version      = 6
	codeAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	codeLength   = 6
	maxCars      = 10
	maxPlayers   = 2 * maxCars
	maxBots      = maxCars - 1 // At least one human team.
	maxPaint     = 8
	maxStyle     = (1 << 30) - 1
)

// Clients send intentions. Neither identity nor room state is writable.
type command struct {
	Channel     *int          `json:"channel"`
	Mutes       uint32        `json:"mutes"`
	workshop    *workshopPair // precomputed outside the room lock
	Version     int           `json:"v"`
	Type        string        `json:"type"`
	Name        string        `json:"name"`
	Code        string        `json:"code"`
	Token       string        `json:"token"`
	Ready       *bool         `json:"ready"`
	Car         string        `json:"car"`
	Paint       *int          `json:"paint"`
	Card        *licenseCard  `json:"card"`
	Style       *int          `json:"style"`
	Watch       *bool         `json:"watch"`
	Track       string        `json:"track"`
	Laps        int           `json:"laps"`
	Mode        string        `json:"mode"`
	Adaptive    *bool         `json:"adaptive"`
	Bots        *int          `json:"bots"`
	Level       *int          `json:"level"`
	Rounds      *int          `json:"rounds"`
	Mods        *int          `json:"mods"`
	Swap        *bool         `json:"swap"`
	Schedule    []string      `json:"schedule"`
	Cue         string        `json:"cue"`
	Revision    *int          `json:"revision"`
	Assignments []assignment  `json:"assignments"`
	Seq         int           `json:"seq"`
	Throttle    *float64      `json:"throttle"`
	Steer       *float64      `json:"steer"`
	Handbrake   *bool         `json:"handbrake"`
}

type licenseCard struct {
	Title int `json:"title"`
	Color int `json:"color"`
	Races int `json:"races"`
	Wins  int `json:"wins"`
	Rams  int `json:"rams"`
}

func (c *licenseCard) valid() bool {
	return c == nil || (c.Title >= 0 && c.Title < 8 && c.Color >= 0 && c.Color < 5 && c.Races >= 0 && c.Races <= 9999999 && c.Wins >= 0 && c.Wins <= c.Races && c.Rams >= 0 && c.Rams <= 9999999)
}

type assignment struct {
	ID       int `json:"id"`
	Team     int `json:"team"`
	Controls int `json:"controls"`
}

// Embedded only in room snapshots. Zero revision and adaptive=false must
// be explicit without adding either field to unrelated messages.
type RoomRules struct {
	Mode     string `json:"mode"`
	Adaptive bool   `json:"adaptive"`
	Revision int    `json:"revision"`
	Options
	Round     int          `json:"round"`
	Schedule  []string     `json:"schedule,omitempty"`
	Played    []string     `json:"played,omitempty"`
	Standings []standing   `json:"standings,omitempty"`
	Grid      []botInfo    `json:"grid,omitempty"`
	Watchers  []playerInfo `json:"watchers,omitempty"`
}

// Keep the public player fields separate from server-only session data.
type playerInfo struct {
	Practice bool `json:"practice,omitempty"`
	assignment
	Name   string       `json:"name"`
	Ready  bool         `json:"ready"`
	Online bool         `json:"online"`
	Car    string       `json:"car"`
	Paint  int          `json:"paint"`
	Style  int          `json:"style"`
	Card   *licenseCard `json:"card,omitempty"`
	Vote   string       `json:"vote,omitempty"`
}

type linkSample struct {
	ID int `json:"id"`
	MS int `json:"ms"`
}

type event struct {
	Links    []linkSample `json:"links,omitempty"`
	Version  int          `json:"v"`
	Type     string       `json:"type"`
	ID       int          `json:"id,omitempty"`
	Seq      int          `json:"seq,omitempty"`
	Token    string       `json:"token,omitempty"`
	Code     string       `json:"code,omitempty"`
	Capacity int          `json:"capacity,omitempty"`
	Players  []playerInfo `json:"players,omitempty"`
	Host     int          `json:"host,omitempty"`
	Track    string       `json:"track,omitempty"`
	Laps     int          `json:"laps,omitempty"`
	Phase    string       `json:"phase,omitempty"`
	Cue      string       `json:"cue,omitempty"`
	*RoomRules
	*RaceFrame
}

func (e event) encode() []byte {
	e.Version = version
	data, err := json.Marshal(e)
	if err != nil {
		panic(err) // The fixed event schema only contains JSON primitives.
	}
	return data
}

func decode(data []byte) (command, string) {
	var cmd command
	d := json.NewDecoder(bytes.NewReader(data))
	d.DisallowUnknownFields()
	if !utf8.Valid(data) || d.Decode(&cmd) != nil || d.Decode(new(any)) != io.EOF {
		return cmd, "invalid_message"
	}
	if cmd.Version != version {
		return cmd, "version_mismatch"
	}
	opening := cmd.Type == "create" || cmd.Type == "join"
	revisioned := cmd.Type == "rules" || cmd.Type == "crew" || cmd.Type == "options" ||
		cmd.Type == "roll" || cmd.Type == "tally" || cmd.Type == "restart"
	if (cmd.Type != "join" && (cmd.Code != "" || cmd.Watch != nil)) ||
		(!opening && cmd.Name != "") ||
		(!opening && cmd.Type != "car" && (cmd.Car != "" || cmd.Paint != nil || cmd.Style != nil || cmd.Card != nil)) ||
		!cmd.Card.valid() ||
		(cmd.Type != "settings" && cmd.Type != "ready" && (cmd.Laps != 0 || (cmd.Type != "vote" && cmd.Track != ""))) ||
		(cmd.Type != "rules" && (cmd.Mode != "" || cmd.Adaptive != nil)) ||
		(cmd.Type != "options" && (cmd.Schedule != nil || cmd.Bots != nil || cmd.Level != nil || cmd.Rounds != nil || cmd.Mods != nil || cmd.Swap != nil)) ||
		(cmd.Type != "call" && cmd.Cue != "") ||
		(cmd.Type != "voice" && (cmd.Channel != nil || cmd.Mutes != 0)) ||
		(cmd.Type != "crew" && cmd.Assignments != nil) ||
		(cmd.Type != "ready" && revisioned != (cmd.Revision != nil)) ||
		(cmd.Type != "input" && cmd.Type != "ping" && cmd.Seq != 0) ||
		(cmd.Type != "input" && (cmd.Throttle != nil || cmd.Steer != nil || cmd.Handbrake != nil)) ||
		(cmd.Type != "resume" && cmd.Token != "") ||
		(cmd.Type != "ready" && cmd.Ready != nil) {
		return cmd, "invalid_message"
	}
	if cmd.Revision != nil && (*cmd.Revision < 0 || *cmd.Revision > 2147483647) {
		return cmd, "invalid_message"
	}
	switch cmd.Type {
	case "create", "join":
		cmd.Name = strings.TrimSpace(cmd.Name)
		if cmd.Name == "" || utf8.RuneCountInString(cmd.Name) > 16 ||
			strings.IndexFunc(cmd.Name, func(r rune) bool { return !unicode.IsPrint(r) }) >= 0 {
			return cmd, "invalid_name"
		}
		if cmd.Type == "join" {
			cmd.Code = strings.ToUpper(strings.TrimSpace(cmd.Code))
			if len(cmd.Code) != codeLength || strings.Trim(cmd.Code, codeAlphabet) != "" {
				return cmd, "invalid_code"
			}
		}
	case "settings":
		if tracks[cmd.Track] == nil {
			cmd.workshop = parseWorkshop(cmd.Track)
		}
	case "ready":
		if cmd.Ready == nil {
			return cmd, "invalid_message"
		}
	case "rules":
		if cmd.Adaptive == nil {
			return cmd, "invalid_message"
		}
	case "call":
		if cmd.Cue != "left" && cmd.Cue != "right" && cmd.Cue != "go" && cmd.Cue != "brake" {
			return cmd, "invalid_message"
		}
	case "options":
		if cmd.Bots == nil || cmd.Rounds == nil || cmd.Mods == nil || cmd.Swap == nil {
			return cmd, "invalid_message"
		}
	case "voice":
		if cmd.Channel == nil || *cmd.Channel < 0 || *cmd.Channel > 2 || cmd.Mutes >= (1<<maxPlayers) {
			return command{}, "invalid_message"
		}
	case "ping", "input":
		if cmd.Seq < 1 || cmd.Seq > 2147483647 {
			return cmd, "invalid_message"
		}
		if cmd.Type == "input" && (cmd.Throttle == nil || cmd.Steer == nil ||
			cmd.Handbrake == nil || *cmd.Throttle < -1 || *cmd.Throttle > 1 ||
			*cmd.Steer < -1 || *cmd.Steer > 1) {
			return cmd, "invalid_message"
		}
	case "resume", "wave", "horn", "leave", "car", "start", "rematch", "reset",
		"crew", "vote", "tally", "restart", "roll", "practice", "pit":
	default:
		return cmd, "invalid_message"
	}
	return cmd, ""
}
