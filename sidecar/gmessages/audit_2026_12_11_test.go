// What the audit of 2026-12-11 found and fixed in this helper, each held by a test.
package main

import (
	"os"
	"testing"

	"go.mau.fi/mautrix-gmessages/pkg/libgm"
)

// Unpairing forgets the kept session whether or not Google can be told: with no client connected, the op used to
// answer "not paired" and leave session.json, with the Google account's cookies, where it was.
func TestAuditUnpairAlwaysForgets(t *testing.T) {
	old := dir
	dir = t.TempDir()
	defer func() { dir = old }()
	mu.Lock()
	cli, auth = nil, libgm.NewAuthData()
	saveSession()
	mu.Unlock()
	_ = os.WriteFile(sessionPath()+".tmp", []byte("{}"), 0o600)
	if _, err := os.Stat(sessionPath()); err != nil {
		t.Fatal("no session was kept to begin with")
	}
	if _, err := do(request{Op: "unpair"}); err != nil {
		t.Fatalf("unpair: %v", err)
	}
	for _, p := range []string{sessionPath(), sessionPath() + ".tmp"} {
		if _, err := os.Stat(p); !os.IsNotExist(err) {
			t.Fatalf("%s was left", p)
		}
	}
	mu.Lock()
	left := auth
	mu.Unlock()
	if left != nil {
		t.Fatal("the session was left in memory")
	}
}
