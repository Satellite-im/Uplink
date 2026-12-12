// What the audit of 2026-12-11 found and fixed in this helper, each held by a test.
package main

import (
	"os"
	"path/filepath"
	"testing"
)

// Signing out empties the log, which names chats and people by id.
func TestAuditForgetEmptiesLog(t *testing.T) {
	old := dir
	dir = t.TempDir()
	defer func() { dir = old }()
	logPath := filepath.Join(dir, "slack.log")
	_ = os.WriteFile(logPath, []byte("who talked to whom\n"), 0o600)
	forgetFiles()
	if st, err := os.Stat(logPath); err != nil || st.Size() != 0 {
		t.Fatalf("the log was left: %v %v", st, err)
	}
}

// Only what has the shape of a Slack id is looked up as a person: a message full of made-up mentions used to cost a
// users.info each, on the one goroutine that reads the live stream.
func TestAuditMentionsAreIds(t *testing.T) {
	got := mentions("<@U024BE7LH> <@W1ABC|name> <@../../a> <@not an id> <@u024be7lh> <@>")
	if len(got) != 2 || got[0] != "U024BE7LH" || got[1] != "W1ABC" {
		t.Fatalf("mentions = %q", got)
	}
}

// A session.json from before there were several workspaces does not outlive the sessions.json that took its place.
func TestOldSessionIsRemoved(t *testing.T) {
	was := dir
	dir = t.TempDir()
	defer func() { dir = was }()
	s := session{Team: "T1", Me: "U1", Token: "xoxc-1", Cookies: map[string]string{cookieD: "d"}}
	if err := saveSessions(sessionsPath(), []session{s}); err != nil {
		t.Fatal(err)
	}
	if err := saveSession(oldSessionPath(), s); err != nil {
		t.Fatal(err)
	}
	if got := keptSessions(); len(got) != 1 {
		t.Fatalf("kept %d sessions", len(got))
	}
	if _, err := os.Stat(oldSessionPath()); !os.IsNotExist(err) {
		t.Fatal("the old session is still there")
	}
}
