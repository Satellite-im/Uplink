package main

// Discord's own markup turned into what Uplink draws (Uplink's lib/message_format.dart: **bold**, *italic*, ~~strike~~,
// `code`, > quotes, ||spoilers||, [words](links) are drawn as written, so those pass as they are), and a message's
// embeds and poll as the cards Uplink draws under a message (as Slack's helper gives an app's attachments: ../slack,
// cards.go). Nothing here reaches the network.

import (
	"cmp"
	"fmt"
	"regexp"
	"strconv"
	"strings"
	"time"

	"github.com/bwmarrin/discordgo"
)

// names finds what a mention of a channel or a role is called; set by the account (servers.go), "" where unknown.
var names = struct {
	channel func(id string) string
	role    func(guild, id string) string
}{
	channel: func(string) string { return "" },
	role:    func(string, string) string { return "" },
}

var (
	channelMention = regexp.MustCompile(`<#([0-9]+)>`)
	roleMention    = regexp.MustCompile(`<@&([0-9]+)>`)
	// A time written for each reader's own clock: <t:1700000000> or <t:1700000000:R>.
	timeTag = regexp.MustCompile(`<t:(-?[0-9]+)(?::([tTdDfFR]))?>`)
	// A heading (# … to ### …) and the small print under one (-# …), at a line's start.
	heading   = regexp.MustCompile(`(?m)^#{1,3} +(.+?) *$`)
	smallText = regexp.MustCompile(`(?m)^-# +`)
	// A slash command's mention: </name:id>.
	commandTag = regexp.MustCompile(`</([^:>]+):[0-9]+>`)
)

// markup turns what Discord writes but Uplink does not draw into words: channel and role mentions by name, times as
// dates, headings as bold lines, small print as plain words, commands by their name.
func markup(guild, content string) string {
	if !strings.ContainsAny(content, "<#-") {
		return content
	}
	content = channelMention.ReplaceAllStringFunc(content, func(s string) string {
		if n := names.channel(channelMention.FindStringSubmatch(s)[1]); n != "" {
			return "#" + n
		}
		return "#unknown-channel"
	})
	content = roleMention.ReplaceAllStringFunc(content, func(s string) string {
		if n := names.role(guild, roleMention.FindStringSubmatch(s)[1]); n != "" {
			return "@" + n
		}
		return "@unknown-role"
	})
	content = timeTag.ReplaceAllStringFunc(content, func(s string) string {
		m := timeTag.FindStringSubmatch(s)
		sec, err := strconv.ParseInt(m[1], 10, 64)
		if err != nil {
			return s
		}
		return timeWords(time.Unix(sec, 0).UTC(), m[2])
	})
	content = commandTag.ReplaceAllString(content, "/$1")
	content = heading.ReplaceAllString(content, "**$1**")
	content = smallText.ReplaceAllString(content, "")
	return content
}

// timeWords is a time as Discord's style letter asks, in UTC (the helper does not know the reader's zone).
func timeWords(t time.Time, style string) string {
	switch style {
	case "t":
		return t.Format("15:04 UTC")
	case "T":
		return t.Format("15:04:05 UTC")
	case "d":
		return t.Format("2006-01-02")
	case "D":
		return t.Format("2 January 2006")
	case "F":
		return t.Format("Monday, 2 January 2006 15:04 UTC")
	case "R":
		return relativeWords(t, time.Now())
	}
	return t.Format("2 January 2006 15:04 UTC")
}

// relativeWords is "in 3 days" or "2 hours ago".
func relativeWords(t, now time.Time) string {
	d := t.Sub(now)
	future := d > 0
	if !future {
		d = -d
	}
	var n int
	var unit string
	switch {
	case d < time.Minute:
		n, unit = int(d/time.Second), "second"
	case d < time.Hour:
		n, unit = int(d/time.Minute), "minute"
	case d < 24*time.Hour:
		n, unit = int(d/time.Hour), "hour"
	case d < 30*24*time.Hour:
		n, unit = int(d/(24*time.Hour)), "day"
	case d < 365*24*time.Hour:
		n, unit = int(d/(30*24*time.Hour)), "month"
	default:
		n, unit = int(d/(365*24*time.Hour)), "year"
	}
	if n != 1 {
		unit += "s"
	}
	if future {
		return fmt.Sprintf("in %d %s", n, unit)
	}
	return fmt.Sprintf("%d %s ago", n, unit)
}

// --- cards ----------------------------------------------------------------------------------------------------------

type cardField struct {
	Title string `json:"title,omitempty"`
	Value string `json:"value"`
	Short bool   `json:"short,omitempty"`
}

type cardButton struct {
	Text string `json:"text"`
	URL  string `json:"url"`
}

// cardOut is one card, as Slack's helper gives one (Uplink's InboxCard).
type cardOut struct {
	Color   string       `json:"color,omitempty"`
	Pretext string       `json:"pretext,omitempty"`
	Author  string       `json:"author,omitempty"`
	Title   string       `json:"title,omitempty"`
	Link    string       `json:"link,omitempty"`
	Text    string       `json:"text,omitempty"`
	Fields  []cardField  `json:"fields,omitempty"`
	Footer  string       `json:"footer,omitempty"`
	TS      int64        `json:"ts,omitempty"`
	Buttons []cardButton `json:"buttons,omitempty"`
}

func (c cardOut) empty() bool {
	return c.Pretext == "" && c.Author == "" && c.Title == "" && c.Text == "" && len(c.Fields) == 0 && c.Footer == "" && len(c.Buttons) == 0
}

// embedCard is an embed as a card: a bot's (rich) and a link's preview (link, article). A picture's or a video's
// preview alone (image, gifv, video) says nothing a card could; it is passed over.
func embedCard(guild string, e *discordgo.MessageEmbed) (cardOut, bool) {
	if e == nil {
		return cardOut{}, false
	}
	switch e.Type {
	case discordgo.EmbedTypeImage, discordgo.EmbedTypeGifv, discordgo.EmbedTypeVideo:
		return cardOut{}, false
	}
	c := cardOut{Title: markup(guild, e.Title), Link: e.URL, Text: markup(guild, e.Description)}
	if e.Color != 0 {
		c.Color = fmt.Sprintf("#%06x", e.Color&0xffffff)
	}
	if e.Author != nil {
		c.Author = e.Author.Name
	}
	if e.Provider != nil && e.Provider.Name != "" && c.Author == "" {
		c.Author = e.Provider.Name
	}
	for _, f := range e.Fields {
		if f != nil && (f.Name != "" || f.Value != "") {
			c.Fields = append(c.Fields, cardField{Title: markup(guild, f.Name), Value: markup(guild, f.Value), Short: f.Inline})
		}
	}
	if e.Footer != nil {
		c.Footer = e.Footer.Text
	}
	if t, err := time.Parse(time.RFC3339, e.Timestamp); err == nil {
		c.TS = t.UnixMilli()
	}
	return c, !c.empty()
}

// pollCard is a poll as a card: its question, each answer with its votes, and when it ends.
func pollCard(p *discordgo.Poll) (cardOut, bool) {
	if p == nil || p.Question.Text == "" {
		return cardOut{}, false
	}
	votes := map[int]int{}
	final := false
	if p.Results != nil {
		final = p.Results.Finalized
		for _, c := range p.Results.AnswerCounts {
			if c != nil {
				votes[c.ID] = c.Count
			}
		}
	}
	c := cardOut{Pretext: "Poll", Title: p.Question.Text}
	for _, a := range p.Answers {
		if a.Media == nil {
			continue
		}
		label := strings.TrimSpace(cmp.Or(emojiOf(a.Media.Emoji)+" ", "") + a.Media.Text)
		n := votes[a.AnswerID]
		c.Fields = append(c.Fields, cardField{Title: label, Value: plural(n, "vote")})
	}
	switch {
	case final:
		c.Footer = "Poll ended"
	case p.Expiry != nil && !p.Expiry.IsZero():
		c.Footer = "Ends " + p.Expiry.UTC().Format("2 January 2006 15:04 UTC")
	}
	if p.AllowMultiselect {
		c.Footer = strings.TrimSpace(c.Footer + " · several answers allowed")
		c.Footer = strings.TrimPrefix(c.Footer, "· ")
	}
	return c, true
}

func emojiOf(e *discordgo.ComponentEmoji) string {
	if e == nil {
		return ""
	}
	return emojiText(discordgo.Emoji{ID: e.ID, Name: e.Name})
}

func plural(n int, one string) string {
	if n == 1 {
		return "1 " + one
	}
	return strconv.Itoa(n) + " " + one + "s"
}

// cardsOf are a message's embeds and poll as cards.
func cardsOf(m *discordgo.Message) []cardOut {
	var out []cardOut
	for _, e := range m.Embeds {
		if c, ok := embedCard(m.GuildID, e); ok {
			out = append(out, c)
		}
	}
	if c, ok := pollCard(m.Poll); ok {
		out = append(out, c)
	}
	return out
}
