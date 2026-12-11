# Before you start

This is the second Uplink book. The first, *Uplink: The Complete Guide*, walks through the app as you use it: every screen, every setting, every feature. This one opens the case. It is about how Uplink is built and why: how a message is sealed on your device and opened only on your friend's, how it crosses the world, what the relays in between can and cannot see, how other apps build on the same network, and what lives on a blockchain and what never does.

It is written for engineers, security reviewers, developers who want to build on Uplink, and anyone who read the first book and wanted to know more. It assumes you are comfortable with ideas like public keys, servers and protocols, but not that you have read a line of Uplink's code. Nothing here needs the source open beside it; where a detail is documented elsewhere, a footnote says where.

## How the book is laid out

There are seven parts. Each is meant to be read in a sitting, somewhere between half an hour and an hour.

| Part | What it covers |
|---|---|
| One: The shape of Uplink | The programs that make up Uplink, how they fit together, identities and devices, and what is stored where |
| Two: How security works | The cryptography, how a message is sealed, forward secrecy, the post-quantum layer, groups, calls, recovery, and what each party can see |
| Three: How data travels | A message's path end to end, delivery to a phone that's asleep, devices kept in step, files, calls, and the other routes besides the relays |
| Four: The relays | The servers in the middle: what they keep, how they link into one network, and how to run your own |
| Five: Building on Uplink | The SDK: putting Uplink's chat into your own app, bots, cards in messages, and the dashboard |
| Six: On Monad | The parts that touch a blockchain: usernames anyone can check, Stardust, paid circles and the wallet |
| Seven: Extending Uplink | Plugins and their sandbox, bridges to other chat networks, the browser extension, and AI on your device and beside it |

You can read the parts in any order. Part Two leans on Part One's vocabulary; Part Four leans on Part Three's; everything else stands on its own.

## How each chapter is laid out

Every chapter starts with the shape of the thing it describes, often as a small diagram, before it goes into how it works. It ends with a short **In short** list you can come back to.

Along the way you will see cards set apart from the text:

> **Tip.** Practical advice: something worth doing, or knowing before you try.

> **Key idea.** The one thing to take away from a section.

> **Architecture.** How the piece being described fits into the whole.

> **Why it's built this way.** The reasoning behind a decision, and what it costs.

> **Not yet.** Something unfinished, off by default, or on a test network only.

Small numbers in the text lead to notes at the end of the chapter: exact figures, history, caveats, and where to read more.[^1]

## A word on honesty

Security writing tends to promise too much. This book tries not to. Where Uplink has a gap, it says so. Where something is on a test network, worth nothing, or behind a switch that is off, it says that too. Software changes; this book describes Uplink as it stood when it was written,[^2] and the app's own docs are the place to check anything that matters to you.

## In short

- Seven parts, each a sitting of half an hour to an hour.
- No code needed: the book explains the design, not the source.
- Cards carry tips and key ideas; footnotes carry the detail.
- Gaps and unfinished work are named as such.

[^1]: Like this one. The app's documentation is at uplinkmessenger.com/docs, and every part of Uplink is open source under the MIT licence at github.com/UplinkMessenger.
[^2]: Uplink 0.13.59, December 2026.
