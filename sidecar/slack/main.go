// Uplink's Slack helper (README.md, PROTOCOL.md). AGPL-3.0, as mautrix-slack and its slack-go fork, on
// whose Slack client it is built.
//
// It signs in to Slack workspaces as the person, each with the token and cookie of a browser signed in to it, behaves
// as Slack's website does (its API with the browser's session, and its live RTM stream, one for each workspace), and
// speaks JSON lines over standard input and output: the protocol all of Uplink's account helpers share
// (../ACCOUNT_HELPERS.md). Requests, each with an "id" its answer carries back:
//
//	{"id":1,"op":"status"}                                       → {"linked","connected","me","name","handle","workspaces"}
//	{"id":2,"op":"sign_in","cookies":{"d":"xoxd-…","token":"xoxc-…"}} → {"me","name","handle","team",…}, and "linked"
//	{"id":3,"op":"unlink","team":"T…"}                           → null; that workspace forgotten (all, with no team)
//	{"id":4,"op":"chats"}                                        → [<chat>…], the chats with the newest messages
//	{"id":5,"op":"history","chat":"T…-C…","before":"<ts>"}       → {"messages":[…],"more":bool}, oldest first
//	{"id":6,"op":"send","to":"…","text":"…","quote":{"id"}}      → {"id":"<ts>","ts":…} (a quote: a reply in its thread)
//	{"id":7,"op":"send_media","to":"…","path":"…","mime":"…","name":"…","text":"…"} → {"id","ts"}
//	{"id":8,"op":"read","to":"…","upto":"<ts>"}                  → null
//	{"id":9,"op":"react","to":"…","target":"<ts>","emoji":"👍","remove":false} → null
//	{"id":10,"op":"delete","to":"…","target":"<ts>"}             → null (your own message)
//	{"id":11,"op":"download","pointer":{…},"path":"…"}           → null once written
//	{"id":12,"op":"who","who":"U…"}                              → {"id","name","handle","avatar"}
//
// and Slack's own (channels.go): workspaces, channels, channel_members, join, leave, create_channel, topic, purpose,
// edit, thread, pins, pin, search, profile, emoji, typing, presence. An op that names a chat is done in the workspace
// the chat id begins with; one that names none in its "team", else the first signed in to.
//
// Answers: {"id":1,"ok":true,"result":…} or {"id":1,"ok":false,"error":"…"}. Events, unasked, each with "ev": ready,
// linked, unlinked, connected, disconnected, chat, message, edited, deleted, reaction, receipt, name, typing, presence,
// left.
package main

import (
	"bufio"
	"cmp"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"slices"
	"sort"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/gorilla/websocket"
	"github.com/rs/zerolog"
	"github.com/slack-go/slack"
)

// pageSize is how many chats `chats` gives, and how many messages a page of history asks for.
const pageSize = 20

// threadsPerPage and repliesPerThread bound what a page of history asks of Slack for the threads under its messages.
const (
	threadsPerPage   = 10
	repliesPerThread = 100
)

// quote is the message a `send` or `send_media` replies to, as the app names it.
type quote struct {
	ID string `json:"id"`
	// What the app knows of the quoted message. Taken and not needed: a reply goes into the quoted message's thread.
	Author string `json:"author"`
	Text   string `json:"text"`
	TS     int64  `json:"ts"`
}

// request is one line Uplink sends: an op, and whichever of the other fields that op takes.
type request struct {
	ID      int64             `json:"id"`
	Op      string            `json:"op"`
	Cookies map[string]string `json:"cookies"`
	Chat    string            `json:"chat"`
	Before  string            `json:"before"`
	// Optional, beside `before`: that message's time (ms). Taken and not needed: a Slack message's id is its time.
	BeforeTS int64           `json:"before_ts"`
	To       string          `json:"to"`
	Upto     string          `json:"upto"`
	Text     string          `json:"text"`
	Quote    *quote          `json:"quote"`
	Path     string          `json:"path"`
	Mime     string          `json:"mime"`
	Name     string          `json:"name"`
	Target   string          `json:"target"`
	Emoji    string          `json:"emoji"`
	Remove   bool            `json:"remove"`
	Pointer  json.RawMessage `json:"pointer"`
	// `who`, `open`, `profile`: a person's id; `presence`: a list of them.
	Who names `json:"who"`
	// `people`: what is looked for in the workspace's members, by name or handle; empty for all of them. `search`:
	// what is looked for in messages.
	Query string `json:"query"`
	// The workspace an op that names no chat is for; the first signed in to where there is none. `unlink`: the one to
	// forget, all of them where there is none.
	Team string `json:"team"`
	// `channels`: archived channels too.
	All bool `json:"all"`
	// `active`: whether the person is online in the app (active.go).
	On bool `json:"on"`
	// `create_channel`: a private channel.
	Private bool `json:"private"`
	// `channel_members`: where the last page ended.
	Cursor string `json:"cursor"`
}

// names is a request's `who`: one id, or a list of them. Anything else is taken as none, so the request is still
// answered.
type names []string

func (n *names) UnmarshalJSON(b []byte) error {
	var one string
	if json.Unmarshal(b, &one) == nil {
		*n = names{one}
		return nil
	}
	var list []string
	if json.Unmarshal(b, &list) == nil {
		*n = list
		return nil
	}
	*n = nil
	return nil
}

// one is the id named, or "".
func (n names) one() string {
	if len(n) == 0 {
		return ""
	}
	return n[0]
}

// account is one signed-in session: the library's client, its live stream, and who it is.
type account struct {
	s   session
	cli *slack.Client

	// Set once the stream is opened; guarded by mu.
	rtm  *slack.RTM
	stop context.CancelFunc
	// Whether the stream has said hello before: a second hello is a reconnection, after which the chats are asked
	// again for what changed meanwhile.
	helloed atomic.Bool
	// Whether the client has the website's version (what sign_in's client already asked for).
	versioned bool
	// Whether this account's stream is up; guarded by mu.
	up bool
	// The people whose presence the stream is asked to say (presence_sub), guarded by mu.
	subs map[string]bool
	// The workspace's icon as a file once fetched (guarded by mu), and whether team.info has been asked for it
	// (guarded by iconLock, held while asking).
	icon     string
	iconDone bool
	iconLock sync.Mutex

	syncLock sync.Mutex
}

var (
	// dir is the folder the session, the log and the cached pictures are kept in (--dir). out is standard output,
	// written a whole line at a time under outLock.
	dir     string
	log     = zerolog.Nop()
	out     = json.NewEncoder(os.Stdout)
	outLock sync.Mutex

	// mu guards accts (the workspaces signed in to, in the order they were; empty while signed out), their streams'
	// fields, and connected (whether any stream is up).
	mu        sync.Mutex
	accts     []*account
	connected bool
	// One sign-in or sign-out at a time.
	signLock sync.Mutex
	// One writing of sessions.json at a time, from the list as it then is.
	persistLock sync.Mutex
	// The requests being answered, and the work they and the stream left going on (telling the app of names and
	// chats), which quitting waits for.
	inflight sync.WaitGroup
	behind   sync.WaitGroup

	// How Slack is reached: the library's requests, files, pictures, and the live stream. The tests point them at a
	// stand-in for Slack; nothing else changes them.
	httpClient           = &http.Client{}
	wsDialer             *websocket.Dialer
	fetchVersion         = true
	reconnectAfterFatal  = time.Minute
	fileShareWait        = time.Second
	fileShareWaitAttempt = 6
)

// slackLog passes the library's own lines to the log, below info: they may carry what a request said.
type slackLog struct{}

// Output is what the library calls with each line (its logger interface); the call depth is not used.
func (slackLog) Output(_ int, s string) error {
	log.Debug().Str("from", "slack-go").Msg(strings.TrimSpace(s))
	return nil
}

// say writes [v] to standard output as one JSON line; the lock keeps lines said from different goroutines whole.
func say(v any) {
	outLock.Lock()
	defer outLock.Unlock()
	_ = out.Encode(v)
}

// event says [name] with [fields] beside "ev".
func event(name string, fields map[string]any) {
	m := map[string]any{"ev": name}
	for k, v := range fields {
		m[k] = v
	}
	say(m)
}

func main() {
	flag.StringVar(&dir, "dir", "", "where the Slack session is kept")
	flag.Parse()
	if dir == "" {
		fmt.Fprintln(os.Stderr, "--dir is needed")
		os.Exit(2)
	}
	setup(os.Stderr)
	serve(os.Stdin)
}

// setup makes the session's folder and the log: [errOut] (Uplink's developer log) and slack.log beside the session,
// never stdout.
func setup(errOut io.Writer) {
	_ = os.MkdirAll(dir, 0o700)
	log = zerolog.New(quietLog{zerolog.MultiLevelWriter(errOut, openLog("slack.log"))}).With().Timestamp().Logger().Level(zerolog.InfoLevel)
	out.SetEscapeHTML(false)
}

// serve says the helper is ready, answers what [in] asks until it closes, then lets the session go.
func serve(in io.Reader) {
	scan := bufio.NewScanner(in)
	scan.Buffer(make([]byte, 1<<20), 8<<20)
	// Uplink's key for the session file comes before anything else (seal.go).
	takeSealKey(scan)
	var kept []*account
	for _, s := range keptSessions() {
		kept = append(kept, newAccount(s, nil))
	}
	mu.Lock()
	accts = append([]*account(nil), kept...)
	mu.Unlock()
	event("ready", map[string]any{"linked": len(kept) > 0})
	for _, a := range kept {
		start(a)
	}

	for scan.Scan() {
		r, err := parseRequest(scan.Bytes())
		if err != nil {
			continue
		}
		inflight.Add(1)
		go func() {
			defer guard("background")
			defer inflight.Done()
			handle(r)
		}()
	}
	// Uplink closed its end: the app is quitting. What was asked is answered first, for a few seconds at most.
	waited := make(chan struct{})
	go func() {
		defer guard("background")
		inflight.Wait()
		for _, a := range accounts() {
			drop(a)
		}
		behind.Wait()
		close(waited)
	}()
	select {
	case <-waited:
	case <-time.After(3 * time.Second):
	}
}

// parseRequest reads one line as a request. A line that is not JSON, or names no op, is an error: serve passes over
// it without an answer.
func parseRequest(line []byte) (request, error) {
	var r request
	err := json.Unmarshal(line, &r)
	if err == nil && r.Op == "" {
		err = errors.New("no op")
	}
	return r, err
}

// answer is the line that answers request [id]: its result, or what went wrong.
func answer(id int64, result any, err error) map[string]any {
	if err != nil {
		return map[string]any{"id": id, "ok": false, "error": err.Error()}
	}
	return map[string]any{"id": id, "ok": true, "result": result}
}

// handle does what [r] asks and says its answer.
func handle(r request) {
	result, err := safely(r.Op, func() (any, error) { return do(r) })
	say(answer(r.ID, result, err))
}

// later does [f] on its own goroutine, as work quitting waits for.
func later(f func()) {
	behind.Add(1)
	go func() {
		defer guard("background")
		defer behind.Done()
		f()
	}()
}

// bg is the context of work no request bounds, carrying the log for the library to write to.
func bg() context.Context { return log.WithContext(context.Background()) }

// --- the session ----------------------------------------------------------------------------------------------------

// errNotLinked answers every op but status, sign_in and unlink while no one is signed in.
var errNotLinked = errors.New("not signed in to Slack")

// accounts is the workspaces signed in to, in the order they were.
func accounts() []*account {
	mu.Lock()
	defer mu.Unlock()
	return append([]*account(nil), accts...)
}

// first is the workspace signed in to first, or nil: the one an op that names no workspace is for.
func first() *account {
	mu.Lock()
	defer mu.Unlock()
	if len(accts) == 0 {
		return nil
	}
	return accts[0]
}

// byTeam is the account of workspace [team], or nil.
func byTeam(team string) *account {
	mu.Lock()
	defer mu.Unlock()
	for _, a := range accts {
		if a.s.Team == team {
			return a
		}
	}
	return nil
}

// liveLocked is whether [a] is still signed in; the caller holds mu.
func liveLocked(a *account) bool {
	for _, b := range accts {
		if b == a {
			return true
		}
	}
	return false
}

// live is whether [a] is still signed in: not signed out, ended by Slack, or replaced by a new sign-in.
func live(a *account) bool {
	mu.Lock()
	defer mu.Unlock()
	return liveLocked(a)
}

// newAccount makes the account for a session, on [cli] where sign_in already made the client. Nothing is asked of
// Slack yet.
func newAccount(s session, cli *slack.Client) *account {
	versioned := cli != nil
	if cli == nil {
		cli = slack.New(s.Token, clientOptions(s.Cookies)...)
	}
	return &account{s: s, cli: cli, versioned: versioned, subs: map[string]bool{}}
}

// start asks for the chats (said as `chat` events), which is also the check that a saved session still holds, then
// opens the live stream, then fetches the workspace's icon.
func start(a *account) {
	later(func() {
		ctx := bg()
		if fetchVersion && !a.versioned {
			// What the website sends with each request; without it Slack still answers.
			if err := a.cli.FetchVersionData(ctx); err != nil {
				log.Warn().Err(err).Msg("Slack's website version")
			}
		}
		a.syncChats(ctx)
		if !live(a) {
			return
		}
		a.connect()
		a.loadIcon(ctx)
	})
}

// connect opens the live stream (Slack's RTM websocket, as the website's own), which connects again by itself.
func (a *account) connect() {
	ctx, cancel := context.WithCancel(bg())
	var opts []slack.RTMOption
	if wsDialer != nil {
		d := *wsDialer
		opts = append(opts, slack.RTMOptionDialer(&d))
	}
	rtm := a.cli.NewRTM(opts...)
	mu.Lock()
	if !liveLocked(a) {
		mu.Unlock()
		cancel()
		return
	}
	a.rtm, a.stop = rtm, cancel
	mu.Unlock()
	go a.consume(ctx, rtm)
	go rtm.ManageConnection()
}

// consume hands what the stream says to onEvent until the stream is let go, then reads on until it falls quiet, so
// the library's own goroutine is never left waiting to say something.
func (a *account) consume(ctx context.Context, rtm *slack.RTM) {
	defer guard("consume")
	for {
		select {
		case <-ctx.Done():
			for {
				select {
				case <-rtm.IncomingEvents:
				case <-time.After(10 * time.Second):
					return
				}
			}
		case ev := <-rtm.IncomingEvents:
			a.onEvent(ctx, ev.Data)
		}
	}
}

// anyUpLocked is whether any workspace's stream is up; the caller holds mu.
func anyUpLocked() bool {
	for _, a := range accts {
		if a.up {
			return true
		}
	}
	return false
}

// setConnected notes whether [a]'s stream is up, and says `connected` or `disconnected` when that changes whether
// any stream is. Nothing is noted for an account no longer signed in.
func setConnected(a *account, now bool) {
	mu.Lock()
	if !liveLocked(a) || a.up == now {
		mu.Unlock()
		return
	}
	a.up = now
	upNow := anyUpLocked()
	changed := upNow != connected
	connected = upNow
	mu.Unlock()
	switch {
	case !changed:
	case upNow:
		event("connected", nil)
	default:
		event("disconnected", nil)
	}
}

// stopStream closes [a]'s live stream, if it was opened.
func stopStream(a *account) {
	mu.Lock()
	rtm, stop := a.rtm, a.stop
	a.up = false
	mu.Unlock()
	if stop != nil {
		stop()
	}
	if rtm != nil {
		_ = rtm.Disconnect()
	}
}

// drop lets go of [a], if it is still signed in: its stream closed, what was kept of its workspace for a while
// forgotten, and once no workspace is left, everything this run remembered. Where others are left and none of their
// streams is up, `disconnected` is said.
func drop(a *account) bool {
	mu.Lock()
	i := slices.Index(accts, a)
	if i < 0 {
		mu.Unlock()
		return false
	}
	accts = slices.Delete(accts, i, i+1)
	a.up = false
	was := connected
	connected = anyUpLocked()
	left := len(accts)
	mu.Unlock()
	stopStream(a)
	forgetTeam(a.s.Team)
	if left == 0 {
		seen.reset()
	} else if was && !connected {
		event("disconnected", nil)
	}
	return true
}

// install puts [a] among the workspaces signed in to: in the place of the account of the same workspace, whose stream
// is closed, else after the others.
func install(a *account) {
	mu.Lock()
	var old *account
	if i := slices.IndexFunc(accts, func(b *account) bool { return b.s.Team == a.s.Team }); i >= 0 {
		old, accts[i] = accts[i], a
	} else {
		accts = append(accts, a)
	}
	mu.Unlock()
	if old == nil {
		return
	}
	stopStream(old)
	forgetTeam(old.s.Team)
	mu.Lock()
	was := connected
	connected = anyUpLocked()
	mu.Unlock()
	if was && !connected {
		event("disconnected", nil)
	}
}

// ended is Slack turning a session away: that workspace is forgotten and the app told, to ask for a new sign-in. The
// other workspaces go on.
func ended(a *account, err error) {
	if !drop(a) {
		return
	}
	log.Warn().Err(err).Str("team", a.s.Team).Msg("Slack ended the session")
	_ = keepOrForget()
	event("unlinked", map[string]any{"error": endedWords(err), "team": a.s.Team})
}

// persist writes sessions.json from the workspaces signed in to now.
func persist() error {
	persistLock.Lock()
	defer persistLock.Unlock()
	list := []session{}
	for _, a := range accounts() {
		list = append(list, a.s)
	}
	return saveSessions(sessionsPath(), list)
}

// keepOrForget writes sessions.json where a workspace is left, and forgets everything kept on disk where none is. An
// error means that the workspace let go is still in the file.
func keepOrForget() error {
	if len(accounts()) == 0 {
		forgetFiles()
		return nil
	}
	if err := persist(); err != nil {
		log.Err(err).Msg("save sessions")
		return errors.New("signed out, but the sign-in could not be removed from this device; sign out again: " + err.Error())
	}
	return nil
}

// forgetFiles removes what the sessions keep on disk: the saved sign-ins (and one half written, and the session.json
// of before), and the cached pictures.
func forgetFiles() {
	persistLock.Lock()
	defer persistLock.Unlock()
	for _, p := range []string{sessionsPath(), oldSessionPath()} {
		forgetSealed(p)
	}
	_ = os.RemoveAll(avatarDir())
	// The log names chats and people by id: it is emptied too (the helper keeps writing to the same file).
	_ = os.Truncate(filepath.Join(dir, "slack.log"), 0)
}

// identity is who the account is and in which workspace, as sign_in's answer and the `linked` event give it.
func (a *account) identity() map[string]any {
	return map[string]any{"me": a.s.Me, "name": a.s.Name, "handle": a.s.Handle, "team": a.s.Team, "team_name": a.s.TeamName, "team_domain": a.s.TeamDomain}
}

// view is what convert.go needs beside a chat or message to put it in the protocol's shape: the workspace, who the
// person is, and this run's memory of people, channel names and messages' words.
func (a *account) view() view {
	return view{
		team:    a.s.Team,
		me:      a.s.Me,
		person:  func(id string) person { p, _ := seen.person(id); return p },
		channel: func(id string) string { ch, _ := seen.chat(id); return ch.Name },
		parent:  func(ch, ts string) string { n, _ := seen.msg(ch, ts); return n.text },
	}
}

// status answers `status`: whether any session is held, whether any stream is up, whose the first is, and every
// workspace (the icon as far as it is fetched already).
func status() map[string]any {
	list := accounts()
	ws := []map[string]any{}
	for _, a := range list {
		ws = append(ws, a.workspace())
	}
	mu.Lock()
	up := connected
	mu.Unlock()
	if len(list) == 0 {
		return map[string]any{"linked": false, "connected": false, "me": "", "name": "", "handle": "", "workspaces": ws}
	}
	a := list[0]
	return map[string]any{"linked": true, "connected": up, "me": a.s.Me, "name": a.s.Name, "handle": a.s.Handle, "workspaces": ws}
}

// signIn takes the browser's token and cookies, asks Slack whose they are (which is also the check that it takes
// them), keeps the session and connects. The workspace is the one the token is for: a new one is added beside those
// signed in to already, and one signed in to already is replaced.
func signIn(ctx context.Context, given map[string]string) (any, error) {
	signLock.Lock()
	defer signLock.Unlock()
	token, cookies, err := credentials(given)
	if err != nil {
		return nil, err
	}
	cli := slack.New(token, clientOptions(cookies)...)
	if fetchVersion {
		if err := cli.FetchVersionData(ctx); err != nil {
			log.Warn().Err(err).Msg("Slack's website version")
		}
	}
	boot, err := cli.ClientUserBootContext(ctx, time.Time{})
	if err != nil {
		log.Warn().Err(err).Msg("sign in")
		return nil, signInWords(err)
	}
	team := boot.Team.ID
	if team == "" {
		// Not seen from Slack, but the token's own workspace is the one auth.test names.
		if who, err := cli.AuthTestContext(ctx); err == nil {
			team = who.TeamID
		}
	}
	if boot.Self.ID == "" || team == "" {
		return nil, errors.New("Slack did not say who this is" + copyAgain)
	}
	me := personOfUser(boot.Self)
	s := session{
		Team:       team,
		TeamName:   boot.Team.Name,
		TeamDomain: boot.Team.Domain,
		Me:         me.ID,
		Name:       me.Name,
		Handle:     me.Handle,
		Token:      token,
		Cookies:    cookies,
	}
	a := newAccount(s, cli)
	// Kept first, then put among the workspaces: what is kept is never less than what runs.
	persistLock.Lock()
	list := []session{}
	replaced := false
	for _, b := range accounts() {
		if b.s.Team == team {
			list, replaced = append(list, s), true
			continue
		}
		list = append(list, b.s)
	}
	if !replaced {
		list = append(list, s)
	}
	if err := saveSessions(sessionsPath(), list); err != nil {
		persistLock.Unlock()
		log.Err(err).Msg("save sessions")
		return nil, errors.New("the sign-in could not be kept on this device: " + err.Error())
	}
	install(a)
	persistLock.Unlock()
	seen.meet(me)
	for _, ch := range boot.Channels {
		seen.noteChat(ch.Channel)
	}
	for _, ch := range boot.IMs {
		seen.noteChat(ch.Channel)
	}
	event("linked", a.identity())
	start(a)
	return a.identity(), nil
}

// unlink forgets the session of workspace [team] here, or every session where [team] is "". Slack is not told: its
// sign-out would end the browser's session too, since the token and cookie are the browser's own.
func unlink(team string) error {
	signLock.Lock()
	defer signLock.Unlock()
	if team == "" {
		for _, a := range accounts() {
			drop(a)
		}
		forgetFiles()
		return nil
	}
	if a := byTeam(team); a != nil {
		drop(a)
	}
	return keepOrForget()
}

// --- requests -------------------------------------------------------------------------------------------------------

// chatOps are the ops that name a chat (in `to`, or `chat` for history): each is done by the account of the
// workspace the chat id begins with, or the first one signed in to for a bare channel id.
var chatOps = map[string]bool{
	"history": true, "send": true, "send_media": true, "read": true, "react": true, "delete": true,
	"channel_members": true, "join": true, "leave": true, "topic": true, "purpose": true, "edit": true,
	"thread": true, "pins": true, "pin": true, "typing": true,
}

// do answers one request: status, sign_in and unlink here, the rest by the account of the workspace it is for. A
// request has a minute, and one that moves a file nearly three. A failure that means Slack turned the session away
// also ends that workspace's session.
func do(r request) (any, error) {
	limit := 60 * time.Second
	if r.Op == "download" || r.Op == "send_media" {
		limit = 170 * time.Second
	}
	ctx, cancel := context.WithTimeout(bg(), limit)
	defer cancel()
	if r.Op != "status" {
		began := time.Now()
		log.Info().Str("op", r.Op).Int64("req", r.ID).Msg("asked")
		defer func() { log.Info().Str("op", r.Op).Int64("req", r.ID).Dur("took", time.Since(began)).Msg("answered") }()
	}
	switch r.Op {
	case "status":
		return status(), nil
	case "sign_in":
		return signIn(ctx, r.Cookies)
	case "unlink":
		return nil, unlink(strings.TrimSpace(r.Team))
	}
	if first() == nil {
		return nil, errNotLinked
	}
	switch {
	case r.Op == "active":
		setActive(r.On)
		return nil, nil
	case r.Op == "chats" && r.Team == "":
		return allChats(ctx)
	case r.Op == "workspaces":
		return workspaces(ctx), nil
	}
	a, err := route(r)
	if err != nil {
		return nil, err
	}
	result, err := a.do(ctx, r)
	if err != nil {
		log.Warn().Err(err).Str("op", r.Op).Int64("req", r.ID).Msg("failed")
		if rejected(err) {
			ended(a, err)
		}
		return nil, plain(err)
	}
	return result, nil
}

// errNoWorkspace answers a request for a workspace not signed in to here.
var errNoWorkspace = errors.New("that Slack workspace is not signed in here")

// route is the account a request is for: by the chat it names, else by its `team` (a file's, for download), else
// the first signed in to.
func route(r request) (*account, error) {
	if chatOps[r.Op] {
		id := strings.TrimSpace(cmp.Or(r.Chat, r.To))
		if id == "" {
			return nil, errors.New("no chat was named")
		}
		team, _, ok := strings.Cut(id, "-")
		if !ok {
			return first(), nil
		}
		if a := byTeam(team); a != nil {
			return a, nil
		}
		return nil, errors.New("that is not a chat of a Slack workspace signed in here")
	}
	team := strings.TrimSpace(r.Team)
	if team == "" && r.Op == "download" {
		if p, err := parsePointer(r.Pointer); err == nil {
			team = teamOfFile(p.URL)
		}
		if team != "" && byTeam(team) == nil {
			team = ""
		}
	}
	if team == "" {
		return first(), nil
	}
	if a := byTeam(team); a != nil {
		return a, nil
	}
	return nil, errNoWorkspace
}

// teamOfFile is the workspace a Slack file's address names ("…/files-pri/T0123-F0456/…"), or "".
func teamOfFile(link string) string {
	u, err := url.Parse(link)
	if err != nil {
		return ""
	}
	for _, part := range strings.Split(u.Path, "/") {
		if team, file, ok := strings.Cut(part, "-"); ok && strings.HasPrefix(team, "T") && slackIDPattern.MatchString(team) && slackIDPattern.MatchString(file) {
			return team
		}
	}
	return ""
}

// allChats answers `chats` without a workspace: every workspace's, in the order they were signed in to. A workspace
// that fails is left out (and its session ended where Slack turned it away); only where all fail is it an error.
func allChats(ctx context.Context) (any, error) {
	out := []chatOut{}
	var firstErr error
	for _, a := range accounts() {
		list, err := a.chats(ctx)
		if err != nil {
			log.Warn().Err(err).Str("team", a.s.Team).Msg("chats")
			if rejected(err) {
				ended(a, err)
			}
			if firstErr == nil {
				firstErr = err
			}
			continue
		}
		out = append(out, list...)
	}
	if len(out) == 0 && firstErr != nil {
		return nil, plain(firstErr)
	}
	return out, nil
}

// channelOf is the Slack channel of chat [id], or an error in words.
func (a *account) channelOf(id string) (string, error) {
	if id == "" {
		return "", errors.New("no chat was named")
	}
	ch, ok := parseChatID(a.s.Team, id)
	if !ok {
		return "", errors.New("that is not a chat of this Slack workspace")
	}
	return ch, nil
}

// do answers the ops that need a session, each on the Slack channel its chat id names.
func (a *account) do(ctx context.Context, r request) (any, error) {
	var ch string
	if chatOps[r.Op] {
		var err error
		if ch, err = a.channelOf(cmp.Or(r.Chat, r.To)); err != nil {
			return nil, err
		}
	}
	switch r.Op {
	case "chats":
		return a.chats(ctx)
	case "history":
		return a.history(ctx, ch, r.Before)
	case "send":
		return a.send(ctx, ch, r)
	case "send_media":
		return a.sendMedia(ctx, ch, r)
	case "read":
		return nil, a.read(ctx, ch, r.Upto)
	case "react":
		return nil, a.react(ctx, ch, r.Target, r.Emoji, r.Remove)
	case "delete":
		if r.Target == "" {
			return nil, errors.New("no message to delete")
		}
		_, _, err := a.cli.DeleteMessageContext(ctx, ch, r.Target)
		return nil, err
	case "download":
		return nil, a.download(ctx, r.Pointer, r.Path)
	case "who":
		return a.who(ctx, r.Who.one())
	case "people":
		return a.people(ctx, r.Query)
	case "open":
		return a.open(ctx, r.Who.one())
	case "channels":
		return a.channels(ctx, r.All)
	case "channel_members":
		return a.channelMembers(ctx, ch, r.Cursor)
	case "join":
		return a.join(ctx, ch)
	case "leave":
		return nil, a.leave(ctx, ch)
	case "create_channel":
		return a.createChannel(ctx, r.Name, r.Private)
	case "topic":
		_, err := a.cli.SetTopicOfConversationContext(ctx, ch, r.Text)
		forgetChannels(a.s.Team)
		return nil, err
	case "purpose":
		_, err := a.cli.SetPurposeOfConversationContext(ctx, ch, r.Text)
		forgetChannels(a.s.Team)
		return nil, err
	case "edit":
		return nil, a.edit(ctx, ch, r.Target, r.Text)
	case "thread":
		return a.thread(ctx, ch, r.Target)
	case "pins":
		return a.pins(ctx, ch)
	case "pin":
		return nil, a.pin(ctx, ch, r.Target, r.Remove)
	case "search":
		return a.search(ctx, r.Query)
	case "profile":
		return a.profile(ctx, r.Who.one())
	case "emoji":
		return a.emoji(ctx)
	case "typing":
		return nil, a.typing(ch)
	case "presence":
		return a.presence(ctx, r.Who)
	}
	return nil, fmt.Errorf("the Slack helper does not know %q", r.Op)
}

// --- what this run has seen -----------------------------------------------------------------------------------------

// Slack's events name a channel, a person and a message by id alone. So the helper remembers, in memory only and for
// this run, the chats, people and newest messages that have passed through it.

// msgNote is what is remembered of one message.
type msgNote struct {
	thread string // the thread's first message, for a reply in one
	text   string // in words, for a quote of it
	from   string
}

// msgNotes is how many messages are remembered before the oldest are let go.
const msgNotes = 5000

// memory is what this run has seen, behind its own lock. Chats and people are kept by Slack's id, messages by msgKey.
type memory struct {
	sync.Mutex
	chats map[string]slack.Channel
	said  map[string]bool // chats the app has been told of
	msgs  map[string]msgNote
	// order is the keys of msgs, oldest first: the order they are let go in.
	order []string
	// people: everyone met; asked: those Slack was asked for and did not name, not asked again this run.
	people map[string]person
	asked  map[string]bool
	named  map[string]string // what the last `name` event said of each person
}

// seen is the one memory, emptied when the session is let go.
var seen = newMemory()

func newMemory() *memory {
	m := &memory{}
	m.clear()
	return m
}

// clear empties everything. The caller holds the lock, or is the only one to know of [m] yet.
func (m *memory) clear() {
	m.chats, m.said, m.msgs, m.order = map[string]slack.Channel{}, map[string]bool{}, map[string]msgNote{}, nil
	m.people, m.asked, m.named = map[string]person{}, map[string]bool{}, map[string]string{}
}

func (m *memory) reset() {
	m.Lock()
	defer m.Unlock()
	m.clear()
}

// chat is the channel remembered under Slack's id for it (not the chat id, which carries the workspace too).
func (m *memory) chat(id string) (slack.Channel, bool) {
	m.Lock()
	defer m.Unlock()
	ch, ok := m.chats[id]
	return ch, ok
}

// noteChat remembers a channel, keeping the members already known where this sighting lists none.
func (m *memory) noteChat(ch slack.Channel) {
	if ch.ID == "" {
		return
	}
	m.Lock()
	defer m.Unlock()
	if old, ok := m.chats[ch.ID]; ok {
		if len(ch.Members) == 0 {
			ch.Members = old.Members
		}
		if ch.Name == "" {
			ch.Name = old.Name
		}
	}
	m.chats[ch.ID] = ch
}

// unsay forgets that the app was told of chat [id] (it was left): a message in it later says it again first.
func (m *memory) unsay(id string) {
	m.Lock()
	defer m.Unlock()
	delete(m.said, id)
}

// markSaid notes that the app was told of chat [id], and says whether it had been before.
func (m *memory) markSaid(id string) bool {
	m.Lock()
	defer m.Unlock()
	had := m.said[id]
	m.said[id] = true
	return had
}

// msgKey is what a message is remembered under: a ts names a message within its channel only.
func msgKey(ch, ts string) string { return ch + "/" + ts }

// msg is what is remembered of message [ts] of channel [ch].
func (m *memory) msg(ch, ts string) (msgNote, bool) {
	m.Lock()
	defer m.Unlock()
	n, ok := m.msgs[msgKey(ch, ts)]
	return n, ok
}

// noteMsg remembers a message, letting the oldest go past msgNotes. One already held is replaced where it stands.
func (m *memory) noteMsg(ch, ts string, n msgNote) {
	if ts == "" {
		return
	}
	k := msgKey(ch, ts)
	m.Lock()
	defer m.Unlock()
	if _, had := m.msgs[k]; !had {
		m.order = append(m.order, k)
		if len(m.order) > msgNotes {
			delete(m.msgs, m.order[0])
			m.order = m.order[1:]
		}
	}
	m.msgs[k] = n
}

// meet remembers a person, keeping the name, handle and picture already known where this sighting has none.
func (m *memory) meet(p person) {
	if p.ID == "" {
		return
	}
	m.Lock()
	defer m.Unlock()
	if old, ok := m.people[p.ID]; ok {
		p.Name, p.Handle, p.Pic = cmp.Or(p.Name, old.Name), cmp.Or(p.Handle, old.Handle), cmp.Or(p.Pic, old.Pic)
	}
	m.people[p.ID] = p
}

func (m *memory) person(id string) (person, bool) {
	m.Lock()
	defer m.Unlock()
	p, ok := m.people[id]
	return p, ok
}

// toAsk is which of [ids] are not known yet and not asked for already, marking them asked.
func (m *memory) toAsk(ids []string) []string {
	m.Lock()
	defer m.Unlock()
	var want []string
	for _, id := range ids {
		if _, ok := m.people[id]; ok || id == "" || m.asked[id] {
			continue
		}
		m.asked[id] = true
		want = append(want, id)
	}
	return want
}

// newsOf is whether [p] differs from what was last said of them, noting it as said.
func (m *memory) newsOf(p person) bool {
	sig := p.Name + "\n" + p.Handle + "\n" + p.Pic
	m.Lock()
	defer m.Unlock()
	if m.named[p.ID] == sig {
		return false
	}
	m.named[p.ID] = sig
	return true
}

// noteMessage remembers a message of channel [ch]: its thread, its words and sender.
func (a *account) noteMessage(ch string, m slack.Msg) {
	root, _ := inThread(m)
	seen.noteMsg(ch, m.Timestamp, msgNote{thread: root, text: messageText(a.view(), ch, m), from: senderOf(m)})
}

// --- people and avatars ---------------------------------------------------------------------------------------------

// avatarDir is where people's pictures are cached, beside the session.
func avatarDir() string { return filepath.Join(dir, "avatars") }

// nullable is [s], or JSON's null for "".
func nullable(s string) any {
	if s == "" {
		return nil
	}
	return s
}

// lookUp asks Slack for whoever of [ids] is not known yet: members by users.info, apps by bots.info.
func (a *account) lookUp(ctx context.Context, ids []string) {
	want := seen.toAsk(ids)
	var wg sync.WaitGroup
	gate := make(chan struct{}, 4)
	for _, id := range want {
		wg.Add(1)
		go func() {
			defer guard("background")
			defer wg.Done()
			gate <- struct{}{}
			defer func() { <-gate }()
			if strings.HasPrefix(id, "B") {
				if b, err := a.cli.GetBotInfoContext(ctx, slack.GetBotInfoParameters{Bot: id, TeamID: a.s.Team}); err == nil && b != nil {
					seen.meet(personOfBot(*b))
				}
				return
			}
			u, err := a.cli.GetUserInfoContext(ctx, id)
			if err != nil {
				log.Debug().Err(err).Str("who", id).Msg("users.info")
				return
			}
			seen.meet(personOfUser(*u))
		}()
	}
	wg.Wait()
}

// avatarName names a person's cached picture: by them and the picture's address, which changes with the picture.
func avatarName(who person) string {
	sum := sha256.Sum256([]byte(who.ID + "\n" + who.Pic))
	return hex.EncodeToString(sum[:12])
}

// avatar is a person's picture as a file under avatars/, fetched once; "" where there is none or it can't be had.
// Slack's picture addresses are public and need no session.
func (a *account) avatar(ctx context.Context, who person) string {
	u, err := url.Parse(who.Pic)
	if who.Pic == "" || err != nil || u.Scheme != "https" {
		return ""
	}
	p := filepath.Join(avatarDir(), avatarName(who))
	if _, err := os.Stat(p); err == nil {
		return p
	}
	ctx, cancel := context.WithTimeout(ctx, 15*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, who.Pic, nil)
	if err != nil {
		return ""
	}
	resp, err := httpClient.Do(req)
	if err != nil {
		return ""
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(io.LimitReader(resp.Body, 4<<20+1))
	if resp.StatusCode != http.StatusOK || err != nil || len(data) == 0 || len(data) > 4<<20 {
		return ""
	}
	_ = os.MkdirAll(avatarDir(), 0o700)
	if os.WriteFile(p, data, 0o600) != nil {
		return ""
	}
	return p
}

// sayName tells the app of someone met in a message, once for each thing known of them.
func (a *account) sayName(id string) {
	who, ok := seen.person(id)
	if !ok || who.Name == "" && who.Pic == "" || !seen.newsOf(who) {
		return
	}
	event("name", map[string]any{"id": who.ID, "name": who.Name, "handle": who.Handle, "avatar": nullable(a.avatar(bg(), who))})
}

// who answers `who`: a member or an app by id, from this run's memory else asked of Slack, with their picture as a
// file.
func (a *account) who(ctx context.Context, id string) (any, error) {
	id = strings.TrimSpace(id)
	if id == "" || !slackIDPattern.MatchString(id) {
		return nil, errors.New("no one was asked for")
	}
	who, ok := seen.person(id)
	if !ok {
		var err error
		if strings.HasPrefix(id, "B") {
			var b *slack.Bot
			if b, err = a.cli.GetBotInfoContext(ctx, slack.GetBotInfoParameters{Bot: id, TeamID: a.s.Team}); err == nil {
				who = personOfBot(*b)
			}
		} else {
			var u *slack.User
			if u, err = a.cli.GetUserInfoContext(ctx, id); err == nil {
				who = personOfUser(*u)
			}
		}
		if err != nil {
			return nil, err
		}
		seen.meet(who)
	}
	return map[string]any{"id": who.ID, "name": who.Name, "handle": who.Handle, "avatar": nullable(a.avatar(ctx, who))}, nil
}

// --- the workspace's members, and a direct message with one (GMFB-61) ------------------------------------------------

// The most members asked for (pages of 200), how many are answered at once, and how long the list is good for.
const (
	peoplePages = 5
	peopleMost  = 50
	peopleFor   = 10 * time.Minute
)

// rosterList is a workspace's members as last listed.
type rosterList struct {
	at   time.Time
	list []person
}

// roster is each workspace's members as last listed, for this run: users.list is the whole workspace a page at a
// time, too much to ask at every letter typed.
var roster = struct {
	sync.Mutex
	of map[string]rosterList
}{of: map[string]rosterList{}}

// members is the workspace's people, listed once every ten minutes: no apps, no one removed, not the person
// themself. The first thousand in a workspace of more; anyone met in a chat is known besides (seen).
func (a *account) members(ctx context.Context) ([]person, error) {
	roster.Lock()
	defer roster.Unlock()
	if got, ok := roster.of[a.s.Team]; ok && time.Since(got.at) < peopleFor {
		return got.list, nil
	}
	list := []person{}
	p := a.cli.GetUsersPaginated(slack.GetUsersOptionLimit(200), slack.GetUsersOptionTeamID(a.s.Team))
	for page := 0; page < peoplePages; page++ {
		var err error
		if p, err = p.Next(ctx); err != nil {
			if p.Done(err) {
				break
			}
			if len(list) == 0 {
				return nil, err
			}
			break
		}
		for _, u := range p.Users {
			if u.Deleted || u.IsBot || u.IsAppUser || u.ID == a.s.Me || u.ID == "USLACKBOT" {
				continue
			}
			who := personOfUser(u)
			seen.meet(who)
			list = append(list, who)
		}
	}
	sort.SliceStable(list, func(i, j int) bool { return strings.ToLower(list[i].Name) < strings.ToLower(list[j].Name) })
	roster.of[a.s.Team] = rosterList{at: time.Now(), list: list}
	return list, nil
}

// people answers `people`: the members whose name or handle has [query] in it (all of them for none), by name, fifty
// at most. No pictures are fetched for a list: `who` gives one person's.
func (a *account) people(ctx context.Context, query string) (any, error) {
	list, err := a.members(ctx)
	if err != nil {
		return nil, err
	}
	q := strings.ToLower(strings.TrimPrefix(strings.TrimSpace(query), "@"))
	out := []map[string]any{}
	for _, who := range list {
		if q != "" && !strings.Contains(strings.ToLower(who.Name), q) && !strings.Contains(strings.ToLower(who.Handle), q) {
			continue
		}
		out = append(out, map[string]any{"id": who.ID, "name": who.Name, "handle": who.Handle, "avatar": nil})
		if len(out) == peopleMost {
			break
		}
	}
	return out, nil
}

// open answers `open`: the direct message with [id], made where there is none yet (conversations.open; nothing is
// sent, and the other person is told nothing). Its chat id.
func (a *account) open(ctx context.Context, id string) (any, error) {
	id = strings.TrimSpace(id)
	if id == "" || !slackIDPattern.MatchString(id) {
		return nil, errors.New("no one was named")
	}
	ch, _, _, err := a.cli.OpenConversationContext(ctx, &slack.OpenConversationParameters{Users: []string{id}, ReturnIM: true})
	if err != nil {
		return nil, err
	}
	if ch == nil || ch.ID == "" {
		return nil, errors.New("Slack did not open a chat with them")
	}
	return map[string]any{"id": chatID(a.s.Team, ch.ID)}, nil
}

// --- chats ----------------------------------------------------------------------------------------------------------

// conversations is every conversation the person is in: channels, private channels, group DMs and DMs, not
// archived ones.
func (a *account) conversations(ctx context.Context) ([]slack.Channel, error) {
	var all []slack.Channel
	cursor := ""
	for range 25 {
		page, next, err := a.cli.GetConversationsForUserContext(ctx, &slack.GetConversationsForUserParameters{
			Types:           []string{"public_channel", "private_channel", "mpim", "im"},
			Limit:           200,
			Cursor:          cursor,
			ExcludeArchived: true,
		})
		if err != nil {
			return nil, err
		}
		all = append(all, page...)
		if next == "" {
			break
		}
		cursor = next
	}
	return all, nil
}

// sidebar is what Slack's sidebar knows of each chat: its newest message and what is unread. Empty where Slack does
// not answer; the chats are then listed in its own order.
func (a *account) sidebar(ctx context.Context) map[string]counts {
	resp, err := a.cli.ClientCountsContext(ctx, &slack.ClientCountsParams{ThreadCountsByChannel: true, OrgWideAware: true})
	if err != nil {
		log.Warn().Err(err).Msg("client.counts")
		return map[string]counts{}
	}
	got := map[string]counts{}
	for _, list := range [][]slack.ClientCountsChannel{resp.Channels, resp.MpIMs, resp.IMs} {
		for _, c := range list {
			got[c.ID] = counts{Latest: c.Latest, Unreads: c.HasUnreads, Mentions: c.MentionCount}
		}
	}
	return got
}

// filled is [ch] with what a `chat` needs that a listing leaves out: a group DM's members.
func (a *account) filled(ctx context.Context, ch slack.Channel) slack.Channel {
	if known, ok := seen.chat(ch.ID); ok && len(ch.Members) == 0 {
		ch.Members = known.Members
	}
	if ch.IsMpIM && len(ch.Members) == 0 {
		if ids, _, err := a.cli.GetUsersInConversationContext(ctx, &slack.GetUsersInConversationParameters{ChannelID: ch.ID, Limit: 50}); err == nil {
			ch.Members = ids
		}
	}
	seen.noteChat(ch)
	return ch
}

// newest is a chat's newest message (not a reply in a thread), or nil.
func (a *account) newest(ctx context.Context, ch string) *slack.Msg {
	resp, err := a.cli.GetConversationHistoryContext(ctx, &slack.GetConversationHistoryParameters{ChannelID: ch, Limit: 1})
	if err != nil || len(resp.Messages) == 0 {
		return nil
	}
	for _, m := range resp.Messages {
		if shown(m.Msg) {
			m := m.Msg
			return &m
		}
	}
	return nil
}

// chatsOf turns [list] into `chat`s, in its order: each with its members named, its newest message and the other
// person's picture, fetched a few at a time.
func (a *account) chatsOf(ctx context.Context, list []slack.Channel, side map[string]counts, latest map[string]*slack.Msg) []chatOut {
	full := make([]slack.Channel, len(list))
	newest := make([]*slack.Msg, len(list))
	var wg sync.WaitGroup
	gate := make(chan struct{}, 4)
	for i, ch := range list {
		wg.Add(1)
		go func() {
			defer guard("background")
			defer wg.Done()
			gate <- struct{}{}
			defer func() { <-gate }()
			full[i] = a.filled(ctx, ch)
			if m, ok := latest[ch.ID]; ok {
				newest[i] = m
			} else {
				newest[i] = a.newest(ctx, ch.ID)
			}
		}()
	}
	wg.Wait()
	var ids []string
	for i, ch := range full {
		if ch.IsIM {
			ids = append(ids, ch.User)
		}
		if ch.IsMpIM {
			ids = append(ids, ch.Members...)
		}
		if m := newest[i]; m != nil {
			ids = append(ids, senderOf(*m))
			ids = append(ids, mentions(m.Text)...)
		}
	}
	a.lookUp(ctx, ids)
	v := a.view()
	outList := make([]chatOut, len(full))
	for i, ch := range full {
		wg.Add(1)
		go func() {
			defer guard("background")
			defer wg.Done()
			gate <- struct{}{}
			defer func() { <-gate }()
			if m := newest[i]; m != nil {
				a.noteMessage(ch.ID, *m)
			}
			outList[i] = chatOf(v, ch, side[ch.ID], newest[i], func(p person) string { return a.avatar(ctx, p) })
		}()
	}
	wg.Wait()
	return outList
}

// sayChats says each of [list] as a `chat` event, noting that the app has now been told of it.
func (a *account) sayChats(list []chatOut) {
	for _, c := range list {
		if ch, ok := parseChatID(a.s.Team, c.ID); ok {
			seen.markSaid(ch)
		}
		event("chat", fields(c))
	}
}

// chats is the chats with the newest messages, as Slack's sidebar orders them by its newest messages.
func (a *account) chats(ctx context.Context) ([]chatOut, error) {
	all, err := a.conversations(ctx)
	if err != nil {
		return nil, err
	}
	side := a.sidebar(ctx)
	var list []slack.Channel
	for _, ch := range all {
		// users.conversations lists the DMs of everyone the person ever had one with; Slack's sidebar shows the
		// open ones and those with something in them.
		if ch.IsIM && ch.IsUserDeleted {
			continue
		}
		// Every conversation it lists is one the person is in.
		ch.IsMember = true
		list = append(list, ch)
	}
	sort.SliceStable(list, func(i, j int) bool { return side[list[i].ID].Latest > side[list[j].ID].Latest })
	if len(list) > pageSize {
		list = list[:pageSize]
	}
	got := a.chatsOf(ctx, list, side, nil)
	a.sayChats(got)
	return got, nil
}

// syncChats asks for the chats and says each as a `chat` event. It is how a saved session is checked when the helper
// starts, and how the app learns what changed while the stream was down.
func (a *account) syncChats(ctx context.Context) {
	a.syncLock.Lock()
	defer a.syncLock.Unlock()
	if !live(a) {
		return
	}
	if _, err := a.chats(ctx); err != nil {
		log.Warn().Err(err).Msg("sync chats")
		if rejected(err) {
			ended(a, err)
		}
	}
}

// sayChat tells the app of one chat again (it was renamed, joined, or a message came in it): asked of Slack, with
// [latest] as its newest message where one just came.
func (a *account) sayChat(ctx context.Context, ch string, latest *slack.Msg) {
	if _, err := a.chatNow(ctx, ch, latest); err != nil {
		log.Warn().Err(err).Msg("conversations.info")
	}
}

// chatNow is one chat as Slack has it now (conversations.info), said as a `chat` event too; [latest] is its newest
// message where one just came.
func (a *account) chatNow(ctx context.Context, ch string, latest *slack.Msg) (chatOut, error) {
	info, err := a.cli.GetConversationInfoContext(ctx, &slack.GetConversationInfoInput{ChannelID: ch, IncludeNumMembers: true})
	if err != nil {
		return chatOut{}, err
	}
	var given map[string]*slack.Msg
	if latest != nil {
		given = map[string]*slack.Msg{ch: latest}
	}
	got := a.chatsOf(ctx, []slack.Channel{*info}, nil, given)
	a.sayChats(got)
	return got[0], nil
}

// groupOf is whether chat [ch] is a group, from what this run knows of it, else asked of Slack.
func (a *account) groupOf(ctx context.Context, ch string) bool {
	if known, ok := seen.chat(ch); ok {
		return isGroup(known)
	}
	if strings.HasPrefix(ch, "D") {
		return false
	}
	if info, err := a.cli.GetConversationInfoContext(ctx, &slack.GetConversationInfoInput{ChannelID: ch}); err == nil {
		seen.noteChat(*info)
		return isGroup(*info)
	}
	return true
}

// --- history --------------------------------------------------------------------------------------------------------

// history is a page of a chat's messages older than [before] (the newest, with none), oldest first. Slack's history
// holds a channel's own messages; the replies of the threads under them are asked for beside, and put among them,
// each quoting the thread's first message.
func (a *account) history(ctx context.Context, ch, before string) (any, error) {
	resp, err := a.cli.GetConversationHistoryContext(ctx, &slack.GetConversationHistoryParameters{ChannelID: ch, Latest: before, Limit: pageSize})
	if err != nil {
		return nil, err
	}
	var page []slack.Msg
	have := map[string]bool{}
	var parents []string
	for _, m := range resp.Messages {
		if before != "" && m.Timestamp >= before {
			continue
		}
		page = append(page, m.Msg)
		have[m.Timestamp] = true
		if m.ReplyCount > 0 && len(parents) < threadsPerPage {
			if _, reply := inThread(m.Msg); !reply {
				parents = append(parents, m.Timestamp)
			}
		}
	}
	more := resp.HasMore
	for _, m := range page {
		a.noteMessage(ch, m)
	}
	replies := make([][]slack.Message, len(parents))
	var wg sync.WaitGroup
	gate := make(chan struct{}, 3)
	for i, root := range parents {
		wg.Add(1)
		go func() {
			defer guard("background")
			defer wg.Done()
			gate <- struct{}{}
			defer func() { <-gate }()
			r, err := a.cli.GetConversationRepliesContext(ctx, &slack.GetConversationRepliesParameters{
				GetConversationHistoryParameters: slack.GetConversationHistoryParameters{ChannelID: ch, Limit: repliesPerThread},
				Timestamp:                        root,
			})
			if err != nil {
				log.Warn().Err(err).Msg("conversations.replies")
				return
			}
			replies[i] = r.Messages
		}()
	}
	wg.Wait()
	for _, list := range replies {
		for _, m := range list {
			if have[m.Timestamp] {
				continue
			}
			have[m.Timestamp] = true
			page = append(page, m.Msg)
		}
	}
	return map[string]any{"messages": a.messagesOf(ctx, ch, page), "more": more}, nil
}

// messagesOf puts messages of channel [ch] into the protocol's shape, oldest first: those to show, with everyone
// they name known first. Each is remembered, and the app is told the names of who sent them.
func (a *account) messagesOf(ctx context.Context, ch string, page []slack.Msg) []messageOut {
	var ids []string
	for _, m := range page {
		ids = append(ids, senderOf(m))
		ids = append(ids, mentions(m.Text)...)
		for _, r := range m.Reactions {
			ids = append(ids, r.Users...)
		}
	}
	a.lookUp(ctx, ids)
	group := a.groupOf(ctx, ch)
	for _, m := range page {
		a.noteMessage(ch, m)
	}
	list := []messageOut{}
	v := a.view()
	for _, m := range page {
		if shown(m) {
			list = append(list, messageOf(v, ch, group, m))
		}
	}
	sort.SliceStable(list, func(i, j int) bool { return list[i].ID < list[j].ID })
	later(func() {
		for _, m := range page {
			a.sayName(senderOf(m))
		}
	})
	return list
}

// --- sending --------------------------------------------------------------------------------------------------------

// threadOf is the thread a reply to message [ts] goes into: the thread it is in, or the one it begins.
func (a *account) threadOf(ctx context.Context, ch, ts string) string {
	if n, ok := seen.msg(ch, ts); ok {
		return cmp.Or(n.thread, ts)
	}
	r, err := a.cli.GetConversationRepliesContext(ctx, &slack.GetConversationRepliesParameters{
		GetConversationHistoryParameters: slack.GetConversationHistoryParameters{ChannelID: ch, Limit: 1, Inclusive: true},
		Timestamp:                        ts,
	})
	if err == nil && len(r.Messages) > 0 {
		m := r.Messages[0]
		return cmp.Or(m.ThreadTimestamp, m.Timestamp, ts)
	}
	return ts
}

// send posts words to a chat; with a quote, as a reply in the quoted message's thread. The answer's id is the new
// message's ts.
func (a *account) send(ctx context.Context, ch string, r request) (any, error) {
	if strings.TrimSpace(r.Text) == "" {
		return nil, errors.New("nothing to send")
	}
	// The words go as written: "<", ">" and "&" are escaped so Slack takes none of them for its own markup.
	opts := []slack.MsgOption{slack.MsgOptionText(r.Text, true)}
	thread := ""
	if r.Quote != nil && r.Quote.ID != "" {
		thread = a.threadOf(ctx, ch, r.Quote.ID)
		opts = append(opts, slack.MsgOptionTS(thread))
	}
	_, ts, err := a.cli.PostMessageContext(ctx, ch, opts...)
	if err != nil {
		return nil, err
	}
	seen.noteMsg(ch, ts, msgNote{thread: thread, text: r.Text, from: a.s.Me})
	return map[string]any{"id": ts, "ts": cmp.Or(tsMillis(ts), time.Now().UnixMilli())}, nil
}

// shareTS is the message [f] was shared into [ch] as, or "".
func shareTS(f *slack.File, ch string) string {
	if f == nil {
		return ""
	}
	for _, shares := range []map[string][]slack.ShareFileInfo{f.Shares.Private, f.Shares.Public} {
		if s := shares[ch]; len(s) > 0 && s[0].Ts != "" {
			return s[0].Ts
		}
	}
	return ""
}

// sendMedia hands Slack a file, shared into the chat with the words beside it, as its website does.
func (a *account) sendMedia(ctx context.Context, ch string, r request) (any, error) {
	f, err := os.Open(r.Path)
	if err != nil {
		return nil, errors.New("the file could not be opened: " + err.Error())
	}
	defer f.Close()
	st, err := f.Stat()
	if err != nil || st.IsDir() || st.Size() == 0 {
		return nil, errors.New("the file is empty or cannot be read")
	}
	name := cmp.Or(r.Name, filepath.Base(r.Path))
	params := slack.UploadFileParameters{Reader: f, FileSize: int(st.Size()), Filename: name, Title: name, Channel: ch, InitialComment: r.Text}
	if r.Quote != nil && r.Quote.ID != "" {
		params.ThreadTimestamp = a.threadOf(ctx, ch, r.Quote.ID)
	}
	file, err := a.cli.UploadFileContext(ctx, params)
	if err != nil {
		return nil, err
	}
	// Slack shares the file into the chat a moment after taking it: the message it became is asked for until then.
	ts := shareTS(file, ch)
	for i := 0; ts == "" && i < fileShareWaitAttempt; i++ {
		select {
		case <-ctx.Done():
			return nil, ctx.Err()
		case <-time.After(fileShareWait):
		}
		if info, _, _, err := a.cli.GetFileInfoContext(ctx, file.ID, 0, 0); err == nil {
			ts = shareTS(info, ch)
		}
	}
	if ts == "" {
		// Sent, but Slack has not said as what yet: the stream says the message when it does.
		log.Warn().Int64("req", r.ID).Msg("the file was taken but not yet shared")
		return map[string]any{"id": "", "ts": time.Now().UnixMilli()}, nil
	}
	seen.noteMsg(ch, ts, msgNote{thread: params.ThreadTimestamp, text: r.Text, from: a.s.Me})
	return map[string]any{"id": ts, "ts": tsMillis(ts)}, nil
}

// read marks a chat read up to [upto] (its newest message, with none). A reply in a thread marks its thread, and the
// chat up to the newest of its own messages at that time: Slack keeps the two apart.
func (a *account) read(ctx context.Context, ch, upto string) error {
	if upto == "" {
		m := a.newest(ctx, ch)
		if m == nil {
			return nil
		}
		upto = m.Timestamp
	}
	n, known := seen.msg(ch, upto)
	if !known || n.thread == "" || n.thread == upto {
		return a.cli.MarkConversationContext(ctx, ch, upto)
	}
	if err := a.cli.MarkThreadContext(ctx, ch, n.thread, upto); err != nil {
		return err
	}
	resp, err := a.cli.GetConversationHistoryContext(ctx, &slack.GetConversationHistoryParameters{ChannelID: ch, Latest: upto, Inclusive: true, Limit: 1})
	if err != nil || len(resp.Messages) == 0 {
		return err
	}
	return a.cli.MarkConversationContext(ctx, ch, resp.Messages[0].Timestamp)
}

// react adds or removes the person's reaction to a message. Slack takes an emoji by its name; a reaction already
// there, or already gone, is no error.
func (a *account) react(ctx context.Context, ch, target, e string, remove bool) error {
	if target == "" || e == "" {
		return errors.New("a reaction needs a message and an emoji")
	}
	name := reactionName(e)
	if name == "" {
		return errors.New("Slack has no emoji for that")
	}
	ref := slack.NewRefToMessage(ch, target)
	if remove {
		if err := a.cli.RemoveReactionContext(ctx, name, ref); err != nil && errCode(err) != "no_reaction" {
			return err
		}
		return nil
	}
	if err := a.cli.AddReactionContext(ctx, name, ref); err != nil && errCode(err) != "already_reacted" {
		return err
	}
	return nil
}

// --- files ----------------------------------------------------------------------------------------------------------

// parsePointer reads a `download`'s pointer: the object a message gave, or that object as a string.
func parsePointer(raw json.RawMessage) (pointer, error) {
	var p pointer
	var inner string
	if json.Unmarshal(raw, &inner) == nil {
		raw = json.RawMessage(inner)
	}
	if err := json.Unmarshal(raw, &p); err != nil || !slackIDPattern.MatchString(p.File) {
		return p, errors.New("that is not a Slack file")
	}
	if p.URL != "" {
		// The library sends the session only to Slack's own file host, and refuses any other address.
		if u, err := url.Parse(p.URL); err != nil || u.Scheme != "https" || u.Host != "files.slack.com" {
			return p, errors.New("that is not a Slack file")
		}
	}
	return p, nil
}

// download writes a message's file to [path], whole or not at all: from the address the message gave, else from a
// fresh one asked of Slack.
func (a *account) download(ctx context.Context, raw json.RawMessage, path string) error {
	p, err := parsePointer(raw)
	if err != nil {
		return err
	}
	if path == "" {
		return errors.New("nowhere to write the file")
	}
	fetch := func(link string) error {
		resp, err := a.cli.GetFileResponseContext(ctx, link)
		if err != nil {
			return err
		}
		defer resp.Body.Close()
		tmp := path + ".part"
		f, err := os.OpenFile(tmp, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o600)
		if err != nil {
			return errors.New("the file could not be written: " + err.Error())
		}
		_, err = io.Copy(&capped{f, mostFile}, resp.Body)
		if cerr := f.Close(); err == nil {
			err = cerr
		}
		if err != nil {
			_ = os.Remove(tmp)
			return err
		}
		return os.Rename(tmp, path)
	}
	if p.URL != "" {
		if err = fetch(p.URL); err == nil {
			return nil
		}
		log.Warn().Err(err).Msg("download from the message's address")
	}
	info, _, _, ierr := a.cli.GetFileInfoContext(ctx, p.File, 0, 0)
	if ierr != nil {
		return ierr
	}
	link := cmp.Or(info.URLPrivateDownload, info.URLPrivate)
	if link == "" || info.IsExternal {
		return errors.New("Slack keeps no copy of that file to download")
	}
	if link == p.URL && err != nil {
		return err
	}
	return fetch(link)
}

// --- what Slack says, live ------------------------------------------------------------------------------------------

// chatOfChannel is the chat id the app knows channel [ch] by.
func (a *account) chatOfChannel(ch string) string { return chatID(a.s.Team, ch) }

// onEvent takes one thing the live stream said: the connection's own state, messages, reactions, reads, and changes
// to chats and people. Nothing once [a] is no longer the session.
func (a *account) onEvent(ctx context.Context, data any) {
	defer guard("onEvent")
	if !live(a) {
		return
	}
	switch ev := data.(type) {
	case *slack.HelloEvent:
		setConnected(a, true)
		a.resubscribe()
		if a.helloed.Swap(true) && !ev.Resume {
			// Connected again: what changed meanwhile. Not on the stream's own goroutine.
			later(func() { a.syncChats(bg()) })
		}
	case *slack.DisconnectedEvent:
		if !ev.Intentional {
			log.Warn().Err(ev.Cause).Msg("the live connection dropped; the library connects again")
			setConnected(a, false)
		}
	case *slack.InvalidAuthEvent:
		ended(a, slack.SlackErrorResponse{Err: "invalid_auth"})
	case *slack.ConnectionErrorEvent:
		setConnected(a, false)
		log.Warn().Err(ev.ErrorObj).Msg("the live connection could not be opened; the library tries again")
		go func() {
			defer guard("background")
			// A refusal at the door may be the session ended: auth.test says which.
			if _, err := a.cli.AuthTestContext(bg()); err != nil && rejected(err) {
				ended(a, err)
			}
		}()
	case *slack.FatalConnectionErrorEvent:
		setConnected(a, false)
		log.Error().Msg("the live connection gave up; trying again in a minute")
		go func() {
			defer guard("background")
			time.Sleep(reconnectAfterFatal)
			if live(a) {
				a.connect()
			}
		}()
	case *slack.MessageEvent:
		a.onMessage(ctx, ev)
	case *slack.ReactionAddedEvent:
		a.onReaction(ev.Item, ev.User, ev.Reaction, false)
	case *slack.ReactionRemovedEvent:
		a.onReaction(ev.Item, ev.User, ev.Reaction, true)
	case *slack.ChannelMarkedEvent:
		a.onMarked(ev.Channel, ev.Timestamp)
	case *slack.IMMarkedEvent:
		a.onMarked(ev.Channel, ev.Timestamp)
	case *slack.GroupMarkedEvent:
		a.onMarked(ev.Channel, ev.Timestamp)
	case *slack.ThreadMarkedEvent:
		a.onMarked(ev.Subscription.Channel, ev.Subscription.LastRead)
	case *slack.ChannelJoinedEvent:
		seen.noteChat(ev.Channel)
		a.changed(ev.Channel.ID)
	case *slack.GroupJoinedEvent:
		seen.noteChat(ev.Channel)
		a.changed(ev.Channel.ID)
	case *slack.ChannelCreatedEvent:
		// Said to everyone in the workspace; only one the person made is one they are in.
		if ev.Channel.Creator == a.s.Me {
			a.changed(ev.Channel.ID)
		} else {
			forgetChannels(a.s.Team)
		}
	case *slack.ChannelRenameEvent:
		a.changed(ev.Channel.ID)
	case *slack.GroupRenameEvent:
		a.changed(ev.Group.ID)
	case *slack.ChannelUpdateEvent:
		a.changed(ev.Channel)
	case *slack.ChannelUnarchiveEvent:
		a.changed(ev.Channel)
	case *slack.GroupUnarchiveEvent:
		a.changed(ev.Channel)
	case *slack.ChannelLeftEvent:
		a.onLeft(ev.Channel)
	case *slack.GroupLeftEvent:
		a.onLeft(ev.Channel)
	case *slack.ChannelDeletedEvent:
		a.onLeft(ev.Channel)
	case *slack.ChannelArchiveEvent:
		a.onLeft(ev.Channel)
	case *slack.GroupArchiveEvent:
		a.onLeft(ev.Channel)
	case *slack.UserTypingEvent:
		if ev.Channel != "" && ev.User != "" && ev.User != a.s.Me {
			event("typing", map[string]any{"chat": a.chatOfChannel(ev.Channel), "from": ev.User})
		}
	case *slack.PresenceChangeEvent:
		ids := ev.Users
		if ev.User != "" {
			ids = append(ids, ev.User)
		}
		for _, id := range ids {
			event("presence", map[string]any{"id": id, "presence": ev.Presence})
		}
	case *slack.ManualPresenceChangeEvent:
		// The person's own presence, set by them.
		event("presence", map[string]any{"id": a.s.Me, "presence": ev.Presence})
	case *slack.UserChangeEvent:
		seen.meet(personOfUser(ev.User))
		later(func() { a.sayName(ev.User.ID) })
	case *slack.UserProfileChangedEvent:
		seen.meet(personOfUser(ev.User))
		later(func() { a.sayName(ev.User.ID) })
	}
}

// changed tells the app of a chat again, as Slack has it now, after it was joined, made, renamed or changed. The
// workspace's list of channels is asked for afresh next time.
func (a *account) changed(ch string) {
	forgetChannels(a.s.Team)
	later(func() { a.sayChat(bg(), ch, nil) })
}

// onLeft is the person no longer in a chat: left (here or in Slack's own app), or the channel archived or deleted.
func (a *account) onLeft(ch string) {
	if ch == "" {
		return
	}
	forgetChannels(a.s.Team)
	seen.unsay(ch)
	event("left", map[string]any{"chat": a.chatOfChannel(ch)})
}

// onMessage takes a message event, which is also how Slack says a deletion, an edit and a chat's renaming: the
// subtype tells which. A new message is said as `message`, after its chat where the app has not been told of it.
func (a *account) onMessage(ctx context.Context, ev *slack.MessageEvent) {
	ch := ev.Channel
	if ch == "" {
		return
	}
	switch ev.SubType {
	case slack.MsgSubTypeMessageDeleted:
		if ev.DeletedTimestamp != "" {
			event("deleted", map[string]any{"chat": a.chatOfChannel(ch), "target": ev.DeletedTimestamp})
		}
		return
	case slack.MsgSubTypeMessageChanged:
		sub := ev.SubMessage
		if sub == nil || sub.Timestamp == "" {
			return
		}
		if sub.SubType == "tombstone" {
			// A thread's first message deleted: Slack leaves a note in its place for the replies to hang from.
			event("deleted", map[string]any{"chat": a.chatOfChannel(ch), "target": sub.Timestamp})
			return
		}
		// Slack changes a message for many things (a reply's count, a link's preview): only a change of its words is
		// an edit.
		before, known := seen.msg(ch, sub.Timestamp)
		// An app's cards changed (an alert resolved, its colour and fields with it): said on their own (cards.go).
		if cards := cardsOf(a.view(), *sub); ev.PreviousMessage == nil && len(cards) > 0 || ev.PreviousMessage != nil && !sameCards(cardsOf(a.view(), *ev.PreviousMessage), cards) {
			event("cards", map[string]any{"chat": a.chatOfChannel(ch), "target": sub.Timestamp, "cards": cards,
				"cards_only": len(cards) > 0 && strings.TrimSpace(sub.Text) == "" && len(sub.Files) == 0})
		}
		if ev.PreviousMessage != nil && ev.PreviousMessage.Text == sub.Text {
			return
		}
		a.lookUp(ctx, mentions(sub.Text))
		text := messageText(a.view(), ch, *sub)
		if known && before.text == text {
			return
		}
		a.noteMessage(ch, *sub)
		event("edited", map[string]any{"chat": a.chatOfChannel(ch), "target": sub.Timestamp, "text": text})
		return
	case slack.MsgSubTypeChannelName, slack.MsgSubTypeGroupName, slack.MsgSubTypeChannelTopic, slack.MsgSubTypeGroupTopic,
		slack.MsgSubTypeChannelPurpose, slack.MsgSubTypeGroupPurpose:
		a.changed(ch)
		return
	}
	if !shown(ev.Msg) || ev.Timestamp == "" {
		return
	}
	a.lookUp(ctx, append(mentions(ev.Text), senderOf(ev.Msg)))
	if _, reply := inThread(ev.Msg); reply {
		if root := ev.ThreadTimestamp; root != "" {
			if _, known := seen.msg(ch, root); !known && ev.Root != nil {
				a.noteMessage(ch, *ev.Root)
			}
		}
	}
	a.noteMessage(ch, ev.Msg)
	if !seen.markSaid(ch) {
		// The first message of a chat the app has not been told of: the chat first.
		latest := ev.Msg
		a.sayChat(ctx, ch, &latest)
	}
	m := messageOf(a.view(), ch, a.groupOf(ctx, ch), ev.Msg)
	event("message", fields(m))
	later(func() { a.sayName(senderOf(ev.Msg)) })
}

// onReaction says a reaction added or removed, Slack's name for the emoji turned back into the emoji.
func (a *account) onReaction(item slack.ReactionItem, from, name string, remove bool) {
	if item.Channel == "" || item.Timestamp == "" || from == "" || name == "" {
		// A reaction to a file, not a message.
		return
	}
	event("reaction", map[string]any{"chat": a.chatOfChannel(item.Channel), "from": from, "target": item.Timestamp, "emoji": reactionEmoji(name), "remove": remove})
}

// onMarked is the person reading a chat (or a thread in it) in Slack's own app. Slack says nothing of others' reads.
func (a *account) onMarked(ch, ts string) {
	if ch == "" || ts == "" {
		return
	}
	event("receipt", map[string]any{"chat": a.chatOfChannel(ch), "from": a.s.Me, "id": ts, "ts": tsMillis(ts), "kind": "read"})
}

// --- the log file ---------------------------------------------------------------------------------------------------
