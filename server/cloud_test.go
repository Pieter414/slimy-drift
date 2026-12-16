package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"maps"
	"net/http"
	"net/http/httptest"
	"os"
	"sync"
	"testing"
)

func fakeSave(s string) []byte {
	body := fmt.Sprintf(`{"name":%q}`, s)
	return []byte(fmt.Sprintf("SDP1\n%x\n%s", sha256.Sum256([]byte(body)), body))
}

func TestCloudRevisionAndKeys(t *testing.T) {
	dir := t.TempDir()
	c := newCloud(dir, 1)
	original := fakeSave("Before")
	account := c.apply(cloudCommand{Op: "create", Save: original})
	if account.Error != "" || account.Revision != 1 || len(account.Key) != 28 {
		t.Fatal("couldn't create a save", account.Error)
	}
	if n := c.apply(cloudCommand{Op: "create", Save: original}); n.Error != "full" {
		t.Fatal("uncapped cloud")
	}
	changed := fakeSave("After")
	var start sync.WaitGroup
	result := make(chan cloudResult, 2)
	for range 2 {
		start.Go(func() { result <- c.apply(cloudCommand{Op: "push", Key: account.Key, Revision: 1, Save: changed}) })
	}
	start.Wait()
	a, b := <-result, <-result
	if a.Error+b.Error != "conflict" || a.Revision+b.Revision != 2 {
		t.Fatal("concurrent saves overwrote each other")
	}
	restarted := newCloud(dir, 1)
	fetched := restarted.apply(cloudCommand{Op: "pull", Key: account.Key})
	if !bytes.Equal(fetched.Save, changed) || fetched.Revision != 2 {
		t.Fatal("disk restore")
	}
	changed[len(changed)-2] = 'x'
	if validSave(changed) || validSave(append(original, 0)) {
		t.Fatal("accepted invalid checksum")
	}
	for _, key := range []string{"", "../wrong", "B-" + account.Key[2:]} {
		if value := c.apply(cloudCommand{Op: "pull", Key: key}); value.Error != "unknown" || len(value.Save) > 0 {
			t.Fatal("bad key")
		}
	}
	for _, rev := range []int{1, 2} {
		result := c.apply(cloudCommand{Op: "delete", Revision: rev, Key: account.Key})
		if (rev == 2) != (result.Error == "") {
			t.Fatal("stale delete")
		}
	}
	files, err := os.ReadDir(dir)
	if err != nil || len(files) != 0 {
		t.Fatal("pending cloud files")
	}
}

func TestCloudClubs(t *testing.T) {
	c := newCloud(t.TempDir(), 3)
	one := c.apply(cloudCommand{Op: "create", Save: fakeSave("confidential save")})
	two := c.apply(cloudCommand{Op: "create", Save: fakeSave("not on the scoreboard")})
	times := map[string]int{"tide_ice8_1234cdef_2": 143550}
	club := c.apply(cloudCommand{Op: "new_board", Key: one.Key, Name: "Arc", Times: times})
	if !club.Owner || len(club.Invite) != 28 || len(club.Members) != 1 || !club.Members[0].Self {
		t.Fatal("club creation", club.Error)
	}
	query := cloudCommand{Op: "board", Key: two.Key, Invite: club.Invite}
	result := c.apply(query)
	if result.Owner || result.Members[0].Self || result.Members[0].Name != "Arc" {
		t.Fatal("friend data wrong")
	}
	data, _ := json.Marshal(result)
	for _, private := range []string{one.Key, two.Key, club.Invite, "confidential", "save", "key", "memberships"} {
		if bytes.Contains(data, []byte(private)) {
			t.Fatal("non-shared field leaked")
		}
	}
	if c.apply(cloudCommand{Op: "board", Key: two.Key, Invite: one.Key}).Error != "bad_invite" {
		t.Fatal("invalid invite")
	}
	publish := cloudCommand{Op: "publish", Key: two.Key, Name: "B", Invite: club.Invite, Times: times}
	if len(c.apply(publish).Members) != 2 || len(c.apply(publish).Members) != 2 {
		t.Fatal("duplicate posts")
	}
	publish.Times = map[string]int{"tide_ice8_1234cdef_2": 720001}
	if c.apply(publish).Error != "invalid" {
		t.Fatal("unbounded record")
	}
	publish.Times = map[string]int{"tide_ice7_1234cdef_2": 160000}
	if c.apply(publish).Error != "invalid" {
		t.Fatal("obsolete record")
	}
	if c.apply(cloudCommand{Op: "delete", Key: two.Key, Revision: 1}).Error != "" {
		t.Fatal("profile removal")
	}
	query.Key = one.Key
	if len(c.apply(query).Members) != 1 {
		t.Fatal("retained private member")
	}
	if c.apply(cloudCommand{Op: "leave", Key: one.Key, Invite: club.Invite}).Error != "" || c.apply(query).Error != "bad_invite" {
		t.Fatal("board disband")
	}
}

func TestCloudPostsPreserveBestsUntilRemoval(t *testing.T) {
	c := newCloud(t.TempDir(), 2)
	owner := c.apply(cloudCommand{Op: "create", Save: fakeSave("Owner")})
	guest := c.apply(cloudCommand{Op: "create", Save: fakeSave("Guest")})
	board := c.apply(cloudCommand{Op: "new_board", Key: owner.Key, Name: "Owner"})
	post := func(name string, times map[string]int, want map[string]int) {
		t.Helper()
		result := c.apply(cloudCommand{Op: "publish", Invite: board.Invite, Key: guest.Key, Name: name, Times: times})
		if result.Error != "" || len(result.Members) != 2 {
			t.Fatal("post failed", result.Error)
		}
		for _, member := range result.Members {
			if member.Self {
				if member.Name != name || member.Times == nil || !maps.Equal(member.Times, want) {
					t.Fatalf("wrong posted records: got %v, want %v", member.Times, want)
				}
				return
			}
		}
		t.Fatal("posted driver missing")
	}
	const lap = "tide_ice8_01234567_1"
	const longer = "tide_ice8_01234567_2"
	const second = "bali_ice8_76543210_1"
	const revised = "tide_ice8_cdef1234_1"
	first := map[string]int{lap: 90111, longer: 190000}
	post("Guest", first, first)
	post("New name", nil, first)
	post("New name", map[string]int{}, first)
	merged := map[string]int{lap: 90111, longer: 181222, second: 85234}
	post("Guest", map[string]int{lap: 90222, longer: 181222, second: 85234}, merged)
	// Never compare times across fingerprints or keep two layouts per slot.
	post("Guest", map[string]int{revised: 95000}, map[string]int{revised: 95000, longer: 181222, second: 85234})
	if result := c.apply(cloudCommand{Op: "leave", Invite: board.Invite, Key: guest.Key}); result.Error != "" {
		t.Fatal("remove failed", result.Error)
	}
	post("Guest", nil, map[string]int{})
}

func TestCloudBoardRecordLimits(t *testing.T) {
	full := make(map[string]int)
	for id := range tracks {
		for laps := 1; laps <= 5; laps++ {
			full[fmt.Sprintf("%s_ice8_12345678_%d", id, laps)] = laps * lapTimeMS
		}
	}
	if len(full) != maxMemberTimes {
		t.Fatal("review the board limit after changing the circuit count")
	}
	cmd := cloudCommand{Op: "new_board", Name: "Driver", Times: full}
	c := newCloud(t.TempDir(), maxClub)
	for i := range maxClub {
		cmd.Key = c.apply(cloudCommand{Op: "create", Save: fakeSave("Driver")}).Key
		result := c.apply(cmd)
		if result.Error != "" || len(result.Members) != i+1 {
			t.Fatal("full board failed at member", i+1, result.Error)
		}
		if i == 0 {
			cmd.Op, cmd.Invite = "publish", result.Invite
		}
	}
	reply := c.apply(cloudCommand{Op: "board", Key: cmd.Key, Invite: cmd.Invite})
	raw, err := json.Marshal(reply)
	if err != nil || len(reply.Members) != maxClub || len(raw) > 256*1024 {
		t.Fatal("full board exceeds disk or response limits")
	}
	cmd.Times = map[string]int{"tide_ice8_11111111_2": 124111, "tide_ice8_22222222_2": 151000}
	if result := c.apply(cmd); result.Error != "invalid" {
		t.Fatal("ambiguous layout accepted")
	}
	// A layout update in a full board still occupies just one slot.
	cmd.Times = map[string]int{"tide_ice8_11111111_2": 124111}
	if result := c.apply(cmd); result.Error != "" {
		t.Fatal("slot replacement failed", result.Error)
	}
}

func TestCloudHTTP(t *testing.T) {
	handler := newService(config{cloudDir: t.TempDir(), cloudLimit: 3, maxConnections: 8}).handler()
	raw, _ := json.Marshal(cloudCommand{Op: "create", Save: fakeSave("Joy")})
	for _, tc := range []struct {
		origin string
		data   []byte
		status int
	}{
		{"https://wrong.example", raw, 403},
		{"https://game.example", append(raw, '!'), 400},
		{"https://game.example", bytes.Repeat([]byte{' '}, 300*1024), 400},
		{"https://game.example", raw, 200},
	} {
		req := httptest.NewRequest(http.MethodPost, "https://game.example/api/sync", bytes.NewReader(tc.data))
		req.Header.Set("Origin", tc.origin)
		req.Header.Set("Content-Type", "application/json")
		res := httptest.NewRecorder()
		handler.ServeHTTP(res, req)
		if res.Code != tc.status || res.Header().Get("Cache-Control") != "no-store" {
			t.Fatal("HTTP status", res.Code)
		}
		if tc.status == 200 && !bytes.Contains(res.Body.Bytes(), []byte(`"key":"S-`)) {
			t.Fatal("no key")
		}
	}
}
