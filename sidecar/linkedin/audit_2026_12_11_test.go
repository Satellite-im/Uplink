// What the audit of 2026-12-11 found and fixed in this helper, each held by a test.
package main

import (
	"os"
	"path/filepath"
	"testing"
	"time"
)

// Signing out empties the log, which names chats and people by id.
func TestAuditForgetEmptiesLog(t *testing.T) {
	old := dir
	dir = t.TempDir()
	defer func() { dir = old }()
	logPath := filepath.Join(dir, "linkedin.log")
	_ = os.WriteFile(logPath, []byte("who talked to whom\n"), 0o600)
	forgetFiles()
	if st, err := os.Stat(logPath); err != nil || st.Size() != 0 {
		t.Fatalf("the log was left: %v %v", st, err)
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
	_ = os.WriteFile(sessionPath(), []byte("{}"), 0o600)
	a.saveLock.Unlock()
	<-done
	if _, err := os.Stat(sessionPath()); !os.IsNotExist(err) {
		t.Fatal("the session a late save wrote was left")
	}
}
