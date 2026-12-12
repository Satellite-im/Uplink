// What the audit of 2026-12-11 found and fixed in this helper, each held by a test.
package main

import (
	"context"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"testing"
)

// Signing out empties the log, which names chats and people by id.
func TestAuditForgetEmptiesLog(t *testing.T) {
	old := dir
	dir = t.TempDir()
	defer func() { dir = old }()
	logPath := filepath.Join(dir, "instagram.log")
	_ = os.WriteFile(logPath, []byte("who talked to whom\n"), 0o600)
	forgetFiles()
	if st, err := os.Stat(logPath); err != nil || st.Size() != 0 {
		t.Fatalf("the log was left: %v %v", st, err)
	}
}

// A person's picture is fetched over https or not at all: an http:// address used to be asked for as it was.
func TestAuditAvatarHTTPSOnly(t *testing.T) {
	old := dir
	dir = t.TempDir()
	defer func() { dir = old }()
	hit := false
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { hit = true; _, _ = w.Write([]byte("png")) }))
	defer srv.Close()
	if p := fetchAvatar(context.Background(), srv.URL+"/pic.jpg"); p != "" || hit {
		t.Fatalf("an http picture was fetched: %q, asked %v", p, hit)
	}
}

// A redirect away from https is not followed.
func TestAuditRedirectStaysHTTPS(t *testing.T) {
	to, _ := url.Parse("http://127.0.0.1:8080/x")
	if err := mediaHTTP.CheckRedirect(&http.Request{URL: to}, []*http.Request{{}}); err == nil {
		t.Fatal("a redirect to http was followed")
	}
	to, _ = url.Parse("https://scontent.cdninstagram.com/x")
	if err := mediaHTTP.CheckRedirect(&http.Request{URL: to}, []*http.Request{{}}); err != nil {
		t.Fatalf("a redirect to https was refused: %v", err)
	}
}
