package main

import (
	"bytes"
	"encoding/json"
	"path/filepath"
	"testing"
	"time"
)

func TestDeleteProfileReferences(t *testing.T) {
	for _, storage := range []string{"memory", "disk"} {
		t.Run(storage, func(t *testing.T) {
			var dir string
			if storage == "disk" {
				dir = t.TempDir()
			}
			cloud := newCloud(dir, 10)
			store := newFriends(cloud)
			store.certify = func(string) bool { return true }
			now := time.Now()
			do := func(cmd friendRequest) reply {
				t.Helper()
				out := store.apply(cmd, now)
				if out["error"] != nil {
					t.Fatalf("%s failed: %v", cmd.Op, out["error"])
				}
				return out
			}
			register := func(name string) (string, string) {
				out := do(friendRequest{Op: "register", Name: name})
				return out["key"].(string), out["id"].(string)
			}
			key, id := register("Mina")
			friend, fid := register("Jin")
			temp, tid := register("Ari")
			other, oid := register("Bo")
			do(friendRequest{Op: "request", Key: key, ID: fid})
			do(friendRequest{Op: "accept", Key: friend, ID: id})
			do(friendRequest{Op: "follow", Key: friend, ID: id})
			do(friendRequest{Op: "invite", Key: key, ID: fid, Code: "ABC234"})
			do(friendRequest{Op: "request", Key: key, ID: oid})
			do(friendRequest{Op: "block", Key: other, ID: tid})
			group := do(friendRequest{Op: "club_create", Key: key, Name: "Cool Slimes"})["club"].(reply)
			invite := group["invite"].(string)
			do(friendRequest{Op: "club_join", Key: friend, Invite: invite})
			do(friendRequest{Op: "club_join", Key: temp, Invite: invite})
			courses := do(friendRequest{Op: "publish", Key: friend, Name: "Harbor", Track: highRoad})
			ref := courses["courses"].([]reply)[0]["id"].(string)
			do(friendRequest{Op: "publish", Key: key, Name: "Valley", Track: stormTrain})
			do(friendRequest{Op: "rate", Key: key, ID: ref, Rating: 2})
			do(friendRequest{Op: "favorite", Key: key, ID: ref, Favorite: true})
			do(friendRequest{Op: "rate", Key: other, ID: ref, Rating: 5})

			for _, cmd := range []friendRequest{
				{Op: "delete_profile", Key: id, ID: id},
				{Op: "delete_profile", Key: key},
				{Op: "delete_profile", Key: friend, ID: id},
			} {
				if store.apply(cmd, now)["error"] == nil {
					t.Fatal("deletion without matching credential and public ID")
				}
			}
			do(friendRequest{Op: "delete_profile", Key: temp, ID: tid})
			if len(do(friendRequest{Op: "status", Key: friend})["club"].(reply)["members"].([]reply)) != 2 {
				t.Fatal("member deletion did not preserve the club")
			}
			if out := do(friendRequest{Op: "delete_profile", Key: key, ID: id}); len(out) != 1 || out["ok"] != true {
				t.Fatal("deletion response")
			}
			if store.online[id] != nil || store.online[fid].follows != "" || len(store.online[fid].inbox) != 0 || len(store.retryAfter) != 1 {
				t.Fatal("deleted profile still present in party, invitation or validation state")
			}
			if dir != "" {
				store = newFriends(cloud)
			}
			if store.apply(friendRequest{Op: "status", Key: key}, now)["error"] != "signin" ||
				store.apply(friendRequest{Op: "club_join", Key: other, Invite: invite}, now)["error"] != "unknown" {
				t.Fatal("old credentials still work")
			}
			state := do(friendRequest{Op: "status", Key: friend})
			if len(state["friends"].([]reply)) != 0 || state["club"] != nil {
				t.Fatal("owner deletion left friends or club")
			}
			rows := do(friendRequest{Op: "courses", Key: friend})["courses"].([]reply)
			if len(rows) != 1 || rows[0]["id"] != ref || rows[0]["votes"] != 1 || rows[0]["rating"] != 5.0 {
				t.Fatal("authored courses or ratings were not removed cleanly")
			}
			raw, err := json.Marshal(store.db)
			if err != nil || bytes.Contains(raw, []byte(id)) || bytes.Contains(raw, []byte(tid)) {
				t.Fatal("deleted ID remains in social storage")
			}
		})
	}
}

func TestDeleteProfileWriteFailure(t *testing.T) {
	dir := t.TempDir()
	cloud := newCloud(dir, 4)
	store := newFriends(cloud)
	now := time.Now()
	me := store.apply(friendRequest{Op: "register", Name: "Aya"}, now)
	them := store.apply(friendRequest{Op: "register", Name: "Jin"}, now)
	key, id := me["key"].(string), me["id"].(string)
	friend, fid := them["key"].(string), them["id"].(string)
	store.apply(friendRequest{Op: "request", Key: key, ID: fid}, now)
	store.apply(friendRequest{Op: "accept", Key: friend, ID: id}, now)
	store.apply(friendRequest{Op: "invite", Key: key, ID: fid, Code: "ABC234"}, now)
	cloud.dir = filepath.Join(dir, "missing")
	if store.apply(friendRequest{Op: "delete_profile", Key: key, ID: id}, now)["error"] != "storage" {
		t.Fatal("failed write was reported as a success")
	}
	cloud.dir = dir
	if store.apply(friendRequest{Op: "status", Key: key}, now)["id"] != id {
		t.Fatal("profile not restored")
	}
	rows := store.apply(friendRequest{Op: "status", Key: friend}, now)["friends"].([]reply)
	if len(rows) != 1 || rows[0]["code"] != "ABC234" || rows[0]["online"] != true {
		t.Fatal("failed write damaged relationships or presence")
	}
}

func TestDeleteProfileLeavesCloudData(t *testing.T) {
	cloud := newCloud(t.TempDir(), 2)
	save := fakeSave("Luna")
	account := cloud.apply(cloudCommand{Op: "create", Save: save})
	board := cloud.apply(cloudCommand{Op: "new_board", Key: account.Key, Name: "Luna"})
	store := newFriends(cloud)
	now := time.Now()
	me := store.apply(friendRequest{Op: "register", Name: "Luna"}, now)
	id := me["id"].(string)
	if store.apply(friendRequest{Op: "delete_profile", Key: account.Key, ID: id}, now)["error"] != "signin" {
		t.Fatal("cloud credential authorized social deletion")
	}
	if store.apply(friendRequest{Op: "delete_profile", Key: me["key"].(string), ID: id}, now)["ok"] != true {
		t.Fatal("profile removal failed")
	}
	if !bytes.Equal(cloud.apply(cloudCommand{Op: "pull", Key: account.Key}).Save, save) ||
		!cloud.apply(cloudCommand{Op: "board", Key: account.Key, Invite: board.Invite}).Owner {
		t.Fatal("social deletion affected a cloud save or time board")
	}
}

func TestDeleteProfileDuringPublish(t *testing.T) {
	store := newFriends(newCloud(t.TempDir(), 2))
	now := time.Now()
	me := store.apply(friendRequest{Op: "register", Name: "Luna"}, now)
	key, id := me["key"].(string), me["id"].(string)
	checking, resume := make(chan struct{}), make(chan struct{})
	store.certify = func(string) bool {
		close(checking)
		<-resume
		return true
	}
	committed := make(chan reply, 1)
	go func() {
		committed <- store.apply(friendRequest{Op: "publish", Key: key, Name: "Night", Track: highRoad}, now)
	}()
	select {
	case <-checking:
	case <-time.After(5 * time.Second):
		t.Fatal("validation never started")
	}
	deleted := store.apply(friendRequest{Op: "delete_profile", Key: key, ID: id}, now)
	close(resume)
	if deleted["ok"] != true || (<-committed)["error"] != "signin" ||
		len(store.db.Courses) != 0 || len(store.retryAfter) != 0 || len(store.online) != 0 {
		t.Fatal("in-flight publication survived deletion")
	}
}
