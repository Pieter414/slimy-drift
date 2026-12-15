package main

import (
	"fmt"
	"testing"
)

// One operation advances 50 ms of game time and broadcasts one complete
// snapshot per room. No sockets, input parsing, TLS or network latency.
func BenchmarkRaceUpdates(b *testing.B) {
	for _, count := range []int{1, 8, 64} {
		b.Run(fmt.Sprintf("%d_rooms", count), func(b *testing.B) {
			l := newLobby(count, maxPlayers)
			for range count {
				r := l.newRoom()
				r.mode = pairs
				for i := range r.seats {
					r.seats[i] = &seat{room: r, id: i + 1, owner: newPeer(), ready: true, car: cars[defaultCar], team: i + 1, controls: allActions}
				}
				r.regroup()
				if code := r.start(); code != "" {
					b.Fatal(code)
				}
				r.race.tick, r.race.phase = greenTick, "racing"
				for _, s := range r.seats {
					// Discard the lobby transition and the starting grid.
					for len(s.owner.out) > 0 {
						<-s.owner.out
					}
				}
			}
			var sent int64
			b.ReportAllocs()
			for b.Loop() {
				for _, r := range l.rooms {
					// Keep the race clock below the time limit on long benchmark runs.
					if r.race.timeMS() >= 60000 {
						r.race.tick = greenTick
					}
					for i := range r.race.drivers {
						d := &r.race.drivers[i]
						d.lastInput = r.race.tick
						d.seq++
						d.input = controls{throttle: 1, steer: float64(i%3-1) * .3}.allowed(d.mask)
					}
				}
				for range 3 {
					l.advance()
				}
				for _, r := range l.rooms {
					for _, s := range r.seats {
						if len(s.owner.out) != 1 {
							b.Fatal("expected one update per driver")
						}
						sent += int64(len(<-s.owner.out))
					}
				}
			}
			b.ReportMetric(float64(sent)*20/float64(b.N)/1e6, "payload-MB/s")
		})
	}
}
