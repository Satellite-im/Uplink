package main

import (
	"bufio"
	"bytes"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func withKey(t *testing.T, key []byte) {
	was := sealKey
	sealKey = key
	t.Cleanup(func() { sealKey = was })
}

func TestSealedFile(t *testing.T) {
	path := filepath.Join(t.TempDir(), "session.json")
	const token = `{"token":"a-secret-token"}`
	withKey(t, bytes.Repeat([]byte{7}, 32))
	if err := writeSealed(path, []byte(token)); err != nil {
		t.Fatal(err)
	}
	raw, _ := os.ReadFile(path)
	if bytes.Contains(raw, []byte("secret")) || !bytes.HasPrefix(raw, []byte(sealMark)) {
		t.Fatalf("not sealed: %q", raw)
	}
	if st, _ := os.Stat(path); st.Mode().Perm()&0o077 != 0 && os.PathSeparator == '/' {
		t.Fatalf("others can read it: %v", st.Mode())
	}
	if got, err := readSealed(path); err != nil || string(got) != token {
		t.Fatalf("read back %q, %v", got, err)
	}
	// Another file's contents in its place, another key, no key: none is read, and the file is left alone.
	other := filepath.Join(filepath.Dir(path), "sessions.json")
	_ = os.WriteFile(other, raw, 0o600)
	if _, err := readSealed(other); !errors.Is(err, errCannotOpen) {
		t.Fatalf("a file under another name: %v", err)
	}
	sealKey = bytes.Repeat([]byte{8}, 32)
	if _, err := readSealed(path); !errors.Is(err, errCannotOpen) {
		t.Fatalf("with another key: %v", err)
	}
	sealKey = nil
	if _, err := readSealed(path); !errors.Is(err, errNoSealKey) {
		t.Fatalf("with no key: %v", err)
	}
	if after, _ := os.ReadFile(path); !bytes.Equal(after, raw) {
		t.Fatal("the file was changed")
	}
}

// A session from before there was a key is read, and sealed there and then; halves of older writes are removed.
func TestOpenFileIsSealed(t *testing.T) {
	path := filepath.Join(t.TempDir(), "session.json")
	const token = `{"token":"a-secret-token"}`
	for _, end := range []string{"", ".new", ".tmp", ".part"} {
		_ = os.WriteFile(path+end, []byte(token), 0o600)
	}
	withKey(t, nil)
	if got, err := readSealed(path); err != nil || string(got) != token {
		t.Fatalf("read %q, %v", got, err)
	}
	if raw, _ := os.ReadFile(path); string(raw) != token {
		t.Fatal("changed with no key")
	}
	sealKey = bytes.Repeat([]byte{7}, 32)
	if got, err := readSealed(path); err != nil || string(got) != token {
		t.Fatalf("read %q, %v", got, err)
	}
	if raw, _ := os.ReadFile(path); bytes.Contains(raw, []byte("secret")) {
		t.Fatal("still in the open")
	}
	if left, _ := os.ReadDir(filepath.Dir(path)); len(left) != 1 {
		t.Fatalf("left beside it: %v", left)
	}
}

func TestTakeSealKey(t *testing.T) {
	key := bytes.Repeat([]byte{9}, 32)
	in := `{"op":"seal_key","key":"` + base64.StdEncoding.EncodeToString(key) + "\"}\n{\"id\":1,\"op\":\"status\"}\n"
	withKey(t, nil)
	lines := bufio.NewScanner(strings.NewReader(in))
	takeSealKey(lines)
	if sealKey != nil {
		t.Fatal("took a key Uplink did not say it would send")
	}
	t.Setenv("UPLINK_SEAL", "stdin")
	takeSealKey(lines)
	if !bytes.Equal(sealKey, key) {
		t.Fatal("did not take the key")
	}
	if !lines.Scan() || !strings.Contains(lines.Text(), "status") {
		t.Fatal("the first request was lost")
	}
}

// A file as Uplink's own test opens one (test/helper_start_test.dart): the two agree on every byte.
func TestSealAgreedWithUplink(t *testing.T) {
	path := filepath.Join(t.TempDir(), "session.json")
	withKey(t, bytes.Repeat([]byte{7}, 32))
	raw, err := hex.DecodeString(sealedVector)
	if err != nil {
		t.Fatal(err)
	}
	_ = os.WriteFile(path, raw, 0o600)
	if got, err := readSealed(path); err != nil || string(got) != `{"token":"t"}` {
		t.Fatalf("read %q, %v", got, err)
	}
}

const sealedVector = "75706c696e6b2d7365616c65642d310a0303030303030303030303035edcd76c314d30604062377e96a286a445da4c166265067de7187c8785"
