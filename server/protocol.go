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
	version      = 2
	codeAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	codeLength   = 6
	maxPlayers   = 8
)

// Clients send intentions. Neither identity nor room state is writable.
type command struct {
	Version   int      `json:"v"`
	Type      string   `json:"type"`
	Name      string   `json:"name"`
	Code      string   `json:"code"`
	Token     string   `json:"token"`
	Ready     *bool    `json:"ready"`
	Car       string   `json:"car"`
	Paint     *int     `json:"paint"`
	Track     string   `json:"track"`
	Laps      int      `json:"laps"`
	Seq       int      `json:"seq"`
	Throttle  *float64 `json:"throttle"`
	Steer     *float64 `json:"steer"`
	Handbrake *bool    `json:"handbrake"`
}

// Keep the public player fields separate from server-only session data.
type playerInfo struct {
	ID     int    `json:"id"`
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
	Token    string       `json:"token,omitempty"`
	Code     string       `json:"code,omitempty"`
	Capacity int          `json:"capacity,omitempty"`
	Players  []playerInfo `json:"players,omitempty"`
	Host     int          `json:"host,omitempty"`
	Track    string       `json:"track,omitempty"`
	Laps     int          `json:"laps,omitempty"`
	Phase    string       `json:"phase,omitempty"`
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
		(cmd.Type != "input" && (cmd.Throttle != nil || cmd.Steer != nil || cmd.Handbrake != nil || cmd.Seq != 0)) ||
		(cmd.Type != "resume" && cmd.Token != "") ||
		(cmd.Type != "ready" && cmd.Ready != nil) {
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
	case "input":
		if cmd.Seq < 1 || cmd.Seq > 2147483647 || cmd.Throttle == nil || cmd.Steer == nil ||
			cmd.Handbrake == nil || *cmd.Throttle < -1 || *cmd.Throttle > 1 ||
			*cmd.Steer < -1 || *cmd.Steer > 1 {
			return cmd, "invalid_message"
		}
	case "resume", "wave", "horn", "leave", "car", "settings", "start", "rematch", "reset":
	default:
		return cmd, "invalid_message"
	}
	return cmd, ""
}
