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
	version      = 4
	codeAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	codeLength   = 6
	maxCars      = 10
	maxPlayers   = 2 * maxCars
	maxPaint     = 8
)

// Clients send intentions. Neither identity nor room state is writable.
type command struct {
	Version     int          `json:"v"`
	Type        string       `json:"type"`
	Name        string       `json:"name"`
	Code        string       `json:"code"`
	Token       string       `json:"token"`
	Ready       *bool        `json:"ready"`
	Car         string       `json:"car"`
	Paint       *int         `json:"paint"`
	Track       string       `json:"track"`
	Laps        int          `json:"laps"`
	Mode        string       `json:"mode"`
	Adaptive    *bool        `json:"adaptive"`
	Revision    *int         `json:"revision"`
	Assignments []assignment `json:"assignments"`
	Seq         int          `json:"seq"`
	Throttle    *float64     `json:"throttle"`
	Steer       *float64     `json:"steer"`
	Handbrake   *bool        `json:"handbrake"`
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
}

// Keep the public player fields separate from server-only session data.
type playerInfo struct {
	assignment
	Name   string `json:"name"`
	Ready  bool   `json:"ready"`
	Online bool   `json:"online"`
	Car    string `json:"car"`
	Paint  int    `json:"paint"`
}

type event struct {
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
	if (cmd.Type != "join" && cmd.Code != "") ||
		(!opening && cmd.Name != "") ||
		(!opening && cmd.Type != "car" && (cmd.Car != "" || cmd.Paint != nil)) ||
		(cmd.Type != "settings" && cmd.Type != "ready" && (cmd.Track != "" || cmd.Laps != 0)) ||
		(cmd.Type != "rules" && (cmd.Mode != "" || cmd.Adaptive != nil)) ||
		(cmd.Type != "crew" && cmd.Assignments != nil) ||
		(cmd.Type != "ready" && cmd.Type != "rules" && cmd.Type != "crew" && cmd.Revision != nil) ||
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
	case "ready":
		if cmd.Ready == nil {
			return cmd, "invalid_message"
		}
	case "rules", "crew":
		if cmd.Revision == nil || (cmd.Type == "rules" && cmd.Adaptive == nil) {
			return cmd, "invalid_message"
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
	case "resume", "wave", "horn", "leave", "car", "settings", "start", "rematch", "reset":
	default:
		return cmd, "invalid_message"
	}
	return cmd, ""
}
