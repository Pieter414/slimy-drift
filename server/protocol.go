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
	version      = 8
	codeAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	codeLength   = 6
	maxCars      = 10
	maxPlayers   = 2 * maxCars
	maxBots      = maxCars - 1 // At least one human team.
	maxPaint     = 8
	maxStyle     = (1 << 53) - 1
)

// Clients send intentions. Neither identity nor room state is writable.
type command struct {
	Stake       int           `json:"stake"`
	Text        string        `json:"text"`
	Target      int           `json:"target"`
	Quiet       *bool         `json:"quiet"`
	Channel     *int          `json:"channel"`
	Mutes       uint32        `json:"mutes"`
	workshop    *workshopPair // precomputed outside the room lock
	Version     int           `json:"v"`
	Listed      *bool         `json:"listed"`
	Type        string        `json:"type"`
	Name        string        `json:"name"`
	Code        string        `json:"code"`
	Token       string        `json:"token"`
	Ready       *bool         `json:"ready"`
	BlindSwap   bool          `json:"blind_swap,omitempty"`
	Car         string        `json:"car"`
	Paint       *int          `json:"paint"`
	Card        *licenseCard  `json:"card"`
	Style       *int          `json:"style"`
	Watch       *bool         `json:"watch"`
	Track       string        `json:"track"`
	Laps        int           `json:"laps"`
	Mode        string        `json:"mode"`
	Event       string        `json:"event,omitempty"`
	Tune        int           `json:"tune,omitempty"`
	Adaptive    *bool         `json:"adaptive"`
	Bots        *int          `json:"bots"`
	Level       *int          `json:"level"`
	Rounds      *int          `json:"rounds"`
	Mods        *int          `json:"mods"`
	Swap        *bool         `json:"swap"`
	Start       startProposal `json:"start_rules,omitzero"`
	Playlist    []string      `json:"playlist"`
	Knockout    bool          `json:"knockout"`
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
	Listed     bool   `json:"listed,omitempty"`
	TeamScores []int  `json:"team_scores,omitempty"`
	Mode       string `json:"mode"`
	Adaptive   bool   `json:"adaptive"`
	Revision   int    `json:"revision"`
	Options
	Round     int          `json:"round"`
	Playlist  []string     `json:"playlist,omitempty"`
	Bracket   *bracket     `json:"bracket,omitempty"`
	Schedule  []string     `json:"schedule,omitempty"`
	Played    []string     `json:"played,omitempty"`
	Standings []standing   `json:"standings,omitempty"`
	Grid      []botInfo    `json:"grid,omitempty"`
	Watchers  []playerInfo `json:"watchers,omitempty"`
}

// Keep the public player fields separate from server-only session data.
type playerInfo struct {
	BlindDriver int  `json:"blind_driver,omitempty"`
	Quiet       bool `json:"quiet,omitempty"`
	Practice    bool `json:"practice,omitempty"`
	Loading     bool `json:"loading,omitempty"`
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
	Sheet    *drawing     `json:"sheet,omitempty"`
	Pick     *prediction  `json:"pick,omitempty"`
	Text     string       `json:"text,omitempty"`
	Court    *incident    `json:"court,omitempty"`
	Region   string       `json:"region,omitempty"`
	Rooms    []listing    `json:"rooms,omitempty"`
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
	preset := cmd.Type == "preset"
	editing := cmd.Type == "workshop"
	revisioned := editing || preset || cmd.Type == "rules" || cmd.Type == "crew" || cmd.Type == "options" ||
		cmd.Type == "roll" || cmd.Type == "tally" || cmd.Type == "restart"
	if (cmd.Type != "chat" && cmd.Text != "") ||
		(cmd.Type != "quiet" && cmd.Quiet != nil) || (cmd.Type != "predict" && cmd.Stake != 0) ||
		(cmd.Type != "quiet" && cmd.Type != "predict" && cmd.Target != 0) ||
		((cmd.Type == "listing") != (cmd.Listed != nil)) ||
		(cmd.Type != "join" && (cmd.Code != "" || cmd.Watch != nil)) ||
		(!opening && cmd.Name != "") ||
		(!opening && cmd.Type != "car" && (cmd.Car != "" || cmd.Paint != nil || cmd.Style != nil || cmd.Card != nil)) ||
		!cmd.Card.valid() ||
		(!preset && cmd.Type != "settings" && cmd.Type != "ready" && (cmd.Laps != 0 || (!editing && cmd.Type != "vote" && cmd.Track != ""))) ||
		(!preset && cmd.Type != "rules" && (cmd.Mode != "" || cmd.Adaptive != nil)) ||
		(!preset && cmd.Type != "options" && (cmd.Start.StartRules != nil || cmd.Event != "" || cmd.Knockout || cmd.Playlist != nil || cmd.Schedule != nil || cmd.Bots != nil || cmd.Level != nil || cmd.Rounds != nil || cmd.Mods != nil || cmd.Swap != nil)) ||
		(!editing && cmd.Type != "direct" && cmd.Type != "judge" && cmd.Type != "react" && cmd.Type != "call" && cmd.Cue != "") ||
		(cmd.Type != "voice" && (cmd.Channel != nil || cmd.Mutes != 0)) ||
		(cmd.Type != "crew" && cmd.Assignments != nil) ||
		(cmd.Type != "ready" && revisioned != (cmd.Revision != nil)) ||
		(cmd.Type != "input" && cmd.Type != "ping" && cmd.Seq != 0) ||
		(cmd.Type != "input" && (cmd.Tune != 0 || cmd.Throttle != nil || cmd.Steer != nil || cmd.Handbrake != nil)) ||
		(cmd.Type != "resume" && cmd.Token != "") ||
		(cmd.Type != "ready" && (cmd.Ready != nil || cmd.BlindSwap)) {
		return cmd, "invalid_message"
	}
	if cmd.Revision != nil && (*cmd.Revision < 0 || *cmd.Revision > 2147483647) {
		return cmd, "invalid_message"
	}
	switch cmd.Type {
	case "workshop":
		if !workshopCommand(&cmd) {
			return cmd, "invalid_message"
		}
	case "chat":
		cmd.Text = strings.TrimSpace(cmd.Text)
		if !printable(cmd.Text, 140) {
			return cmd, "invalid_message"
		}
	case "predict":
		if cmd.Target < 1 || cmd.Target > maxPlayers+maxBots || (cmd.Stake != 10 && cmd.Stake != 25 && cmd.Stake != 50) {
			return cmd, "invalid_message"
		}
	case "quiet":
		if cmd.Quiet == nil || cmd.Target < 1 || cmd.Target > maxPlayers {
			return cmd, "invalid_message"
		}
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
	case "settings", "preset":
		if preset && (cmd.Adaptive == nil || cmd.Bots == nil || cmd.Rounds == nil || cmd.Mods == nil || cmd.Swap == nil || cmd.Level == nil || cmd.Schedule == nil) {
			return cmd, "invalid_message"
		}
		if tracks[cmd.Track] == nil {
			cmd.workshop = parseWorkshop(cmd.Track)
		}
	case "ready":
		if cmd.Ready == nil || (cmd.BlindSwap && !*cmd.Ready) {
			return cmd, "invalid_message"
		}
	case "rules":
		if cmd.Adaptive == nil {
			return cmd, "invalid_message"
		}
	case "direct":
		if findDisaster(cmd.Cue) == nil {
			return cmd, "invalid_message"
		}
	case "judge":
		if cmd.Cue != "left" && cmd.Cue != "right" && cmd.Cue != "neither" {
			return cmd, "invalid_message"
		}
	case "react":
		if cmd.Cue != "laugh" && cmd.Cue != "sorry" && cmd.Cue != "nice" && cmd.Cue != "foul" {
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
		if cmd.Type == "input" && (cmd.Tune < 0 || cmd.Tune > 53 || cmd.Throttle == nil || cmd.Steer == nil ||
			cmd.Handbrake == nil || *cmd.Throttle < -1 || *cmd.Throttle > 1 ||
			*cmd.Steer < -1 || *cmd.Steer > 1) {
			return cmd, "invalid_message"
		}
	case "rooms", "listing", "resume", "wave", "horn", "leave", "car", "start", "rematch", "reset",
		"crew", "vote", "tally", "restart", "roll", "practice", "pit":
	default:
		return cmd, "invalid_message"
	}
	return cmd, ""
}
