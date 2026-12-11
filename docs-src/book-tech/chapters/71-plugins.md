# 25. Plugins and their sandbox

Most of what Uplink does beyond sending and receiving is a plugin: the Codes tab, the spam filter, recording a call, live captions, the wallet in a chat, Claude in a circle, even the other chat networks. A person can also add plugins written by other developers, from a Marketplace inside the app. This chapter explains the one contract all of them meet, and then the much tighter box that a stranger's plugin is put in: what it is made of, what it may see, what it may do, how it is reviewed, and why a reviewed plugin can't be faked by a server.

## The shape

Every screen in the app that can be extended asks one place, the plugin registry, what the plugins that are switched on have for it. The registry asks each plugin in turn and hands the answers back. A plugin is never given a screen or the app's state. It is given plain facts about a conversation or a message, and it answers with plain values that the app then draws or acts on itself.

```
   a screen (the list, a chat, a call, Settings)
        |  "what is there for this place?"
        v
   +-------------------- plugin registry --------------------+
   |  asks only the plugins that are on, in a fixed order    |
   +----+----------------------+------------------------+----+
        |                      |                        |
   built-in plugins     reviewed packs from       packs in development
   (compiled into       the Marketplace           (Developer mode,
    the app)            (data, checked,           this device only)
                         signature verified)
        |                      |                        |
        +----------> facts in, values out <-------------+
                     (tags, a tab, a button, a rule)
                               |
                     a host that does the work,
                     holding each verb to what
                     the plugin is allowed
```

Because the contract is data in and data out, a plugin that throws an error, or answers badly, costs only its own part: the registry leaves it out and logs it in the Developer log, and the list still draws.

### The extension points

A plugin contributes through a handful of kinds of extension point.

| Extension point | What the plugin gives | Example |
|---|---|---|
| Classifier | Tags for a conversation or message, each with an optional detail | `code` with the code itself; `spam` with why |
| List section | A tab of its own, or a "kind" in the list's filter, that takes conversations with certain tags | Codes, Spam, a developer's Bills tab |
| Slot | Buttons and menu lines in named places, or (for built-ins only) widgets | "Copy the code" in a message's menu; Record in a call's controls |
| Incoming rule | What to do with a message the moment it arrives | Mark a receipt read; silence a notification |
| Text rule | What a message is *shown* as, in place of what it says | Translate's translation in the bubble |

The slots are named places: around the list, a conversation's header and menus, the composer, a message's menu, a call's controls, a space's header, a Slack or Discord workspace.

> **Architecture.** The registry is the only thing a screen talks to. Turning a plugin off doesn't need any screen to know about it: the registry simply stops asking it. That is why a plugin can be removed at any moment without leaving anything half-drawn.

## The app's own features are plugins

The built-in plugins are compiled into the app and meet the same contract as everything else. Settings › Plugins lists them all, on or off, with what each does.[^1]

| Group | Built-in plugins | Starts |
|---|---|---|
| Sorting texts | Codes, Spam filter, Kinds of text, Unknown numbers, Quiet hours, Cleaner | On |
| Messages | Link previews, Quick actions, Replies | On |
| Messages | Translate, Human check | Off |
| Calls | Record call, Scribe, Live captions, Watch together, Soundboard, Auto leveler | Off |
| A circle only | Notion, Spotify, Claude | Off |
| Yourself | Voice changer, Wallet, Game activity, Music activity, Performance | Off |
| Other networks | WhatsApp, Matrix, Microsoft Teams, Google Chat, Messenger, Instagram, Discord, X, Slack | Off |

Built-in plugins are asked first, in that order, so a sign-in code is in Codes whatever the spam filter thinks; plugins from other developers come after. The network plugins are cards in the Marketplace whose switch is the network's own connection (Chapter 72); Telegram and Signal are the app's own connections, not plugins.

### For a whole circle

Some built-ins can be switched on for everyone in a circle at once: Record call, Scribe, Live captions, Watch together, Soundboard and Auto leveler, and three that only exist in circles, Notion, Spotify and Claude. Whoever may change the circle turns them on, and the switch lives in the circle's signed page, the manifest every member holds (Part Two covers circles). In a circle's space, a plugin that a circle may hold is on exactly when the circle says so, whatever the person's own switch says.

Two of those circle plugins show the trade-off between convenience and secrecy in opposite directions:

- **Notion** keeps the circle's Notion integration token *in* the circle's page, so every member's device reads Notion itself and nobody else has to set anything up. The cost is that every member, and anyone given the invite, holds that token. Its settings say so, and say to share with the integration only what the whole circle may see.
- **Claude** keeps the Anthropic API key *out* of the circle's page, on the one device of the admin who set it up, because anyone holding the key could spend it. The cost is that Claude only answers while that device is running. Chapter 74 covers it.

> **Why it's built this way.** A circle's page is readable by everyone in it. A secret put there is shared with every member. Each circle plugin that needs a credential has to choose whether that is acceptable.

### Which plugins are on, on every device

Which plugins a person has switched on is synced across their devices, in the account's one sealed slot on the relay beside the browser extension's sign-ins (Chapter 73).[^2] It carries only what the person did (a switch pressed, a pack added or removed), never a plugin's settings, a plugin in development, or a sign-in. The newer change wins; on a tie, "on" wins.

## Plugins from other developers: data, not code

A built-in plugin is code that Uplink's own team wrote. A plugin from anyone else is not code at all. It is one file of JSON that describes rules, and the app compiles those rules into the same classifier, tabs, buttons and incoming rules its own plugins provide. Nothing in the file runs.

Everything else follows from that. A stranger's plugin can't reach the network, run a loop, read a file, or do anything the format has no word for, because there is no code to do it with.

### The file

A plugin is a file named after its id with the extension `.uplinkplugin`, in a format called `ghost-plugin/1`.

```
a plugin file (one JSON object)
  format        "ghost-plugin/1"
  id            3-24 lower-case letters and digits
  version       three numbers, e.g. 1.2.0
  name, tagline, description, icon, symbol, hue
  shelf, labels             where it sits in the Marketplace
  permissions   exactly the verbs its rules use
  links         at most one https address
  developer, support, whatsNew, minApp
  settings      up to 24 switches, choices, word lists
  rules
    tags        up to 32 tag rules (phrases -> a tag)
    sections    up to 4 tabs or kinds
    actions     up to 12 buttons and menu lines
    incoming    up to 8 rules for texts as they arrive
```

The format is strict on purpose, so that a reviewer sees everything a plugin holds:

- At most 256 KB (262,144 bytes) and nested at most 8 deep. Numbers are whole numbers.
- A key the format doesn't define is an error at any depth. Nothing can be hidden in an extra field.
- Every string is one line (except a description, a what's-new note and setting hints), with no invisible characters: no zero-width spaces, direction overrides, private-use characters or blank-looking letters. Lengths are counted in UTF-16 code units, as Dart and JavaScript count them.
- A name can't be a built-in plugin's, or contain "uplink", "ghost" or "gogho", and names are compared with look-alikes folded first, so "Сodes" with a Cyrillic С is still Codes.
- The icon is a square PNG holding only eight named chunks: no animation, no text, no EXIF.
- A web address is https only, with no port, no user name and a fixed query; its host can't be an IP address or a local name.

A submitted plugin is written in one canonical form (keys sorted, no whitespace), so its SHA-256 names exactly one file, and changing one character means a new review.[^3]

> **Key idea.** A third-party plugin is a description, not a program. The app does all the work, and the description can only ask for things the app already knows how to do safely.

### Phrases instead of regular expressions

A plugin finds words in a text with **phrases**: plain words, with tokens where something varies. "amount due {amount}" finds "$1,234.56" in "Amount due $1,234.56 by Friday". There are eleven tokens (digits, a number, an amount with a currency, a code of letters and digits, a word, a few words, a web address, an email address, a phone number, a date and a time), each with fixed bounds.

The app turns each phrase into a search of its own making with every repeat bounded, so no phrase can run away with a phone however strange the text. A regular expression could.[^4]

Two more limits keep many plugins quick together:

- **Only the first 2,000 characters** of a text are read.
- **Anchors.** Each phrase's longest run of plain letters and digits, at least three long, is its anchor. The phrase is only tried on a text that contains its anchor, which is how hundreds of phrases stay fast. A phrase with no anchor (like "{phone}") is tried on every text, so a plugin may have only 8 of them.

| Limit | At most |
|---|---|
| Phrases in one plugin | 200 |
| Anchorless phrases in one plugin | 8 |
| Tokens in one phrase | 4 |
| Plugins from outside on one device | 16 |
| Phrases across all of a device's plugins | 1,600 |

## What a stranger's plugin sees

The app decides what a third-party plugin is shown, not the plugin. It sees only:

1. **Texts** (SMS and picture messages). Never chats on other networks, circles and spaces, or friends by username.
2. **From one person who isn't in the phone's contacts.** Never a group, never a contact.
3. **In words known to be theirs.** Never your own messages, and not a conversation you started that has had no reply yet.
4. **Not sent with Uplink's own encryption.**

While Uplink can't read the phone's contacts, no number has a name and a contact can't be told from a stranger, so a third-party plugin sees nothing at all.

### Sign-in codes are off limits

Whatever a plugin sees, it does nothing to a text with a sign-in code in it. It may tag it, but its tabs won't take it, its rows won't draw it, a conversation moved into its tab by hand goes back, and its incoming rules leave it alone. The test for "a code" is deliberately wide: a word like code, password or verification anywhere in the text, with a run of four to ten letters and digits containing a digit. It also holds while a code waits unread under newer words, since the phone's notification still shows it.

> **Why it's built this way.** The texts a sorting plugin is for (bills, parcels, appointments) come from numbers people don't save. The texts that matter most (friends, family, groups, codes, anything sealed) are exactly the ones excluded.

## What a stranger's plugin may do

Reading texts to tag them is always allowed. Everything else is a **permission**, and the list must be exact: every permission a rule uses must be listed, and every permission listed must be used. So the list is always precisely what the plugin does.

| Permission | Allows | What the person is told |
|---|---|---|
| `sort` | Tabs and kinds of its own | Texts leave Messages for its tab while it's added |
| `move` | A button that files a conversation | Only when you press it, into its own tabs or back |
| `markread` | Marking read, by a button or an incoming rule | Only the conversation pressed, or its own tabs once switched on |
| `mute` | Taking a notification away as a text arrives | Only its own tabs, once switched on |
| `copy` | A button that copies to the clipboard | Only when you press it |
| `write` | A button that writes a reply into the box | Nothing is sent until you send it |
| `links` | A button that opens its one web page | The address never changes; nothing from your texts goes with it |

Two lines are always shown as well: that it reads texts from numbers not in your contacts, and that it **can't reach the internet**.

### The gated host

When a third-party plugin's button is pressed, the app makes a fresh host for that one press. Each request goes through only if the plugin lists that permission, only for the conversation the button was offered on, and only within limits: words shown at most once every 1.5 seconds, copies at most ten a minute and 200 characters, a written reply at most 300 characters and only into the box. Opening another conversation, showing a page of its own, and deleting are always refused. A refused request does nothing and is logged, so a developer can see what their plugin tried.

### What no permission allows

Some things are out of reach whatever a plugin lists:

- **Change what a message says.** Translate does this, but a stranger's plugin rewriting someone's words could put words in their mouth.
- **Choose a conversation's name.** Otherwise anyone who texts could pick the name their conversation shows.
- **Draw anything of its own.** Its buttons go only in four places: a conversation's menu, a conversation's header, a message's menu, and its own rows.
- **Put words from a text into an address**, or open more than one address. A plugin with a link button can't sort by sender at all, because which texts offer the button would tell the page which numbers wrote.
- **Write words that came from a text into the app's menus.** Only a copy button's text, a row's value and its caption may hold placeholders. The words a button writes are exactly the words the reviewer read.

## "On this phone alone"

Every third-party plugin is for the one device it's added on. It can't be turned on for a circle, and its choices don't travel. Its incoming rules (mark read, silence) run **only on an Android phone, only while the app is open**, after Android has shown the notification, which the rule then takes away; so the sound has already played. Nothing runs while the app is closed.

On a computer, the same plugin sorts and offers its buttons, but its incoming rules do nothing, and the lines it shows say so. Plugins from other developers aren't on iPhone at all.

An incoming rule's switch must start off, is switched off again when the plugin is removed, and starts off again whenever a new version gives it a job it didn't have.

> **Careful.** A rule that marks a conversation read marks every text in it read, and its one notification lists every unread text. So it acts only where every unread text is one it would mark read itself. A bank's alert unread under a receipt keeps a bills plugin from marking the receipt read.

### A plugin that slows the app is paused

A plugin with 200 phrases on a busy phone could still be slow, so the app times each third-party plugin on each text. A text that takes 20 ms or more, twice running, is a strike; so is more than 100 ms of reading in one second, or more than half of any second. Five strikes in ten minutes pause the plugin, and the pause holds across restarts until the person turns it back on or a new version arrives.

## Consent, drawn from the file

Before a third-party plugin is switched on, a sheet lists what it can do and what it adds. Those lines are generated by the app from the plugin file itself: never from the developer's own description, and never from anything the Marketplace's server says. A sheet for a bills plugin might read: a Bills tab in the list; a kind in the filter, Receipts; choices in a conversation's menu; it can mark Receipts texts as read as they arrive, once you switch it on; settings of its own.

The sheet shows again whenever a new copy can do more than was agreed to (a new permission, link, tab or kind), showing only what's new, and the plugin stays off until the person agrees.

## Review, and why "Reviewed" can't be faked

The Marketplace is run from Uplink's own relay server, but the relay is not what makes a plugin trusted. A signature is.

### Sending and reviewing

To submit, a developer needs a username claimed at least a week before and their Uplink identity on the sending device. A person then reviews every plugin, in the same app, with in front of them: what it can do in the same lines people will see; every rule that acts on texts gathered in one place, so none hides among the phrases (every number it names, every incoming rule, every reply it writes, its link, every anchorless phrase); a check that the file is the very one the Marketplace holds, in canonical form; Try it on samples and on texts of their own; the whole file with a diff against the last version; and the username's history. The outcome is Approve and list, Ask for changes, or Reject, the last two with a written reason.

### The signature

Approving a plugin is a signature made on the reviewer's own device: ECDSA on P-256 with SHA-256, over a short text that names what is being signed and binds the plugin's id, its version, and the SHA-256 of its canonical file.

```
approval, as signed
  line 1   "ghost-market approve v1"
  line 2   the plugin's id
  line 3   its version
  line 4   the SHA-256 of its canonical file
  + the reviewer's public key (33 bytes) and signature (64 bytes)
```

Every copy of the app carries the reviewers' public keys, fixed at build time. It checks the approval when the plugin is added and **every time the app starts**. Changing the list of trusted keys is an app release.[^5]

Two other signed messages use the same keys. A **revocation** withdraws one exact file of one plugin, with the reason, which is signed too, so the reason a person sees is the reviewer's own words. A **retirement** is a review key saying, by its own signature, that it is no longer to be trusted. The app ships with the revocations and retirements known at its build and merges in what the relay sends, each one verified.

> **Key idea.** The relay can withhold plugins, withdrawals and retirements. It can never make a plugin "reviewed". A relay that is wrong, broken into or self-hosted can't pass off a changed file, or one nobody reviewed, as reviewed, because it doesn't hold a reviewer's key. Each signed text starts with a line naming its kind, so an approval can never pass as a withdrawal.

"Reviewed" means a person read that file and its listing and found it does what it says within the guidelines. It says nothing about who the developer is.

A developer can take a plugin off the Marketplace, and people who have it keep it. Review can withdraw a version that should never have been approved, and every device switches it off and says why. Anyone can report a plugin from its page, and every report is read by a person.

## Building and testing one

A developer works in **Developer mode** (twelve taps on the app's version in Settings › About). A plugin in development loads only on that device, runs only while Developer mode is on, and is always marked "In development · not reviewed". **Try it** runs it on typed words as if from a stranger and reports the tags, tab, row, buttons, what it would do on arrival, and how long it took; it works on every platform, an iPhone's included, since nothing is sent. **Try the samples** runs it on sixteen fixed texts, among them a sign-in code, a dinner plan and a prize scam, which should come out untouched. A reload with errors never replaces a copy that works, and one that can do more is switched off until agreed to. Over USB, the app's local developer API can load and check a plugin, but never switches one on unseen: only where the phone has already agreed to all it can do, and the phone says it was loaded. Problems are reported as named codes with their place in the file, several dozen errors and four warnings.[^6]

## Limits

> **Not yet.** Third-party plugins are declarative only. The contract was written so that a plugin loaded from outside the app (a script, or a package) could one day meet it, but nothing like that exists: no plugin from outside runs code, and the design notes list what that would still need.

> **Not yet.** Plugins from other developers aren't on iPhone, can't act for a circle, and see only strangers' texts. Chats on other networks, circles and spaces never reach them.

## In short

- Every extensible screen asks one registry; plugins get facts and return values, and the app draws and acts. Most of the app's own features, and the other chat networks, are built-in plugins on that contract.
- A third-party plugin is a strict JSON file of rules, not code: phrases instead of regular expressions, an exact permission list, a host that holds every button to its permissions and to the conversation it was offered on.
- It sees only texts from strangers, in their own words, not sealed by Uplink, and never touches a sign-in code.
- It runs on the one device it's added to; its incoming rules run on an Android phone while the app is open, and a slow plugin is paused.
- "Reviewed" is a reviewer's P-256 signature over the plugin's id, version and file hash, checked against keys built into the app at every start, so no server can fake it.

[^1]: The full list, with what each one does and whether it starts on, is on the documentation's Plugins page.
[^2]: The same slot the browser extension uses, sealed with AES-256-GCM under a key derived by HKDF from a secret in the account's backup. Each device also keeps the whole list itself, so a write by something that doesn't know about plugins loses nothing for long.
[^3]: The documentation's "The plugin format" page lists every field and its rules; the two worked examples, Bills and Parcels, are published with it. Their ids load in Developer mode but can't be submitted, so nobody takes the id every reader starts with.
[^4]: The tokens and their bounds are on the documentation's "Phrases" page. For example, a code token is a whole word of 4 to 24 letters and digits with at least one digit; a words token is 0 to 4 words and must have a space on each side.
[^5]: The public key is 33 bytes, compressed, and the signature 64 bytes (r then s). The time an approval was made is kept beside it but not signed and never shown, since a relay could change it.
[^6]: The documentation's "Testing a plugin" page lists every error and warning code. The four warnings are a phrase that is too broad, a web address in the description, a tag nothing uses, and a plugin that opens a link.
