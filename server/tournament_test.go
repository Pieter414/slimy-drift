package main

import (
	"testing"
	"time"
)

func TestMixedTournamentGrid(t *testing.T) {
	for _, tc := range []struct {
		people, bots int
		event, want  string
	}{
		{3, 1, double, "pairs_needed"},
		{1, 1, relay, "relay_needed"},
		{2, 0, chained, "rivals_needed"},
	} {
		_, r, _ := lobbyPlayers(t, tc.people)
		host := r.seats[0]
		if why := r.action(host, propose(r, pairs, false)); why != "" {
			t.Fatal(why)
		}
		cmd := configure(r, Options{Rounds: 3, Bots: tc.bots})
		cmd.Playlist = []string{"", tc.event, ""}
		if why := r.action(host, cmd); why != "" {
			t.Fatal(why)
		}
		readyAll(r)
		host.vote = "tide"
		if why := r.start(); why != tc.want || r.race != nil || host.vote == "" || r.cup.round != 1 {
			t.Fatalf("future %s: got %q, want %q and an unchanged lobby", tc.event, why, tc.want)
		}
		if why := r.action(host, configure(r, Options{Rounds: 1, Bots: tc.bots})); why != "" {
			t.Fatal(why)
		}
		readyAll(r)
		if why := r.start(); why != "" {
			t.Fatalf("canceling the plan left the room blocked: %s", why)
		}
	}
}

func TestMixedTournamentRosterChange(t *testing.T) {
	l, r, peers := lobbyPlayers(t, 4)
	host := r.seats[0]
	if why := r.action(host, propose(r, pairs, false)); why != "" {
		t.Fatal(why)
	}
	cmd := configure(r, Options{Rounds: 3, Event: chained})
	cmd.Playlist = []string{chained, double, ""}
	if why := r.action(host, cmd); why != "" {
		t.Fatal(why)
	}
	readyAll(r)
	if why := r.start(); why != "" {
		t.Fatal(why)
	}
	for i, d := range r.race.order {
		d.finish(1000 + i)
	}
	r.race.phase = "results"
	now := time.Now()
	token := peers[3].seat.token
	l.detach(peers[3], now)
	if why := r.action(host, command{Type: "rematch"}); why != "" {
		t.Fatal(why)
	}
	drainPeers(peers...)
	peers[3] = newPeer()
	if why := l.handle(peers[3], command{Type: "resume", Token: token}, now); why != "" || r.cup.scores[4].Points != 18 {
		t.Fatalf("returning driver lost their place: %q, %+v", why, r.cup)
	}
	if why := l.handle(peers[3], command{Type: "leave"}, now); why != "" {
		t.Fatal(why)
	}
	readyAll(r)
	if why := r.start(); why != "pairs_needed" {
		t.Fatalf("odd grid after a departure: %q", why)
	}
	if why := l.handle(peers[2], command{Type: "leave"}, now); why != "" {
		t.Fatal(why)
	}
	readyAll(r)
	if why := r.start(); why != "" || r.race.event != double || r.cup.scores[1].Points != 25 {
		t.Fatalf("finished Chained leg still blocked a single pair: %q, %+v", why, r.cup)
	}
}

func TestMixedTournament(t *testing.T) {
	_, room, peers := lobbyPlayers(t, 5)
	host := room.seats[0]
	plan := configure(room, Options{Rounds: 3, Level: 1})
	plan.Knockout = true
	plan.Schedule = []string{"tide", "puncak", "banjir"}
	plan.Playlist = []string{"", sabotage, wrongWay}
	room.laps = 1
	if why := room.action(host, plan); why != "" || room.laps != 2 {
		t.Fatalf("plan failed: %s, laps %d", why, room.laps)
	}
	// Seed 5 wins the individual final, but only seed 4 and seed 2
	// made the cut. A late wildcard can't win the title.
	times := [][5]int{{1, 2, 3, 4, 5}, {4, 2, 3, 1, 5}, {3, 2, 5, 4, 1}}
	for i, times := range times {
		drainPeers(peers...)
		if room.cup.round != i+1 || room.track != plan.Schedule[i] || room.options.Event != plan.Playlist[i] {
			t.Fatalf("wrong leg %+v %s %+v", room.cup, room.track, room.options)
		}
		readyAll(room)
		if why := room.start(); why != "" {
			t.Fatal(why)
		}
		for n, result := range times {
			room.race.cars[n].finish(result * 1000)
		}
		room.race.phase = "results"
		room.scoreRound()
		room.scoreRound()
		if len(room.cup.played) != i+1 {
			t.Fatal("duplicate delivery scored twice")
		}
		b := room.cup.bracket
		if b.Semis != [4]int{1, 4, 2, 3} || i >= 1 && b.Final != [2]int{4, 2} || i == 2 && b.Winner != 2 {
			t.Fatalf("unexpected tournament after %d: %+v", i+1, b)
		}
		if why := room.action(host, command{Type: "rematch"}); why != "" {
			t.Fatal(why)
		}
	}
	if room.cup.round != 1 || len(room.cup.scores) != 0 || room.cup.bracket != (bracket{}) || room.options.Event != "" || room.track != "tide" {
		t.Fatal("new series retained old scores or last event")
	}
}

func TestKnockoutChainedFinal(t *testing.T) {
	_, r, peers := lobbyPlayers(t, 4)
	host := r.seats[0]
	plan := configure(r, Options{Rounds: 3})
	plan.Knockout = true
	plan.Playlist = []string{"", "", chained}
	if why := r.action(host, plan); why != "" {
		t.Fatal(why)
	}
	// Seats 1 and 2 qualify, then race on the same chain. Both teams
	// display 100.000 seconds, but the first chain finishes .01 tick sooner.
	for leg := range 3 {
		drainPeers(peers...)
		readyAll(r)
		if why := r.start(); why != "" {
			t.Fatal(why)
		}
		r.race.tick = greenTick + 6001
		for i, d := range r.race.order {
			d.progress = float64(r.race.laps)
			if leg == 2 {
				d.finishTick = [4]float64{6000.01, 5940, 5880, 6000.02}[i]
				d.finish([4]int{100000, 99000, 98000, 100000}[i])
			} else {
				d.finish((i + 1) * 1000)
			}
		}
		r.race.eventStep()
		r.race.phase = "results"
		r.scoreRound()
		if leg == 2 {
			if r.cup.bracket.Final != [2]int{1, 2} || r.cup.bracket.Winner != 2 {
				t.Fatalf("faster teammate lost the duel: %+v", r.cup.bracket)
			}
			for i, d := range r.race.order {
				if d.finishMS != 100000 || r.race.place(d) != [4]int{2, 1, 3, 4}[i] {
					t.Fatalf("incorrect chain time or place for seat %d", d.seat.id)
				}
			}
		}
		if why := r.action(host, command{Type: "rematch"}); why != "" {
			t.Fatal(why)
		}
	}
}

func TestTournamentValidation(t *testing.T) {
	_, r, _ := lobbyPlayers(t, 2)
	for _, plan := range [][]string{{"", double, ""}, {"", "not-an-event", ""}, {"", ""}, {journey, journey, journey}, {"", relay, ""}, {teams, "", ""}} {
		cmd := configure(r, Options{Rounds: 3})
		cmd.Playlist = plan
		cmd.Knockout = true
		if r.action(r.seats[0], cmd) != "invalid_options" || r.cup.round != 1 || r.options.Rounds != 1 {
			t.Fatalf("accepted plan: %v", plan)
		}
	}
	cmd := configure(r, Options{Rounds: 3, Mods: fuelStops})
	cmd.Playlist = []string{"", seek, wrongWay}
	if r.action(r.seats[0], cmd) != "invalid_options" {
		t.Fatal("blocked future modifier accepted")
	}
	cmd = configure(r, Options{Rounds: 3})
	cmd.Playlist = []string{"", seek, wrongWay}
	cmd.Knockout = true
	if r.action(r.seats[0], cmd) != "" {
		t.Fatal("valid plan refused")
	}
	for range 24 {
		if r.action(r.seats[0], command{Type: "roll", Revision: &r.revision}) != "" || r.options.Mods&blockedOptions(seek, classic) != 0 {
			t.Fatal("rolled incompatible modifier")
		}
	}
	if r.action(r.seats[0], propose(r, pairs, false)) != "" || r.options.Knockout || len(r.playlist) > 0 {
		t.Fatal("crew switched into solo bracket")
	}
}

func TestDuelByeAndSeatReuse(t *testing.T) {
	_, r, _ := lobbyPlayers(t, 3)
	r.options.Rounds = 3
	r.options.Knockout = true
	readyAll(r)
	if why := r.start(); why != "" {
		t.Fatal(why)
	}
	for i := range 3 {
		r.race.cars[i].finish(100 + i)
	}
	r.scoreRound()
	if r.cup.bracket.Semis != [4]int{1, 0, 2, 3} {
		t.Fatal(r.cup.bracket)
	}
	r.cup.release(2)
	r.cup.round = 2
	r.scoreDuel()
	if r.cup.bracket.Final != [2]int{1, 3} {
		t.Fatal("new entrant inherited semifinal")
	}
}
