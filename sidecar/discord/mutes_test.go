package main

import (
	"testing"
	"time"

	"github.com/bwmarrin/discordgo"
)

// What is muted in Discord reaches the app: a server muted as a whole, a channel's own mute (and so its threads'), a
// mute for a while that ends when it runs out, and each change while the helper runs said at once (Matt, 2026-12-09:
// "a muted server on discord isn't muted on uplink").
func TestServerMutes(t *testing.T) {
	h := setup(t)
	h.signIn()
	a := current()
	defer a.mutes.disarm()
	general := chatID(serverID, chanID)
	// The app has been told of #general (a message came, say).
	a.sayChat(a.channelOf(chatRef{Guild: serverID, Channel: chanID}))
	byName := func() map[string]channelOut {
		t.Helper()
		res, err := do(request{ID: 20, Op: "channels", Team: serverID})
		if err != nil {
			t.Fatal(err)
		}
		out := map[string]channelOut{}
		for _, c := range res.([]channelOut) {
			out[c.Name] = c
		}
		return out
	}
	server := func() workspaceOut {
		t.Helper()
		for _, w := range a.workspaces() {
			if w.ID == serverID {
				return w
			}
		}
		t.Fatal("no server")
		return workspaceOut{}
	}
	said := func(id string) []map[string]any {
		var got []map[string]any
		for _, e := range h.events("chat") {
			if e["id"] == id {
				got = append(got, e)
			}
		}
		return got
	}
	// The chat as said after its first [n] sayings with `muted` [muted] (waiting for it): a chat is said once at
	// once and again with its picture, so the sayings are looked through, not counted.
	saidAt := func(id string, n int, muted bool) map[string]any {
		t.Helper()
		deadline := time.Now().Add(5 * time.Second)
		for time.Now().Before(deadline) {
			got := said(id)
			for _, e := range got[min(n, len(got)):] {
				if e["muted"] == muted {
					return e
				}
			}
			time.Sleep(5 * time.Millisecond)
		}
		t.Fatalf("chat %s not said with muted %v after %d: %v", id, muted, n, said(id))
		return nil
	}

	// READY's: the Clubs category muted, and with it the forum's post in it; the server itself is not.
	if c := byName(); !c["mods"].Muted || !c["What next?"].Muted || c["general"].Muted || c["Dune spoilers"].Muted {
		t.Fatalf("READY's mutes: %+v", c)
	}
	if server().Muted {
		t.Fatal("server muted")
	}

	// #general muted in Discord while Uplink runs: said again at once, muted, and its thread with it; a `muted` event
	// says to ask for the server's channels again. The category's override is no longer said, so it is gone.
	n := len(said(general))
	a.onEvent(&discordgo.UserGuildSettingsUpdate{UserGuildSettings: &discordgo.UserGuildSettings{GuildID: serverID,
		ChannelOverrides: []*discordgo.UserGuildSettingsChannelOverride{{ChannelID: chanID, Muted: true}}}})
	if e := saidAt(general, n, true); e["muted"] != true || e["muted_until"] != float64(0) {
		t.Fatalf("general said: %v", e)
	}
	h.waitFor("muted", func(e map[string]any) bool { return e["team"] == serverID })
	if c := byName(); !c["general"].Muted || !c["Dune spoilers"].Muted || c["mods"].Muted || c["What next?"].Muted {
		t.Fatalf("general muted: %+v", c)
	}

	// The whole server muted for a little while: the server says so, with its end, as does every channel; when it
	// runs out the chats are said again, unmuted, with nothing more from Discord.
	end := time.Now().Add(300 * time.Millisecond).Truncate(time.Millisecond)
	n = len(said(general))
	a.onEvent(&discordgo.UserGuildSettingsUpdate{UserGuildSettings: &discordgo.UserGuildSettings{GuildID: serverID, Muted: true, MuteConfig: &discordgo.MuteConfig{EndTime: &end}}})
	if e := saidAt(general, n, true); e["muted"] != true || e["muted_until"] != float64(end.UnixMilli()) {
		t.Fatalf("general in a server muted for a while: %v", e)
	}
	if w := server(); !w.Muted || w.MutedUntil != end.UnixMilli() {
		t.Fatalf("server muted for a while: %+v", w)
	}
	if c := byName(); !c["mods"].Muted || c["mods"].MutedUntil != end.UnixMilli() {
		t.Fatalf("a muted server's channels: %+v", c)
	}
	if e := saidAt(general, n, false); e["muted"] != false {
		t.Fatalf("after the mute ran out: %v", e)
	}
	if !time.Now().After(end) {
		t.Fatal("said again before the mute ran out")
	}
	h.waitFor("muted", func(e map[string]any) bool { _, team := e["team"]; return !team })
	if server().Muted || byName()["mods"].Muted {
		t.Fatal("the mute that ran out holds")
	}

	// A channel muted for a while in a server muted for good is muted for good.
	later := time.Now().Add(time.Hour)
	a.mutes.take(&discordgo.UserGuildSettings{GuildID: serverID, Muted: true,
		ChannelOverrides: []*discordgo.UserGuildSettingsChannelOverride{{ChannelID: chanID, Muted: true, MuteConfig: &discordgo.MuteConfig{EndTime: &later}}}})
	if c := byName()["general"]; !c.Muted || c.MutedUntil != 0 {
		t.Fatalf("general: %+v", c)
	}

	// A direct message muted in Discord (the settings of no server).
	n = len(said(dmID))
	a.onEvent(&discordgo.UserGuildSettingsUpdate{UserGuildSettings: &discordgo.UserGuildSettings{
		ChannelOverrides: []*discordgo.UserGuildSettingsChannelOverride{{ChannelID: dmID, Muted: true}}}})
	if e := saidAt(dmID, n, true); e["muted"] != true {
		t.Fatalf("muted DM: %v", e)
	}
}
