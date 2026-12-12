package main

// The rest of what Uplink offers a workspace, for Discord's servers (PROTOCOL.md, Servers): a server's people and who
// can see a channel, profiles and presence, a direct message opened from a profile, typing, pins, search, the server's
// own emoji, a channel's topic and new channels, and threads listed under their channels.
//
// Discord gives a person's session no full list of a server's members (that is the website's side panel, filled range
// by range as it scrolls); its people here are those this run has met (READY, messages, typing, presence) and those a
// search by name finds (the gateway's member search, as the website's @-mention box asks it).

import (
	"cmp"
	"context"
	"errors"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/bwmarrin/discordgo"
)

// personOut is someone in a server as the app's WorkspaceMember takes them (as Slack's helper gives them).
type personOut struct {
	ID          string  `json:"id"`
	Name        string  `json:"name"`
	Handle      string  `json:"handle"`
	Avatar      *string `json:"avatar"`
	Title       string  `json:"title"`
	StatusText  string  `json:"status_text"`
	StatusEmoji string  `json:"status_emoji"`
	TZ          string  `json:"tz"`
	Presence    string  `json:"presence"`
	Bot         bool    `json:"bot"`
	Admin       bool    `json:"admin"`
	Owner       bool    `json:"owner"`
	Email       string  `json:"email"`
	Phone       string  `json:"phone"`
}

// presences is what Discord last said of each person's presence and custom status.
type presences struct {
	sync.Mutex
	status map[string]presenceNote
}

type presenceNote struct {
	Presence string // "active" or "away"
	Text     string // their custom status
	Emoji    string
}

// presenceWord is Discord's status as Slack's words, which the app takes: online and do-not-disturb are active, idle
// and offline away.
func presenceWord(s discordgo.Status) string {
	switch s {
	case discordgo.StatusOnline, discordgo.StatusDoNotDisturb:
		return "active"
	case discordgo.StatusIdle, discordgo.StatusOffline, discordgo.StatusInvisible:
		return "away"
	}
	return ""
}

// take notes a presence, and says whether the presence word changed.
func (p *presences) take(pr *discordgo.Presence) (string, bool) {
	if pr == nil || pr.User == nil || pr.User.ID == "" {
		return "", false
	}
	n := presenceNote{Presence: presenceWord(pr.Status)}
	for _, a := range pr.Activities {
		if a != nil && a.Type == discordgo.ActivityTypeCustom {
			n.Text = a.State
			n.Emoji = emojiText(a.Emoji)
		}
	}
	p.Lock()
	defer p.Unlock()
	if p.status == nil {
		p.status = map[string]presenceNote{}
	}
	before := p.status[pr.User.ID]
	p.status[pr.User.ID] = n
	return n.Presence, before.Presence != n.Presence
}

func (p *presences) of(id string) presenceNote {
	p.Lock()
	defer p.Unlock()
	return p.status[id]
}

// topRole is the highest of a member's roles that the server shows apart (hoisted), else the highest named one: what
// the app shows as their title, as Slack's shows what someone does.
func topRole(g *discordgo.Guild, roles []string) string {
	var best *discordgo.Role
	for _, r := range g.Roles {
		if r == nil || r.ID == g.ID || !slices.Contains(roles, r.ID) {
			continue
		}
		if best == nil || (r.Hoist && !best.Hoist) || (r.Hoist == best.Hoist && r.Position > best.Position) {
			best = r
		}
	}
	if best == nil {
		return ""
	}
	return best.Name
}

// isAdmin is whether a member's roles hold Administrator.
func isAdmin(g *discordgo.Guild, roles []string) bool {
	for _, r := range g.Roles {
		if r != nil && slices.Contains(roles, r.ID) && r.Permissions&discordgo.PermissionAdministrator != 0 {
			return true
		}
	}
	return false
}

// personIn is a member as the app takes them; their picture where this device has it already (else fetched beside,
// for the next asking).
func (a *account) personIn(g *discordgo.Guild, m *discordgo.Member) personOut {
	who := personOf(m.User, m)
	pr := a.presence.of(who.ID)
	out := personOut{ID: who.ID, Name: who.Name, Handle: who.Handle, Presence: pr.Presence, StatusText: pr.Text, StatusEmoji: pr.Emoji}
	if m.User != nil {
		out.Bot = m.User.Bot
	}
	if g != nil {
		out.Title = topRole(g, m.Roles)
		out.Admin = isAdmin(g, m.Roles)
		out.Owner = g.OwnerID != "" && g.OwnerID == who.ID
	}
	if pic := userIcon(who); pic.URL != "" {
		if p, ok := cachedAvatar(pic); ok {
			out.Avatar = &p
		} else {
			spawn(func() {
				picturesAtOnce <- struct{}{}
				defer func() { <-picturesAtOnce }()
				a.avatar(bg(), pic)
			})
		}
	}
	return out
}

// picturesAtOnce holds the pictures fetched for lists of people to a few at a time: a large server lists thousands.
var picturesAtOnce = make(chan struct{}, 6)

// byName orders people as a list of names is read.
func byName(x, y personOut) int {
	return cmp.Or(cmp.Compare(strings.ToLower(x.Name), strings.ToLower(y.Name)), cmp.Compare(x.ID, y.ID))
}

// --- people ---------------------------------------------------------------------------------------------------------

// membersPage is how many people a page of a channel's members holds.
const membersPage = 100

// channelMembers answers `channel_members`: the people this run has met in the server who may see the channel, by
// name, a page at a time.
func (a *account) channelMembers(r request) (any, error) {
	c, err := parseChat(r.To)
	if err != nil {
		return nil, err
	}
	g := a.cli.Guild(c.Guild)
	if g == nil {
		return nil, errors.New("that is not a channel of a Discord server")
	}
	var list []personOut
	for _, m := range a.cli.Members(g.ID) {
		if m == nil || m.User == nil {
			continue
		}
		if p, ok := a.cli.MemberPermissions(m.User.ID, c.Channel); ok && p&discordgo.PermissionAdministrator == 0 && p&discordgo.PermissionViewChannel == 0 {
			continue
		}
		list = append(list, a.personIn(g, m))
	}
	slices.SortFunc(list, byName)
	from, _ := strconv.Atoi(r.Cursor)
	from = min(max(from, 0), len(list))
	to := min(from+membersPage, len(list))
	next := ""
	if to < len(list) {
		next = strconv.Itoa(to)
	}
	page := list[from:to]
	if page == nil {
		page = []personOut{}
	}
	return map[string]any{"members": page, "next": next}, nil
}

// people answers `people`: a server's people whose name or username has [query] in it, 50 at most. A query is also
// asked of Discord's member search, as the website's @-mention box does, and its answer waited for a moment.
func (a *account) people(r request) (any, error) {
	g, err := a.server(r.Team)
	if err != nil {
		return nil, err
	}
	q := strings.ToLower(strings.TrimSpace(r.Query))
	if q != "" {
		a.searchMembers(g.ID, q)
	}
	var list []personOut
	for _, m := range a.cli.Members(g.ID) {
		if m == nil || m.User == nil || m.User.ID == a.me {
			continue
		}
		p := personOf(m.User, m)
		if q != "" && !strings.Contains(strings.ToLower(p.Name), q) && !strings.Contains(strings.ToLower(p.Handle), q) && !strings.Contains(strings.ToLower(m.User.Username), q) {
			continue
		}
		list = append(list, a.personIn(g, m))
	}
	slices.SortFunc(list, byName)
	if list == nil {
		list = []personOut{}
	}
	return list[:min(len(list), 50)], nil
}

// searchMembers asks Discord's gateway for a server's members whose names begin with [q], and waits up to two seconds
// for its answer (a chunk event, which the library keeps).
func (a *account) searchMembers(guild, q string) {
	nonce := strconv.FormatInt(time.Now().UnixNano(), 36)
	done := make(chan struct{})
	a.chunkLock.Lock()
	a.chunks[nonce] = done
	a.chunkLock.Unlock()
	defer func() {
		a.chunkLock.Lock()
		delete(a.chunks, nonce)
		a.chunkLock.Unlock()
	}()
	if err := a.cli.RequestMembers(guild, q, nonce); err != nil {
		log.Warn().Err(err).Msg("search a server's members")
		return
	}
	select {
	case <-done:
	case <-time.After(2 * time.Second):
	}
}

// onChunk is Discord's answer to a member search: its waiter goes on, and the presences in it are noted.
func (a *account) onChunk(ev *discordgo.GuildMembersChunk) {
	for _, p := range ev.Presences {
		a.presence.take(p)
	}
	if ev.ChunkIndex+1 < ev.ChunkCount {
		return
	}
	a.chunkLock.Lock()
	done := a.chunks[ev.Nonce]
	delete(a.chunks, ev.Nonce)
	a.chunkLock.Unlock()
	if done != nil {
		close(done)
	}
}

// profile answers `profile`: someone as the server knows them (their nickname, top role, presence and status), else
// as Discord says of them.
func (a *account) profile(ctx context.Context, r request) (any, error) {
	if !snowflake(r.Who.id) {
		return nil, errors.New("no one was asked for")
	}
	g, err := a.server(r.Team)
	if err != nil {
		return nil, err
	}
	for _, m := range a.cli.Members(g.ID) {
		if m != nil && m.User != nil && m.User.ID == r.Who.id {
			p := a.personIn(g, m)
			if p.Avatar == nil {
				if pic := userIcon(personOf(m.User, m)); pic.URL != "" {
					if f := a.avatar(ctx, pic); f != "" {
						p.Avatar = &f
					}
				}
			}
			return p, nil
		}
	}
	u, err := a.cli.User(ctx, r.Who.id)
	if err != nil {
		return nil, err
	}
	p := a.personIn(nil, &discordgo.Member{User: u})
	if pic := userIcon(personOf(u, nil)); pic.URL != "" && p.Avatar == nil {
		if f := a.avatar(ctx, pic); f != "" {
			p.Avatar = &f
		}
	}
	return p, nil
}

// presenceOf answers `presence`: what Discord last said of each one asked for ("" where it said nothing).
func (a *account) presenceOf(r request) (any, error) {
	out := map[string]string{}
	for _, id := range r.Who.list {
		out[id] = a.presence.of(id).Presence
	}
	return out, nil
}

// onPresence notes someone's presence and tells the app where it changed.
func (a *account) onPresence(ev *discordgo.PresenceUpdate) {
	if word, changed := a.presence.take(&ev.Presence); changed && word != "" {
		event("presence", map[string]any{"id": ev.User.ID, "presence": word})
	}
}

// openDM answers `open`: the direct message with someone, made where there is none (nothing is sent). It is the
// account's, not the server's: the app keeps it among the conversations.
func (a *account) openDM(ctx context.Context, r request) (any, error) {
	if !snowflake(r.Who.id) {
		return nil, errors.New("no one was asked for")
	}
	ch, err := a.cli.OpenDM(ctx, r.Who.id)
	if err != nil {
		return nil, err
	}
	if ch == nil || ch.ID == "" {
		return nil, errors.New("Discord did not open the conversation")
	}
	c := a.chatOfChannel(ctx, ch, true)
	seen.toldChat(c.ID)
	event("chat", fields(c))
	f := fields(c)
	f["kind"] = "dm"
	return f, nil
}

// --- channels: typing, pins, topic, new channels --------------------------------------------------------------------

// onTyping tells the app someone is typing in a chat it hears of.
func (a *account) onTyping(ev *discordgo.TypingStart) {
	c := chatRef{Guild: ev.GuildID, Channel: ev.ChannelID}
	if ev.UserID == "" || ev.UserID == a.me || !snowflake(c.Channel) || !a.passed(c) {
		return
	}
	event("typing", map[string]any{"chat": c.id(), "from": ev.UserID})
}

// pins answers `pins`: a channel's pinned messages, newest first.
func (a *account) pins(ctx context.Context, r request) (any, error) {
	c, err := parseChat(r.To)
	if err != nil {
		return nil, err
	}
	msgs, err := a.cli.Pins(ctx, c)
	if err != nil {
		return nil, err
	}
	group := a.isGroup(c)
	out := []messageOut{}
	for _, m := range msgs {
		if m != nil {
			if m.GuildID == "" {
				m.GuildID = c.Guild
			}
			out = append(out, messageOf(a.me, c.id(), group, m))
		}
	}
	return map[string]any{"messages": out}, nil
}

// setTopic answers `topic`. Discord refuses one who may not manage the channel, in its own words.
func (a *account) setTopic(ctx context.Context, r request) error {
	c, err := parseChat(r.To)
	if err != nil {
		return err
	}
	if c.Guild == "" {
		return errors.New("only a server's channel has a topic")
	}
	if len([]rune(r.Text)) > 1024 {
		return errors.New("Discord takes at most 1024 characters in a topic")
	}
	return a.cli.SetTopic(ctx, c, r.Text)
}

// channelName is a new channel's name as Discord keeps a text channel's: lower case, words joined by dashes.
func channelName(words string) string {
	var b strings.Builder
	dash := false
	for _, r := range strings.ToLower(strings.TrimSpace(words)) {
		switch {
		case r == ' ' || r == '-' || r == '\t':
			dash = b.Len() > 0
		default:
			if dash {
				b.WriteByte('-')
				dash = false
			}
			b.WriteRune(r)
		}
	}
	return string([]rune(b.String())[:min(100, len([]rune(b.String())))])
}

// createChannel answers `create_channel`: a text channel in the server, closed to its everyone where [private] (with
// the person let in), said as a chat. Discord refuses one who may not manage channels.
func (a *account) createChannel(ctx context.Context, r request) (any, error) {
	g, err := a.server(r.Team)
	if err != nil {
		return nil, err
	}
	name := channelName(r.Name)
	if name == "" {
		return nil, errors.New("a channel needs a name")
	}
	data := discordgo.GuildChannelCreateData{Name: name, Type: discordgo.ChannelTypeGuildText}
	if r.Private {
		data.PermissionOverwrites = []*discordgo.PermissionOverwrite{
			{ID: g.ID, Type: discordgo.PermissionOverwriteTypeRole, Deny: discordgo.PermissionViewChannel},
			{ID: a.me, Type: discordgo.PermissionOverwriteTypeMember, Allow: discordgo.PermissionViewChannel | discordgo.PermissionSendMessages},
		}
	}
	ch, err := a.cli.CreateChannel(ctx, g.ID, data)
	if err != nil {
		return nil, err
	}
	if ch == nil || ch.ID == "" {
		return nil, errors.New("Discord did not say the channel was made")
	}
	if ch.GuildID == "" {
		ch.GuildID = g.ID
	}
	c := a.chatOfChannel(ctx, ch, false)
	seen.toldChat(c.ID)
	f := a.serverChat(c, ch)
	event("chat", f)
	return f, nil
}

// --- search and emoji -----------------------------------------------------------------------------------------------

// search answers `search`: a server's messages with [query] in them, as Discord's own search finds them, newest first.
func (a *account) search(ctx context.Context, r request) (any, error) {
	g, err := a.server(r.Team)
	if err != nil {
		return nil, err
	}
	q := strings.TrimSpace(r.Query)
	if q == "" {
		return map[string]any{"messages": []messageOut{}}, nil
	}
	msgs, err := a.cli.Search(ctx, g.ID, q)
	if err != nil {
		return nil, err
	}
	out := []messageOut{}
	for _, m := range msgs {
		if m == nil || !snowflake(m.ChannelID) {
			continue
		}
		if m.GuildID == "" {
			m.GuildID = g.ID
		}
		out = append(out, messageOf(a.me, chatID(g.ID, m.ChannelID), true, m))
	}
	slices.SortStableFunc(out, func(x, y messageOut) int { return cmp.Compare(y.TS, x.TS) })
	return map[string]any{"messages": out}, nil
}

// emojiOut is one of a server's own emoji: its name and its picture's address.
type emojiOut struct {
	Name  string `json:"name"`
	URL   string `json:"url"`
	Alias string `json:"alias"`
}

// emoji answers `emoji`: the server's own emoji, by name.
func (a *account) emoji(r request) (any, error) {
	g, err := a.server(r.Team)
	if err != nil {
		return nil, err
	}
	out := []emojiOut{}
	for _, e := range g.Emojis {
		if e == nil || e.ID == "" || e.Name == "" {
			continue
		}
		ext := ".png"
		if e.Animated {
			ext = ".gif"
		}
		out = append(out, emojiOut{Name: e.Name, URL: "https://cdn.discordapp.com/emojis/" + e.ID + ext})
	}
	slices.SortFunc(out, func(x, y emojiOut) int { return cmp.Compare(strings.ToLower(x.Name), strings.ToLower(y.Name)) })
	return out, nil
}

// --- names in messages ----------------------------------------------------------------------------------------------

// nameChannels lets markup.go find what a mentioned channel or role is called.
func (a *account) nameChannels() {
	names.channel = func(id string) string {
		if ch := a.cli.Channel(id); ch != nil {
			return ch.Name
		}
		return ""
	}
	names.role = func(guild, id string) string {
		if g := a.cli.Guild(guild); g != nil {
			for _, r := range g.Roles {
				if r != nil && r.ID == id {
					return strings.TrimPrefix(r.Name, "@")
				}
			}
		}
		return ""
	}
}

// --- threads --------------------------------------------------------------------------------------------------------

// thread is whether [ch] is a thread: a public or private one, or one of an announcement channel.
func thread(ch *discordgo.Channel) bool { return ch != nil && ch.IsThread() }

// threadOpen is a thread not archived or locked: one the website lists under its channel.
func threadOpen(ch *discordgo.Channel) bool {
	return thread(ch) && (ch.ThreadMetadata == nil || (!ch.ThreadMetadata.Archived && !ch.ThreadMetadata.Locked))
}

// canSendInThread is whether the person may write in a thread: its own permission, Discord's "send messages in threads".
func (a *account) canSendInThread(ch *discordgo.Channel) bool {
	p, ok := a.cli.Permissions(ch.ID)
	return !ok || p&discordgo.PermissionAdministrator != 0 || p&discordgo.PermissionSendMessagesInThreads != 0
}
