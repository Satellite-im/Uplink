// What the audit of 2026-12-11 found and fixed in this helper, each held by a test.
package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"testing"
	"time"
)

// A file's address comes from the message. The cookies go only to X's file store, and no other address of X's is
// fetched at all: before, https://api.x.com/... passed and was asked for with auth_token and ct0.
func TestAuditFileAddresses(t *testing.T) {
	for _, u := range []string{"https://api.x.com/1.1/account/settings.json", "https://x.com/i/api/1.1/dm/inbox_initial_state.json", "https://evil.x.com.example/x", "http://ton.x.com/a"} {
		raw, _ := json.Marshal(map[string]string{"url": u, "kind": "image"})
		if _, err := parsePointer(raw); err == nil {
			t.Errorf("%s was taken as a file", u)
		}
	}
	for _, u := range []string{"https://ton.x.com/i/ton/data/dm/1/2/a.jpg", "https://ton.twitter.com/1.1/ton/data/dm/1/2/a.jpg", "https://pbs.twimg.com/dm_gif_preview/1/a.jpg", "https://video.twimg.com/dm_video/1/a.mp4"} {
		raw, _ := json.Marshal(map[string]string{"url": u, "kind": "image"})
		if _, err := parsePointer(raw); err != nil {
			t.Errorf("%s was refused: %v", u, err)
		}
	}
	for host, want := range map[string]bool{"ton.x.com": true, "ton.twitter.com": true, "api.x.com": false, "x.com": false, "pbs.twimg.com": false, "video.twimg.com": false, "evil.ton.x.com": false} {
		if cookieHost(host) != want {
			t.Errorf("cookieHost(%s) = %v", host, !want)
		}
	}
}

// A sealed file's name is put into an address of X's file store: nothing that could step out of its folder.
func TestAuditSealedPointer(t *testing.T) {
	for _, hash := range []string{"..", "a..b", "%2e%2e%2fx", "a%2fb"} {
		raw, _ := json.Marshal(map[string]string{"conv": "1:2", "hash": hash})
		if _, err := parsePointer(raw); err == nil {
			t.Errorf("hash %q was taken", hash)
		}
	}
}

// Signing out empties the log, which names chats and people by id.
func TestAuditForgetEmptiesLog(t *testing.T) {
	old := dir
	dir = t.TempDir()
	defer func() { dir = old }()
	logPath := filepath.Join(dir, "twitter.log")
	_ = os.WriteFile(logPath, []byte("who talked to whom\n"), 0o600)
	_ = os.WriteFile(sessionPath(), []byte("{}"), 0o600)
	forgetFiles()
	if st, err := os.Stat(logPath); err != nil || st.Size() != 0 {
		t.Fatalf("the log was left: %v %v", st, err)
	}
	if _, err := os.Stat(sessionPath()); !os.IsNotExist(err) {
		t.Fatal("the session was left")
	}
}

// Signing out waits for a save under way, so the save cannot write the session back after it is removed.
func TestAuditForgetWaitsForSave(t *testing.T) {
	old := dir
	dir = t.TempDir()
	defer func() { dir = old }()
	a := &account{}
	a.saveLock.Lock()
	done := make(chan struct{})
	go func() { forgetAccount(a); close(done) }()
	select {
	case <-done:
		t.Fatal("forgot while a save was under way")
	case <-time.After(100 * time.Millisecond):
	}
	// The save finishes: it writes the session, and only then is everything removed.
	_ = os.WriteFile(sessionPath(), []byte("{}"), 0o600)
	a.saveLock.Unlock()
	<-done
	if _, err := os.Stat(sessionPath()); !os.IsNotExist(err) {
		t.Fatal("the session a late save wrote was left")
	}
}
