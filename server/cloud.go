package main

import (
	"bytes"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"
	"unicode"
	"unicode/utf8"
)

// Optional, independent of races. Neither storage nor HTTP work acquires the
// lobby mutex. Save keys and club invites have different prefixes and scopes.
const saveLimit = 128 * 1024
const maxClub = 20
const maxMemberships = 8
const maxMemberTimes = 200 // 40 standard circuits, one to five laps.

type cloudStore struct {
	dir   string
	limit int
	slots chan struct{}
	mu    sync.Mutex
}
type cloudCommand struct {
	Op       string         `json:"op"`
	Key      string         `json:"key,omitempty"`
	Revision int            `json:"revision,omitempty"`
	Save     []byte         `json:"save,omitempty"`
	Invite   string         `json:"invite,omitempty"`
	Name     string         `json:"name,omitempty"`
	Times    map[string]int `json:"times,omitempty"`
}
type cloudAccount struct {
	Revision    int
	Save        []byte
	Memberships map[string]bool
}
type clubMember struct {
	Name  string         `json:"name"`
	Times map[string]int `json:"times"`
	Self  bool           `json:"self,omitempty"`
}
type club struct {
	Owner   string
	Members map[string]clubMember
}
type cloudResult struct {
	Error    string       `json:"error,omitempty"`
	Key      string       `json:"key,omitempty"`
	Revision int          `json:"revision,omitempty"`
	Save     []byte       `json:"save,omitempty"`
	Invite   string       `json:"invite,omitempty"`
	Owner    bool         `json:"owner,omitempty"`
	Members  []clubMember `json:"members,omitempty"`
}

func newCloud(dir string, limit int) *cloudStore {
	return &cloudStore{dir: dir, limit: limit, slots: make(chan struct{}, 4)}
}

func (s *service) syncCloud(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Cache-Control", "no-store")
	send := func(code int, v cloudResult) { w.WriteHeader(code); _ = json.NewEncoder(w).Encode(v) }
	reject := func(code int, why string) { send(code, cloudResult{Error: why}) }
	cloud := s.cloud
	if cloud == nil || cloud.dir == "" {
		reject(404, "offline")
		return
	}
	ip, ok := s.cfg.client(r)
	if !ok || r.URL.RawQuery != "" || strings.Split(r.Header.Get("Content-Type"), ";")[0] != "application/json" {
		reject(403, "invalid")
		return
	}
	b, code := s.reserve(ip, time.Now())
	if code != 0 {
		reject(code, "busy")
		return
	}
	defer s.release(b)
	select {
	case cloud.slots <- struct{}{}:
		defer func() { <-cloud.slots }()
	default:
		reject(503, "busy")
		return
	}
	_ = http.NewResponseController(w).SetReadDeadline(time.Now().Add(4 * time.Second))
	defer http.NewResponseController(w).SetReadDeadline(time.Time{})
	var cmd cloudCommand
	d := json.NewDecoder(http.MaxBytesReader(w, r.Body, 256*1024))
	d.DisallowUnknownFields()
	if d.Decode(&cmd) != nil || d.Decode(new(any)) != io.EOF {
		reject(400, "invalid")
		return
	}
	result := cloud.apply(cmd)
	send(http.StatusOK, result)
}

func cloudID(key, prefix string) string {
	if len(key) != 28 || !strings.HasPrefix(key, prefix) || strings.Trim(key[2:], "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567") != "" {
		return ""
	}
	sum := sha256.Sum256([]byte(key))
	return hex.EncodeToString(sum[:])
}
func validSave(data []byte) bool {
	if len(data) < 72 || len(data) > saveLimit || !bytes.HasPrefix(data, []byte("SDP1\n")) || data[69] != '\n' || data[70] != '{' || !utf8.Valid(data) || !json.Valid(data[70:]) {
		return false
	}
	sum := sha256.Sum256(data[70:])
	return string(data[5:69]) == hex.EncodeToString(sum[:])
}

// Each course and lap count has one slot. Only identical layout hashes
// represent comparable times inside that slot.
func clubSlot(key string, ms int) string {
	id, tail, ok := strings.Cut(key, "_ice8_")
	if !ok || tracks[id] == nil || len(tail) != 10 || tail[8] != '_' || tail[9] < '1' || tail[9] > '5' ||
		strings.Trim(tail[:8], "0123456789abcdef") != "" || ms <= 0 || ms > lapTimeMS*int(tail[9]-'0') {
		return ""
	}
	return id + tail[8:]
}

// A second device may have only a few laps or no local records at all.
// Publishing updates the display name and preserves every comparable best.
func updatedMember(previous clubMember, cmd cloudCommand) (clubMember, bool) {
	if strings.TrimSpace(cmd.Name) == "" || utf8.RuneCountInString(cmd.Name) > 16 ||
		strings.IndexFunc(cmd.Name, func(r rune) bool { return !unicode.IsPrint(r) }) >= 0 ||
		len(cmd.Times) > maxMemberTimes {
		return clubMember{}, false
	}
	slots := make(map[string]bool, len(cmd.Times))
	times := make(map[string]int, len(cmd.Times))
	for key, ms := range cmd.Times {
		slot := clubSlot(key, ms)
		if slot == "" || slots[slot] {
			return clubMember{}, false
		}
		slots[slot] = true
		if best := previous.Times[key]; best > 0 {
			ms = min(ms, best)
		}
		times[key] = ms
	}
	for key, ms := range previous.Times {
		if slot := clubSlot(key, ms); slot != "" && !slots[slot] {
			times[key] = ms
		}
	}
	return clubMember{Name: cmd.Name, Times: times}, len(times) <= maxMemberTimes
}
func (c *cloudStore) file(kind, id string) string { return filepath.Join(c.dir, kind+"-"+id+".json") }
func (c *cloudStore) read(kind, id string, v any) bool {
	if len(id) != 64 || strings.Trim(id, "0123456789abcdef") != "" {
		return false
	}
	f, err := os.Open(c.file(kind, id))
	if err != nil {
		return false
	}
	defer f.Close()
	return json.NewDecoder(io.LimitReader(f, 256*1024)).Decode(v) == nil
}
func (c *cloudStore) write(kind, id string, v any) bool {
	f, err := os.CreateTemp(c.dir, ".sync-*")
	if err != nil {
		return false
	}
	defer os.Remove(f.Name())
	err = json.NewEncoder(f).Encode(v)
	if err == nil {
		err = f.Sync()
	}
	if closeErr := f.Close(); err != nil || closeErr != nil {
		return false
	}
	return os.Rename(f.Name(), c.file(kind, id)) == nil
}
func (c *cloudStore) roomFor(kind string) bool {
	entries, err := os.ReadDir(c.dir)
	if err != nil {
		return false
	}
	left := c.limit
	for _, entry := range entries {
		if strings.HasPrefix(entry.Name(), kind+"-") {
			left--
		}
	}
	return left > 0
}
func (c *cloudStore) leave(id, gid string) bool {
	var group club
	if !c.read("board", gid, &group) {
		_, err := os.Stat(c.file("board", gid))
		return errors.Is(err, os.ErrNotExist)
	}
	if group.Owner == id {
		return os.Remove(c.file("board", gid)) == nil
	}
	delete(group.Members, id)
	return c.write("board", gid, group)
}

func (c *cloudStore) apply(cmd cloudCommand) cloudResult {
	c.mu.Lock()
	defer c.mu.Unlock()
	fail := func(reason string) cloudResult { return cloudResult{Error: reason} }
	if c.dir == "" {
		return fail("offline")
	}
	if err := os.MkdirAll(c.dir, 0700); err != nil {
		return fail("storage")
	}
	var account cloudAccount
	if cmd.Op == "create" {
		if cmd.Key != "" || !validSave(cmd.Save) {
			return fail("invalid")
		}
		if !c.roomFor("save") {
			return fail("full")
		}
		key := "S-" + rand.Text()
		id := cloudID(key, "S-")
		account = cloudAccount{Revision: 1, Save: cmd.Save}
		if id == "" || !c.write("save", id, account) {
			return fail("storage")
		}
		return cloudResult{Key: key, Revision: 1}
	}
	id := cloudID(cmd.Key, "S-")
	if id == "" || !c.read("save", id, &account) {
		return fail("unknown")
	}
	out := cloudResult{Revision: account.Revision}
	switch cmd.Op {
	case "pull":
		out.Save = account.Save
	case "push":
		if !validSave(cmd.Save) {
			return fail("invalid")
		}
		if account.Revision != cmd.Revision {
			return fail("conflict")
		}
		account.Revision++
		account.Save = cmd.Save
		if !c.write("save", id, account) {
			return fail("storage")
		}
		out.Revision = account.Revision
	case "delete":
		if account.Revision != cmd.Revision {
			return fail("conflict")
		}
		for gid := range account.Memberships {
			if !c.leave(id, gid) {
				return fail("storage")
			}
		}
		if os.Remove(c.file("save", id)) != nil {
			return fail("storage")
		}
		out.Revision = 0
	case "new_board", "board", "publish", "leave":
		gid := cloudID(cmd.Invite, "B-")
		var group club
		if cmd.Op == "new_board" {
			if !c.roomFor("board") {
				return fail("full")
			}
			out.Invite = "B-" + rand.Text()
			gid = cloudID(out.Invite, "B-")
			group = club{Owner: id, Members: make(map[string]clubMember)}
		} else if gid == "" || !c.read("board", gid, &group) || group.Members == nil {
			return fail("bad_invite")
		}
		if cmd.Op == "leave" {
			if !c.leave(id, gid) {
				return fail("storage")
			}
			delete(account.Memberships, gid)
			if !c.write("save", id, account) {
				return fail("storage")
			}
			return out
		}
		if cmd.Op != "board" {
			member, valid := updatedMember(group.Members[id], cmd)
			if !valid {
				return fail("invalid")
			}
			if _, member := group.Members[id]; !member && len(group.Members) >= maxClub {
				return fail("crowded")
			}
			if account.Memberships == nil {
				account.Memberships = make(map[string]bool)
			}
			if !account.Memberships[gid] {
				for old := range account.Memberships {
					if _, err := os.Stat(c.file("board", old)); errors.Is(err, os.ErrNotExist) {
						delete(account.Memberships, old)
					}
				}
				if len(account.Memberships) >= maxMemberships {
					return fail("too_many")
				}
				account.Memberships[gid] = true
				if !c.write("save", id, account) {
					return fail("storage")
				}
			}
			group.Members[id] = member
			if !c.write("board", gid, group) {
				return fail("storage")
			}
		}
		out.Owner = group.Owner == id
		for member, entry := range group.Members {
			entry.Self = member == id
			out.Members = append(out.Members, entry)
		}
		sort.Slice(out.Members, func(i, j int) bool { return out.Members[i].Name < out.Members[j].Name })
	default:
		return fail("invalid")
	}
	return out
}
