package main

import (
	"bufio"
	"context"
	"crypto/tls"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/gorilla/websocket"
	"github.com/slack-go/slack"
)

func encode(t *testing.T, v any) string {
	t.Helper()
	b, err := json.Marshal(v)
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

// --- the pure parts -------------------------------------------------------------------------------------------------

func TestParseRequest(t *testing.T) {
	r, err := parseRequest([]byte(`{"id":2,"op":"sign_in","cookies":{"d":"xoxd-a%2Fb","token":"xoxc-1","d-s":"9"}}`))
	if err != nil || r.ID != 2 || r.Op != "sign_in" || r.Cookies["d"] != "xoxd-a%2Fb" || r.Cookies["token"] != "xoxc-1" {
		t.Fatalf("sign_in: %+v %v", r, err)
	}
	r, err = parseRequest([]byte(`{"id":5,"op":"history","chat":"T1-C1","before":"1700000000.000100","before_ts":1700000000000}`))
	if err != nil || r.Chat != "T1-C1" || r.Before != "1700000000.000100" || r.BeforeTS != 1700000000000 {
		t.Fatalf("history: %+v %v", r, err)
	}
	r, err = parseRequest([]byte(`{"id":8,"op":"read","to":"T1-C1","upto":"1.2"}`))
	if err != nil || r.ID != 8 || r.Upto != "1.2" {
		t.Fatalf("read: %+v %v", r, err)
	}
	if _, err := parseRequest([]byte(`{"id":1}`)); err == nil {
		t.Fatal("a request without op was taken")
	}
	if _, err := parseRequest([]byte(`not json`)); err == nil {
		t.Fatal("a broken line was taken")
	}
}

func TestAnswerEncoding(t *testing.T) {
	if got := encode(t, answer(1, nil, nil)); got != `{"id":1,"ok":true,"result":null}` {
		t.Fatalf("null result: %s", got)
	}
	if got := encode(t, answer(3, nil, errors.New("no"))); got != `{"error":"no","id":3,"ok":false}` {
		t.Fatalf("error: %s", got)
	}
}

func TestCredentials(t *testing.T) {
	cases := []struct {
		given map[string]string
		want  string
	}{
		{map[string]string{"token": "xoxc-1"}, "the d cookie is missing"},
		{map[string]string{"d": "xoxd-1"}, "the token (xoxc-…) is missing"},
		{map[string]string{"d": "xoxd-1", "token": "  "}, "the token (xoxc-…) is missing"},
		{nil, "the d cookie is missing and the token (xoxc-…) is missing"},
		{map[string]string{"d": "xoxd-1", "token": "xoxb-1"}, "that token is not a browser session's"},
		{map[string]string{"d": "abc", "token": "xoxc-1"}, "that d cookie is not Slack's sign-in"},
	}
	for _, c := range cases {
		_, _, err := credentials(c.given)
		if err == nil || !strings.HasPrefix(err.Error(), c.want) || !strings.Contains(err.Error(), "copy the cookies and token again") {
			t.Fatalf("%v: %v", c.given, err)
		}
	}
	token, cookies, err := credentials(map[string]string{"D": " xoxd-a%2Fb%3D ", "Token": `"xoxc-1"`, "d-s": "17", "bad;name": "x", "empty": ""})
	if err != nil || token != "xoxc-1" {
		t.Fatalf("token: %q %v", token, err)
	}
	// The browser shows the cookie escaped; it is kept as Slack set it, for the library to escape once.
	if cookies["d"] != "xoxd-a/b=" || cookies["d-s"] != "17" || len(cookies) != 2 {
		t.Fatalf("cookies: %v", cookies)
	}
	if _, cookies, _ := credentials(map[string]string{"d": "xoxd-a+b/c=", "token": "xoxc-1"}); cookies["d"] != "xoxd-a+b/c=" {
		t.Fatalf("an unescaped d: %v", cookies)
	}
}

func TestSessionRoundTrip(t *testing.T) {
	path := filepath.Join(t.TempDir(), "session.json")
	if loadSession(path) != nil {
		t.Fatal("a session where there is no file")
	}
	if err := os.WriteFile(path, []byte(`{"team":"T1","me":"U1"}`), 0o644); err != nil {
		t.Fatal(err)
	}
	if loadSession(path) != nil {
		t.Fatal("a session without its token was taken")
	}
	s := session{Team: "T1", TeamName: "Acme", Me: "UME", Name: "Mo", Handle: "mo", Token: "xoxc-1", Cookies: map[string]string{"d": "xoxd-1", "d-s": "2"}}
	if err := saveSession(path, s); err != nil {
		t.Fatal(err)
	}
	if runtime.GOOS != "windows" {
		st, err := os.Stat(path)
		if err != nil || st.Mode().Perm() != 0o600 {
			t.Fatalf("mode: %v %v", st.Mode().Perm(), err)
		}
	}
	if _, err := os.Stat(path + ".new"); !os.IsNotExist(err) {
		t.Fatal("the half-written file was left behind")
	}
	got := loadSession(path)
	if got == nil || got.Team != "T1" || got.Me != "UME" || got.Token != "xoxc-1" || got.Cookies["d-s"] != "2" {
		t.Fatalf("loaded: %+v", got)
	}
}

func TestWords(t *testing.T) {
	code := func(c string) error { return fmt.Errorf("x: %w", slack.SlackErrorResponse{Err: c}) }
	for _, c := range []string{"invalid_auth", "token_revoked", "account_inactive", "user_removed_from_team"} {
		if !rejected(code(c)) {
			t.Fatalf("%s was not seen as the session ending", c)
		}
	}
	if rejected(code("ratelimited")) || rejected(code("channel_not_found")) || rejected(errors.New("dial tcp")) {
		t.Fatal("a passing trouble was taken for the session ending")
	}
	if endedWords(code("invalid_auth")) != wordsSignedOut || !strings.Contains(endedWords(code("account_inactive")), "deactivated") {
		t.Fatal("ended words")
	}
	if got := signInWords(code("invalid_auth")).Error(); !strings.Contains(got, "did not take that token") {
		t.Fatalf("sign in: %s", got)
	}
	if got := plain(&slack.RateLimitedError{RetryAfter: time.Second}).Error(); !strings.Contains(got, "too many requests") {
		t.Fatalf("rate limited: %s", got)
	}
	if got := plain(code("weird_thing")).Error(); !strings.Contains(got, "weird_thing") {
		t.Fatalf("unknown: %s", got)
	}
	if got := plain(slack.StatusCodeError{Code: 503}).Error(); !strings.Contains(got, "problem of its own") {
		t.Fatalf("503: %s", got)
	}
	if err := errors.New("nothing to send"); plain(err) != err {
		t.Fatal("words already plain were changed")
	}
}

func TestIDs(t *testing.T) {
	if chatID("T1", "C2") != "T1-C2" {
		t.Fatal("chat id")
	}
	if ch, ok := parseChatID("T1", "T1-C2"); !ok || ch != "C2" {
		t.Fatalf("parse: %q %v", ch, ok)
	}
	if ch, ok := parseChatID("T1", "D9"); !ok || ch != "D9" {
		t.Fatalf("a bare channel: %q %v", ch, ok)
	}
	for _, bad := range []string{"T2-C2", "T1-", "", "T1-c2", "T1-C2/../x"} {
		if _, ok := parseChatID("T1", bad); ok {
			t.Fatalf("%q was taken", bad)
		}
	}
	if tsMillis("1700000000.000100") != 1700000000000 || tsMillis("1700000001.123456") != 1700000001123 || tsMillis("") != 0 || tsMillis("0000000000.000000") != 0 {
		t.Fatal("ts")
	}
}

func TestPlainText(t *testing.T) {
	user := func(id string) string {
		if id == "UANN" {
			return "Ann"
		}
		return ""
	}
	channel := func(id string) string {
		if id == "C1" {
			return "general"
		}
		return ""
	}
	cases := map[string]string{
		"hi <@UANN>, see <#C1> and <#C2|random>":    "hi @Ann, see #general and #random",
		"<@UZZZ|zed> <@UQQQ>":                       "@zed @UQQQ",
		"<!here> <!channel> <!subteam^S1|@design>":  "@here @channel @design",
		"<https://x.com|the site> <https://y.com>":  "the site (https://x.com) https://y.com",
		"<mailto:a@b.c|a@b.c> <http://q.com|q.com>": "a@b.c http://q.com",
		"a &lt;b&gt; &amp; c :tada: :not_an_emoji:": "a <b> & c 🎉 :not_an_emoji:",
		"*bold* _it_":                      "*bold* _it_",
		"<!date^1700000000^{date}|Nov 14>": "Nov 14",
		"<https://x.com/?a=1&amp;b=2>":     "https://x.com/?a=1&b=2",
	}
	for in, want := range cases {
		if got := plainText(in, user, channel); got != want {
			t.Fatalf("%q:\n got %q\nwant %q", in, got, want)
		}
	}
	if got := mentions("<@UANN> <@UBEN|ben> <#C1> <!here>"); len(got) != 2 || got[0] != "UANN" || got[1] != "UBEN" {
		t.Fatalf("mentions: %v", got)
	}
}

func TestReactions(t *testing.T) {
	if reactionName("👍") != "+1" || reactionName(":partyparrot:") != "partyparrot" || reactionName("thumbsup") != "thumbsup" || reactionName("hello there") != "" {
		t.Fatal("names")
	}
	if !strings.HasPrefix(reactionEmoji("+1"), "👍") || reactionEmoji("partyparrot") != ":partyparrot:" {
		t.Fatal("emoji")
	}
	if e := reactionEmoji("+1::skin-tone-2"); e == "" || strings.HasPrefix(e, ":") {
		t.Fatalf("skin tone: %q", e)
	}
}

func testView() view {
	people := map[string]person{
		"UME":  {ID: "UME", Name: "Mo", Handle: "mo"},
		"UANN": {ID: "UANN", Name: "Ann Lee", Handle: "ann", Pic: "https://avatars.slack-edge.com/ann_192.png"},
		"UBEN": {ID: "UBEN", Name: "Ben Okoro", Handle: "ben"},
	}
	return view{
		team:   "T1",
		me:     "UME",
		person: func(id string) person { return people[id] },
		parent: func(ch, ts string) string {
			if ch == "D1" && ts == "1700000001.000000" {
				return "lunch?"
			}
			return ""
		},
	}
}

func TestChatOf(t *testing.T) {
	v := testView()
	im := slack.Channel{IsMember: true}
	im.ID, im.IsIM, im.User = "D1", true, "UANN"
	latest := slack.Msg{User: "UME", Text: "see you then", Timestamp: "1700000003.000000"}
	var asked []string
	got := encode(t, chatOf(v, im, counts{Latest: "1700000003.000000", Unreads: true, Mentions: 2}, &latest, func(p person) string {
		asked = append(asked, p.ID)
		return "/d/avatars/aa"
	}))
	want := `{"id":"T1-D1","title":"Ann Lee","group":false,"members":[{"id":"UANN","name":"Ann Lee"}],"avatar":"/d/avatars/aa","unread":2,"last":1700000003000,"snippet":"see you then","snippet_mine":true,` +
		`"team":"T1","kind":"dm","name":"","topic":"","purpose":"","archived":false,"member":true,"mentions":2}`
	if got != want {
		t.Fatalf("a DM:\n got %s\nwant %s", got, want)
	}
	if len(asked) != 1 || asked[0] != "UANN" {
		t.Fatalf("avatar asked of %v", asked)
	}

	mpim := slack.Channel{}
	mpim.ID, mpim.IsMpIM, mpim.Name, mpim.Members = "G1", true, "mpdm-ann--ben--mo-1", []string{"UME", "UANN", "UBEN"}
	got = encode(t, chatOf(v, mpim, counts{}, nil, func(person) string { t.Fatal("a group has no one picture"); return "" }))
	want = `{"id":"T1-G1","title":"Ann Lee, Ben Okoro","group":true,"members":[{"id":"UANN","name":"Ann Lee"},{"id":"UBEN","name":"Ben Okoro"}],"avatar":null,"unread":0,"last":0,` +
		`"team":"T1","kind":"group","name":"","topic":"","purpose":"","archived":false,"member":true,"mentions":0}`
	if got != want {
		t.Fatalf("a group DM:\n got %s\nwant %s", got, want)
	}
	// Members not listed: the names in the group DM's own name stand in.
	mpim.Members = nil
	if c := chatOf(view{team: "T1", me: "UME", person: func(id string) person { return person{Handle: "mo"} }}, mpim, counts{}, nil, nil); c.Title != "ann, ben" {
		t.Fatalf("a group DM from its name: %q", c.Title)
	}

	channel := slack.Channel{IsChannel: true}
	channel.ID, channel.Name, channel.Topic.Value, channel.Purpose.Value = "C1", "general", "Everything", "Talk"
	c := chatOf(v, channel, counts{Latest: "1700000002.000100", Unreads: true}, nil, nil)
	if c.Title != "#general" || !c.Group || len(c.Members) != 0 || c.Unread != 1 || c.Last != 1700000002000 || c.Avatar != nil {
		t.Fatalf("a channel: %+v", c)
	}
	if c.Kind != "channel" || c.Name != "general" || c.Topic != "Everything" || c.Purpose != "Talk" || c.Member || c.Team != "T1" || c.Archived {
		t.Fatalf("a channel, Slack's own: %+v", c)
	}
	private := slack.Channel{IsMember: true}
	private.ID, private.Name, private.IsPrivate, private.IsArchived = "C2", "secret", true, true
	if c := chatOf(v, private, counts{Unreads: true, Mentions: 4}, nil, nil); c.Kind != "private" || !c.Member || !c.Archived || c.Unread != 4 || c.Mentions != 4 {
		t.Fatalf("a private channel: %+v", c)
	}
}

func TestMessageOf(t *testing.T) {
	v := testView()
	reply := slack.Msg{
		User:            "UANN",
		Text:            "yes <@UME> :tada:",
		Timestamp:       "1700000002.000000",
		ThreadTimestamp: "1700000001.000000",
		Files: []slack.File{
			{ID: "F1", Name: "menu.pdf", Mimetype: "application/pdf", Size: 4096, URLPrivateDownload: "https://files.slack.com/files-pri/T1-F1/download/menu.pdf"},
			{ID: "F2", Name: "pic.png", Mimetype: "image/png", OriginalW: 640, OriginalH: 480, URLPrivate: "https://files.slack.com/files-pri/T1-F2/pic.png"},
			{ID: "F3", Mode: "hidden_by_limit"},
			{ID: "F4", IsExternal: true, Permalink: "https://drive.example/doc"},
		},
		Reactions: []slack.ItemReaction{{Name: "+1", Users: []string{"UME", "UBEN"}}},
	}
	got := encode(t, messageOf(v, "D1", false, reply))
	want := `{"chat":"T1-D1","group":false,"id":"1700000002.000000","from":"UANN","name":"Ann Lee","mine":false,"ts":1700000002000,"text":"yes @Mo 🎉\nhttps://drive.example/doc",` +
		`"media":[{"pointer":{"file":"F1","url":"https://files.slack.com/files-pri/T1-F1/download/menu.pdf","kind":"file"},"mime":"application/pdf","name":"menu.pdf","size":4096,"width":0,"height":0},` +
		`{"pointer":{"file":"F2","url":"https://files.slack.com/files-pri/T1-F2/pic.png","kind":"image"},"mime":"image/png","name":"pic.png","size":0,"width":640,"height":480}],` +
		`"quote":{"id":"1700000001.000000","text":"lunch?"},"reactions":[{"from":"UME","emoji":"👍️"},{"from":"UBEN","emoji":"👍️"}],` +
		`"thread":"1700000001.000000","edited":false,"pinned":false,"mentions":["UME"]}`
	if got != want {
		t.Fatalf("a reply:\n got %s\nwant %s", got, want)
	}
	// A thread's first message is not a reply; an app's message has the name it posted under.
	bot := slack.Msg{BotID: "B1", Username: "Deploys", Timestamp: "1700000001.000000", ThreadTimestamp: "1700000001.000000", Attachments: []slack.Attachment{{Fallback: "built <https://ci|#42>"}},
		ReplyCount: 7, ReplyUsers: []string{"U1", "U2", "U3", "U4", "U5", "U6"}, LatestReply: "1700000009.000000", PinnedTo: []string{"C1"}, Edited: &slack.Edited{User: "B1", Timestamp: "1700000002.000000"}}
	if got := encode(t, messageOf(v, "C1", true, bot)); got != `{"chat":"T1-C1","group":true,"id":"1700000001.000000","from":"B1","name":"Deploys","mine":false,"ts":1700000001000,"text":"built #42 (https://ci)","media":[],`+
		`"replies":7,"reply_users":["U1","U2","U3","U4","U5"],"last_reply":1700000009000,"edited":true,"pinned":true,"mentions":[]}` {
		t.Fatalf("an app's message: %s", got)
	}
	if !shown(slack.Msg{}) || shown(slack.Msg{SubType: "channel_join"}) || shown(slack.Msg{SubType: "something_new", Hidden: true}) || !shown(slack.Msg{SubType: "thread_broadcast"}) {
		t.Fatal("shown")
	}
}

func TestPointer(t *testing.T) {
	p, err := parsePointer(json.RawMessage(`{"file":"F1","url":"https://files.slack.com/x","kind":"file"}`))
	if err != nil || p.File != "F1" || p.URL != "https://files.slack.com/x" {
		t.Fatalf("object: %+v %v", p, err)
	}
	if p, err = parsePointer(json.RawMessage(`"{\"file\":\"F2\",\"kind\":\"image\"}"`)); err != nil || p.File != "F2" {
		t.Fatalf("string: %+v %v", p, err)
	}
	for _, bad := range []string{`{}`, `null`, `{"file":"F1","url":"https://evil.example/x"}`, `{"file":"F1","url":"http://files.slack.com/x"}`, `{"file":"../x"}`, ``} {
		if _, err := parsePointer(json.RawMessage(bad)); err == nil {
			t.Fatalf("%q was taken for a file", bad)
		}
	}
}

// --- the protocol, against a stand-in for Slack ---------------------------------------------------------------------

// standIn plays Slack: its web API at slack.com/api, files at files.slack.com, pictures, and the RTM websocket at
// wss-primary.slack.com. Every address the helper asks for is dialled to it. It has two workspaces: T1 (Acme, where
// the person is UME, with testToken) and T2 (Zed Co, where they are UZED, with testToken2).
type standIn struct {
	t   *testing.T
	srv *httptest.Server

	mu       sync.Mutex
	calls    []call
	out      map[string]bool // workspaces signed out: everything there answers invalid_auth
	ws       map[string]*websocket.Conn
	wsReady  map[string]chan struct{}
	wsGot    []map[string]any // what the helper said on the streams, each with "team" added
	joined   map[string]bool
	searchOK bool
}

type call struct {
	method string
	team   string
	form   url.Values
}

const (
	testToken  = "xoxc-test"
	testToken2 = "xoxc-two"
	testD      = "xoxd-a/b="
)

func user(id, name, display string) map[string]any {
	return map[string]any{"id": id, "name": strings.ToLower(strings.Fields(display)[0]), "real_name": name, "profile": map[string]any{
		"display_name": display, "real_name": name, "image_192": "https://avatars.slack-edge.com/" + id + "_192.png",
	}}
}

var testUsers = map[string]map[string]any{
	"UME":  user("UME", "Mo Example", "Mo"),
	"UANN": user("UANN", "Ann Lee", "Ann Lee"),
	"UBEN": user("UBEN", "Ben Okoro", "Ben Okoro"),
	"UZED": user("UZED", "Zed Example", "Zed"),
}

func init() {
	ann := testUsers["UANN"]
	ann["tz"], ann["is_admin"] = "Europe/London", true
	p := ann["profile"].(map[string]any)
	p["title"], p["status_text"], p["status_emoji"], p["email"], p["phone"] = "Designer", "at lunch", ":sandwich:", "ann@acme.example", "+44 1"
}

func newStandIn(t *testing.T) *standIn {
	s := &standIn{t: t, out: map[string]bool{}, ws: map[string]*websocket.Conn{}, joined: map[string]bool{}, searchOK: true,
		wsReady: map[string]chan struct{}{"T1": make(chan struct{}), "T2": make(chan struct{})}}
	s.srv = httptest.NewTLSServer(http.HandlerFunc(s.serve))
	t.Cleanup(s.srv.Close)
	addr := s.srv.Listener.Addr().String()
	dial := func(ctx context.Context, network, _ string) (net.Conn, error) {
		return (&net.Dialer{}).DialContext(ctx, network, addr)
	}
	tlsConf := &tls.Config{InsecureSkipVerify: true}
	oldHTTP, oldWS, oldFetch, oldWait := httpClient, wsDialer, fetchVersion, fileShareWait
	httpClient = &http.Client{Transport: &http.Transport{DialContext: dial, TLSClientConfig: tlsConf}}
	wsDialer = &websocket.Dialer{NetDialContext: dial, TLSClientConfig: tlsConf, HandshakeTimeout: 5 * time.Second}
	fetchVersion = true // answered 404 here: the helper goes on without it
	fileShareWait = 10 * time.Millisecond
	t.Cleanup(func() { httpClient, wsDialer, fetchVersion, fileShareWait = oldHTTP, oldWS, oldFetch, oldWait })
	return s
}

// signOut has Slack end the session of workspace [team].
func (s *standIn) signOut(team string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.out[team] = true
}

func (s *standIn) called(method string) []url.Values {
	s.mu.Lock()
	defer s.mu.Unlock()
	var got []url.Values
	for _, c := range s.calls {
		if c.method == method {
			got = append(got, c.form)
		}
	}
	return got
}

// calledLast is the last call of [method].
func (s *standIn) calledLast(method string) url.Values {
	got := s.called(method)
	if len(got) == 0 {
		return nil
	}
	return got[len(got)-1]
}

// calledIn is the calls of [method] made in workspace [team].
func (s *standIn) calledIn(team, method string) []url.Values {
	s.mu.Lock()
	defer s.mu.Unlock()
	var got []url.Values
	for _, c := range s.calls {
		if c.method == method && c.team == team {
			got = append(got, c.form)
		}
	}
	return got
}

// push says [v] on workspace T1's stream.
func (s *standIn) push(v any) { s.pushTo("T1", v) }

func (s *standIn) pushTo(team string, v any) {
	select {
	case <-s.wsReady[team]:
	case <-time.After(5 * time.Second):
		s.t.Fatalf("the helper never opened %s's live stream", team)
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.ws[team].WriteJSON(v); err != nil {
		s.t.Fatalf("push: %v", err)
	}
}

// heard waits for the helper to say something on a stream that [match] takes.
func (s *standIn) heard(match func(map[string]any) bool) map[string]any {
	s.t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		s.mu.Lock()
		for _, m := range s.wsGot {
			if match(m) {
				s.mu.Unlock()
				return m
			}
		}
		s.mu.Unlock()
		time.Sleep(20 * time.Millisecond)
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	s.t.Fatalf("not heard on the stream; heard %v", s.wsGot)
	return nil
}

func reply(w http.ResponseWriter, v map[string]any) {
	if _, ok := v["ok"]; !ok {
		v["ok"] = true
	}
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(v)
}

// authed is the workspace a request's token and cookie are for, or "" where Slack would turn them away.
func (s *standIn) authed(r *http.Request, token string) string {
	team := map[string]string{testToken: "T1", testToken2: "T2"}[token]
	s.mu.Lock()
	out := s.out[team]
	s.mu.Unlock()
	c, err := r.Cookie("d")
	if err != nil || out || team == "" {
		return ""
	}
	if d, _ := url.QueryUnescape(c.Value); d != testD {
		return ""
	}
	return team
}

func (s *standIn) serve(w http.ResponseWriter, r *http.Request) {
	switch r.Host {
	case "app.slack.com":
		http.NotFound(w, r)
		return
	case "avatars.slack-edge.com":
		_, _ = w.Write([]byte("PNGDATA"))
		return
	case "wss-primary.slack.com":
		team := s.authed(r, r.URL.Query().Get("token"))
		if team == "" {
			http.Error(w, "no", http.StatusUnauthorized)
			return
		}
		conn, err := (&websocket.Upgrader{CheckOrigin: func(*http.Request) bool { return true }}).Upgrade(w, r, nil)
		if err != nil {
			return
		}
		s.mu.Lock()
		s.ws[team] = conn
		_ = conn.WriteJSON(map[string]any{"type": "hello"})
		select {
		case <-s.wsReady[team]:
		default:
			close(s.wsReady[team])
		}
		s.mu.Unlock()
		for {
			var m map[string]any
			if err := conn.ReadJSON(&m); err != nil {
				return
			}
			m["team"] = team
			s.mu.Lock()
			s.wsGot = append(s.wsGot, m)
			s.mu.Unlock()
		}
	case "files.slack.com":
		if strings.HasPrefix(r.URL.Path, "/upload/") {
			_, _ = io.Copy(io.Discard, r.Body)
			_, _ = w.Write([]byte("OK"))
			return
		}
		if r.Header.Get("Authorization") != "Bearer "+testToken {
			http.Error(w, "no", http.StatusForbidden)
			return
		}
		if strings.Contains(r.URL.Path, "expired") {
			http.NotFound(w, r)
			return
		}
		_, _ = w.Write([]byte("FILEDATA"))
		return
	}
	method := strings.TrimPrefix(r.URL.Path, "/api/")
	_ = r.ParseForm()
	team := s.authed(r, r.Form.Get("token"))
	s.mu.Lock()
	s.calls = append(s.calls, call{method, team, r.Form})
	s.mu.Unlock()
	if team == "" {
		reply(w, map[string]any{"ok": false, "error": "invalid_auth"})
		return
	}
	if team == "T2" {
		s.serveT2(w, method, r.Form)
		return
	}
	switch method {
	case "client.userBoot":
		reply(w, map[string]any{"self": testUsers["UME"], "team": map[string]any{"id": "T1", "name": "Acme", "domain": "acme"}})
	case "auth.test":
		reply(w, map[string]any{"team_id": "T1", "user_id": "UME"})
	case "team.info":
		reply(w, map[string]any{"team": map[string]any{"id": "T1", "name": "Acme", "domain": "acme", "icon": map[string]any{"image_132": "https://avatars.slack-edge.com/T1_132.png"}}})
	case "users.conversations":
		reply(w, map[string]any{"channels": []map[string]any{
			{"id": "C1", "name": "general", "is_channel": true, "is_member": true, "topic": map[string]any{"value": "Everything"}},
			{"id": "D1", "is_im": true, "user": "UANN"},
			{"id": "G1", "name": "mpdm-ann--ben--mo-1", "is_mpim": true, "is_group": true},
			{"id": "C2", "name": "random", "is_channel": true, "is_member": true},
		}, "response_metadata": map[string]any{"next_cursor": ""}})
	case "client.counts":
		reply(w, map[string]any{
			"channels": []map[string]any{{"id": "C1", "latest": "1700000002.000100", "has_unreads": true, "mention_count": 3}, {"id": "C2", "latest": "0000000000.000000"}},
			"ims":      []map[string]any{{"id": "D1", "latest": "1700000003.000000", "has_unreads": true, "mention_count": 2}},
			"mpims":    []map[string]any{{"id": "G1", "latest": "1700000001.000000"}},
		})
	case "conversations.list":
		// Two pages: the second has an archived channel, given only where archived ones are asked for.
		if r.Form.Get("cursor") == "" {
			reply(w, map[string]any{"channels": []map[string]any{
				{"id": "C1", "name": "general", "is_channel": true, "is_member": true, "num_members": 3, "created": 1600000000, "topic": map[string]any{"value": "Everything"}},
				{"id": "C5", "name": "Alpha", "is_channel": true, "is_member": s.joined["C5"], "num_members": 12, "created": 1600000100, "purpose": map[string]any{"value": "First things"}},
			}, "response_metadata": map[string]any{"next_cursor": "page2"}})
			return
		}
		list := []map[string]any{{"id": "C6", "name": "beta", "is_channel": true, "is_private": true, "is_member": true, "num_members": 2}}
		if r.Form.Get("exclude_archived") != "true" {
			list = append(list, map[string]any{"id": "C7", "name": "old", "is_channel": true, "is_archived": true})
		}
		reply(w, map[string]any{"channels": list, "response_metadata": map[string]any{"next_cursor": ""}})
	case "conversations.members":
		if r.Form.Get("channel") == "C5" {
			if r.Form.Get("cursor") == "" {
				reply(w, map[string]any{"members": []string{"UANN", "UBEN"}, "response_metadata": map[string]any{"next_cursor": "m2"}})
			} else {
				reply(w, map[string]any{"members": []string{"UME"}, "response_metadata": map[string]any{"next_cursor": ""}})
			}
			return
		}
		reply(w, map[string]any{"members": []string{"UME", "UANN", "UBEN"}})
	case "conversations.info":
		switch ch := r.Form.Get("channel"); ch {
		case "D1":
			reply(w, map[string]any{"channel": map[string]any{"id": "D1", "is_im": true, "user": "UANN"}})
		case "C3":
			reply(w, map[string]any{"channel": map[string]any{"id": "C3", "name": "new-room", "is_channel": true}})
		case "C5":
			s.mu.Lock()
			in := s.joined["C5"]
			s.mu.Unlock()
			reply(w, map[string]any{"channel": map[string]any{"id": "C5", "name": "alpha", "is_channel": true, "is_member": in, "topic": map[string]any{"value": "New topic"}}})
		default:
			reply(w, map[string]any{"channel": map[string]any{"id": ch, "name": "general", "is_channel": true, "is_member": true}})
		}
	case "conversations.join":
		s.mu.Lock()
		s.joined[r.Form.Get("channel")] = true
		s.mu.Unlock()
		reply(w, map[string]any{"channel": map[string]any{"id": r.Form.Get("channel"), "name": "alpha", "is_channel": true, "purpose": map[string]any{"value": "First things"}}})
	case "conversations.leave":
		s.mu.Lock()
		delete(s.joined, r.Form.Get("channel"))
		s.mu.Unlock()
		reply(w, map[string]any{})
	case "conversations.create":
		reply(w, map[string]any{"channel": map[string]any{"id": "C8", "name": r.Form.Get("name"), "is_channel": true, "is_private": r.Form.Get("is_private") == "true", "is_group": r.Form.Get("is_private") == "true"}})
	case "conversations.setTopic", "conversations.setPurpose":
		reply(w, map[string]any{"channel": map[string]any{"id": r.Form.Get("channel")}})
	case "users.info":
		if u, ok := testUsers[r.Form.Get("user")]; ok {
			reply(w, map[string]any{"user": u})
		} else {
			reply(w, map[string]any{"ok": false, "error": "user_not_found"})
		}
	case "users.getPresence":
		if r.Form.Get("user") == "UANN" {
			reply(w, map[string]any{"presence": "active"})
		} else if _, ok := testUsers[r.Form.Get("user")]; ok {
			reply(w, map[string]any{"presence": "away"})
		} else {
			reply(w, map[string]any{"ok": false, "error": "user_not_found"})
		}
	case "users.list":
		list := []map[string]any{}
		for _, id := range []string{"UME", "UANN", "UBEN"} {
			list = append(list, testUsers[id])
		}
		gone := user("UGONE", "Gone Away", "Gone")
		gone["deleted"] = true
		app := user("UAPP", "Deploys", "Deploys")
		app["is_bot"] = true
		reply(w, map[string]any{"members": append(list, gone, app), "response_metadata": map[string]any{"next_cursor": ""}})
	case "conversations.open":
		reply(w, map[string]any{"channel": map[string]any{"id": "D2", "is_im": true, "user": r.Form.Get("users")}})
	case "bots.info":
		reply(w, map[string]any{"bot": map[string]any{"id": r.Form.Get("bot"), "name": "Deploys"}})
	case "conversations.history":
		s.history(w, r.Form)
	case "conversations.replies":
		// The thread under "lunch?", in two pages.
		if r.Form.Get("cursor") == "" {
			reply(w, map[string]any{"messages": []map[string]any{
				{"ts": "1700000001.000000", "thread_ts": "1700000001.000000", "user": "UANN", "text": "lunch?", "reply_count": 2, "reply_users": []string{"UME", "UANN"}, "latest_reply": "1700000001.700000"},
				{"ts": "1700000001.500000", "thread_ts": "1700000001.000000", "user": "UME", "text": "yes <@UANN>"},
			}, "has_more": true, "response_metadata": map[string]any{"next_cursor": "r2"}})
			return
		}
		reply(w, map[string]any{"messages": []map[string]any{
			{"ts": "1700000001.000000", "thread_ts": "1700000001.000000", "user": "UANN", "text": "lunch?", "reply_count": 2},
			{"ts": "1700000001.700000", "thread_ts": "1700000001.000000", "user": "UANN", "text": "noon", "edited": map[string]any{"user": "UANN", "ts": "1700000001.800000"}},
		}, "has_more": false})
	case "pins.list":
		reply(w, map[string]any{"items": []map[string]any{
			{"type": "message", "channel": r.Form.Get("channel"), "message": map[string]any{"ts": "1700000002.000000", "user": "UANN", "text": "the place", "pinned_to": []string{r.Form.Get("channel")}}},
			{"type": "file", "file": map[string]any{"id": "F1"}},
			{"type": "message", "channel": r.Form.Get("channel"), "message": map[string]any{"ts": "1700000003.000000", "user": "UME", "text": "see you then"}},
		}})
	case "pins.add":
		if r.Form.Get("timestamp") == "1700000002.000000" {
			reply(w, map[string]any{"ok": false, "error": "already_pinned"})
			return
		}
		reply(w, map[string]any{})
	case "search.messages":
		reply(w, map[string]any{"messages": map[string]any{"total": 2, "matches": []map[string]any{
			{"channel": map[string]any{"id": "C1", "name": "general"}, "user": "UANN", "ts": "1700000040.000000", "text": "found <@UME>"},
			{"channel": map[string]any{"id": "D1", "name": "UANN"}, "user": "UME", "ts": "1700000030.000000", "text": "found it too"},
		}}})
	case "emoji.list":
		reply(w, map[string]any{"emoji": map[string]any{
			"partyparrot": "https://emoji.slack-edge.com/T1/partyparrot/abc.gif",
			"pp":          "alias:partyparrot",
			"thumbs":      "alias:+1",
		}})
	case "chat.postMessage":
		reply(w, map[string]any{"channel": r.Form.Get("channel"), "ts": "1700000010.000100"})
	case "chat.update":
		reply(w, map[string]any{"channel": r.Form.Get("channel"), "ts": r.Form.Get("ts"), "text": r.Form.Get("text")})
	case "chat.delete", "reactions.add", "reactions.remove", "conversations.mark", "subscriptions.thread.mark", "pins.remove":
		reply(w, map[string]any{})
	case "files.getUploadURLExternal":
		reply(w, map[string]any{"upload_url": "https://files.slack.com/upload/v1/abc", "file_id": "F9"})
	case "files.completeUploadExternal":
		reply(w, map[string]any{"files": []map[string]any{{"id": "F9", "title": "note.txt"}}})
	case "files.info":
		if r.Form.Get("file") == "F9" {
			reply(w, map[string]any{"file": map[string]any{"id": "F9", "shares": map[string]any{"private": map[string]any{"D1": []map[string]any{{"ts": "1700000011.000000"}}}}}})
			return
		}
		reply(w, map[string]any{"file": map[string]any{"id": r.Form.Get("file"), "url_private_download": "https://files.slack.com/files-pri/T1-F1/download/fresh.pdf"}})
	case "users.setPresence", "users.setActive":
		reply(w, map[string]any{})
	default:
		reply(w, map[string]any{"ok": false, "error": "unknown_method"})
	}
}

// serveT2 answers for the second workspace: one channel, #design, with one message; no search for this session.
func (s *standIn) serveT2(w http.ResponseWriter, method string, form url.Values) {
	switch method {
	case "client.userBoot":
		reply(w, map[string]any{"self": testUsers["UZED"], "team": map[string]any{"id": "T2", "name": "Zed Co", "domain": "zedco"}})
	case "team.info":
		reply(w, map[string]any{"team": map[string]any{"id": "T2", "name": "Zed Co", "domain": "zedco", "icon": map[string]any{"image_default": true}}})
	case "users.conversations":
		reply(w, map[string]any{"channels": []map[string]any{{"id": "C9", "name": "design", "is_channel": true, "is_member": true}}})
	case "client.counts":
		reply(w, map[string]any{"channels": []map[string]any{{"id": "C9", "latest": "1700000050.000000"}}})
	case "conversations.history":
		reply(w, map[string]any{"messages": []map[string]any{{"ts": "1700000050.000000", "user": "UZED", "text": "over here"}}})
	case "conversations.info":
		reply(w, map[string]any{"channel": map[string]any{"id": form.Get("channel"), "name": "design", "is_channel": true, "is_member": true}})
	case "users.info":
		if u, ok := testUsers[form.Get("user")]; ok {
			reply(w, map[string]any{"user": u})
		} else {
			reply(w, map[string]any{"ok": false, "error": "user_not_found"})
		}
	case "chat.postMessage":
		reply(w, map[string]any{"channel": form.Get("channel"), "ts": "1700000060.000000"})
	case "search.messages":
		reply(w, map[string]any{"ok": false, "error": "not_allowed_token_type"})
	default:
		reply(w, map[string]any{"ok": false, "error": "unknown_method"})
	}
}

func (s *standIn) history(w http.ResponseWriter, form url.Values) {
	var msgs []map[string]any
	switch form.Get("channel") {
	case "D1":
		msgs = []map[string]any{
			{"ts": "1700000003.000000", "user": "UME", "text": "see you then"},
			{"ts": "1700000002.000000", "user": "UANN", "text": "at <https://x.com|the place> :tada:", "files": []map[string]any{
				{"id": "F1", "name": "menu.pdf", "mimetype": "application/pdf", "size": 9, "url_private_download": "https://files.slack.com/files-pri/T1-F1/download/expired.pdf"},
			}, "reactions": []map[string]any{{"name": "heart", "users": []string{"UME"}, "count": 1}}},
			{"ts": "1700000001.200000", "subtype": "channel_join", "user": "UANN", "text": "joined"},
			{"ts": "1700000001.000000", "thread_ts": "1700000001.000000", "user": "UANN", "text": "lunch?", "reply_count": 1, "latest_reply": "1700000001.500000"},
		}
		if latest := form.Get("latest"); latest != "" {
			var older []map[string]any
			for _, m := range msgs {
				if m["ts"].(string) < latest || form.Get("inclusive") == "true" && m["ts"].(string) == latest {
					older = append(older, m)
				}
			}
			msgs = older
		}
		if form.Get("limit") == "1" && len(msgs) > 1 {
			msgs = msgs[:1]
		}
	case "C1":
		msgs = []map[string]any{{"ts": "1700000002.000100", "bot_id": "B1", "username": "Deploys", "text": "built"}}
	}
	reply(w, map[string]any{"messages": msgs, "has_more": false})
}

// harness runs the helper's protocol loop on pipes, reading what it says into lines a test waits for.
type harness struct {
	t     *testing.T
	in    *io.PipeWriter
	done  chan struct{}
	mu    sync.Mutex
	lines []map[string]any
	used  []bool
	added chan struct{}
}

func start1(t *testing.T, folder string) *harness {
	t.Helper()
	dir = folder
	accts, connected = nil, false
	seen.reset()
	for _, team := range []string{"T1", "T2"} {
		forgetTeam(team)
	}
	setup(io.Discard)
	inR, inW := io.Pipe()
	outR, outW := io.Pipe()
	outLock.Lock()
	out = json.NewEncoder(outW)
	out.SetEscapeHTML(false)
	outLock.Unlock()
	h := &harness{t: t, in: inW, done: make(chan struct{}), added: make(chan struct{}, 1)}
	go func() {
		sc := bufio.NewScanner(outR)
		sc.Buffer(make([]byte, 1<<20), 8<<20)
		for sc.Scan() {
			var m map[string]any
			if json.Unmarshal(sc.Bytes(), &m) != nil {
				t.Errorf("not JSON on stdout: %s", sc.Text())
				continue
			}
			h.mu.Lock()
			h.lines = append(h.lines, m)
			h.used = append(h.used, false)
			h.mu.Unlock()
			select {
			case h.added <- struct{}{}:
			default:
			}
		}
	}()
	go func() {
		serve(inR)
		close(h.done)
	}()
	t.Cleanup(func() {
		_ = inW.Close()
		select {
		case <-h.done:
		case <-time.After(5 * time.Second):
		}
		_ = outW.Close()
	})
	return h
}

// wait is the first line not yet waited for that [match] takes.
func (h *harness) wait(what string, match func(map[string]any) bool) map[string]any {
	h.t.Helper()
	deadline := time.After(10 * time.Second)
	for {
		h.mu.Lock()
		for i, m := range h.lines {
			if !h.used[i] && match(m) {
				h.used[i] = true
				h.mu.Unlock()
				return m
			}
		}
		h.mu.Unlock()
		select {
		case <-h.added:
		case <-time.After(50 * time.Millisecond):
		case <-deadline:
			h.mu.Lock()
			defer h.mu.Unlock()
			h.t.Fatalf("no %s; said: %s", what, encode(h.t, h.lines))
		}
	}
}

func (h *harness) ev(name string, also func(map[string]any) bool) map[string]any {
	h.t.Helper()
	return h.wait("event "+name, func(m map[string]any) bool { return m["ev"] == name && (also == nil || also(m)) })
}

var nextID = int64(100)

// ask sends a request and waits for its answer: the result, failing the test on an error.
func (h *harness) ask(op string, fields map[string]any) any {
	h.t.Helper()
	m := h.ask2(op, fields)
	if m["ok"] != true {
		h.t.Fatalf("%s: %v", op, m["error"])
	}
	return m["result"]
}

func (h *harness) ask2(op string, fields map[string]any) map[string]any {
	h.t.Helper()
	nextID++
	id := nextID
	req := map[string]any{"id": id, "op": op}
	for k, v := range fields {
		req[k] = v
	}
	b, _ := json.Marshal(req)
	if _, err := h.in.Write(append(b, '\n')); err != nil {
		h.t.Fatal(err)
	}
	return h.wait("answer to "+op, func(m map[string]any) bool { n, ok := m["id"].(float64); return ok && int64(n) == id && m["ev"] == nil })
}

func TestProtocolAgainstStandIn(t *testing.T) {
	s := newStandIn(t)
	folder := t.TempDir()
	h := start1(t, folder)
	if r := h.ev("ready", nil); r["linked"] != false {
		t.Fatalf("ready: %v", r)
	}
	if m := h.ask2("chats", nil); m["ok"] != false || m["error"] != "not signed in to Slack" {
		t.Fatalf("chats before signing in: %v", m)
	}
	if m := h.ask2("sign_in", map[string]any{"cookies": map[string]string{"token": testToken}}); m["ok"] != false || !strings.Contains(m["error"].(string), "the d cookie is missing") {
		t.Fatalf("sign in without d: %v", m)
	}
	if m := h.ask2("sign_in", map[string]any{"cookies": map[string]string{"token": "xoxc-wrong", "d": "xoxd-a%2Fb%3D"}}); m["ok"] != false || !strings.Contains(m["error"].(string), "did not take that token") {
		t.Fatalf("sign in turned away: %v", m)
	}

	got := h.ask("sign_in", map[string]any{"cookies": map[string]string{"token": testToken, "d": "xoxd-a%2Fb%3D", "d-s": "1700000000"}})
	if encode(t, got) != `{"handle":"mo","me":"UME","name":"Mo","team":"T1","team_domain":"acme","team_name":"Acme"}` {
		t.Fatalf("signed in as %s", encode(t, got))
	}
	h.ev("linked", func(m map[string]any) bool { return m["me"] == "UME" && m["team"] == "T1" && m["team_name"] == "Acme" })
	saved := loadSessions(filepath.Join(folder, "sessions.json"))
	if len(saved) != 1 || saved[0].Team != "T1" || saved[0].Token != testToken || saved[0].Cookies["d"] != testD || saved[0].Cookies["d-s"] != "1700000000" {
		t.Fatalf("sessions.json: %+v", saved)
	}
	if runtime.GOOS != "windows" {
		if st, _ := os.Stat(filepath.Join(folder, "sessions.json")); st.Mode().Perm() != 0o600 {
			t.Fatalf("sessions.json mode %v", st.Mode().Perm())
		}
	}
	h.ev("chat", func(m map[string]any) bool { return m["id"] == "T1-D1" })
	h.ev("connected", nil)
	if st := h.ask("status", nil).(map[string]any); st["linked"] != true || st["connected"] != true || st["me"] != "UME" {
		t.Fatalf("status: %v", st)
	}

	// chats: newest first, by Slack's sidebar.
	list := h.ask("chats", nil).([]any)
	var titles []string
	for _, c := range list {
		titles = append(titles, c.(map[string]any)["title"].(string))
	}
	if strings.Join(titles, "|") != "Ann Lee|#general|Ann Lee, Ben Okoro|#random" {
		t.Fatalf("chats: %v", titles)
	}
	dm := list[0].(map[string]any)
	if dm["group"] != false || dm["unread"] != 2.0 || dm["snippet"] != "see you then" || dm["snippet_mine"] != true || dm["avatar"] == nil {
		t.Fatalf("the DM: %v", dm)
	}
	if b, err := os.ReadFile(dm["avatar"].(string)); err != nil || string(b) != "PNGDATA" {
		t.Fatalf("avatar: %q %v", b, err)
	}
	if g := list[2].(map[string]any); g["group"] != true || len(g["members"].([]any)) != 2 {
		t.Fatalf("the group DM: %v", g)
	}
	if c := list[1].(map[string]any); c["snippet"] != "built" || c["snippet_mine"] != false || c["unread"] != 3.0 || c["mentions"] != 3.0 ||
		c["kind"] != "channel" || c["team"] != "T1" || c["member"] != true || c["name"] != "general" || c["topic"] != "Everything" {
		t.Fatalf("the channel: %v", c)
	}

	// history: oldest first, the thread's reply among them quoting its first message.
	hist := h.ask("history", map[string]any{"chat": "T1-D1"}).(map[string]any)
	var lines []string
	for _, m := range hist["messages"].([]any) {
		m := m.(map[string]any)
		q := ""
		if m["quote"] != nil {
			qq := m["quote"].(map[string]any)
			q = " > " + qq["id"].(string) + " " + qq["text"].(string)
		}
		lines = append(lines, fmt.Sprintf("%s %s %v: %s%s", m["id"], m["from"], m["mine"], m["text"], q))
	}
	want := []string{
		"1700000001.000000 UANN false: lunch?",
		"1700000001.500000 UME true: yes @Ann Lee > 1700000001.000000 lunch?",
		"1700000002.000000 UANN false: at the place (https://x.com) 🎉",
		"1700000003.000000 UME true: see you then",
	}
	if strings.Join(lines, "\n") != strings.Join(want, "\n") || hist["more"] != false {
		t.Fatalf("history:\n%s", strings.Join(lines, "\n"))
	}
	withFile := hist["messages"].([]any)[2].(map[string]any)
	if encode(t, withFile["reactions"]) != `[{"emoji":"❤️","from":"UME"}]` {
		t.Fatalf("reactions: %s", encode(t, withFile["reactions"]))
	}
	older := h.ask("history", map[string]any{"chat": "T1-D1", "before": "1700000002.000000"}).(map[string]any)
	if n := len(older["messages"].([]any)); n != 2 {
		t.Fatalf("older page: %s", encode(t, older))
	}

	// send: a quote of the reply goes into its thread.
	sent := h.ask("send", map[string]any{"to": "T1-D1", "text": "a <b> & c", "quote": map[string]any{"id": "1700000001.500000"}}).(map[string]any)
	if sent["id"] != "1700000010.000100" || sent["ts"] != 1700000010000.0 {
		t.Fatalf("sent: %v", sent)
	}
	post := s.called("chat.postMessage")
	if len(post) != 1 || post[0].Get("channel") != "D1" || post[0].Get("thread_ts") != "1700000001.000000" || post[0].Get("text") != "a &lt;b&gt; &amp; c" {
		t.Fatalf("postMessage: %v", post)
	}
	if m := h.ask2("send", map[string]any{"to": "T2-D1", "text": "x"}); m["ok"] != false || !strings.Contains(m["error"].(string), "not a chat of a Slack workspace signed in here") {
		t.Fatalf("a chat of another workspace: %v", m)
	}

	h.ask("react", map[string]any{"to": "T1-D1", "target": "1700000002.000000", "emoji": "👍", "remove": false})
	h.ask("react", map[string]any{"to": "T1-D1", "target": "1700000002.000000", "emoji": ":partyparrot:", "remove": true})
	if add, rm := s.called("reactions.add"), s.called("reactions.remove"); len(add) != 1 || add[0].Get("name") != "+1" || add[0].Get("timestamp") != "1700000002.000000" || len(rm) != 1 || rm[0].Get("name") != "partyparrot" {
		t.Fatalf("reactions: %v %v", add, rm)
	}

	// read: up to a reply marks its thread, and the chat up to its own newest message then.
	h.ask("read", map[string]any{"to": "T1-D1", "upto": "1700000001.500000"})
	if th, conv := s.called("subscriptions.thread.mark"), s.called("conversations.mark"); len(th) != 1 || th[0].Get("thread_ts") != "1700000001.000000" || len(conv) != 1 || conv[0].Get("ts") != "1700000001.200000" {
		t.Fatalf("read a reply: %v %v", th, conv)
	}
	h.ask("read", map[string]any{"to": "T1-D1", "upto": "1700000003.000000"})
	if conv := s.called("conversations.mark"); len(conv) != 2 || conv[1].Get("ts") != "1700000003.000000" {
		t.Fatalf("read: %v", conv)
	}

	h.ask("delete", map[string]any{"to": "T1-D1", "target": "1700000003.000000"})
	if del := s.called("chat.delete"); len(del) != 1 || del[0].Get("ts") != "1700000003.000000" {
		t.Fatalf("delete: %v", del)
	}

	who := h.ask("who", map[string]any{"who": "UBEN"}).(map[string]any)
	if who["name"] != "Ben Okoro" || who["handle"] != "ben" || who["avatar"] == nil {
		t.Fatalf("who: %v", who)
	}
	if bot := h.ask("who", map[string]any{"who": "B1"}).(map[string]any); bot["name"] != "Deploys" {
		t.Fatalf("who, an app: %v", bot)
	}

	// people (GMFB-61): the workspace's members by name or handle, no apps, no one removed, not the person; and open,
	// the direct message with one of them.
	if all := h.ask("people", nil).([]any); len(all) != 2 || all[0].(map[string]any)["id"] != "UANN" || all[1].(map[string]any)["handle"] != "ben" {
		t.Fatalf("people: %v", all)
	}
	if found := h.ask("people", map[string]any{"query": "@BEN"}).([]any); len(found) != 1 || found[0].(map[string]any)["name"] != "Ben Okoro" {
		t.Fatalf("people, searched: %v", found)
	}
	if n := len(s.called("users.list")); n != 1 {
		t.Fatalf("the members were listed %d times for two askings", n)
	}
	if opened := h.ask("open", map[string]any{"who": "UBEN"}).(map[string]any); opened["id"] != "T1-D2" || s.called("conversations.open")[0].Get("users") != "UBEN" {
		t.Fatalf("open: %v", opened)
	}
	if m := h.ask2("open", map[string]any{"who": ""}); m["ok"] != false {
		t.Fatalf("a chat with no one was opened: %v", m)
	}

	// download: the message's address has run out here, so a fresh one is asked for.
	target := filepath.Join(t.TempDir(), "menu.pdf")
	h.ask("download", map[string]any{"pointer": withFile["media"].([]any)[0].(map[string]any)["pointer"], "path": target})
	if b, err := os.ReadFile(target); err != nil || string(b) != "FILEDATA" {
		t.Fatalf("downloaded %q %v", b, err)
	}
	if m := h.ask2("download", map[string]any{"pointer": map[string]any{"file": "F1", "url": "https://evil.example/x"}, "path": target}); m["ok"] != false {
		t.Fatalf("a file elsewhere was fetched: %v", m)
	}

	file := filepath.Join(t.TempDir(), "note.txt")
	if err := os.WriteFile(file, []byte("hello"), 0o600); err != nil {
		t.Fatal(err)
	}
	media := h.ask("send_media", map[string]any{"to": "T1-D1", "path": file, "mime": "text/plain", "name": "note.txt", "text": "here"}).(map[string]any)
	if media["id"] != "1700000011.000000" {
		t.Fatalf("send_media: %v", media)
	}
	if done := s.called("files.completeUploadExternal"); len(done) != 1 || done[0].Get("channel_id") != "D1" || done[0].Get("initial_comment") != "here" {
		t.Fatalf("completeUploadExternal: %v", done)
	}

	// What Slack says live.
	s.push(map[string]any{"type": "message", "channel": "D1", "user": "UANN", "text": "new <@UME>", "ts": "1700000020.000000"})
	msg := h.ev("message", func(m map[string]any) bool { return m["id"] == "1700000020.000000" })
	if msg["chat"] != "T1-D1" || msg["text"] != "new @Mo" || msg["mine"] != false || msg["group"] != false || msg["name"] != "Ann Lee" {
		t.Fatalf("message: %v", msg)
	}
	s.push(map[string]any{"type": "message", "channel": "D1", "user": "UANN", "text": "in thread", "ts": "1700000021.000000", "thread_ts": "1700000001.000000"})
	if m := h.ev("message", func(m map[string]any) bool { return m["id"] == "1700000021.000000" }); encode(t, m["quote"]) != `{"id":"1700000001.000000","text":"lunch?"}` {
		t.Fatalf("a live reply: %v", m)
	}
	// A message in a chat the app has not been told of: the chat comes first.
	s.push(map[string]any{"type": "message", "channel": "C3", "user": "UBEN", "text": "hello room", "ts": "1700000022.000000"})
	h.ev("chat", func(m map[string]any) bool {
		return m["id"] == "T1-C3" && m["title"] == "#new-room" && m["snippet"] == "hello room"
	})
	h.ev("message", func(m map[string]any) bool { return m["id"] == "1700000022.000000" && m["group"] == true })
	s.push(map[string]any{"type": "reaction_added", "user": "UANN", "reaction": "+1", "item": map[string]any{"type": "message", "channel": "D1", "ts": "1700000010.000100"}})
	h.ev("reaction", func(m map[string]any) bool {
		return m["chat"] == "T1-D1" && m["from"] == "UANN" && m["target"] == "1700000010.000100" && strings.HasPrefix(m["emoji"].(string), "👍") && m["remove"] == false
	})
	s.push(map[string]any{"type": "im_marked", "channel": "D1", "ts": "1700000020.000000"})
	h.ev("receipt", func(m map[string]any) bool {
		return m["chat"] == "T1-D1" && m["from"] == "UME" && m["id"] == "1700000020.000000" && m["kind"] == "read"
	})
	s.push(map[string]any{"type": "message", "subtype": "message_changed", "channel": "D1", "ts": "1700000030.000000",
		"message":          map[string]any{"user": "UANN", "text": "new, changed", "ts": "1700000020.000000"},
		"previous_message": map[string]any{"user": "UANN", "text": "new <@UME>", "ts": "1700000020.000000"}})
	h.ev("edited", func(m map[string]any) bool { return m["target"] == "1700000020.000000" && m["text"] == "new, changed" })
	s.push(map[string]any{"type": "message", "subtype": "message_deleted", "channel": "D1", "deleted_ts": "1700000020.000000", "ts": "1700000031.000000", "hidden": true})
	h.ev("deleted", func(m map[string]any) bool { return m["chat"] == "T1-D1" && m["target"] == "1700000020.000000" })
	h.ev("name", func(m map[string]any) bool { return m["id"] == "UANN" && m["name"] == "Ann Lee" })

	if h.ask("unlink", nil) != nil {
		t.Fatal("unlink answered something")
	}
	if _, err := os.Stat(filepath.Join(folder, "sessions.json")); !os.IsNotExist(err) {
		t.Fatal("sessions.json was kept after unlink")
	}
	if st := h.ask("status", nil).(map[string]any); st["linked"] != false {
		t.Fatalf("status after unlink: %v", st)
	}
}

func TestSavedSessionThenSignedOut(t *testing.T) {
	s := newStandIn(t)
	folder := t.TempDir()
	dir = folder
	// A session.json kept by a helper of one workspace is moved into sessions.json.
	if err := saveSession(oldSessionPath(), session{Team: "T1", Me: "UME", Name: "Mo", Handle: "mo", Token: testToken, Cookies: map[string]string{"d": testD}}); err != nil {
		t.Fatal(err)
	}
	h := start1(t, folder)
	if r := h.ev("ready", nil); r["linked"] != true {
		t.Fatalf("ready: %v", r)
	}
	if list := loadSessions(sessionsPath()); len(list) != 1 || list[0].Team != "T1" || list[0].Token != testToken {
		t.Fatalf("sessions.json after the move: %+v", list)
	}
	if _, err := os.Stat(oldSessionPath()); !os.IsNotExist(err) {
		t.Fatal("session.json was left after its move")
	}
	h.ev("connected", nil)
	if st := h.ask("status", nil).(map[string]any); st["me"] != "UME" || st["linked"] != true {
		t.Fatalf("status: %v", st)
	}
	// Slack signs the session out: the next request finds it so, and the app is told.
	s.signOut("T1")
	m := h.ask2("history", map[string]any{"chat": "T1-C1"})
	if m["ok"] != false || m["error"] != wordsSignedOut {
		t.Fatalf("history after sign-out: %v", m)
	}
	h.ev("unlinked", func(m map[string]any) bool { return m["error"] == wordsSignedOut && m["team"] == "T1" })
	if _, err := os.Stat(filepath.Join(folder, "sessions.json")); !os.IsNotExist(err) {
		t.Fatal("sessions.json was kept after Slack ended the session")
	}
}

// signIn2 signs in to both of the stand-in's workspaces, T1 then T2, and waits for both streams.
func signIn2(t *testing.T, h *harness) {
	t.Helper()
	h.ask("sign_in", map[string]any{"cookies": map[string]string{"token": testToken, "d": testD}})
	h.ev("connected", nil)
	got := h.ask("sign_in", map[string]any{"cookies": map[string]string{"token": testToken2, "d": testD}}).(map[string]any)
	if got["team"] != "T2" || got["me"] != "UZED" || got["team_name"] != "Zed Co" || got["team_domain"] != "zedco" {
		t.Fatalf("the second sign-in: %v", got)
	}
	h.ev("linked", func(m map[string]any) bool { return m["team"] == "T2" })
	deadline := time.Now().Add(5 * time.Second)
	for {
		ws := h.ask("status", nil).(map[string]any)["workspaces"].([]any)
		if len(ws) == 2 && ws[0].(map[string]any)["connected"] == true && ws[1].(map[string]any)["connected"] == true {
			return
		}
		if time.Now().After(deadline) {
			t.Fatalf("both streams never came up: %v", ws)
		}
		time.Sleep(20 * time.Millisecond)
	}
}

func TestTwoWorkspaces(t *testing.T) {
	s := newStandIn(t)
	folder := t.TempDir()
	h := start1(t, folder)
	h.ev("ready", nil)
	signIn2(t, h)

	saved := loadSessions(filepath.Join(folder, "sessions.json"))
	if len(saved) != 2 || saved[0].Team != "T1" || saved[1].Team != "T2" || saved[1].Token != testToken2 {
		t.Fatalf("sessions.json: %+v", saved)
	}
	st := h.ask("status", nil).(map[string]any)
	if st["linked"] != true || st["connected"] != true || st["me"] != "UME" {
		t.Fatalf("status: %v", st)
	}

	// chats without a workspace: both workspaces', the first's first.
	var ids []string
	for _, c := range h.ask("chats", nil).([]any) {
		ids = append(ids, c.(map[string]any)["id"].(string))
	}
	if strings.Join(ids, " ") != "T1-D1 T1-C1 T1-G1 T1-C2 T2-C9" {
		t.Fatalf("all chats: %v", ids)
	}
	if only := h.ask("chats", map[string]any{"team": "T2"}).([]any); len(only) != 1 || only[0].(map[string]any)["team"] != "T2" {
		t.Fatalf("T2's chats: %v", only)
	}

	// A chat id goes to its own workspace; a bare channel id to the first.
	hist := h.ask("history", map[string]any{"chat": "T2-C9"}).(map[string]any)
	if msgs := hist["messages"].([]any); len(msgs) != 1 || msgs[0].(map[string]any)["chat"] != "T2-C9" || msgs[0].(map[string]any)["mine"] != true {
		t.Fatalf("T2's history: %v", hist)
	}
	if got := s.calledIn("T2", "conversations.history"); len(got) == 0 || got[len(got)-1].Get("channel") != "C9" {
		t.Fatalf("history was not asked of T2: %v", got)
	}
	if sent := h.ask("send", map[string]any{"to": "T2-C9", "text": "hi"}).(map[string]any); sent["id"] != "1700000060.000000" {
		t.Fatalf("send in T2: %v", sent)
	}
	h.ask("send", map[string]any{"to": "C1", "text": "hi"})
	if p := s.calledIn("T1", "chat.postMessage"); len(p) != 1 || p[0].Get("channel") != "C1" {
		t.Fatalf("a bare channel id: %v", p)
	}
	if m := h.ask2("send", map[string]any{"to": "T3-C1", "text": "x"}); m["ok"] != false || !strings.Contains(m["error"].(string), "not a chat of a Slack workspace signed in here") {
		t.Fatalf("a chat of a workspace not signed in to: %v", m)
	}
	if m := h.ask2("people", map[string]any{"team": "T3"}); m["ok"] != false || m["error"] != errNoWorkspace.Error() {
		t.Fatalf("a workspace not signed in to: %v", m)
	}
	// Search is refused for T2's session: said in words.
	if m := h.ask2("search", map[string]any{"team": "T2", "query": "x"}); m["ok"] != false || !strings.Contains(m["error"].(string), "does not let this session search") {
		t.Fatalf("search refused: %v", m)
	}

	// workspaces: the icon fetched once and kept as a file; T2 has none of its own.
	ws := h.ask("workspaces", nil).([]any)
	one, two := ws[0].(map[string]any), ws[1].(map[string]any)
	if one["id"] != "T1" || one["name"] != "Acme" || one["domain"] != "acme" || one["url"] != "https://acme.slack.com" || one["me"] != "UME" || one["my_name"] != "Mo" || one["handle"] != "mo" || one["connected"] != true {
		t.Fatalf("T1: %v", one)
	}
	if b, err := os.ReadFile(one["icon"].(string)); err != nil || string(b) != "PNGDATA" {
		t.Fatalf("T1's icon: %q %v", b, err)
	}
	if two["id"] != "T2" || two["icon"] != nil || two["my_name"] != "Zed" {
		t.Fatalf("T2: %v", two)
	}
	h.ask("workspaces", nil)
	if n := len(s.calledIn("T1", "team.info")); n != 1 {
		t.Fatalf("team.info asked %d times", n)
	}

	// Signing in to T1 again replaces its session, in its place.
	h.ask("sign_in", map[string]any{"cookies": map[string]string{"token": testToken, "d": testD}})
	if saved := loadSessions(sessionsPath()); len(saved) != 2 || saved[0].Team != "T1" || saved[1].Team != "T2" {
		t.Fatalf("sessions.json after signing in again: %+v", saved)
	}

	// unlink one: only it is forgotten.
	if h.ask("unlink", map[string]any{"team": "T2"}) != nil {
		t.Fatal("unlink answered something")
	}
	if saved := loadSessions(sessionsPath()); len(saved) != 1 || saved[0].Team != "T1" {
		t.Fatalf("sessions.json after unlinking T2: %+v", saved)
	}
	if ws := h.ask("status", nil).(map[string]any)["workspaces"].([]any); len(ws) != 1 || ws[0].(map[string]any)["id"] != "T1" {
		t.Fatalf("workspaces after unlinking T2: %v", ws)
	}
	if m := h.ask2("history", map[string]any{"chat": "T2-C9"}); m["ok"] != false {
		t.Fatalf("T2 still answered: %v", m)
	}
	h.ask("history", map[string]any{"chat": "T1-D1"})
}

func TestOneOfTwoSignedOut(t *testing.T) {
	s := newStandIn(t)
	folder := t.TempDir()
	h := start1(t, folder)
	h.ev("ready", nil)
	signIn2(t, h)
	s.signOut("T2")
	if m := h.ask2("history", map[string]any{"chat": "T2-C9"}); m["ok"] != false || m["error"] != wordsSignedOut {
		t.Fatalf("history after T2 signed out: %v", m)
	}
	h.ev("unlinked", func(m map[string]any) bool { return m["team"] == "T2" })
	if saved := loadSessions(sessionsPath()); len(saved) != 1 || saved[0].Team != "T1" {
		t.Fatalf("sessions.json: %+v", saved)
	}
	if st := h.ask("status", nil).(map[string]any); st["linked"] != true || len(st["workspaces"].([]any)) != 1 {
		t.Fatalf("status: %v", st)
	}
	h.ask("history", map[string]any{"chat": "T1-D1"})
}

func TestSlackLayout(t *testing.T) {
	s := newStandIn(t)
	h := start1(t, t.TempDir())
	h.ev("ready", nil)
	h.ask("sign_in", map[string]any{"cookies": map[string]string{"token": testToken, "d": testD}})
	h.ev("connected", nil)

	// channels: both pages, by name, archived ones only when asked; kept for a while.
	names := func(list []any) string {
		var n []string
		for _, c := range list {
			n = append(n, c.(map[string]any)["name"].(string))
		}
		return strings.Join(n, " ")
	}
	list := h.ask("channels", nil).([]any)
	if names(list) != "Alpha beta general" {
		t.Fatalf("channels: %s", names(list))
	}
	alpha, beta, general := list[0].(map[string]any), list[1].(map[string]any), list[2].(map[string]any)
	if alpha["id"] != "T1-C5" || alpha["member"] != false || alpha["members"] != 12.0 || alpha["created"] != 1600000100000.0 || alpha["purpose"] != "First things" || alpha["private"] != false || alpha["last"] != 0.0 {
		t.Fatalf("alpha: %v", alpha)
	}
	if beta["private"] != true || beta["member"] != true {
		t.Fatalf("beta: %v", beta)
	}
	if general["member"] != true || general["unread"] != 3.0 || general["mentions"] != 3.0 || general["last"] != 1700000002000.0 || general["topic"] != "Everything" {
		t.Fatalf("general: %v", general)
	}
	h.ask("channels", nil)
	if n := len(s.called("conversations.list")); n != 2 {
		t.Fatalf("conversations.list asked %d times for one list of two pages", n)
	}
	if got := s.called("conversations.list"); got[0].Get("limit") != "1000" || got[0].Get("exclude_archived") != "true" || got[0].Get("types") != "public_channel,private_channel" {
		t.Fatalf("conversations.list: %v", got[0])
	}
	if all := h.ask("channels", map[string]any{"all": true}).([]any); names(all) != "Alpha beta general old" || all[3].(map[string]any)["archived"] != true {
		t.Fatalf("all channels: %s", names(all))
	}

	// channel_members: a page at a time, named, with pictures.
	page := h.ask("channel_members", map[string]any{"to": "T1-C5"}).(map[string]any)
	members := page["members"].([]any)
	if page["next"] != "m2" || len(members) != 2 || members[0].(map[string]any)["name"] != "Ann Lee" || members[1].(map[string]any)["handle"] != "ben" || members[0].(map[string]any)["avatar"] == nil {
		t.Fatalf("channel_members: %v", page)
	}
	page = h.ask("channel_members", map[string]any{"to": "T1-C5", "cursor": "m2"}).(map[string]any)
	if page["next"] != "" || len(page["members"].([]any)) != 1 || s.calledLast("conversations.members").Get("cursor") != "m2" {
		t.Fatalf("channel_members, page 2: %v", page)
	}

	// join: the chat, said as a chat too; the list of channels asked for afresh.
	joined := h.ask("join", map[string]any{"to": "T1-C5"}).(map[string]any)
	if joined["id"] != "T1-C5" || joined["member"] != true || joined["kind"] != "channel" || joined["name"] != "alpha" || joined["team"] != "T1" {
		t.Fatalf("join: %v", joined)
	}
	h.ev("chat", func(m map[string]any) bool { return m["id"] == "T1-C5" && m["member"] == true })
	if after := h.ask("channels", nil).([]any); after[0].(map[string]any)["member"] != true {
		t.Fatalf("channels after joining: %v", after[0])
	}
	if h.ask("leave", map[string]any{"to": "T1-C5"}) != nil || len(s.called("conversations.leave")) != 1 {
		t.Fatal("leave")
	}
	h.ev("left", func(m map[string]any) bool { return m["chat"] == "T1-C5" })

	made := h.ask("create_channel", map[string]any{"team": "T1", "name": " #Team Plans ", "private": true}).(map[string]any)
	if made["id"] != "T1-C8" || made["kind"] != "private" || made["member"] != true || s.called("conversations.create")[0].Get("name") != "team-plans" {
		t.Fatalf("create_channel: %v %v", made, s.called("conversations.create"))
	}
	if m := h.ask2("create_channel", map[string]any{"name": "  "}); m["ok"] != false {
		t.Fatalf("a channel without a name: %v", m)
	}

	h.ask("topic", map[string]any{"to": "T1-C1", "text": "New topic"})
	h.ask("purpose", map[string]any{"to": "T1-C1", "text": "New purpose"})
	if tp, pp := s.called("conversations.setTopic"), s.called("conversations.setPurpose"); len(tp) != 1 || tp[0].Get("topic") != "New topic" || len(pp) != 1 || pp[0].Get("purpose") != "New purpose" {
		t.Fatalf("topic and purpose: %v %v", tp, pp)
	}

	h.ask("edit", map[string]any{"to": "T1-D1", "target": "1700000003.000000", "text": "see you <then>"})
	if up := s.called("chat.update"); len(up) != 1 || up[0].Get("ts") != "1700000003.000000" || up[0].Get("channel") != "D1" || up[0].Get("text") != "see you &lt;then&gt;" {
		t.Fatalf("edit: %v", up)
	}

	// thread: the first message and every reply, from both pages, oldest first; a reply names its thread.
	th := h.ask("thread", map[string]any{"to": "T1-D1", "target": "1700000001.000000"}).(map[string]any)["messages"].([]any)
	if len(th) != 3 {
		t.Fatalf("thread: %s", encode(t, th))
	}
	root, last := th[0].(map[string]any), th[2].(map[string]any)
	if root["id"] != "1700000001.000000" || root["replies"] != 2.0 || encode(t, root["reply_users"]) != `["UME","UANN"]` || root["last_reply"] != 1700000001700.0 || root["thread"] != nil {
		t.Fatalf("the thread's first message: %v", root)
	}
	if th[1].(map[string]any)["thread"] != "1700000001.000000" || encode(t, th[1].(map[string]any)["mentions"]) != `["UANN"]` || last["text"] != "noon" || last["edited"] != true || last["quote"] == nil {
		t.Fatalf("the replies: %s", encode(t, th[1:]))
	}

	// history: a thread's first message carries its count.
	hist := h.ask("history", map[string]any{"chat": "T1-D1"}).(map[string]any)["messages"].([]any)
	if first := hist[0].(map[string]any); first["replies"] != 1.0 || first["last_reply"] != 1700000001500.0 || first["thread"] != nil {
		t.Fatalf("history's thread: %v", first)
	}

	// pins: messages only, newest first, each pinned.
	pins := h.ask("pins", map[string]any{"to": "T1-D1"}).(map[string]any)["messages"].([]any)
	if len(pins) != 2 || pins[0].(map[string]any)["id"] != "1700000003.000000" || pins[1].(map[string]any)["pinned"] != true || pins[0].(map[string]any)["pinned"] != true {
		t.Fatalf("pins: %s", encode(t, pins))
	}
	h.ask("pin", map[string]any{"to": "T1-D1", "target": "1700000002.000000"}) // pinned already: no error
	h.ask("pin", map[string]any{"to": "T1-D1", "target": "1700000003.000000", "remove": true})
	if add, rm := s.called("pins.add"), s.called("pins.remove"); len(add) != 1 || len(rm) != 1 || rm[0].Get("timestamp") != "1700000003.000000" || rm[0].Get("channel") != "D1" {
		t.Fatalf("pin: %v %v", add, rm)
	}

	// search: newest first, each with its chat.
	found := h.ask("search", map[string]any{"query": "found"}).(map[string]any)["messages"].([]any)
	if len(found) != 2 || found[0].(map[string]any)["chat"] != "T1-C1" || found[0].(map[string]any)["text"] != "found @Mo" || found[1].(map[string]any)["chat"] != "T1-D1" || found[1].(map[string]any)["group"] != false {
		t.Fatalf("search: %s", encode(t, found))
	}
	if q := s.called("search.messages")[0]; q.Get("sort") != "timestamp" || q.Get("sort_dir") != "" || q.Get("query") != "found" {
		t.Fatalf("search.messages: %v", q)
	}

	prof := h.ask("profile", map[string]any{"who": "UANN"}).(map[string]any)
	want := map[string]any{"id": "UANN", "name": "Ann Lee", "handle": "ann", "title": "Designer", "status_text": "at lunch", "status_emoji": ":sandwich:",
		"tz": "Europe/London", "presence": "active", "bot": false, "admin": true, "owner": false, "deleted": false, "email": "ann@acme.example", "phone": "+44 1"}
	for k, v := range want {
		if prof[k] != v {
			t.Fatalf("profile %s: %v, not %v (%v)", k, prof[k], v, prof)
		}
	}
	if prof["avatar"] == nil {
		t.Fatalf("profile without a picture: %v", prof)
	}

	emoji := h.ask("emoji", map[string]any{"team": "T1"}).([]any)
	if encode(t, emoji) != `[{"alias":"","name":"partyparrot","url":"https://emoji.slack-edge.com/T1/partyparrot/abc.gif"},{"alias":"partyparrot","name":"pp","url":"https://emoji.slack-edge.com/T1/partyparrot/abc.gif"},{"alias":"+1","name":"thumbs","url":""}]` {
		t.Fatalf("emoji: %s", encode(t, emoji))
	}
	h.ask("emoji", nil)
	if n := len(s.called("emoji.list")); n != 1 {
		t.Fatalf("emoji.list asked %d times", n)
	}

	// presence: asked of Slack, and the stream asked to say changes.
	pres := h.ask("presence", map[string]any{"who": []string{"UANN", "UBEN", "UNOBODY"}}).(map[string]any)
	if pres["UANN"] != "active" || pres["UBEN"] != "away" || len(pres) != 2 {
		t.Fatalf("presence: %v", pres)
	}
	s.heard(func(m map[string]any) bool {
		return m["type"] == "presence_sub" && encode(t, m["ids"]) == `["UANN","UBEN","UNOBODY"]`
	})

	// active: online in the app is active in Slack, presence left to Slack, said again while on; off stops it.
	activeEvery = 50 * time.Millisecond
	h.ask("active", map[string]any{"on": true})
	for deadline := time.Now().Add(3 * time.Second); len(s.called("users.setActive")) < 3; {
		if time.Now().After(deadline) {
			t.Fatalf("users.setActive asked %d times", len(s.called("users.setActive")))
		}
		time.Sleep(10 * time.Millisecond)
	}
	if p := s.called("users.setPresence"); len(p) == 0 || p[0].Get("presence") != "auto" {
		t.Fatalf("users.setPresence: %v", p)
	}
	h.ask("active", map[string]any{"on": false})
	time.Sleep(120 * time.Millisecond)
	n := len(s.called("users.setActive"))
	time.Sleep(200 * time.Millisecond)
	if len(s.called("users.setActive")) != n {
		t.Fatal("still said active once off")
	}

	// typing: said on the stream.
	h.ask("typing", map[string]any{"to": "T1-D1"})
	s.heard(func(m map[string]any) bool { return m["type"] == "typing" && m["channel"] == "D1" && m["team"] == "T1" })

	// What Slack says live.
	s.push(map[string]any{"type": "user_typing", "channel": "D1", "user": "UANN"})
	h.ev("typing", func(m map[string]any) bool { return m["chat"] == "T1-D1" && m["from"] == "UANN" })
	s.push(map[string]any{"type": "presence_change", "user": "UANN", "presence": "away"})
	h.ev("presence", func(m map[string]any) bool { return m["id"] == "UANN" && m["presence"] == "away" })
	s.push(map[string]any{"type": "presence_change", "users": []string{"UBEN"}, "presence": "active"})
	h.ev("presence", func(m map[string]any) bool { return m["id"] == "UBEN" && m["presence"] == "active" })
	s.push(map[string]any{"type": "channel_left", "channel": "C2"})
	h.ev("left", func(m map[string]any) bool { return m["chat"] == "T1-C2" })
	s.push(map[string]any{"type": "channel_archive", "channel": "C1", "user": "UANN"})
	h.ev("left", func(m map[string]any) bool { return m["chat"] == "T1-C1" })
	s.push(map[string]any{"type": "channel_joined", "channel": map[string]any{"id": "C5", "name": "alpha", "is_channel": true}})
	h.ev("chat", func(m map[string]any) bool { return m["id"] == "T1-C5" && m["topic"] == "New topic" })
	s.push(map[string]any{"type": "message", "subtype": "channel_topic", "channel": "C3", "user": "UBEN", "topic": "x", "ts": "1700000070.000000"})
	h.ev("chat", func(m map[string]any) bool { return m["id"] == "T1-C3" && m["kind"] == "channel" })
	s.push(map[string]any{"type": "message", "channel": "D1", "user": "UANN", "text": "a thread starts", "ts": "1700000080.000000", "thread_ts": "1700000080.000000", "reply_count": 1, "latest_reply": "1700000081.000000"})
	h.ev("message", func(m map[string]any) bool {
		return m["id"] == "1700000080.000000" && m["replies"] == 1.0 && m["last_reply"] == 1700000081000.0 && m["thread"] == nil
	})
	s.push(map[string]any{"type": "message", "channel": "D1", "user": "UANN", "text": "in it", "ts": "1700000081.000000", "thread_ts": "1700000080.000000"})
	h.ev("message", func(m map[string]any) bool {
		return m["id"] == "1700000081.000000" && m["thread"] == "1700000080.000000" && encode(t, m["quote"]) == `{"id":"1700000080.000000","text":"a thread starts"}`
	})

	// typing with the stream down is an error in words.
	a := first()
	stopStream(a)
	if m := h.ask2("typing", map[string]any{"to": "T1-D1"}); m["ok"] != false || !strings.Contains(m["error"].(string), "live connection") {
		t.Fatalf("typing with the stream down: %v", m)
	}
}

func TestCards(t *testing.T) {
	v := testView()
	var alarm slack.Msg
	// An alert as monitoring apps post it: a headline, and an attachment with a colour bar, fields and a link.
	if err := json.Unmarshal([]byte(`{"type":"message","subtype":"bot_message","bot_id":"B9","username":"Staging alerts","ts":"1700000100.000000",
		"text":"","attachments":[{"fallback":"P1 ALARM: Mark Divergence","color":"danger","pretext":"*P1 ALARM*","title":"Mark Divergence",
		"title_link":"https://grafana.example/d/1","text":"Mark price diverged from index by *2.4%* for <@UANN>",
		"fields":[{"title":"Market","value":"BTC-PERP","short":true},{"title":"Env","value":"staging","short":true}],
		"actions":[{"type":"button","text":"Runbook","url":"https://wiki.example/rb"},{"type":"button","text":"Ack","name":"ack"}],
		"footer":"Grafana","ts":1700000099}]}`), &alarm); err != nil {
		t.Fatal(err)
	}
	m := messageOf(v, "C1", true, alarm)
	got := encode(t, m.Cards)
	want := `[{"color":"#e01e5a","pretext":"P1 ALARM","title":"Mark Divergence","link":"https://grafana.example/d/1","text":"Mark price diverged from index by 2.4% for @Ann Lee",` +
		`"fields":[{"title":"Market","value":"BTC-PERP","short":true},{"title":"Env","value":"staging","short":true}],"footer":"Grafana","ts":1700000099000,` +
		`"buttons":[{"text":"Runbook","url":"https://wiki.example/rb"}]}]`
	if got != want || !m.CardsOnly || m.Text != "P1 ALARM: Mark Divergence" {
		t.Fatalf("an attachment's card:\n got %s (cards_only %v, text %q)\nwant %s", got, m.CardsOnly, m.Text, want)
	}

	// The same in Block Kit, its headline the message's text, which a section says again.
	var blocks slack.Msg
	if err := json.Unmarshal([]byte(`{"type":"message","bot_id":"B9","ts":"1700000200.000000","text":"⚠️ P1 ALARM: Relayer Contract Error","blocks":[
		{"type":"section","text":{"type":"mrkdwn","text":"⚠️ P1 ALARM: Relayer Contract Error"}},
		{"type":"header","text":{"type":"plain_text","text":"Relayer Contract Error"}},
		{"type":"section","text":{"type":"mrkdwn","text":"Reverts on _submitBatch_ since 14:02"},"fields":[{"type":"mrkdwn","text":"*Severity*\nP1"},{"type":"mrkdwn","text":"*Chain*\nMonad testnet"}],
		 "accessory":{"type":"button","text":{"type":"plain_text","text":"Open"},"url":"https://grafana.example/d/2"}},
		{"type":"divider"},
		{"type":"context","elements":[{"type":"mrkdwn","text":"staging"},{"type":"mrkdwn","text":"alertmanager"}]},
		{"type":"actions","elements":[{"type":"button","text":{"type":"plain_text","text":"Silence"},"action_id":"s"}]},
		{"type":"rich_text","elements":[]}]}`), &blocks); err != nil {
		t.Fatal(err)
	}
	m = messageOf(v, "C1", true, blocks)
	got = encode(t, m.Cards)
	want = `[{"title":"Relayer Contract Error","text":"Reverts on submitBatch since 14:02","fields":[{"title":"Severity","value":"P1","short":true},{"title":"Chain","value":"Monad testnet","short":true}],` +
		`"footer":"staging  ·  alertmanager","buttons":[{"text":"Open","url":"https://grafana.example/d/2"}]}]`
	if got != want || m.CardsOnly {
		t.Fatalf("blocks' card:\n got %s\nwant %s", got, want)
	}

	// A person's message (rich text only) and a link's preview have none.
	var plain slack.Msg
	_ = json.Unmarshal([]byte(`{"type":"message","user":"UANN","ts":"1700000300.000000","text":"see https://x.com","blocks":[{"type":"rich_text","elements":[]}],
		"attachments":[{"from_url":"https://x.com","title":"X","text":"a page"}]}`), &plain)
	if c := messageOf(v, "C1", true, plain).Cards; len(c) != 0 {
		t.Fatalf("a person's message: %v", c)
	}
	if cardColor("good") != "#2eb67d" || cardColor("#F00") != "#ff0000" || cardColor("3AA3E3") != "#3aa3e3" || cardColor("nope") != "" {
		t.Fatal("cardColor")
	}
}
