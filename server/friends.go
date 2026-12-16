package main

// Social profiles are opt-in and independent of save keys and WebSocket seats.
// Only public friend IDs and names leave the server. Room invitations and online
// presence expire in memory. Game ticks never take the social storage lock.
import (
	"crypto/rand"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"os"
	"slices"
	"strings"
	"sync"
	"time"
	"unicode"
	"unicode/utf8"
)

const maxFriends = 40
const maxCommunity = 100
const directoryLimit = 1024

var directoryID = cloudID("D-AAAAAAAAAAAAAAAAAAAAAAAAAA", "D-")

type friendRequest struct {
	Op       string `json:"op"`
	Key      string `json:"key,omitempty"`
	ID       string `json:"id,omitempty"`
	Name     string `json:"name,omitempty"`
	Invite   string `json:"invite,omitempty"`
	Code     string `json:"code,omitempty"`
	Color    int    `json:"color,omitempty"`
	Emblem   int    `json:"emblem,omitempty"`
	Track    string `json:"track,omitempty"`
	Favorite bool   `json:"favorite,omitempty"`
	Rating   int    `json:"rating,omitempty"`
}

type socialProfile struct {
	Name, Hash, Club           string
	Friends, Blocked, Requests map[string]bool
}

type racingClub struct {
	Owner, Name, Invite string
	Color, Emblem       int
	Members             map[string]bool
}

type communityCourse struct {
	Author, Name, Code string
	Stars              map[string]int
	Saved              map[string]bool
}

type socialData struct {
	People  map[string]*socialProfile
	Clubs   map[string]*racingClub
	Courses map[string]*communityCourse
}

type invitation struct {
	code  string
	until time.Time
}

type presence struct {
	seen    time.Time
	follows string
	inbox   map[string]invitation
}

type friendDirectory struct {
	mu         sync.Mutex
	db         socialData
	online     map[string]*presence
	cloud      *cloudStore
	loaded     bool
	check      chan struct{}
	certify    func(string) bool
	retryAfter map[string]time.Time
}

func newFriends(cloud *cloudStore) *friendDirectory {
	return &friendDirectory{
		db:     socialData{map[string]*socialProfile{}, map[string]*racingClub{}, map[string]*communityCourse{}},
		online: map[string]*presence{}, cloud: cloud, check: make(chan struct{}, 1),
		certify: workshopFinishable, retryAfter: map[string]time.Time{},
	}
}

type reply map[string]any

func rejected(code string) reply { return reply{"error": code} }

// Authenticate before expensive course checks and release the social lock
// while simulating. A second membership check runs before committing.
func (s *service) friendsAPI(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Cache-Control", "no-store")
	send := func(code int, data reply) { w.WriteHeader(code); _ = json.NewEncoder(w).Encode(data) }
	ip, ok := s.cfg.client(r)
	if !ok || r.URL.RawQuery != "" || strings.Split(r.Header.Get("Content-Type"), ";")[0] != "application/json" {
		send(403, rejected("invalid"))
		return
	}
	now := time.Now()
	b, code := s.reserve(ip, now)
	if code != 0 {
		send(code, rejected("busy"))
		return
	}
	defer s.release(b)
	select {
	case s.cloud.slots <- struct{}{}:
		defer func() { <-s.cloud.slots }()
	default:
		send(503, rejected("busy"))
		return
	}
	_ = http.NewResponseController(w).SetReadDeadline(now.Add(4 * time.Second))
	defer http.NewResponseController(w).SetReadDeadline(time.Time{})
	var req friendRequest
	d := json.NewDecoder(http.MaxBytesReader(w, r.Body, 4096))
	d.DisallowUnknownFields()
	if d.Decode(&req) != nil || d.Decode(new(any)) != io.EOF || len(req.ID) > 32 || len(req.Key) > 28 || len(req.Invite) > 28 || len(req.Track) > maxWorkshopCode {
		send(400, rejected("invalid"))
		return
	}
	send(200, s.friends.apply(req, now))
}

func printable(s string, limit int) bool {
	return s != "" && strings.TrimSpace(s) == s && utf8.ValidString(s) && utf8.RuneCountInString(s) <= limit &&
		!strings.ContainsRune(s, utf8.RuneError) && strings.IndexFunc(s, func(r rune) bool { return !unicode.IsPrint(r) }) < 0
}

func (d *friendDirectory) load() bool {
	if d.loaded || d.cloud.dir == "" {
		return true
	}
	if err := os.MkdirAll(d.cloud.dir, 0700); err != nil {
		return false
	}
	f, err := os.Open(d.cloud.file("social", directoryID))
	if err == nil {
		defer f.Close()
		var db socialData
		if json.NewDecoder(io.LimitReader(f, 16<<20)).Decode(&db) != nil || db.People == nil || db.Clubs == nil || db.Courses == nil {
			return false
		}
		d.db = db
	} else if !errors.Is(err, os.ErrNotExist) {
		return false
	}
	d.loaded = true
	return true
}

// A private 128-bit recovery credential never doubles as an invite. Checking
// the full stored digest makes the shorter, shareable ID useless for sign-in.
func (d *friendDirectory) account(key string) (string, *socialProfile) {
	digest := cloudID(key, "F-")
	if digest == "" {
		return "", nil
	}
	id := "D" + strings.ToUpper(digest[:14])
	p := d.db.People[id]
	if p == nil || p.Hash != digest {
		return "", nil
	}
	return id, p
}

func (d *friendDirectory) here(id string) *presence {
	if d.online[id] == nil {
		d.online[id] = &presence{inbox: map[string]invitation{}}
	}
	return d.online[id]
}

func (d *friendDirectory) apply(req friendRequest, now time.Time) reply {
	d.mu.Lock()
	defer d.mu.Unlock()
	if !d.load() {
		return rejected("storage")
	}
	id, p := d.account(req.Key)
	req.Name = strings.TrimSpace(req.Name)
	if req.Op == "courses" && req.Key == "" {
		return d.community("", now)
	}
	var key string
	if req.Op == "register" {
		if req.Key != "" || !printable(req.Name, 16) {
			return rejected("invalid")
		}
		if len(d.db.People) >= directoryLimit || (d.cloud.limit > 0 && len(d.db.People) >= d.cloud.limit) {
			return rejected("full")
		}
		key = "F-" + rand.Text()
		hash := cloudID(key, "F-")
		id = "D" + strings.ToUpper(hash[:14])
		if d.db.People[id] != nil {
			return rejected("busy")
		}
		p = &socialProfile{Name: req.Name, Hash: hash, Friends: map[string]bool{}, Requests: map[string]bool{}, Blocked: map[string]bool{}}
		d.db.People[id] = p
	} else if p == nil {
		return rejected("signin")
	}
	if req.Op == "delete_profile" {
		// The typed public code confirms the account already authenticated
		// by the full F- key. It can never select a different target.
		if req.ID != id {
			return rejected("confirm")
		}
		return d.deleteProfile(id, p)
	}
	me := d.here(id)
	me.seen = now
	if req.Op == "publish" {
		if why := d.validateCourse(req, id, now); why != "" {
			return rejected(why)
		}
		if !d.load() {
			return rejected("storage")
		}
		if _, p = d.account(req.Key); p == nil {
			return rejected("signin")
		}
	}
	persistent := true
	courses := false
	switch req.Op {
	case "register":
	case "status":
		persistent = false
	case "logout":
		delete(d.online, id)
		return reply{"ok": true}
	case "request", "remove", "accept", "block", "unblock", "reject", "follow", "unfollow", "invite", "gather", "dismiss", "exclude":
		var reason string
		persistent, reason = d.friendAction(req, id, p, now)
		if reason != "" {
			return rejected(reason)
		}
	case "club_create", "club_join", "club_leave", "club_style", "club_remove":
		if why := d.clubAction(req, id, p); why != "" {
			return rejected(why)
		}
	case "courses", "rate", "favorite", "publish", "withdraw":
		courses = true
		var reason string
		persistent, reason = d.courseAction(req, id)
		if reason != "" {
			return rejected(reason)
		}
	default:
		return rejected("invalid")
	}
	if persistent && !d.persist() {
		return rejected("storage")
	}
	if courses {
		return d.community(id, now)
	}
	out := d.summary(id, p, now)
	if key != "" {
		out["key"] = key
	}
	return out
}

func (d *friendDirectory) persist() bool {
	if d.cloud.dir == "" || d.cloud.write("social", directoryID, d.db) {
		return true
	}
	// Reload the previous atomic snapshot before serving another request.
	d.loaded = false
	d.db = socialData{map[string]*socialProfile{}, map[string]*racingClub{}, map[string]*communityCourse{}}
	return false
}

// Caller holds d.mu. All durable references live in the social file, separate
// from cloud saves, time boards and active room seats.
func (d *friendDirectory) deleteProfile(id string, p *socialProfile) reply {
	if p.Club != "" {
		if why := d.clubAction(friendRequest{Op: "club_leave"}, id, p); why != "" {
			return rejected(why)
		}
	}
	delete(d.db.People, id)
	for _, other := range d.db.People {
		delete(other.Friends, id)
		delete(other.Requests, id)
		delete(other.Blocked, id)
	}
	for ref, course := range d.db.Courses {
		if course.Author == id {
			delete(d.db.Courses, ref)
			continue
		}
		delete(course.Stars, id)
		delete(course.Saved, id)
	}
	if !d.persist() {
		return rejected("storage")
	}
	// Keep presence, invitations and validation cooldowns on a failed write.
	delete(d.online, id)
	delete(d.retryAfter, id)
	for _, other := range d.online {
		delete(other.inbox, id)
		if other.follows == id {
			other.follows = ""
		}
	}
	return reply{"ok": true}
}

func validRoomCode(code string) bool {
	return len(code) == codeLength && strings.Trim(code, codeAlphabet) == ""
}

func (d *friendDirectory) friendAction(req friendRequest, id string, p *socialProfile, now time.Time) (bool, string) {
	me := d.here(id)
	send := func(who string) { d.here(who).inbox[id] = invitation{req.Code, now.Add(5 * time.Minute)} }
	switch req.Op {
	case "unfollow":
		me.follows = ""
		return false, ""
	case "gather":
		if !validRoomCode(req.Code) {
			return false, "invalid"
		}
		for friend := range p.Friends {
			if d.here(friend).follows == id {
				send(friend)
			}
		}
		return false, ""
	}
	other := d.db.People[req.ID]
	if other == nil || id == req.ID {
		return false, "unknown"
	}
	f := req.ID
	them := d.here(f)
	if req.Op == "unblock" {
		delete(p.Blocked, f)
		return true, ""
	}
	if req.Op == "block" || req.Op == "remove" || req.Op == "reject" {
		if req.Op == "block" {
			if len(p.Blocked) >= maxFriends {
				return false, "full"
			}
			p.Blocked[f] = true
		}
		delete(p.Requests, f)
		if req.Op != "reject" {
			delete(p.Friends, f)
			delete(other.Friends, id)
			delete(other.Requests, id)
			delete(me.inbox, f)
			delete(them.inbox, id)
			if me.follows == f {
				me.follows = ""
			}
			if them.follows == id {
				them.follows = ""
			}
		}
		return true, ""
	}
	if p.Blocked[f] || other.Blocked[id] {
		return false, "unknown"
	}
	if req.Op == "request" || req.Op == "accept" {
		if p.Friends[f] {
			return false, ""
		}
		if len(p.Friends) >= maxFriends || len(other.Friends) >= maxFriends {
			return false, "full"
		}
		if p.Requests[f] {
			p.Friends[f] = true
			other.Friends[id] = true
			delete(p.Requests, f)
			delete(other.Requests, id)
		} else if req.Op == "request" {
			if len(other.Requests) >= maxFriends {
				return false, "full"
			}
			other.Requests[id] = true
		} else {
			return false, "unknown"
		}
		return true, ""
	}
	if !p.Friends[f] {
		return false, "unknown"
	}
	switch req.Op {
	case "follow":
		me.follows = f
	case "exclude":
		if them.follows == id {
			them.follows = ""
		}
	case "invite":
		if !validRoomCode(req.Code) {
			return false, "invalid"
		}
		send(f)
	case "dismiss":
		delete(me.inbox, f)
	default:
		return false, "invalid"
	}
	return false, ""
}

func (d *friendDirectory) clubAction(req friendRequest, id string, p *socialProfile) string {
	db := d.db
	group := db.Clubs[p.Club]
	if req.Op == "club_create" || req.Op == "club_style" {
		if !printable(req.Name, 22) || req.Color < 0 || req.Color > 8 || req.Emblem < 0 || req.Emblem > 5 {
			return "invalid"
		}
		if req.Op == "club_create" {
			if group != nil {
				return "leave"
			}
			token := "C-" + rand.Text()
			p.Club = cloudID(token, "C-")
			group = &racingClub{Owner: id, Invite: token, Members: map[string]bool{id: true}}
			db.Clubs[p.Club] = group
		} else if group == nil || group.Owner != id {
			return "owner"
		}
		group.Name, group.Color, group.Emblem = req.Name, req.Color, req.Emblem
		return ""
	}
	if req.Op == "club_join" {
		if group != nil {
			return "leave"
		}
		clubID := cloudID(req.Invite, "C-")
		group = db.Clubs[clubID]
		if group == nil {
			return "unknown"
		}
		if len(group.Members) >= maxClub {
			return "full"
		}
		group.Members[id] = true
		p.Club = clubID
		return ""
	}
	if group == nil {
		return "unknown"
	}
	if req.Op == "club_remove" {
		if group.Owner != id || req.ID == id || !group.Members[req.ID] {
			return "owner"
		}
		delete(group.Members, req.ID)
		d.db.People[req.ID].Club = ""
		// Revoke the old invitation as well.
		delete(db.Clubs, p.Club)
		group.Invite = "C-" + rand.Text()
		next := cloudID(group.Invite, "C-")
		db.Clubs[next] = group
		for member := range group.Members {
			db.People[member].Club = next
		}
	} else if group.Owner == id {
		delete(db.Clubs, p.Club)
		for member := range group.Members {
			db.People[member].Club = ""
		}
	} else {
		delete(group.Members, id)
		p.Club = ""
	}
	return ""
}

func (d *friendDirectory) summary(id string, p *socialProfile, now time.Time) reply {
	me := d.here(id)
	list := func(set map[string]bool, public bool) []reply {
		rows := make([]reply, 0, len(set))
		for user := range set {
			if d.db.People[user] == nil {
				continue
			}
			status := d.here(user)
			row := reply{"name": d.db.People[user].Name, "id": user}
			if !public && !p.Blocked[user] && !d.db.People[user].Blocked[id] {
				row["online"] = now.Sub(status.seen) < 65*time.Second
				row["following"] = status.follows == id
				if invite := me.inbox[user]; p.Friends[user] && now.Before(invite.until) {
					row["code"] = invite.code
				}
			}
			rows = append(rows, row)
		}
		slices.SortFunc(rows, func(a, b reply) int { return strings.Compare(a["id"].(string), b["id"].(string)) })
		return rows
	}
	out := reply{"id": id, "name": p.Name, "temporary": d.cloud.dir == "", "friends": list(p.Friends, false),
		"requests": list(p.Requests, true), "blocked": list(p.Blocked, true), "leader": me.follows}
	if g := d.db.Clubs[p.Club]; g != nil {
		club := reply{"name": g.Name, "color": g.Color, "emblem": g.Emblem, "owner": g.Owner, "members": list(g.Members, false)}
		if g.Owner == id {
			club["invite"] = g.Invite
		}
		out["club"] = club
	}
	return out
}
