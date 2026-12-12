package main

// The session file, sealed: what signs in to the account is kept encrypted (AES-256-GCM) with a key only Uplink has,
// from the system's keychain. The same file in every helper that keeps a session file (seal.go; tool/same.sh).
//
// Uplink says it will send the key by starting the helper with UPLINK_SEAL=stdin, and sends it as the first line on
// standard input: {"op":"seal_key","key":"<32 bytes, base64>"}. Never in the environment or on the command line, which
// other programs of the same person can read. Without UPLINK_SEAL the file is kept as it was before there was a key.
//
// A file written before there was a key is read as it is and sealed there and then. One sealed with a key the helper
// was not given is left alone, and is no session: the person signs in again.

import (
	"bufio"
	"bytes"
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"encoding/base64"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
)

// sealMark begins a sealed file; the nonce (12 bytes) and then what is sealed follow it. The mark and the file's name
// are sealed with it, so one file cannot stand in for another.
const sealMark = "uplink-sealed-1\n"

// sealKey is the key Uplink sent, or nil. Set once, before anything else runs.
var sealKey []byte

var (
	errNoSealKey  = errors.New("the session is sealed, and Uplink sent no key for it")
	errCannotOpen = errors.New("the session could not be opened with the key Uplink sent")
)

// takeSealKey reads the key from [lines], where Uplink said that it sends one. Called before the session is read and
// before any request.
func takeSealKey(lines *bufio.Scanner) {
	if os.Getenv("UPLINK_SEAL") != "stdin" || !lines.Scan() {
		return
	}
	var first struct {
		Op  string `json:"op"`
		Key string `json:"key"`
	}
	if json.Unmarshal(lines.Bytes(), &first) == nil && first.Op == "seal_key" {
		if key, err := base64.StdEncoding.DecodeString(first.Key); err == nil && len(key) == 32 {
			sealKey = key
			return
		}
	}
	log.Error().Msg("Uplink said it would send the session's key, and sent something else")
}

func sealer() (cipher.AEAD, error) {
	block, err := aes.NewCipher(sealKey)
	if err != nil {
		return nil, err
	}
	return cipher.NewGCM(block)
}

// seal is [data] as the file at [path] is to hold it: sealed where there is a key, else as it is.
func seal(path string, data []byte) ([]byte, error) {
	if sealKey == nil {
		return data, nil
	}
	gcm, err := sealer()
	if err != nil {
		return nil, err
	}
	nonce := make([]byte, gcm.NonceSize())
	if _, err := rand.Read(nonce); err != nil {
		return nil, err
	}
	out := append([]byte(sealMark), nonce...)
	return gcm.Seal(out, nonce, data, []byte(sealMark+filepath.Base(path))), nil
}

// readSealed is what the file at [path] holds, opened. One kept in the open is sealed now, where there is a key.
func readSealed(path string) ([]byte, error) {
	halves(path)
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	rest, sealed := bytes.CutPrefix(data, []byte(sealMark))
	if !sealed {
		if sealKey != nil {
			if err := writeSealed(path, data); err != nil {
				log.Err(err).Msg("seal the session kept before there was a key")
			}
		}
		return data, nil
	}
	if sealKey == nil {
		log.Warn().Err(errNoSealKey).Msg("read the session")
		return nil, errNoSealKey
	}
	gcm, err := sealer()
	if err != nil {
		return nil, err
	}
	if len(rest) < gcm.NonceSize() {
		return nil, errCannotOpen
	}
	plain, err := gcm.Open(nil, rest[:gcm.NonceSize()], rest[gcm.NonceSize():], []byte(sealMark+filepath.Base(path)))
	if err != nil {
		log.Warn().Err(errCannotOpen).Msg("read the session")
		return nil, errCannotOpen
	}
	return plain, nil
}

// halves removes what a write that never finished left beside the file at [path], under each name these have had.
func halves(path string) {
	for _, end := range []string{".new", ".tmp", ".part"} {
		_ = os.Remove(path + end)
	}
}

// forgetSealed removes the file at [path], and any half written.
func forgetSealed(path string) {
	_ = os.Remove(path)
	halves(path)
}

// writeSealed writes [data] to [path], sealed where there is a key, for the person alone to read (0600), whole or not at
// all.
func writeSealed(path string, data []byte) error {
	data, err := seal(path, data)
	if err != nil {
		return err
	}
	tmp := path + ".new"
	if err := os.WriteFile(tmp, data, 0o600); err != nil {
		return err
	}
	// WriteFile keeps the mode of a file already there; this one is the sign-in.
	if err := os.Chmod(tmp, 0o600); err != nil {
		_ = os.Remove(tmp)
		return err
	}
	if err := os.Rename(tmp, path); err != nil {
		_ = os.Remove(tmp)
		return err
	}
	return nil
}
