package main

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"sync"
	"testing"
	"time"
)

func TestSocialIdentityAndPrivateClubs(t *testing.T) {
	dir := t.TempDir()
	cloud := newCloud(dir, 10)
	store := newFriends(cloud)
	now := time.Now()
	act := func(cmd friendRequest) reply {
		t.Helper()
		v := store.apply(cmd, now)
		if v["error"] != nil {
			t.Fatalf("%s failed: %v", cmd.Op, v["error"])
		}
		return v
	}
	me := act(friendRequest{Op: "register", Name: "Hani"})
	them := act(friendRequest{Op: "register", Name: "Ani"})
	meKey, themKey := me["key"].(string), them["key"].(string)
	meID, themID := me["id"].(string), them["id"].(string)
	if store.apply(friendRequest{Op: "status", Key: meID}, now)["error"] != "signin" {
		t.Fatal("public code authenticated")
	}
	act(friendRequest{Op: "request", Key: themKey, ID: meID})
	if store.apply(friendRequest{Op: "invite", Key: themKey, ID: meID, Code: "ABC234"}, now)["error"] == nil {
		t.Fatal("one-way invite leaked")
	}
	v := act(friendRequest{Op: "accept", Key: meKey, ID: themID})
	if len(v["friends"].([]reply)) != 1 || len(v["requests"].([]reply)) != 0 {
		t.Fatal("mutual request failed")
	}
	act(friendRequest{Op: "follow", Key: themKey, ID: meID})
	act(friendRequest{Op: "gather", Key: meKey, Code: "ABC234"})
	state := act(friendRequest{Op: "status", Key: themKey})
	row := state["friends"].([]reply)[0]
	if row["code"] != "ABC234" || row["online"] != true {
		t.Fatal("party invitation not delivered")
	}
	now = now.Add(6 * time.Minute)
	state = act(friendRequest{Op: "status", Key: themKey})
	row = state["friends"].([]reply)[0]
	if row["code"] != nil || row["online"] != false {
		t.Fatal("old presence leaked")
	}
	group := act(friendRequest{Op: "club_create", Key: meKey, Name: "Sundays", Color: 4, Emblem: 3})["club"].(reply)
	token := group["invite"].(string)
	member := act(friendRequest{Op: "club_join", Key: themKey, Invite: token})["club"].(reply)
	if member["invite"] != nil || len(member["members"].([]reply)) != 2 {
		t.Fatal("club permissions")
	}
	if store.apply(friendRequest{Op: "club_style", Key: themKey, Name: "abc"}, now)["error"] != "owner" {
		t.Fatal("non-owner renamed club")
	}
	raw, _ := os.ReadFile(cloud.file("social", directoryID))
	if strings.Contains(string(raw), meKey) || strings.Contains(string(raw), themKey) || strings.Contains(string(raw), "ABC234") {
		t.Fatal("persistent secret or room code")
	}
	store = newFriends(cloud)
	state = act(friendRequest{Op: "status", Key: meKey})
	if len(state["friends"].([]reply)) != 1 || state["club"].(reply)["name"] != "Sundays" {
		t.Fatal("lost private group on restart")
	}
	act(friendRequest{Op: "club_remove", Key: meKey, ID: themID})
	if store.apply(friendRequest{Op: "club_join", Key: themKey, Invite: token}, now)["error"] == nil {
		t.Fatal("revoked invite accepted")
	}
	act(friendRequest{Op: "block", Key: meKey, ID: themID})
	if store.apply(friendRequest{Op: "request", Key: themKey, ID: meID}, now)["error"] == nil {
		t.Fatal("blocked request")
	}
	act(friendRequest{Op: "unblock", Key: meKey, ID: themID})
	act(friendRequest{Op: "request", Key: themKey, ID: meID})
}

func TestCommunityBoundedAndPrivate(t *testing.T) {
	store := newFriends(newCloud("", 20))
	store.certify = func(s string) bool { return s == demoWorkshop }
	now := time.Now()
	a := store.apply(friendRequest{Op: "register", Name: "Hani"}, now)["key"].(string)
	b := store.apply(friendRequest{Op: "register", Name: "Tina"}, now)["key"].(string)
	invalid := store.apply(friendRequest{Op: "publish", Key: a, Name: "X", Track: strings.Repeat("!", 72)}, now)
	if invalid["error"] != "course" {
		t.Fatal("published invalid course")
	}
	now = now.Add(6 * time.Second)
	v := store.apply(friendRequest{Op: "publish", Key: a, Name: "Slime 8", Track: demoWorkshop}, now)
	id := v["courses"].([]reply)[0]["id"].(string)
	for _, x := range []int{4, 3, 5} {
		store.apply(friendRequest{Op: "rate", Key: b, ID: id, Rating: x}, now)
	}
	personal := store.apply(friendRequest{Op: "favorite", Key: b, ID: id, Favorite: true}, now)["courses"].([]reply)[0]
	if personal["rating"] != 5.0 || personal["votes"] != 1 || personal["favorite"] != true || personal["featured"] != true {
		t.Fatal("rating replacement, favorite or spotlight failed")
	}
	public := store.apply(friendRequest{Op: "courses"}, now)["courses"].([]reply)[0]
	if public["stars"] != 0 || public["favorite"] != false || public["mine"] != false {
		t.Fatal("personal fields leaked")
	}
	if store.apply(friendRequest{Op: "withdraw", Key: b, ID: id}, now)["error"] != "owner" {
		t.Fatal("non-author delete")
	}
	if len(store.apply(friendRequest{Op: "withdraw", Key: a, ID: id}, now)["courses"].([]reply)) != 0 {
		t.Fatal("withdrawal failed")
	}
}

func TestFriendsHTTPAndConcurrency(t *testing.T) {
	s := newService(config{maxConnections: 60, capacity: 10, maxRooms: 3})
	handler := s.handler()
	serve := func(body string) (int, reply) {
		w := httptest.NewRecorder()
		r := httptest.NewRequest(http.MethodPost, "/api/social", strings.NewReader(body))
		r.Header.Set("Content-Type", "application/json")
		handler.ServeHTTP(w, r)
		var v reply
		if json.Unmarshal(w.Body.Bytes(), &v) != nil || w.Header().Get("Cache-Control") != "no-store" {
			t.Error("response encoding")
		}
		return w.Code, v
	}
	if code, _ := serve(`{"op":"register","name":"Nora","owner":true}`); code != 400 {
		t.Fatal("unknown fields")
	}
	_, v := serve(`{"op":"register","name":"Nora"}`)
	key := v["key"].(string)
	var wg sync.WaitGroup
	for i := 0; i < 4; i++ {
		wg.Go(func() {
			code, result := serve(fmt.Sprintf(`{"op":"status","key":"%s"}`, key))
			if code != 200 || result["name"] != "Nora" || result["key"] != nil {
				t.Error("request leaked or lost")
			}
		})
	}
	wg.Wait()
	if _, result := serve(fmt.Sprintf(`{"op":"delete_profile","key":"%s"}`, key)); result["error"] != "confirm" {
		t.Fatal("missing deletion confirmation")
	}
	code, result := serve(fmt.Sprintf(`{"op":"delete_profile","key":"%s","id":"%s"}`, key, v["id"]))
	if code != http.StatusOK || len(result) != 1 || result["ok"] != true {
		t.Fatal("profile deletion did not return a plain acknowledgement")
	}
}
