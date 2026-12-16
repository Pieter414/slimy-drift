package main

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func TestCommunityCommitAndRetry(t *testing.T) {
	cloud := newCloud(t.TempDir(), 10)
	store := newFriends(cloud)
	now := time.Now()
	author := store.apply(friendRequest{Op: "register", Name: "Ari"}, now)["key"].(string)
	reader := store.apply(friendRequest{Op: "register", Name: "Bri"}, now)["key"].(string)
	publication := friendRequest{Op: "publish", Key: author, Track: stormTrain, Name: "Storm train"}
	second := friendRequest{Op: "publish", Key: reader, Track: highRoad, Name: "High road"}

	// Stall one check while another account browses and attempts a test.
	checking, resume := make(chan struct{}), make(chan struct{})
	finished := make(chan reply, 1)
	store.certify = func(code string) bool {
		close(checking)
		<-resume
		return code == stormTrain
	}
	go func() { finished <- store.apply(publication, now) }()
	select {
	case <-checking:
	case <-time.After(5 * time.Second):
		t.Fatal("publication never reached the bot")
	}
	competing := make(chan reply, 1)
	go func() { competing <- store.apply(second, now) }()
	select {
	case result := <-competing:
		if result["error"] != "busy" || len(store.apply(friendRequest{Op: "courses"}, now)["courses"].([]reply)) != 0 {
			close(resume)
			t.Fatal("unverified entry leaked or another bot was started")
		}
	case <-time.After(5 * time.Second):
		close(resume)
		t.Fatal("the bot blocked the social lock")
	}
	close(resume)
	list := (<-finished)["courses"].([]reply)
	id := list[0]["id"].(string)
	store.certify = func(string) bool { t.Fatal("avoidable bot invocation"); return false }
	if store.apply(publication, now.Add(7*time.Second))["error"] != "duplicate" {
		t.Fatal("repeated publish not rejected before simulation")
	}
	store.apply(friendRequest{Op: "logout", Key: author}, now)
	second.Key = author
	if store.apply(second, now.Add(time.Second))["error"] != "busy" {
		t.Fatal("logout bypassed the validation cooldown")
	}

	for _, req := range []friendRequest{
		{Op: "rate", Key: reader, ID: id, Rating: 4},
		{Op: "favorite", Key: reader, ID: id, Favorite: true},
	} {
		if reply := store.apply(req, now); reply["error"] != nil {
			t.Fatal("first mutation failed")
		}
		account, _ := store.account(reader)
		if changed, reason := store.courseAction(req, account); changed || reason != "" {
			t.Fatal("an idempotent retry would rewrite storage", req.Op)
		}
	}
	// Read through a freshly loaded directory, including private state.
	reopened := newFriends(cloud)
	rows := reopened.apply(friendRequest{Op: "courses", Key: reader}, now)["courses"].([]reply)
	if len(rows) != 1 || rows[0]["track"] != stormTrain || rows[0]["stars"] != 4 || rows[0]["favorite"] != true || rows[0]["mine"] != false {
		t.Fatal("stored course or rating lost after reload")
	}
}

func TestCommunityHTTPBounds(t *testing.T) {
	service := newService(config{maxConnections: 8, capacity: 10, maxRooms: 2})
	handler := service.handler()
	serve := func(data string) int {
		t.Helper()
		w := httptest.NewRecorder()
		r := httptest.NewRequest(http.MethodPost, "/api/social", strings.NewReader(data))
		r.Header.Set("Content-Type", "application/json")
		handler.ServeHTTP(w, r)
		return w.Code
	}
	if serve(`{"op":"courses"}`) != http.StatusOK ||
		serve(`{"op":"courses"} {}`) != http.StatusBadRequest ||
		serve(fmt.Sprintf(`{"op":"publish","track":"%s"}`, strings.Repeat("x", maxWorkshopCode+1))) != http.StatusBadRequest ||
		serve(fmt.Sprintf(`{"op":"courses","name":"%s"}`, strings.Repeat("x", 4096))) != http.StatusBadRequest {
		t.Fatal("unexpected HTTP course request bounds")
	}
	if service.active != 0 || len(service.cloud.slots) != 0 {
		t.Fatal("rejected requests retained capacity")
	}
	db := service.friends
	now := time.Now()
	key := db.apply(friendRequest{Op: "register", Name: "Owner"}, now)["key"].(string)
	author, _ := db.account(key)
	db.certify = func(string) bool { t.Fatal("a full directory should not simulate"); return false }
	for i := range maxCommunity {
		owner := author
		if i >= 8 {
			owner = "other"
		}
		db.db.Courses[fmt.Sprintf("%016x", i)] = &communityCourse{
			Name: strings.Repeat("🌋", 28), Author: owner, Code: strings.Repeat("0", maxWorkshopCode),
		}
		if i == 7 {
			if _, why := db.courseSlot(highRoad, author); why != "full" {
				t.Fatal("per-author course limit")
			}
		}
	}
	if db.apply(friendRequest{Op: "publish", Key: key, Name: "Ninth", Track: highRoad}, now)["error"] != "full" {
		t.Fatal("global catalog limit")
	}
	db.db.People["other"] = &socialProfile{Name: strings.Repeat("🥞", 16)}
	body, err := json.Marshal(db.community("", now))
	if err != nil || len(body) > 192*1024 {
		t.Fatal("the largest catalog exceeds the Godot response limit")
	}
}
