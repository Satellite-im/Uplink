// What the audit of 2026-12-11 found and fixed in this helper, each held by a test.
package main

import (
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"testing"
)

// A file is fetched from Meta's servers and nowhere else (PROTOCOL.md): a redirect is held to that too. Before, only
// the first address was checked.
func TestAuditRedirectStaysWithMeta(t *testing.T) {
	for u, ok := range map[string]bool{"http://127.0.0.1:8080/x": false, "https://example.com/x": false, "http://scontent.xx.fbcdn.net/x": false, "https://scontent.xx.fbcdn.net/x": true} {
		to, _ := url.Parse(u)
		err := fileClient.CheckRedirect(&http.Request{URL: to}, []*http.Request{{}})
		if (err == nil) != ok {
			t.Errorf("redirect to %s: %v", u, err)
		}
	}
}

// Signing out removes a half-written session (it holds the cookies) and empties the log.
func TestAuditWipeLeavesNothing(t *testing.T) {
	old := dir
	dir = t.TempDir()
	defer func() { closeKeys(); dir = old }()
	part, logPath := sessionPath(dir)+".part", filepath.Join(dir, "messenger.log")
	_ = os.WriteFile(part, []byte("{\"cookies\":{}}"), 0o600)
	_ = os.WriteFile(logPath, []byte("who talked to whom\n"), 0o600)
	if err := wipe(); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(part); !os.IsNotExist(err) {
		t.Fatal("the half-written session was left")
	}
	if st, err := os.Stat(logPath); err != nil || st.Size() != 0 {
		t.Fatalf("the log was left: %v %v", st, err)
	}
}
