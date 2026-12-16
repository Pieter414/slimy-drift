package main

import (
	"crypto/sha256"
	"encoding/hex"
	"slices"
	"strings"
	"time"
)

// Check both before a bot lap and when committing its result. Authentication
// and the catalog may have changed while the room simulation was running.
func (d *friendDirectory) courseSlot(track, id string) (string, string) {
	hash := sha256.Sum256([]byte(track))
	ref := hex.EncodeToString(hash[:8])
	if d.db.Courses[ref] != nil {
		return "", "duplicate"
	}
	if len(d.db.Courses) >= maxCommunity {
		return "", "full"
	}
	count := 0
	for _, current := range d.db.Courses {
		if current.Author == id {
			count++
		}
	}
	if count >= 8 {
		return "", "full"
	}
	return ref, ""
}

// Caller holds d.mu. Only one validation may run at once. Keep the per-account
// cooldown across logout, capped by directoryLimit, and release the social
// lock during both bot laps. The caller rechecks membership before writing.
func (d *friendDirectory) validateCourse(req friendRequest, id string, now time.Time) string {
	if !printable(req.Name, 28) || len(req.Track) < 45 || len(req.Track) > maxWorkshopCode {
		return "invalid"
	}
	if _, why := d.courseSlot(req.Track, id); why != "" {
		return why
	}
	if now.Before(d.retryAfter[id]) {
		return "busy"
	}
	select {
	case d.check <- struct{}{}:
	default:
		return "busy"
	}
	d.retryAfter[id] = now.Add(5 * time.Second)
	d.mu.Unlock()
	defer func() {
		d.mu.Lock()
		<-d.check
	}()
	if !d.certify(req.Track) {
		return "course"
	}
	return ""
}

// Return whether the operation changed persistent state. An identical vote
// or favorite retry must not rewrite the entire directory.
func (d *friendDirectory) courseAction(req friendRequest, id string) (bool, string) {
	c := d.db.Courses[req.ID]
	switch req.Op {
	case "courses":
		return false, ""
	case "publish":
		ref, why := d.courseSlot(req.Track, id)
		if why != "" {
			return false, why
		}
		d.db.Courses[ref] = &communityCourse{Name: req.Name, Author: id, Code: req.Track, Stars: map[string]int{}, Saved: map[string]bool{}}
		return true, ""
	}
	if c == nil {
		return false, "unknown"
	}
	switch req.Op {
	case "withdraw":
		if c.Author != id {
			return false, "owner"
		}
		delete(d.db.Courses, req.ID)
	case "rate":
		if req.Rating < 1 || req.Rating > 5 || c.Author == id {
			return false, "invalid"
		}
		if c.Stars[id] == req.Rating {
			return false, ""
		}
		c.Stars[id] = req.Rating
	case "favorite":
		if c.Saved[id] == req.Favorite {
			return false, ""
		}
		if req.Favorite {
			c.Saved[id] = true
		} else {
			delete(c.Saved, id)
		}
	default:
		return false, "invalid"
	}
	return true, ""
}

// Rotate the spotlight by UTC week. Favorites and a driver's own vote remain
// private, and a second vote replaces the first rather than inflating counts.
func (d *friendDirectory) community(id string, now time.Time) reply {
	rows := make([]reply, 0, len(d.db.Courses))
	year, week := now.UTC().ISOWeek()
	for ref, c := range d.db.Courses {
		if d.db.People[c.Author] == nil {
			continue
		}
		votes, sum := len(c.Stars), 0
		for _, v := range c.Stars {
			sum += v
		}
		rows = append(rows, reply{"id": ref, "name": c.Name, "track": c.Code, "author": d.db.People[c.Author].Name,
			"rating": float64(sum) / float64(max(1, votes)), "votes": votes, "mine": id == c.Author,
			"favorite": c.Saved[id], "featured": false, "stars": c.Stars[id]})
	}
	slices.SortFunc(rows, func(a, b reply) int { return strings.Compare(a["id"].(string), b["id"].(string)) })
	if len(rows) > 0 {
		index := (year*53 + week) % len(rows)
		rows[index]["featured"] = true
		rows[0], rows[index] = rows[index], rows[0]
	}
	return reply{"courses": rows}
}
