package main

import (
	"regexp"
	"time"
)

// Lobby only. Never persist chat, replay it to late joiners or send it
// to other rooms. Stop accidental pastes of private account/save keys.
var privateCode = regexp.MustCompile("(?i)[a-z]-[a-z2-7]{26}")

func (r *room) chat(s *seat, cmd command, now time.Time) {
	if r.race != nil || s.practicing() {
		return
	}
	if cmd.Type == "quiet" {
		if s.id != r.host || cmd.Target == s.id || cmd.Target > len(r.seats) {
			return
		}
		target := r.seats[cmd.Target-1]
		if target != nil && target.quiet != *cmd.Quiet {
			target.quiet = *cmd.Quiet
			r.snapshot()
		}
		return
	}
	if s.quiet || now.Before(s.nextChat) || privateCode.MatchString(cmd.Text) {
		s.owner.send(event{Type: "notice", Code: "chat_rejected"}.encode())
		return
	}
	s.nextChat = now.Add(850 * time.Millisecond)
	r.broadcast(event{Type: "chat", ID: s.id, Text: cmd.Text})
}
