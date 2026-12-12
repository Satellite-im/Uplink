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
	logPath := filepath.Join(dir, "discord.log")
	_ = os.WriteFile(logPath, []byte("who talked to whom\n"), 0o600)
	forgetFiles()
	if st, err := os.Stat(logPath); err != nil || st.Size() != 0 {
		t.Fatalf("the log was left: %v %v", st, err)
	}
}

// The servers left out of Uplink stay out at the next start, from before the gateway connects; someone else who signs
// in later doesn't take them up; and signing out forgets them, with no save on its way writing anything back.
func TestServersOffAreKept(t *testing.T) {
	h := setup(t)
	h.signIn()
	a := current()
	a.leaveOut([]string{"111111111111111111", "not-an-id"})
	next := &account{me: a.me, cli: h.f, subscribed: map[string]bool{}}
	next.keptOut()
	if !next.leftOut("111111111111111111") || next.leftOut("222222222222222222") {
		t.Fatal("the servers left out were not kept")
	}
	other := &account{me: "someone-else", cli: h.f, subscribed: map[string]bool{}}
	other.keptOut()
	if other.leftOut("111111111111111111") {
		t.Fatal("someone else's choice was taken up")
	}
	if _, err := os.Stat(sessionPath()); err != nil {
		t.Fatal("no session was kept to begin with")
	}
	drop(a)
	forgetFiles()
	a.keep()
	a.leaveOut([]string{"111111111111111111"})
	for _, path := range []string{sessionPath(), offPath()} {
		if _, err := os.Stat(path); !os.IsNotExist(err) {
			t.Errorf("%s came back after signing out", filepath.Base(path))
		}
	}
}
