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
	if err := openStore(); err != nil {
		t.Fatal(err)
	}
	logPath := filepath.Join(dir, "whatsapp.log")
	_ = os.WriteFile(logPath, []byte("who talked to whom\n"), 0o600)
	if err := forget(); err != nil {
		t.Fatal(err)
	}
	if st, err := os.Stat(logPath); err != nil || st.Size() != 0 {
		t.Fatalf("the log was left: %v %v", st, err)
	}
}
