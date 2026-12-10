package main

import (
	"strings"
	"testing"
	"time"

	"github.com/bwmarrin/discordgo"
)

// A server the person left out of Uplink (Matt, 2026-12-10: "allow picking and choosing which discord servers to sync
// in uplink from the plugin settings page"): nothing of it is passed on, not even a message for them, and it is not
// subscribed to; brought back in, it is subscribed to and heard again. It is still listed, to be brought back.
func TestServersLeftOut(t *testing.T) {
	h := setup(t)
	h.signIn()
	a := current()
	subscribes := func(g string) int {
		h.f.mu.Lock()
		defer h.f.mu.Unlock()
		n := 0
		for _, c := range h.f.calls {
			if c == "subscribe "+g {
				n++
			}
		}
		return n
	}
	messages := func(chat string) int {
		n := 0
		for _, e := range h.events("message") {
			if e["chat"] == chat {
				n++
			}
		}
		return n
	}
	general := chatID(serverID, chanID)

	if _, err := do(request{ID: 30, Op: "servers_off", Teams: []string{serverID, "not-an-id"}}); err != nil {
		t.Fatal(err)
	}
	a.subLock.Lock()
	a.subscribed = map[string]bool{}
	a.subLock.Unlock()
	before := subscribes(serverID)
	a.subscribe(serverID)
	if subscribes(serverID) != before {
		t.Fatal("a server left out was subscribed to")
	}
	a.onEvent(&discordgo.MessageCreate{Message: &discordgo.Message{ID: idAt(t0 + 9800), ChannelID: chanID, GuildID: serverID, Author: ben, Content: "hi <@" + meID + ">",
		Mentions: []*discordgo.User{{ID: meID}}}})
	time.Sleep(50 * time.Millisecond)
	if messages(general) != 0 {
		t.Fatal("a message in a server left out was passed on")
	}
	if ws := a.workspaces(); len(ws) != 2 {
		t.Fatalf("a server left out is still listed: %+v", ws)
	}

	// Brought back in: subscribed to, and heard.
	if _, err := do(request{ID: 31, Op: "servers_off", Teams: nil}); err != nil {
		t.Fatal(err)
	}
	if subscribes(serverID) != before+1 {
		t.Fatalf("not subscribed again: %v", h.f.calls)
	}
	a.onEvent(&discordgo.MessageCreate{Message: &discordgo.Message{ID: idAt(t0 + 9810), ChannelID: chanID, GuildID: serverID, Author: ben, Content: "back"}})
	h.waitFor("message", func(e map[string]any) bool { return e["chat"] == general && strings.Contains(e["text"].(string), "back") })
}
