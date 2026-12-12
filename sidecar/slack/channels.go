package main

// What Slack's own app shows beside the chats, for Uplink's Slack layout (PROTOCOL.md, Workspaces): the workspaces
// signed in to, a workspace's channels to browse and join, a channel's members, threads, pins, search, people's
// profiles and presence, the workspace's own emoji, and typing.

import (
	"cmp"
	"context"
	"errors"
	"regexp"
	"sort"
	"strings"
	"sync"
	"time"

	"github.com/slack-go/slack"
)

// How much of a workspace is asked for at once, and how long what was asked is good for.
const (
	channelsPage   = 1000
	channelsMost   = 5000
	channelsFor    = 2 * time.Minute
	membersPage    = 200
	threadMost     = 1000
	searchCount    = 20
	presenceMost   = 50
	presenceSubMax = 500
	emojiFor       = 10 * time.Minute
)

// --- what is kept for a while, by workspace --------------------------------------------------------------------------

// kept is an answer asked of Slack and when.
type kept[T any] struct {
	at  time.Time
	val T
}

// lists is each workspace's channels (by workspace and whether archived ones are in) and emoji, as last asked for.
var lists = struct {
	sync.Mutex
	channels map[string]kept[[]channelOut]
	emoji    map[string]kept[[]emojiOut]
}{channels: map[string]kept[[]channelOut]{}, emoji: map[string]kept[[]emojiOut]{}}

// channelsKey is what a workspace's list of channels is kept under: with archived ones or without.
func channelsKey(team string, all bool) string {
	if all {
		return team + "/all"
	}
	return team + "/open"
}

// forgetChannels lets go of workspace [team]'s list of channels, to be asked for afresh: one was joined, left, made
// or changed.
func forgetChannels(team string) {
	lists.Lock()
	defer lists.Unlock()
	delete(lists.channels, channelsKey(team, false))
	delete(lists.channels, channelsKey(team, true))
}

// forgetTeam lets go of everything kept for a while of workspace [team]: it was signed out of.
func forgetTeam(team string) {
	forgetChannels(team)
	lists.Lock()
	delete(lists.emoji, team)
	lists.Unlock()
	roster.Lock()
	delete(roster.of, team)
	roster.Unlock()
}

// codeShape is an error code of Slack's given by the library as bare words ("channel_not_found").
var codeShape = regexp.MustCompile(`^[a-z_]+$`)

// asSlack is [err] as Slack's own error where the library gave its code as bare words, so it is put in words as
// any other.
func asSlack(err error) error {
	if err == nil || errCode(err) != "" {
		return err
	}
	if s := err.Error(); codeShape.MatchString(s) {
		return slack.SlackErrorResponse{Err: s}
	}
	return err
}

// --- workspaces ------------------------------------------------------------------------------------------------------

// workspace is one workspace as `workspaces` gives it: the icon as far as it is fetched already.
func (a *account) workspace() map[string]any {
	mu.Lock()
	up, icon := a.up, a.icon
	mu.Unlock()
	link := ""
	if a.s.TeamDomain != "" {
		link = "https://" + a.s.TeamDomain + ".slack.com"
	}
	return map[string]any{
		"id": a.s.Team, "name": a.s.TeamName, "domain": a.s.TeamDomain, "url": link, "icon": nullable(icon),
		"me": a.s.Me, "my_name": a.s.Name, "handle": a.s.Handle, "connected": up,
	}
}

// loadIcon fetches the workspace's icon (team.info's 132-pixel one) into avatars/, once a run. Where Slack does not
// answer or the picture can't be had, it is tried again next time.
func (a *account) loadIcon(ctx context.Context) {
	a.iconLock.Lock()
	defer a.iconLock.Unlock()
	if a.iconDone {
		return
	}
	info, err := a.cli.GetTeamInfoContext(ctx)
	if err != nil {
		log.Warn().Err(err).Msg("team.info")
		return
	}
	link, _ := info.Icon["image_132"].(string)
	file := ""
	if link != "" {
		if file = a.avatar(ctx, person{ID: "team " + a.s.Team, Pic: link}); file == "" {
			return
		}
	}
	a.iconDone = true
	mu.Lock()
	a.icon = file
	mu.Unlock()
}

// workspaces answers `workspaces`: every workspace signed in to, in the order they were, each icon fetched first.
func workspaces(ctx context.Context) []map[string]any {
	out := []map[string]any{}
	for _, a := range accounts() {
		a.loadIcon(ctx)
		out = append(out, a.workspace())
	}
	return out
}

// --- channels --------------------------------------------------------------------------------------------------------

// channelOut is one of a workspace's channels as `channels` gives it, to browse and join.
type channelOut struct {
	ID       string `json:"id"`
	Name     string `json:"name"`
	Topic    string `json:"topic"`
	Purpose  string `json:"purpose"`
	Private  bool   `json:"private"`
	Archived bool   `json:"archived"`
	Member   bool   `json:"member"`
	Members  int    `json:"members"`
	Created  int64  `json:"created"`
	Unread   int    `json:"unread"`
	Mentions int    `json:"mentions"`
	Last     int64  `json:"last"`
}

// channels answers `channels`: the workspace's public channels and the private ones the person is in
// (conversations.list), archived ones only with [all], by name. Kept two minutes.
func (a *account) channels(ctx context.Context, all bool) ([]channelOut, error) {
	key := channelsKey(a.s.Team, all)
	lists.Lock()
	got, ok := lists.channels[key]
	lists.Unlock()
	if ok && time.Since(got.at) < channelsFor {
		return got.val, nil
	}
	var found []slack.Channel
	cursor := ""
	for len(found) < channelsMost {
		page, next, err := a.cli.GetConversationsContext(ctx, &slack.GetConversationsParameters{
			Types:           []string{"public_channel", "private_channel"},
			Limit:           channelsPage,
			Cursor:          cursor,
			ExcludeArchived: !all,
			TeamID:          a.s.Team,
		})
		if err != nil {
			if len(found) == 0 {
				return nil, err
			}
			log.Warn().Err(err).Msg("conversations.list, a later page")
			break
		}
		found = append(found, page...)
		if next == "" {
			break
		}
		cursor = next
	}
	if len(found) > channelsMost {
		found = found[:channelsMost]
	}
	side := a.sidebar(ctx)
	out := make([]channelOut, 0, len(found))
	for _, ch := range found {
		seen.noteChat(ch)
		c := side[ch.ID]
		out = append(out, channelOut{
			ID:       chatID(a.s.Team, ch.ID),
			Name:     strings.TrimPrefix(cmp.Or(ch.Name, ch.NameNormalized, ch.ID), "#"),
			Topic:    ch.Topic.Value,
			Purpose:  ch.Purpose.Value,
			Private:  ch.IsPrivate || ch.IsGroup,
			Archived: ch.IsArchived,
			Member:   ch.IsMember,
			Members:  ch.NumMembers,
			Created:  int64(ch.Created) * 1000,
			Unread:   unreadOf(ch, c),
			Mentions: c.Mentions,
			Last:     tsMillis(c.Latest),
		})
	}
	sort.SliceStable(out, func(i, j int) bool { return strings.ToLower(out[i].Name) < strings.ToLower(out[j].Name) })
	lists.Lock()
	lists.channels[key] = kept[[]channelOut]{at: time.Now(), val: out}
	lists.Unlock()
	return out, nil
}

// channelMembers answers `channel_members`: a page of 200 of a chat's members (conversations.members), each named
// and with their picture as a file, and where the next page begins ("" after the last).
func (a *account) channelMembers(ctx context.Context, ch, cursor string) (any, error) {
	ids, next, err := a.cli.GetUsersInConversationContext(ctx, &slack.GetUsersInConversationParameters{ChannelID: ch, Cursor: cursor, Limit: membersPage})
	if err != nil {
		return nil, err
	}
	a.lookUp(ctx, ids)
	out := make([]map[string]any, len(ids))
	var wg sync.WaitGroup
	gate := make(chan struct{}, 8)
	for i, id := range ids {
		wg.Add(1)
		go func() {
			defer guard("background")
			defer wg.Done()
			gate <- struct{}{}
			defer func() { <-gate }()
			who, _ := seen.person(id)
			who.ID = id
			out[i] = map[string]any{"id": id, "name": who.Name, "handle": who.Handle, "avatar": nullable(a.avatar(ctx, who))}
		}()
	}
	wg.Wait()
	return map[string]any{"members": out, "next": next}, nil
}

// join answers `join`: the person joins a channel (conversations.join), which is then said as a `chat` and answered.
func (a *account) join(ctx context.Context, ch string) (any, error) {
	info, _, _, err := a.cli.JoinConversationContext(ctx, ch)
	if err != nil {
		return nil, err
	}
	forgetChannels(a.s.Team)
	if info == nil || info.ID == "" {
		return a.chatNow(ctx, ch, nil)
	}
	info.IsMember = true
	got := a.chatsOf(ctx, []slack.Channel{*info}, nil, nil)
	a.sayChats(got)
	return got[0], nil
}

// leave answers `leave`: the person leaves a channel (conversations.leave), said as `left`.
func (a *account) leave(ctx context.Context, ch string) error {
	if _, err := a.cli.LeaveConversationContext(ctx, ch); err != nil {
		return err
	}
	a.onLeft(ch)
	return nil
}

// channelName is a name as Slack takes one for a channel: lower case, without a "#", spaces as dashes.
func channelName(s string) string {
	s = strings.ToLower(strings.TrimSpace(s))
	s = strings.TrimSpace(strings.TrimPrefix(s, "#"))
	return strings.Join(strings.Fields(s), "-")
}

// createChannel answers `create_channel`: a new channel the person is in (conversations.create), said as a `chat`
// and answered.
func (a *account) createChannel(ctx context.Context, name string, private bool) (any, error) {
	name = channelName(name)
	if name == "" {
		return nil, errors.New("a channel needs a name")
	}
	ch, err := a.cli.CreateConversationContext(ctx, slack.CreateConversationParams{ChannelName: name, IsPrivate: private})
	if err != nil {
		if code := errCode(err); strings.HasPrefix(code, "invalid_name") {
			return nil, errors.New("Slack does not take that name for a channel: use letters, numbers, dashes and underscores, 80 at most.")
		}
		return nil, err
	}
	forgetChannels(a.s.Team)
	ch.IsMember = true
	if ch.ID == "" {
		return nil, errors.New("Slack did not say which channel it made")
	}
	got := a.chatsOf(ctx, []slack.Channel{*ch}, nil, nil)
	a.sayChats(got)
	return got[0], nil
}

// --- messages --------------------------------------------------------------------------------------------------------

// edit answers `edit`: the person's own message's words changed (chat.update). The stream says `edited` back.
func (a *account) edit(ctx context.Context, ch, target, text string) error {
	if target == "" {
		return errors.New("no message to change")
	}
	if strings.TrimSpace(text) == "" {
		return errors.New("nothing to change it to")
	}
	_, _, _, err := a.cli.UpdateMessageContext(ctx, ch, target, slack.MsgOptionText(text, true))
	return err
}

// thread answers `thread`: a thread's first message and its replies (conversations.replies, a thousand at most),
// oldest first.
func (a *account) thread(ctx context.Context, ch, root string) (any, error) {
	if root == "" {
		return nil, errors.New("no message was named")
	}
	root = a.threadOf(ctx, ch, root)
	var page []slack.Msg
	have := map[string]bool{}
	cursor := ""
	for len(page) < threadMost {
		r, err := a.cli.GetConversationRepliesContext(ctx, &slack.GetConversationRepliesParameters{
			GetConversationHistoryParameters: slack.GetConversationHistoryParameters{ChannelID: ch, Limit: 200, Cursor: cursor},
			Timestamp:                        root,
		})
		if err != nil {
			if len(page) == 0 {
				return nil, err
			}
			log.Warn().Err(err).Msg("conversations.replies, a later page")
			break
		}
		for _, m := range r.Messages {
			if !have[m.Timestamp] {
				have[m.Timestamp] = true
				page = append(page, m.Msg)
			}
		}
		cursor = r.ResponseMetaData.NextCursor
		if !r.HasMore || cursor == "" {
			break
		}
	}
	return map[string]any{"messages": a.messagesOf(ctx, ch, page)}, nil
}

// pins answers `pins`: the messages pinned in a chat (pins.list), newest first.
func (a *account) pins(ctx context.Context, ch string) (any, error) {
	items, _, err := a.cli.ListPinsContext(ctx, ch)
	if err != nil {
		return nil, asSlack(err)
	}
	var page []slack.Msg
	for _, it := range items {
		if it.Type == slack.TYPE_MESSAGE && it.Message != nil {
			page = append(page, it.Message.Msg)
		}
	}
	list := a.messagesOf(ctx, ch, page)
	for i := range list {
		list[i].Pinned = true
	}
	sort.SliceStable(list, func(i, j int) bool { return list[i].ID > list[j].ID })
	return map[string]any{"messages": list}, nil
}

// pin answers `pin`: a message pinned in its chat, or unpinned. One pinned already, or not pinned, is no error.
func (a *account) pin(ctx context.Context, ch, target string, remove bool) error {
	if target == "" {
		return errors.New("no message was named")
	}
	ref := slack.ItemRef{Channel: ch, Timestamp: target}
	if remove {
		if err := a.cli.RemovePinContext(ctx, ch, ref); err != nil && errCode(err) != "no_pin" {
			return err
		}
		return nil
	}
	if err := a.cli.AddPinContext(ctx, ch, ref); err != nil && errCode(err) != "already_pinned" {
		return err
	}
	return nil
}

// search answers `search`: the 20 newest messages of the workspace with [query] in them (search.messages), newest
// first, each with the chat it is in.
func (a *account) search(ctx context.Context, query string) (any, error) {
	query = strings.TrimSpace(query)
	if query == "" {
		return nil, errors.New("nothing to search for")
	}
	params := slack.NewSearchParameters()
	params.Sort, params.SortDirection, params.Count = "timestamp", "desc", searchCount
	res, err := a.cli.SearchMessagesContext(ctx, query, params)
	if err != nil {
		switch errCode(err) {
		case "not_allowed_token_type", "missing_scope", "no_permission", "access_denied":
			return nil, errors.New("Slack does not let this session search the workspace; search in Slack's own app.")
		}
		return nil, err
	}
	var ids []string
	for _, m := range res.Matches {
		ids = append(ids, m.User)
		ids = append(ids, mentions(m.Text)...)
	}
	a.lookUp(ctx, ids)
	v := a.view()
	list := []messageOut{}
	for _, m := range res.Matches {
		if m.Channel.ID == "" || m.Timestamp == "" {
			continue
		}
		msg := slack.Msg{User: m.User, Username: m.Username, Text: m.Text, Timestamp: m.Timestamp, Attachments: m.Attachments, Blocks: m.Blocks}
		list = append(list, messageOf(v, m.Channel.ID, !strings.HasPrefix(m.Channel.ID, "D"), msg))
	}
	return map[string]any{"messages": list}, nil
}

// --- people ----------------------------------------------------------------------------------------------------------

// profile answers `profile`: what Slack's own app shows of a person (users.info, asked afresh), with their presence
// (users.getPresence; "" where Slack does not say). An app that posts without a user is its name and icon.
func (a *account) profile(ctx context.Context, id string) (any, error) {
	id = strings.TrimSpace(id)
	if id == "" || !slackIDPattern.MatchString(id) {
		return nil, errors.New("no one was asked for")
	}
	out := map[string]any{
		"id": id, "name": "", "handle": "", "avatar": nil, "title": "", "status_text": "", "status_emoji": "", "tz": "",
		"presence": "", "bot": false, "admin": false, "owner": false, "deleted": false, "email": "", "phone": "",
	}
	if strings.HasPrefix(id, "B") {
		b, err := a.cli.GetBotInfoContext(ctx, slack.GetBotInfoParameters{Bot: id, TeamID: a.s.Team})
		if err != nil {
			return nil, err
		}
		who := personOfBot(*b)
		seen.meet(who)
		out["name"], out["avatar"], out["bot"], out["deleted"] = who.Name, nullable(a.avatar(ctx, who)), true, b.Deleted
		return out, nil
	}
	u, err := a.cli.GetUserInfoContext(ctx, id)
	if err != nil {
		return nil, err
	}
	who := personOfUser(*u)
	seen.meet(who)
	out["name"], out["handle"], out["avatar"] = who.Name, who.Handle, nullable(a.avatar(ctx, who))
	out["title"], out["status_text"], out["status_emoji"], out["tz"] = u.Profile.Title, u.Profile.StatusText, u.Profile.StatusEmoji, u.TZ
	out["bot"], out["admin"], out["owner"], out["deleted"] = u.IsBot || u.IsAppUser, u.IsAdmin, u.IsOwner || u.IsPrimaryOwner, u.Deleted
	out["email"], out["phone"] = u.Profile.Email, u.Profile.Phone
	if p, err := a.cli.GetUserPresenceContext(ctx, id); err == nil {
		out["presence"] = p.Presence
	} else {
		log.Debug().Err(err).Msg("users.getPresence")
	}
	return out, nil
}

// presence answers `presence`: whether each of [ids] (fifty at most) is "active" or "away" (users.getPresence),
// leaving out those Slack does not say of. The stream is asked to say their changes from then on.
func (a *account) presence(ctx context.Context, ids []string) (any, error) {
	var want []string
	had := map[string]bool{}
	for _, id := range ids {
		id = strings.TrimSpace(id)
		if id != "" && slackIDPattern.MatchString(id) && !had[id] {
			had[id] = true
			want = append(want, id)
		}
	}
	if len(want) == 0 {
		return nil, errors.New("no one was asked for")
	}
	if len(want) > presenceMost {
		want = want[:presenceMost]
	}
	out := map[string]string{}
	var lock sync.Mutex
	var wg sync.WaitGroup
	gate := make(chan struct{}, 4)
	for _, id := range want {
		wg.Add(1)
		go func() {
			defer guard("background")
			defer wg.Done()
			gate <- struct{}{}
			defer func() { <-gate }()
			p, err := a.cli.GetUserPresenceContext(ctx, id)
			if err != nil || p.Presence == "" {
				return
			}
			lock.Lock()
			out[id] = p.Presence
			lock.Unlock()
		}()
	}
	wg.Wait()
	a.subscribe(want)
	return out, nil
}

// subscribe adds [ids] to the people whose presence the stream says (Slack's presence_sub names them all each time),
// and asks the stream for them where it is up.
func (a *account) subscribe(ids []string) {
	mu.Lock()
	for _, id := range ids {
		if len(a.subs) >= presenceSubMax {
			break
		}
		a.subs[id] = true
	}
	mu.Unlock()
	a.resubscribe()
}

// resubscribe asks the stream for the presence of everyone subscribed to; again after it connects again.
func (a *account) resubscribe() {
	mu.Lock()
	rtm := a.rtm
	ids := make([]string, 0, len(a.subs))
	for id := range a.subs {
		ids = append(ids, id)
	}
	mu.Unlock()
	if rtm == nil || len(ids) == 0 {
		return
	}
	sort.Strings(ids)
	rtm.TrySendMessage(rtm.NewSubscribeUserPresence(ids))
}

// --- emoji and typing ------------------------------------------------------------------------------------------------

// emojiOut is one of a workspace's own emoji: its picture's address, or for another name of one, that one's name
// (and its picture, where it is the workspace's own).
type emojiOut struct {
	Name  string `json:"name"`
	URL   string `json:"url"`
	Alias string `json:"alias"`
}

// emoji answers `emoji`: the workspace's own emoji (emoji.list), by name. Kept ten minutes.
func (a *account) emoji(ctx context.Context) ([]emojiOut, error) {
	lists.Lock()
	got, ok := lists.emoji[a.s.Team]
	lists.Unlock()
	if ok && time.Since(got.at) < emojiFor {
		return got.val, nil
	}
	all, err := a.cli.GetEmojiContext(ctx)
	if err != nil {
		return nil, err
	}
	out := make([]emojiOut, 0, len(all))
	for name, value := range all {
		e := emojiOut{Name: name}
		if target, ok := strings.CutPrefix(value, "alias:"); ok {
			e.Alias = target
			if link := all[target]; !strings.HasPrefix(link, "alias:") {
				e.URL = link
			}
		} else {
			e.URL = value
		}
		out = append(out, e)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].Name < out[j].Name })
	lists.Lock()
	lists.emoji[a.s.Team] = kept[[]emojiOut]{at: time.Now(), val: out}
	lists.Unlock()
	return out, nil
}

// typing answers `typing`: the person typing in a chat, said on the workspace's live stream as Slack's website does.
func (a *account) typing(ch string) error {
	mu.Lock()
	rtm, up := a.rtm, a.up
	mu.Unlock()
	if rtm == nil || !up {
		return errors.New("the live connection to Slack is down, so typing can't be shown. Try again in a moment.")
	}
	if !rtm.TrySendMessage(rtm.NewTypingMessage(ch)) {
		return errors.New("the live connection to Slack is busy. Try again in a moment.")
	}
	return nil
}
