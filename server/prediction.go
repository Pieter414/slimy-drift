package main

// Spectator-only confidence points stay inside one room. No account
// balance, purchase, transfer, payout or effect on race results.
type prediction struct {
	Car     int  `json:"car"`
	Stake   int  `json:"stake"`
	Points  int  `json:"points"`
	Settled bool `json:"settled"`
}

func (r *race) predictionOpen() bool {
	if len(r.order) < 2 || r.phase != "racing" || r.tick >= greenTick+60*60 {
		return false
	}
	for _, d := range r.order {
		if d.finishMS > 0 {
			return false
		}
	}
	return true
}

func (s *seat) predict(target, stake int) {
	r := s.room.race
	if target < 1 || target > maxPlayers+maxBots || stake <= 0 || r == nil || !s.watching() || !r.predictionOpen() || s.pick != nil ||
		r.director != nil && r.director.ID == s.id || r.cars[target-1] == nil || r.cars[target-1].finishMS != 0 || stake > s.points {
		return
	}
	s.points -= stake
	s.pick = &prediction{Car: target, Stake: stake, Points: s.points}
	s.predictionUpdate()
}

func (s *seat) predictionUpdate() {
	if s.pick == nil {
		return
	}
	r := s.room.race
	if !s.pick.Settled && r.phase == "results" {
		d := r.cars[s.pick.Car-1]
		s.pick.Settled = true
		if d != nil && d.finishMS > 0 && r.place(d) == 1 {
			s.points = min(1000000, s.points+2*s.pick.Stake)
		} else if d == nil || !r.hasFinisher() {
			s.points += s.pick.Stake
		}
		s.pick.Points = s.points
	}
	if s.owner != nil {
		s.owner.send(event{Type: "prediction", Pick: s.pick}.encode())
	}
}

func (r *race) hasFinisher() bool {
	for _, d := range r.order {
		if d.finishMS > 0 {
			return true
		}
	}
	return false
}
