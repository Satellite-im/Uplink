package main

import (
	"bytes"
	"errors"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/rs/zerolog"
)

// A crash in a request is an answer, one in a goroutine is over with it, and the log says where without saying what the
// crash carried.
func TestGuardCatches(t *testing.T) {
	var said bytes.Buffer
	was := log
	log = zerolog.New(&said)
	defer func() { log = was }()

	if _, err := safely("history", func() (any, error) { panic("words of a message") }); !errors.Is(err, errBadly) {
		t.Fatalf("a crashed request answered %v", err)
	}
	if got, err := safely("status", func() (any, error) { return 7, nil }); got != 7 || err != nil {
		t.Fatalf("a request that did not crash answered %v, %v", got, err)
	}
	done := make(chan struct{})
	go func() {
		defer close(done)
		defer guard("background")
		var none []int
		_ = none[len(done)]
	}()
	<-done
	for _, want := range []string{"a crash, caught", "index out of range", `"where":"history"`} {
		if !strings.Contains(said.String(), want) {
			t.Errorf("the log lacks %q", want)
		}
	}
	if strings.Contains(said.String(), "words of a message") {
		t.Error("the log holds what the crash carried")
	}
	// The lock is free, so the helper is not ended.
	time.Sleep(20 * time.Millisecond)
}

func TestLogSaysNoAddress(t *testing.T) {
	for _, c := range []struct{ in, want string }{
		{`{"error":"Get \"https://discord.com/api/v9/search?content=a+secret\\u0026x=1\": EOF"}`, `{"error":"Get \"https://discord.com/…\": EOF"}`},
		{`{"error":"Get \"https://me:pw@files.slack.com/a/plan.pdf\": EOF"}`, `{"error":"Get \"https://files.slack.com/…\": EOF"}`},
		{`{"url":"wss://wss.slack.com?token=xoxc-1"}`, `{"url":"wss://wss.slack.com/…"}`},
		{`{"response_body":"{\"text\":\"hi\"}","status":403}`, `{"response_body":"…","status":403}`},
		{`{"message":"asked","op":"send"}`, `{"message":"asked","op":"send"}`},
	} {
		in := strings.ReplaceAll(c.in, `\\u0026`, `&`)
		var out bytes.Buffer
		if n, err := (quietLog{&out}).Write([]byte(in)); n != len(in) || err != nil {
			t.Fatalf("wrote %d, %v", n, err)
		}
		if out.String() != c.want {
			t.Errorf("%s\n became %s\n not    %s", in, out.String(), c.want)
		}
	}
}

func TestLogBeginsAfresh(t *testing.T) {
	was := dir
	dir = t.TempDir()
	defer func() { dir = was }()
	w := openLog("x.log")
	line := bytes.Repeat([]byte("a"), 1<<20)
	for range 9 {
		if _, err := w.Write(line); err != nil {
			t.Fatal(err)
		}
	}
	st, err := os.Stat(dir + "/x.log")
	if err != nil || st.Size() > mostLog || st.Size() == 0 {
		t.Fatalf("the log is %v bytes, %v", st.Size(), err)
	}
	if k, ok := w.(*keptLog); ok {
		_ = k.f.Close()
	}
}

func TestCapped(t *testing.T) {
	var out bytes.Buffer
	w := &capped{&out, 5}
	if _, err := w.Write([]byte("abc")); err != nil {
		t.Fatal(err)
	}
	if _, err := w.Write([]byte("def")); !errors.Is(err, errTooBig) {
		t.Fatalf("past the size: %v", err)
	}
	if out.String() != "abc" {
		t.Fatalf("wrote %q", out.String())
	}
}
