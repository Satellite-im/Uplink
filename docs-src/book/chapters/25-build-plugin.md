# 20. Building a plugin

You do not have to be a programmer to write a plugin for Uplink, and that is not an accident. A plugin from another developer is not code. It is one small file that describes what to look for in a text and what to do with it, and the app follows the description. Nothing in the file runs. That single decision explains almost every rule in this chapter: because a plugin is a description and not a program, the app can check everything it says before letting it near your texts, show you exactly what it will do in words it writes itself, and guarantee that it can never reach the internet, hang your phone or read what it should not.

This chapter walks through what a plugin can do, the shape of the file, how it finds words, how you try it on your own device, and how it reaches the Marketplace. It finishes with a complete plugin built from scratch.

## What a plugin can and cannot do

A plugin can:

- **Tag texts by their words.** *your bill is ready*, *amount due $45.20*, a tracking number. A tag can keep what it found, such as the amount.
- **Give texts a tab of their own** beside Messages and Codes, or a **kind** in the list's filter that people show or hide.
- **Draw its texts' rows**: a value large on the row (the amount, a tracking number), a short caption explaining why it is there, a face with a letter and a colour, and a button at the row's end.
- **Add buttons**: lines in a conversation's menu in the list, one button in a conversation's header, lines in a message's menu. A button can show a few words, copy text, write a reply for you to send, mark the conversation read, move it to one of the plugin's tabs or back to Messages, or open the plugin's own web page.
- **Act as texts arrive**: mark texts in its own tabs and kinds as read, or take their notification away, but only behind a switch in its settings that starts off.
- **Have settings of its own**: switches, choices, and words the person types, shown on its page in Plugins.

It cannot:

- Reach the internet, run code, or use regular expressions.
- See your contacts' texts, group texts, texts sent with Uplink's encryption, your own messages, chats on other networks, or circles and spaces.
- Act on a text with a sign-in code in it. It can tag one, but never sort it, mark it read or silence it.
- Change what a message says, or what a conversation is called. A row always keeps the conversation's own name; otherwise anyone who texted you could choose the name their conversation shows.
- Draw anything of its own beyond the four places it is given.
- Work for a whole circle, or run while the app is closed.

### Where it runs

On an **Android phone**, everything works, as texts arrive. On a **computer paired with an Android phone**, a plugin added on the computer sorts the phone's texts there too, though marking read and silencing as texts come happen only on the phone. A Mac or Windows PC on its own has no texts, so a plugin does nothing there. Plugins from other developers are not on **iPhone** at all, though Developer mode can load your own there so you can try it with **Try it**.

## The file

A plugin is one file named after its id, such as *mybills.uplinkplugin*. Inside it is JSON in a format called *ghost-plugin/1*: one object holding the plugin's name and description, its icon, what it may do, its settings and its rules. It may be at most 256 KB and nested at most 8 levels deep. Any key the format does not know is an error, anywhere in the file, so a reviewer always sees everything a plugin holds.

The fields at the top level:

| Field | What it is | Rules |
|---|---|---|
| format | The format | Exactly *ghost-plugin/1*. |
| id | Your plugin's id | 3 to 24 lower-case letters and digits, starting with a letter. |
| version | This version, like 1.0.0 | Three whole numbers with dots. 1.10.0 is newer than 1.9.0. |
| name | What it is called | 1 to 32 characters, one line, not a built-in plugin's. |
| tagline | The short line under its name | 1 to 60 characters. |
| description | What it does, on its page | Up to 1,500 characters; line breaks allowed. |
| icon | Its picture | A square PNG in base64. Needed only to submit. |
| symbol | A plain icon for rows and its tile | One of the app's icon names. |
| hue | Its colour | One of sixteen: amber, blue, coral, cyan, green, indigo, lime, magenta, mint, orange, purple, red, rose, slate, yellow, graphite. |
| shelf | Its Marketplace category | organise, safety, messages or tools. |
| labels | Its tags in the Marketplace | 1 to 4 of sixteen, such as bills, money, deliveries, travel. |
| permissions | What it may do beyond reading texts | Exactly the ones its rules use. |
| links | The one web page its buttons may open | 0 or 1 https address. |
| developer | Your username | Needed to submit; the form fills it in. |
| support | Where people get help | An https address or an email. Needed to submit. |
| whatsNew | What this version changed | Up to 500 characters. |
| minApp | The oldest Uplink it works in | A version. |
| settings | Its own settings | Up to 24. |
| rules | What it does | tags, sections, actions and incoming. |

A few of these deserve a word.

**Ids and names are protected.** An id cannot be one the app keeps for itself (codes, spam, kinds, translate, and so on), nor contain *uplink*, *ghost* or *gogho*. A name cannot be a built-in plugin's, compared after folding look-alike letters, so *Сodes* spelled with a Cyrillic С is still Codes. Inside the app, your plugin's id gets an *x* in front (Bills becomes *xbills*), and no built-in plugin's id starts with x, so the two can never be mixed up.

**Words are kept clean.** Every string in a plugin has no space at its start or end, is one line (only the description, whatsNew and settings' hints may have line breaks), and holds nothing invisible: no control characters, zero-width spaces, direction marks, private-use characters or blank-looking letters. That is what stops a plugin smuggling in a fake company logo or a name that looks empty.

**Web addresses are narrow.** A plugin's link is https, with no user name, port, # part or braces, never an IP address or a local name, and never one of Uplink's own domains. A query is allowed, but it is fixed: nothing from a text is ever put into an address.

## Rules: tags, sections, actions and incoming

A plugin's rules have four parts, each optional, though it needs at least one tag rule or one section.

### Tags

A tag rule gives a text a tag when its words match. Several rules may give the same tag, as different ways to earn it. A rule has:

- **any**: up to 30 phrases, of which at least **atLeast** (1 to 5, default 1) must match;
- **all**: up to 8 phrases that must all match;
- **none**: up to 20 phrases none of which may match;
- **wordsFrom**: the key of a words setting, whose entries join *any* as plain phrases;
- **when**: a condition, such as *untagged: paid*;
- **detail**: what the tag keeps. Either fixed words of your own, *from: token* (what the first token in the matching phrase found), or *from: match* (the whole of what the phrase matched).

Rules run in the order written. For each text, a rule is passed over if its condition does not hold with the tags given so far, if too few of its phrases match, or if an *all* phrase is missing or a *none* phrase is present. Otherwise the text gets the tag, with its detail. Whenever one of the plugin's settings changes, every conversation's tags are worked out again.

*atLeast* lets you demand more than one sign. A rule tagging *school* with any of *school*, *pupils*, *uniform*, *half term* and atLeast 2 tags *Half term starts Monday: uniform list attached* (two match) but not *School's out!* (one).

### Sections: tabs and kinds

A section takes the conversations whose last text from the other person meets its **takes** condition. A **tab** is a tab of its own in the list; by default its conversations leave Messages for it (set *leavesMain* to false to keep them in both). A **kind** is a line in the list's filter, shown or hidden like the built-in kinds, and starts shown. A plugin may have up to 4 sections. Each needs a key, a label of up to 24 characters, an icon, and *takes*, which must use *tagged* or *from*.

A section's **row** decides how its conversations look in the list: a **value** (up to 24 characters, large where the last words would be), a **caption** (up to 60, a quiet line saying why it is here), a **face** (a letter on a colour, in place of the sender's picture), and an **end**, **word** or **tap** naming one of its actions. Value and caption are templates: *{tag:bill}* becomes whatever the *bill* tag kept, such as *$45.20*. A row's tap can only copy: tapping what looks like a conversation must never open a page or write anything.

Remember that built-in plugins sort first. Codes, the spam filter and the kinds of Kinds of text are asked before any developer's plugin, and Kinds of text's Payment reminders and Deliveries & tracking take most bill and parcel texts. Your plugin still tags them, but its tab only gets them where the person switches that kind off. Try it tells you when this happens, and every plugin page with tabs or kinds tells the person adding it.

### Actions: buttons and menu lines

An action has an id, a label of up to 32 characters, an icon, one to four **slots**, an optional **when**, and what it does (**do**).

| Slot | Where it shows |
|---|---|
| row | On its sections' rows, where a row names it. |
| list.conversation.menu | A line in a conversation's menu in the list. At most 3. |
| conversation.header | A button in a texts conversation's header. At most 1. |
| conversation.message.menu | A line in a message's menu. At most 3. |

| do | What it does | Needs |
|---|---|---|
| say | Shows some words for a moment. | nothing |
| copy | Copies text (a template) to the clipboard. | copy |
| write | Writes text in the conversation's box for you to send or not. | write |
| markread | Marks the conversation read. | markread |
| move | Moves the conversation to one of its tabs, or back to Messages. | move |
| link | Opens the plugin's one web page. | links |

Only a copy's text may hold placeholders. Labels, *say* words and the words a *write* button writes have no braces at all, so a stranger's words never reach the app's menus, and the reply a button writes is exactly the reply the reviewer read. Buttons are also kept from running away: words are shown at most once every second and a half, and copying at most ten times a minute.

### Incoming: acting as texts arrive

An incoming rule marks a text read or takes its notification away as it comes: *in* names one of the plugin's sections, *do* is *markread*, *mute* or both, and *setting* names the switch that turns it on. That switch must start off, so nothing is ever marked read or silenced until the person chooses it. It runs on the phone, while the app is open, after Android has shown the notification, which it then removes. It never acts on a text with a sign-in code in it, and if anything in the conversation's notification is a text it would not have handled itself (a bank's alert unread under a receipt, say), it leaves the whole thing alone.

Two combinations are forbidden outright. A plugin with an incoming rule cannot use *from* anywhere, because nobody could judge a rule that silences texts from numbers they do not know. And a plugin with a link button cannot use *from* anywhere either, because which texts offer the link would then tell the web page which numbers had written to you.

### Conditions

A condition (a rule's *when*, or a section's *takes*) holds when all of its keys hold: **from** (the sender is one of up to 50 numbers or names, compared by digits alone for numbers), **tagged** and **untagged** (the text has all, or none, of some of the plugin's own tags), **setting** (a switch is on, or a choice has a given value), and for actions only, **section** (the conversation is in a given section, or *main* for Messages). There is no condition on groups, because a plugin never sees one.

## Phrases and tokens

This is the heart of a plugin, and the reason it never needs regular expressions. A **phrase** is plain words, up to 120 characters, with **tokens** in braces where something varies. *your code is {digits:4-8}* matches *Your code is 123456.* and finds *123456*.

| Token | Matches | Example |
|---|---|---|
| {digits:N-M} | A run of N to M digits, not part of a longer run | your code is {digits:4-8} |
| {number} | A number such as 1,234 or 12.5 | order {number} |
| {amount} | A number with a currency sign or code: $45.20, 45,00 EUR, £30 | amount due {amount} |
| {code:N-M} | A word of letters and digits with at least one digit | code {code:4-8} |
| {word} | One word | {word} delivery |
| {words:N-M} | 0 to 4 words between two plain parts | your {words:0-3} has shipped |
| {url} | A web address | track {url} |
| {email} | An email address | from {email} |
| {phone} | A phone number of 7 to 15 digits | {phone} |
| {date} | A date: 12/03/2026, March 5th, 5 jan | on {date} |
| {time} | A time: 3pm, 10:30 a.m., 14:05 | at {time} |

Matching follows a few sensible rules. Words match whole: *bill* finds *Your bill is ready* but not *Your billing statement*. Case does not matter, accents included. Curly quotes, odd dashes and unusual spaces are straightened in both the text and the phrase first, so *don't forget* finds *Don’t forget* typed on a phone. A run of spaces in a phrase matches any run of space in the text, line breaks included. Everything else is matched as itself; a full stop is a full stop, never "any character". Only the first 2,000 characters of a text are read.

A phrase keeps some rules of its own: two tokens need something between them; a token cannot touch a letter or digit (but may touch punctuation, as in *#{digits:4-10}*); *{words}* needs a space on each side; *{url}* must be followed by a space or the end; at most four tokens, with only one *{words}* and one *{url}*; and a phrase with no token needs at least two letters or digits.

### Why phrases are fast

Each phrase has an **anchor**: its longest run of plain letters and digits, at least three long. The phrase is only tried on texts that contain its anchor, which is how hundreds of phrases stay quick. *your code is {digits:4-8}* is anchored on *your*; *tracking no. {code:8-24}* on *tracking*. A phrase with no such run, like *{phone}* or *at {time}*, is anchorless and must be tried on every text, so a plugin may have only 8 of them. A plugin may have 200 phrases in all, and one device's plugins 1,600 together, with at most 16 plugins.

Even so, the app times every developer's plugin as it reads. A text that takes 20 milliseconds or more is read again; if it is slow twice, that is a strike. Too much reading in any one second is also a strike. Five strikes in ten minutes pause the plugin, and its page says *Paused: it was slowing the app down*, with **Turn it back on**.

### The person's own words

A *words* setting lets the person type words of their own, a line each or with commas between. A tag rule's *wordsFrom* names it, and each of the first 50 entries becomes a plain phrase in that rule's *any*. Braces in them are plain braces, never tokens, so a person cannot accidentally write a broken phrase.

## Settings

Settings are shown on the plugin's page in the order written:

| type | Shown as |
|---|---|
| toggle | A switch, with a default |
| choice | A choice of one, from 2 to 8 options |
| words | A field for the person's own words |
| note | A line of words |
| heading | A heading over the next group |

The person's choices are kept if they remove the plugin and are there again if they add it back. A toggle that an incoming rule uses must start off, and is switched off again when the plugin is removed.

## Permissions

A plugin lists what it may do beyond reading texts, and the list must be exact: every permission a rule uses must be listed, and every one listed must be used. These become the lines people read before adding it, in this order:

| Permission | Needed for | What people see |
|---|---|---|
| (always) | — | Reads texts from numbers not in your contacts |
| sort | any tab or kind | Sorts texts into its own tabs and kinds |
| move | a move button | Moves a conversation when you ask |
| markread | a markread button or incoming rule | Can mark texts as read |
| mute | an incoming rule that silences | Can silence notifications |
| copy | a copy button | Copies to your clipboard when you ask |
| write | a write button | Writes a reply for you to send |
| links | a link button | Opens example.com in your browser |
| (always) | — | Can't reach the internet |

Under these, the sheet lists what the plugin adds: *A Bills tab in the list*, *A kind in the list's filter: Receipts*, *Choices in a message's menu*, and so on. Every line is made by the app from the file. Nothing the developer writes, and nothing the Marketplace's server says, goes into it.

## Trying it: Developer mode

### Turning it on

Open **Settings › About** and tap **Version** twelve times in a row (taps more than two seconds apart start again; from the eighth, a note counts down). **Settings › Developer** appears, and on an Android phone **Settings › API** too. The **Developer mode** switch at the top turns it off again; plugins in development stop while it is off and come back when it is on.

### Loading a plugin

**Settings › Developer › Plugins in development** offers three ways: **Load a plugin from a file** (Android and Mac), **Paste a plugin** (its text, copied from anywhere, on every platform), and **Load a plugin from a link** (https anywhere, or plain http only to the device itself). The usual setup while writing is to serve the folder from your computer and reach it from a phone plugged in by USB:

<figure>
<m-screen title="Developer" back>
<m-section>
<m-row icon="braces" hue="indigo" label="Developer mode" switch="on"/>
</m-section>
<m-section title="Plugins in development">
<m-row icon="folder-open" hue="amber" label="Load a plugin from a file"/>
<m-row icon="clipboard-paste" hue="blue" label="Paste a plugin"/>
<m-row icon="link" hue="purple" label="Load a plugin from a link"/>
<m-row icon="calculator" hue="amber" label="Bills" hint="1.0.0 · from a link · needs your OK" switch="off" tap/>
</m-section>
</m-screen>
<figcaption>Settings › Developer with a plugin loaded from a link, waiting to be switched on.</figcaption>
</figure>

- `python3 -m http.server 8080` in the plugin's folder, then
- `adb reverse tcp:8080 tcp:8080`, and load *http://127.0.0.1:8080/yours.uplinkplugin* on the phone.

On a Mac or PC, load *http://localhost:8080/…* the same way, or on a Mac load the file itself. A loaded plugin gets a row, switched off until you agree to what it can do: the first time you switch it on, the same sheet people see from the Marketplace appears, titled *Switch on Bills?*, with *Not reviewed by anyone: switch this on only if you made it.* While a plugin in development is on, the list of conversations says so in a quiet line, so its rows can never pass for a reviewed plugin's.

<figure>
<m-screen>
<m-sheet title="Switch on Bills?">
<m-row icon="calculator" hue="amber" label="Bills" hint="By @yourname"/>
<m-p>Not reviewed by anyone: switch this on only if you made it.</m-p>
<m-row icon="eye" hue="slate" label="Reads texts from numbers not in your contacts"/>
<m-row icon="list-filter" hue="slate" label="Sorts texts into its own tabs and kinds"/>
<m-row icon="check-check" hue="slate" label="Can mark texts as read"/>
<m-btn kind="primary" tap>Switch it on</m-btn>
</m-sheet>
</m-screen>
<figcaption>The sheet made from the plugin's own file, shown before it can do anything.</figcaption>
</figure>

### Try it and the samples

Press the plugin's row for its page. **Try it** runs it on words you type, as if they had come from a number not in your contacts. Nothing is sent, no text has to arrive, and it works on every platform, iPhone included. It tells you the tags given and what each kept, the tab or kind the text goes to, the row's value and caption, the buttons offered in each place, what it would do as the text arrived, how long it took, and whether a built-in plugin would take the text first. **Every switch on** tries it with all its switches on. **Try the samples** runs it on sixteen ready-made texts (a bill, a receipt, a parcel, a sign-in code, a dinner plan, a scam, a political text and more) and lists what it made of each. A good plugin leaves the dinner plan and the sign-in code untouched.

<figure>
<m-screen title="Bills" back>
<m-field value="Your bill is ready. Amount due: $45.20 by 3 Dec."/>
<m-btn kind="primary" icon="flask-conical" tap>Try it</m-btn>
<m-section>
<m-row icon="tag" hue="amber" label="Tags" value="bill: $45.20"/>
<m-row icon="list-filter" hue="amber" label="Its tab" value="Bills"/>
<m-row icon="calculator" hue="amber" label="Its row" value="$45.20 · A bill"/>
<m-row icon="copy" hue="slate" label="Copy the amount" hint="On its row, in the list's menu and in a message's menu"/>
</m-section>
</m-screen>
<figcaption>Try it runs the plugin on words you type, with no text needing to arrive.</figcaption>
</figure>

### Reload, problems and warnings

**Reload** fetches it again from where it came. A copy with problems never replaces one that works; the last good copy keeps running. A copy whose id changed is refused. A copy that can do more than you agreed to is switched off until you agree again.

The page lists **Problems**, each with a code, its place in the file (*rules.tags[0].any[2]*) and what is wrong in words, and **Lately**, what it ran into while running. Errors stop a plugin loading. Warnings do not, but reviewers see them: *broad_phrase* (a phrase of one short word, which matches far more than you mean), *description_link*, *unused_tag*, and *opens_links*.

From a computer, with **Settings › API › Serve the API** on, a script can load, check and remove plugins in development through the app's API (*plugins.devInstall*, *filters.classify*, *plugins.devRemove*). A plugin loaded that way is never switched on unseen: the phone has to have agreed to everything it can do already, and it says when one was loaded.

## Submitting it to the Marketplace

When it works, send it from **Settings › Plugins › Submit a plugin**. You need a username claimed at least a week ago (*A username can submit plugins a week after it's claimed*), your own Uplink identity on the device you send from, the app on Uplink's own server, and not an iPhone.

Load your plugin into the form first; everything else is filled in from the file, and you can change any of it there: the **icon** (any picture; a square 256-pixel PNG is made from its middle), name, short line, description, category, colour, tags, version, what is new, a help link or email, up to four **screenshots** (or **Add a picture of the samples**, which draws the list's rows for the sample texts your plugin sorts, so nothing real is shown), **List it once it's approved**, notes for the reviewer, and the switch *I made this plugin, and it follows the Marketplace guidelines*. The form checks with the Marketplace as you go, so an id another developer has, or a version not newer than the listed one, shows up before you have filled in the rest. **Send for review** opens **My submissions** with the new one marked.

### Review

A person at Uplink reviews it in the same app you have. In front of them: what it can do, in the lines people will see; **Look closely**, which gathers every rule that acts on texts, every number it names, every reply it writes, its link and every anchorless phrase, so none can hide among two hundred phrases; checks that the file is the very one the Marketplace holds; Try it on the samples and their own texts; the whole file, with what changed since your last version; and your listing. Then **Approve and list**, **Ask for changes** or **Reject**, the last two always with a note.

**My submissions** shows where each version stands: *Waiting for review*, *In review*, *Changes asked for*, *Approved* (listed or not), *Not accepted*, *Withdrawn*, *Replaced by a newer version*. The app tells you once when one changes. **Submit a new version** reopens the form with your listing's words kept. **Take it off the Marketplace** unlists it: people who have it keep it, nobody new can add it.

<figure>
<m-screen title="My submissions" back>
<m-section title="My bills">
<m-row icon="calculator" hue="amber" label="1.1.0" hint="Sent 2 days ago"/>
<m-status kind="in_review">In review</m-status>
<m-row icon="calculator" hue="amber" label="1.0.0" hint="Listed"/>
<m-status kind="approved">Approved</m-status>
</m-section>
</m-screen>
<figcaption>My submissions shows each version you sent and where its review stands.</figcaption>
</figure>

### What "Reviewed" means

Approving a plugin is a signature, made on the reviewer's own device, over exactly that file: its id, its version and its SHA-256 hash. Every Uplink app carries the reviewer's key and checks that signature when the plugin is added and every time the app starts. So no server, Uplink's included, can pass off a changed file, or one nobody reviewed, as reviewed. A change of one character is a new file and needs a new review. That is also why the app sends a plugin in one fixed form, keys sorted and nothing spare, so one hash names exactly one file.

*Reviewed* says that a person read that file and its listing and found it does what it says within the guidelines. It says nothing about who you are.

### The guidelines

What gets a plugin listed: it does what it says and nothing else; its phrases are precise; anything that marks texts read or silences them is clearly worded behind its switch; its help link works; its screenshots show it as it is, with made-up texts; its words are plain, with no web addresses in the description and no promises it cannot keep.

What keeps one out: another company's name, logo or marks anywhere, including your username and help address (a plugin that sorts a bank's texts can say "bank", not the bank's name); looking like Uplink or a built-in plugin; screenshots with real people's messages, names or numbers; links to anything but your own pages; anything hateful, sexual or harassing; replies that are not plain and polite.

Anyone can report a plugin from its page, and every report is read by a person. A version that should never have been approved can be withdrawn by review, which switches it off on every device that has it, with the reason shown. Blocking a developer stops them submitting and may take their plugins down.

## A worked example: Bills

Let us build the example plugin the docs ship with, Bills, piece by piece, to see the parts fit together. Its aim: texts from companies about a bill go to a **Bills** tab with the amount large on the row and a press to copy it, while receipts for payments become a kind in the filter that can be marked read automatically.

**The header.** `"format": "ghost-plugin/1"`, `"id": "mybills"` (the examples' own ids, bills and parcels, cannot be submitted), `"version": "1.0.0"`, `"name": "Bills"`, a tagline, a description, `"symbol": "calculator"`, `"hue": "amber"`, `"shelf": "organise"`, `"labels": ["bills", "money", "sorting"]`.

**Permissions.** It will sort (a tab and a kind), copy (the amount) and markread (receipts as they come), so `"permissions": ["sort", "copy", "markread"]`. No more, no fewer.

**Settings.** Two. A toggle `autoread`, *Mark receipts as read*, which must start `false` because an incoming rule will use it. And a words setting `extra`, *More words for bills*, with the placeholder *council tax, water rates*, for bills the built-in phrases miss.

**Tags.** The first rule gives `bill` when any of *your bill is ready*, *your statement is ready*, *amount due {amount}*, *amount due: {amount}*, *payment of {amount} is due* or *minimum payment due* matches, plus the person's own words from `extra`, and keeps the first token's find: `"detail": {"from": "token"}`. So *Amount due: $45.20 by 3 Dec* is tagged `bill` with *$45.20*. Note the two forms of *amount due*: a phrase without the colon does not match text with one. The second rule gives `paid` for *payment received*, *thank you for your payment*, *payment of {amount} received* or *we've received your payment*.

**Sections.** A tab `bills`, labelled *Bills*, that takes texts tagged `bill` and untagged `paid` (a receipt mentioning the bill should not land in Bills), with the row `{"value": "{tag:bill}", "caption": "A bill", "end": "copyamount"}`. And a kind `receipts`, labelled *Receipts*, that takes texts tagged `paid`.

**Actions.** One: `copyamount`, *Copy the amount*, in the slots `row`, `list.conversation.menu` and `conversation.message.menu`, only when tagged `bill`, doing `copy` with the text `{tag:bill}` and saying *Amount copied*.

**Incoming.** One: `{"in": "receipts", "do": ["markread"], "setting": "autoread"}`.

Load it, open Try it, and type *Your bill is ready. Amount due: $45.20 by 3 Dec.* It answers that Bills tags the text `bill` with *$45.20*, puts it in the Bills tab with *$45.20* on the row, and offers Copy the amount. It also adds, on most phones: *In this app, Kinds of text › Payment reminders takes this text first.* That is built-in plugins sorting first, and it is the moment most first-time plugin writers learn about it. Switch off Payment reminders in Kinds of text's settings, and a real bill text now lands in your Bills tab, its row reading *$45.20 · A bill* under the sender's own name.

From here, the path is the same for any plugin: change a phrase, save, press **Reload**, try again, run the samples, and when the dinner plan and the sign-in code come out untouched, submit it.

> **Tip.** The complete example files, Bills and Parcels, are on the docs site at satellite.im/docs/examples, and Developer mode can load them straight from there. Parcels shows the features Bills does not: words between words, tracking codes, a choice setting, a reply to send, a link, moving a conversation back to Messages, and silencing behind a switch.
