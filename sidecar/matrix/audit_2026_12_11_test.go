package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"maunium.net/go/mautrix/crypto/attachment"
	"maunium.net/go/mautrix/event"
)

// A server out on the network without encryption is refused until the person has been asked (L9).
func TestPlainBase(t *testing.T) {
	for base, want := range map[string]bool{
		"http://matrix.example.com": true, "HTTP://8.8.8.8:8008": true, "http://[2001:db8::1]": true,
		"https://matrix.example.com": false, "http://localhost:8008": false, "http://127.0.0.1": false, "http://[::1]:8008": false,
		"http://192.168.1.4:8008": false, "http://10.0.0.2": false, "http://nas.local": false,
	} {
		if got := plainBase(base); got != want {
			t.Errorf("%s: %v", base, got)
		}
	}
	if _, err := loginPassword(bg(), request{Homeserver: "http://matrix.example.com", User: "matt", Password: "x"}); err == nil || err.Error() != "insecure server http://matrix.example.com" {
		t.Fatalf("answered %v", err)
	}
	if _, err := beginSSO(bg(), request{Homeserver: "http://matrix.example.com", Redirect: "http://127.0.0.1:1/x"}); err == nil || !strings.HasPrefix(err.Error(), "insecure server ") {
		t.Fatalf("answered %v", err)
	}
}

// A file is written as it comes: whole, decrypted, held to its size, and refused where it is not the one its sender
// encrypted (L6).
func TestWriteMedia(t *testing.T) {
	path := filepath.Join(t.TempDir(), "f")
	plain := bytes.Repeat([]byte("picture "), 10000)
	if err := writeMedia(path, bytes.NewReader(plain), nil, mostFile); err != nil {
		t.Fatal(err)
	}
	if got, _ := os.ReadFile(path); !bytes.Equal(got, plain) {
		t.Fatal("not what came")
	}
	enc := attachment.NewEncryptedFile()
	sealed := enc.Encrypt(plain)
	// As it comes to the helper: the file object's words.
	words, err := json.Marshal(&event.EncryptedFileInfo{EncryptedFile: *enc})
	if err != nil {
		t.Fatal(err)
	}
	info := func() *event.EncryptedFileInfo {
		var got event.EncryptedFileInfo
		if err := json.Unmarshal(words, &got); err != nil {
			t.Fatal(err)
		}
		return &got
	}
	if err := writeMedia(path, bytes.NewReader(sealed), info(), mostFile); err != nil {
		t.Fatal(err)
	}
	if got, _ := os.ReadFile(path); !bytes.Equal(got, plain) {
		t.Fatal("not decrypted")
	}
	sealed[5] ^= 1
	if err := writeMedia(path, bytes.NewReader(sealed), info(), mostFile); err == nil {
		t.Fatal("a changed file was taken")
	}
	if err := writeMedia(path, bytes.NewReader(plain), nil, 100); !errors.Is(err, errTooBig) {
		t.Fatalf("past the size: %v", err)
	}
}
