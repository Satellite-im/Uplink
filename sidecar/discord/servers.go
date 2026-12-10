package main

// A person's Discord servers as workspaces (Matt, 2026-12-09: "have discord servers render the same way slack
// communities do where it's a clone of the actual server in Uplink so messages can go through the discord server when
// not DMs leaving out voice chats for now"). The app lays each out as it does a Slack workspace (Uplink's
// lib/inbox/workspaces.dart): a face on its navigation rail, the server's text channels under their categories, read
// and written as any chat. PROTOCOL.md, Servers, says what the app is given.
//
// One token is every server the person is in, so a server is not signed in to on its own: `workspaces` lists the
// servers READY named, `channels` a server's text channels the person may see. Voice and stage channels are left out,
// as are forums and threads for now.

import (
	"cmp"
	"context"
	"errors"
	"slices"
	"sync"
	"time"

	"github.com/bwmarrin/discordgo"
)

// subscribePace is how long apart servers are subscribed to as the gateway connects, so a person in many servers does
// not send Discord a burst the website never would.
var subscribePace = 2 * time.Second

// inOrder is [guilds] in the order [order] names them; those it leaves out follow, in their own order.
func inOrder(guilds []*discordgo.Guild, order []string) []*discordgo.Guild {
	at := make(map[string]int, len(order))
	for i, id := range order {
		at[id] = i
	}
	out := make([]*discordgo.Guild, 0, len(guilds))
	for _, g := range guilds {
		if g != nil && g.ID != "" && !g.Unavailable {
			out = append(out, g)
		}
	}
	slices.SortStableFunc(out, func(a, b *discordgo.Guild) int {
		ia, oka := at[a.ID]
		ib, okb := at[b.ID]
		switch {
		case oka && okb:
			return ia - ib
		case oka:
			return -1
		case okb:
			return 1
		}
		return 0
	})
	return out
}

// --- muted servers and channels -------------------------------------------------------------------------------------

// mutes is what the person has muted in Discord: whole servers, and channels (a category's mute covers its channels).
type mutes struct {
	sync.Mutex
	guilds   map[string]bool
	channels map[string]bool
}

// mutedNow is whether a mute is in force: muted, and not run out.
func mutedNow(muted bool, cfg *discordgo.MuteConfig, now time.Time) bool {
	return muted && (cfg == nil || cfg.EndTime == nil || cfg.EndTime.After(now))
}

// take notes one server's settings (READY's, or a USER_GUILD_SETTINGS_UPDATE), in place of what was known of it.
func (m *mutes) take(s *discordgo.UserGuildSettings) {
	if s == nil || s.GuildID == "" {
		return
	}
	now := time.Now()
	m.Lock()
	defer m.Unlock()
	if m.guilds == nil {
		m.guilds, m.channels = map[string]bool{}, map[string]bool{}
	}
	m.guilds[s.GuildID] = mutedNow(s.Muted, s.MuteConfig, now)
	for _, o := range s.ChannelOverrides {
		if o != nil && o.ChannelID != "" {
			m.channels[o.ChannelID] = mutedNow(o.Muted, o.MuteConfig, now)
		}
	}
}

// muted is whether a server's channel is muted: the server, the channel or its category.
func (m *mutes) muted(guild string, ch *discordgo.Channel) bool {
	m.Lock()
	defer m.Unlock()
	return m.guilds[guild] || (ch != nil && (m.channels[ch.ID] || (ch.ParentID != "" && m.channels[ch.ParentID])))
}

// --- servers --------------------------------------------------------------------------------------------------------

// workspaceOut is one server as `workspaces` gives it: as Slack's helper gives a workspace, so the app takes both alike.
type workspaceOut struct {
	ID        string  `json:"id"`
	Name      string  `json:"name"`
	Domain    string  `json:"domain"`
	URL       string  `json:"url"`
	Icon      *string `json:"icon"`
	Me        string  `json:"me"`
	MyName    string  `json:"my_name"`
	Handle    string  `json:"handle"`
	Connected bool    `json:"connected"`
}

// guildIcon is a server's picture at the size the rail shows.
func guildIcon(g *discordgo.Guild) icon {
	if g == nil || g.Icon == "" {
		return icon{}
	}
	return icon{URL: discordgo.EndpointGuildIcon(g.ID, g.Icon) + "?size=128", Key: "g" + g.ID + "/" + g.Icon}
}

// myName is the person's name in a server: their nickname there, else their own.
func (a *account) myName(g *discordgo.Guild) string {
	for _, m := range g.Members {
		if m != nil && m.User != nil && m.User.ID == a.me && m.Nick != "" {
			return m.Nick
		}
	}
	return a.name
}

// workspaces lists the servers. A server's icon is given where it is on this device already; one not yet fetched is
// fetched beside the answer, and a `workspaces` event says when there are new ones to read.
func (a *account) workspaces() []workspaceOut {
	mu.Lock()
	up := connected
	mu.Unlock()
	out := []workspaceOut{}
	var missing []icon
	for _, g := range a.cli.Guilds() {
		w := workspaceOut{ID: g.ID, Name: g.Name, URL: "https://discord.com/channels/" + g.ID, Me: a.me, MyName: a.myName(g), Handle: a.handle, Connected: up}
		if pic := guildIcon(g); pic.URL != "" {
			if p, ok := cachedAvatar(pic); ok {
				w.Icon = &p
			} else {
				missing = append(missing, pic)
			}
		}
		out = append(out, w)
	}
	if len(missing) > 0 {
		spawn(func() {
			got := false
			for _, pic := range missing {
				got = a.avatar(bg(), pic) != "" || got
			}
			if got {
				event("workspaces", nil)
			}
		})
	}
	return out
}

// --- channels -------------------------------------------------------------------------------------------------------

// channelOut is one of a server's channels as `channels` gives it (the fields Slack's helper gives, and Discord's own:
// its category, its place in the list, whether the person may write in it, its slowmode).
type channelOut struct {
	ID               string `json:"id"`
	Name             string `json:"name"`
	Topic            string `json:"topic"`
	Purpose          string `json:"purpose"`
	Private          bool   `json:"private"`
	Archived         bool   `json:"archived"`
	Member           bool   `json:"member"`
	Members          int    `json:"members"`
	Unread           int    `json:"unread"`
	Mentions         int    `json:"mentions"`
	Last             int64  `json:"last"`
	Category         string `json:"category"`
	CategoryID       string `json:"category_id"`
	CategoryPosition int    `json:"category_position"`
	Position         int    `json:"position"`
	CanSend          bool   `json:"can_send"`
	Slowmode         int    `json:"slowmode"`
	NSFW             bool   `json:"nsfw"`
	Announce         bool   `json:"announce"`
	Muted            bool   `json:"muted"`
	// A thread (people.go): the chat id of the channel or forum it is in, and that one's name. A thread is listed right
	// under its channel; a forum's posts under the forum's name (the forum itself holds no messages and is not listed).
	Thread     bool   `json:"thread"`
	Parent     string `json:"parent,omitempty"`
	ParentName string `json:"parent_name,omitempty"`
	// What the list is ordered by: the channel itself, or a thread's channel.
	base string
}

// hiddenFromEveryone is whether a channel is closed to the server's everyone (its @everyone role, whose id is the
// server's, is denied seeing it): Discord draws such a channel with a lock, as Slack does a private one.
func hiddenFromEveryone(guild string, ch *discordgo.Channel) bool {
	for _, o := range ch.PermissionOverwrites {
		if o != nil && o.ID == guild && o.Type == discordgo.PermissionOverwriteTypeRole && o.Deny&discordgo.PermissionViewChannel != 0 {
			return true
		}
	}
	return false
}

// canSee is whether the person may see a server's channel (a thread: its channel). Where Discord's state can't say,
// a channel is taken as seen: Discord itself refuses what may not be read.
func (a *account) canSee(ch *discordgo.Channel) bool {
	if thread(ch) {
		if parent := a.cli.Channel(ch.ParentID); parent != nil {
			ch = parent
		}
	}
	p, ok := a.cli.Permissions(ch.ID)
	return !ok || p&discordgo.PermissionAdministrator != 0 || p&discordgo.PermissionViewChannel != 0
}

// canSend is whether the person may write in a server's channel; true where it can't be worked out.
func (a *account) canSend(ch *discordgo.Channel) bool {
	if thread(ch) {
		if parent := a.cli.Channel(ch.ParentID); parent != nil {
			return a.canSendInThread(parent)
		}
	}
	p, ok := a.cli.Permissions(ch.ID)
	return !ok || p&discordgo.PermissionAdministrator != 0 || p&discordgo.PermissionSendMessages != 0
}

// serverChannels are a server's text and announcement channels the person can see, with the categories they are in.
func (a *account) serverChannels(g *discordgo.Guild) (chans []*discordgo.Channel, cats map[string]*discordgo.Channel) {
	cats = map[string]*discordgo.Channel{}
	for _, ch := range g.Channels {
		if ch != nil && ch.Type == discordgo.ChannelTypeGuildCategory {
			cats[ch.ID] = ch
		}
	}
	for _, ch := range g.Channels {
		if textChannel(ch) && a.canSee(ch) {
			chans = append(chans, ch)
		}
	}
	// Open threads, of a text channel or a forum the person can see.
	for _, ch := range g.Threads {
		if threadOpen(ch) && a.canSee(ch) {
			chans = append(chans, ch)
		}
	}
	return chans, cats
}

// channelInfo is one channel as `channels` and a `chat` event say it.
func (a *account) channelInfo(g *discordgo.Guild, ch *discordgo.Channel, cats map[string]*discordgo.Channel) channelOut {
	c := channelOut{
		ID:       chatID(g.ID, ch.ID),
		Name:     ch.Name,
		Topic:    ch.Topic,
		Private:  hiddenFromEveryone(g.ID, ch),
		Member:   true,
		Last:     snowflakeMS(ch.LastMessageID),
		Position: ch.Position,
		CanSend:  a.canSend(ch),
		Slowmode: ch.RateLimitPerUser,
		NSFW:     ch.NSFW,
		Announce: ch.Type == discordgo.ChannelTypeGuildNews,
		Muted:    a.mutes.muted(g.ID, ch),
		// Where a category is not known, its channels sort before every category, as Discord's own list has them.
		CategoryPosition: -1,
	}
	c.base = ch.ID
	placed := ch
	if thread(ch) {
		c.Thread, c.Private, c.Topic, c.Announce = true, ch.Type == discordgo.ChannelTypeGuildPrivateThread, "", false
		if parent := a.cli.Channel(ch.ParentID); parent != nil {
			c.Parent, c.ParentName, c.base, placed = chatID(g.ID, parent.ID), parent.Name, parent.ID, parent
			c.Position = parent.Position
			if c.Slowmode == 0 {
				c.Slowmode = parent.RateLimitPerUser
			}
			c.NSFW = c.NSFW || parent.NSFW
		}
	}
	if cat := cats[placed.ParentID]; cat != nil {
		c.Category, c.CategoryID, c.CategoryPosition = cat.Name, cat.ID, cat.Position
	} else if cat := a.cli.Channel(placed.ParentID); cat != nil && cat.Type == discordgo.ChannelTypeGuildCategory {
		c.Category, c.CategoryID, c.CategoryPosition = cat.Name, cat.ID, cat.Position
	}
	if r := a.readOf(ch.ID); r != nil {
		if ch.LastMessageID != "" && newer(ch.LastMessageID, r.Last) {
			c.Unread = 1
		}
		c.Mentions = r.Mentions
	}
	return c
}

// channelOrder is Discord's own order of a server's list: channels in no category first, then each category in its
// place, its channels in theirs (ids settle a tie, as Discord's do).
func channelOrder(x, y channelOut) int {
	thread := func(c channelOut) int {
		if c.Thread {
			return 1
		}
		return 0
	}
	return cmp.Or(cmp.Compare(x.CategoryPosition, y.CategoryPosition), cmp.Compare(x.CategoryID, y.CategoryID), cmp.Compare(x.Position, y.Position),
		cmp.Compare(len(x.base), len(y.base)), cmp.Compare(x.base, y.base), cmp.Compare(thread(x), thread(y)), cmp.Compare(len(x.ID), len(y.ID)), cmp.Compare(x.ID, y.ID))
}

// channels answers `channels`: a server's channels the person can see, in Discord's order. Discord has no channels
// to join, so `all` gives the same list. Asking is the server being shown, so it is subscribed to as the website does.
func (a *account) channels(team string) (any, error) {
	g, err := a.server(team)
	if err != nil {
		return nil, err
	}
	a.subscribe(g.ID)
	chans, cats := a.serverChannels(g)
	out := make([]channelOut, 0, len(chans))
	for _, ch := range chans {
		out = append(out, a.channelInfo(g, ch, cats))
	}
	slices.SortStableFunc(out, channelOrder)
	return out, nil
}

// server is the server [team] names; the first without one, as Slack's helper takes a missing team.
func (a *account) server(team string) (*discordgo.Guild, error) {
	guilds := a.cli.Guilds()
	if team == "" {
		if len(guilds) == 0 {
			return nil, errors.New("not in any Discord servers")
		}
		return guilds[0], nil
	}
	if !snowflake(team) {
		return nil, errors.New("that is not a Discord server")
	}
	if g := a.cli.Guild(team); g != nil {
		return g, nil
	}
	return nil, errors.New("not in that Discord server")
}

// --- live events ----------------------------------------------------------------------------------------------------

// subscribe asks for a server's live events, once a connection.
func (a *account) subscribe(guild string) {
	a.subLock.Lock()
	if a.subscribed[guild] {
		a.subLock.Unlock()
		return
	}
	a.subscribed[guild] = true
	a.subLock.Unlock()
	if err := a.cli.Subscribe(guild); err != nil {
		log.Warn().Err(err).Msg("subscribe to a server")
		a.subLock.Lock()
		delete(a.subscribed, guild)
		a.subLock.Unlock()
	}
}

// subscribeAll subscribes to every server, a few seconds apart, after a new connection (READY: what was subscribed
// to went with the last one).
func (a *account) subscribeAll(gen int64) {
	a.subLock.Lock()
	a.subscribed = map[string]bool{}
	a.subLock.Unlock()
	for _, g := range a.cli.Guilds() {
		if a.subGen.Load() != gen || current() != a {
			return
		}
		a.subscribe(g.ID)
		select {
		case <-a.stop:
			return
		case <-time.After(subscribePace):
		}
	}
}

// heardInServer is whether a server channel's events are passed on: a text channel the person can see in a server
// they are in.
func (a *account) heardInServer(c chatRef) bool {
	if a.cli.Guild(c.Guild) == nil {
		return false
	}
	ch := a.cli.Channel(c.Channel)
	if ch == nil {
		return false
	}
	return (textChannel(ch) || thread(ch)) && a.canSee(ch)
}

// serverChat adds to a server channel's `chat` what the app lays the server out by (lib/inbox/workspaces.dart).
func (a *account) serverChat(c chatOut, ch *discordgo.Channel) map[string]any {
	f := fields(c)
	if ch == nil || ch.GuildID == "" {
		return f
	}
	g := a.cli.Guild(ch.GuildID)
	if g == nil {
		f["team"] = ch.GuildID
		f["kind"] = "channel"
		f["name"] = ch.Name
		return f
	}
	cats := map[string]*discordgo.Channel{}
	if ch.ParentID != "" {
		if cat := a.cli.Channel(ch.ParentID); cat != nil {
			cats[cat.ID] = cat
		}
	}
	info := a.channelInfo(g, ch, cats)
	kind := "channel"
	if info.Private {
		kind = "private"
	}
	f["team"], f["kind"], f["name"], f["topic"] = g.ID, kind, info.Name, info.Topic
	f["category"], f["category_id"], f["category_position"], f["position"] = info.Category, info.CategoryID, info.CategoryPosition, info.Position
	f["can_send"], f["slowmode"], f["nsfw"], f["announce"], f["muted"] = info.CanSend, info.Slowmode, info.NSFW, info.Announce, info.Muted
	f["mentions"] = info.Mentions
	if info.Thread {
		f["thread"], f["parent"], f["parent_name"] = true, info.Parent, info.ParentName
	}
	return f
}

// edit changes the words of the person's own message.
func (a *account) edit(ctx context.Context, r request) (any, error) {
	c, err := parseChat(r.To)
	if err != nil {
		return nil, err
	}
	if !snowflake(r.Target) {
		return nil, errors.New("no message to edit")
	}
	if text := r.Text; len([]rune(text)) > 2000 {
		return nil, errors.New("Discord takes at most 2000 characters in a message")
	} else if len(text) == 0 {
		return nil, errors.New("a message can't be edited to nothing; delete it instead")
	}
	m, err := a.cli.Edit(ctx, c, r.Target, r.Text)
	if err != nil {
		return nil, err
	}
	if m != nil {
		seen.noteMsg(m.ID, m.Content)
	}
	return nil, nil
}

// takeSettings notes what READY said is muted, for a sign-in whose READY came before the session was kept.
func (a *account) takeSettings() {
	for _, s := range a.cli.GuildSettings() {
		a.mutes.take(s)
	}
}
