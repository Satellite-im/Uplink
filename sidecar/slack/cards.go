package main

import (
	"bytes"
	"cmp"
	"encoding/json"
	"regexp"
	"strconv"
	"strings"

	"github.com/slack-go/slack"
)

// Cards: what an app's message lays out beside its words (an alert's colour bar, title, fields and links), from
// Slack's two ways of doing it, a message's attachments and its Block Kit blocks (README.md, Cards). Each comes to
// the app as one `cards` entry, drawn under the message as Slack draws it. What can only be answered in Slack itself
// (a menu, a date picker, a button with no address) is left out; a button with an address is a link.

type cardField struct {
	Title string `json:"title,omitempty"`
	Value string `json:"value"`
	Short bool   `json:"short,omitempty"`
}

type cardButton struct {
	Text string `json:"text"`
	URL  string `json:"url"`
}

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

// cardColor is an attachment's colour as #rrggbb: Slack's three named ones, or the hex it was given.
func cardColor(s string) string {
	switch s = strings.TrimSpace(strings.ToLower(s)); s {
	case "":
		return ""
	case "good":
		return "#2eb67d"
	case "warning":
		return "#ecb22e"
	case "danger":
		return "#e01e5a"
	}
	s = strings.TrimPrefix(s, "#")
	if len(s) == 3 {
		s = string([]byte{s[0], s[0], s[1], s[1], s[2], s[2]})
	}
	if len(s) != 6 {
		return ""
	}
	if _, err := strconv.ParseUint(s, 16, 32); err != nil {
		return ""
	}
	return "#" + s
}

var (
	boldMark   = regexp.MustCompile(`(^|[\s(>])\*([^*\n]+)\*`)
	italicMark = regexp.MustCompile(`(^|[\s(>])_([^_\n]+)_`)
	strikeMark = regexp.MustCompile(`(^|[\s(>])~([^~\n]+)~`)
)

// cardText is a card's mrkdwn as words: its tags and emoji as in a message, and Slack's *bold*, _italic_ and
// ~struck~ marks taken off, the card's own layout saying what they would.
func cardText(v view, s string) string {
	s = plainText(s, v.name, v.channel)
	s = boldMark.ReplaceAllString(s, "$1$2")
	s = italicMark.ReplaceAllString(s, "$1$2")
	s = strikeMark.ReplaceAllString(s, "$1$2")
	return strings.TrimSpace(s)
}

func textOf(v view, t *slack.TextBlockObject) string {
	if t == nil {
		return ""
	}
	return cardText(v, t.Text)
}

func buttonOf(v view, b *slack.ButtonBlockElement) (cardButton, bool) {
	if b == nil || b.URL == "" {
		return cardButton{}, false
	}
	return cardButton{Text: cmp.Or(textOf(v, b.Text), b.URL), URL: b.URL}, true
}

// blocksCard is one card from Block Kit blocks: a header its title, sections its words and fields, context lines
// its footer, and buttons with an address its links. Rich text (the words a person typed, which the message's text
// already says) and what needs Slack to answer are left out, as is a block saying only [said] again (blocks often
// repeat the message's text, which is what a notification shows). ok is false where nothing is left.
func blocksCard(v view, blocks slack.Blocks, said string) (cardOut, bool) {
	var c cardOut
	var text, footer []string
	for _, b := range blocks.BlockSet {
		switch b := b.(type) {
		case *slack.HeaderBlock:
			if s := textOf(v, b.Text); s != "" && s != said {
				if c.Title == "" {
					c.Title = s
				} else {
					text = append(text, s)
				}
			}
		case *slack.SectionBlock:
			if s := textOf(v, b.Text); s != "" && s != said {
				text = append(text, s)
			}
			for _, f := range b.Fields {
				if s := textOf(v, f); s != "" {
					title, value := fieldParts(s)
					c.Fields = append(c.Fields, cardField{Title: title, Value: value, Short: true})
				}
			}
			if b.Accessory != nil {
				if btn, ok := buttonOf(v, b.Accessory.ButtonElement); ok {
					c.Buttons = append(c.Buttons, btn)
				}
			}
		case *slack.ContextBlock:
			var parts []string
			for _, e := range b.ContextElements.Elements {
				if t, ok := e.(*slack.TextBlockObject); ok {
					if s := textOf(v, t); s != "" {
						parts = append(parts, s)
					}
				}
			}
			if len(parts) > 0 {
				footer = append(footer, strings.Join(parts, "  ·  "))
			}
		case *slack.ActionBlock:
			if b.Elements == nil {
				continue
			}
			for _, e := range b.Elements.ElementSet {
				if btn, ok := buttonOf(v, asButton(e)); ok {
					c.Buttons = append(c.Buttons, btn)
				}
			}
		}
	}
	c.Text = strings.Join(text, "\n\n")
	c.Footer = strings.Join(footer, "\n")
	return c, !c.empty()
}

func asButton(e slack.BlockElement) *slack.ButtonBlockElement {
	if b, ok := e.(*slack.ButtonBlockElement); ok {
		return b
	}
	return nil
}

// fieldParts splits a section's field, which Block Kit gives as one piece of mrkdwn ("*Status*\nFiring"), into the
// label on its first line and the value under it, where it has both.
func fieldParts(s string) (string, string) {
	if title, value, ok := strings.Cut(s, "\n"); ok && strings.TrimSpace(value) != "" && len(title) <= 60 {
		return strings.TrimSpace(title), strings.TrimSpace(value)
	}
	return "", s
}

// attachmentCard is one card from a legacy attachment. A link's preview (Slack's unfurl of an address in the words)
// is not one: the app draws its own link previews.
func attachmentCard(v view, a slack.Attachment) (cardOut, bool) {
	if !a.IsMsgUnfurl && (a.FromURL != "" || a.OriginalURL != "") {
		return cardOut{}, false
	}
	c := cardOut{
		Color:   cardColor(a.Color),
		Pretext: cardText(v, a.Pretext),
		Author:  cardText(v, a.AuthorName),
		Title:   cardText(v, a.Title),
		Link:    a.TitleLink,
		Text:    cardText(v, a.Text),
		Footer:  cardText(v, a.Footer),
	}
	if ts := string(a.Ts); ts != "" {
		c.TS = tsMillis(ts)
	}
	for _, f := range a.Fields {
		if value := cardText(v, f.Value); value != "" || f.Title != "" {
			c.Fields = append(c.Fields, cardField{Title: cardText(v, f.Title), Value: value, Short: f.Short})
		}
	}
	for _, act := range a.Actions {
		if act.URL != "" {
			c.Buttons = append(c.Buttons, cardButton{Text: cmp.Or(cardText(v, act.Text), act.URL), URL: act.URL})
		}
	}
	// An attachment laid out in blocks (newer apps): those, under the attachment's own colour.
	if len(a.Blocks.BlockSet) > 0 {
		if b, ok := blocksCard(v, a.Blocks, ""); ok {
			c.Title = cmp.Or(c.Title, b.Title)
			c.Text = strings.TrimSpace(strings.Join([]string{c.Text, b.Text}, "\n\n"))
			c.Fields = append(c.Fields, b.Fields...)
			c.Footer = cmp.Or(c.Footer, b.Footer)
			c.Buttons = append(c.Buttons, b.Buttons...)
		}
	}
	// Only a fallback, or a colour: nothing the message's words (made of the fallback, messageText) don't say.
	return c, !c.empty()
}

// cardsOf is every card of a message: its blocks' first (where they hold more than the words it says), then one for
// each of its attachments.
func cardsOf(v view, m slack.Msg) []cardOut {
	var out []cardOut
	if c, ok := blocksCard(v, m.Blocks, cardText(v, m.Text)); ok {
		out = append(out, c)
	}
	for _, a := range m.Attachments {
		if c, ok := attachmentCard(v, a); ok {
			out = append(out, c)
		}
	}
	return out
}

// sameCards is whether two lists of cards say the same.
func sameCards(a, b []cardOut) bool {
	x, _ := json.Marshal(a)
	y, _ := json.Marshal(b)
	return bytes.Equal(x, y)
}
