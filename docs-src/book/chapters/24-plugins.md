# 19. Plugins

A plugin is an extra you choose. Some sort your texts, some add buttons to a call, some connect Uplink to another service. The idea behind them is simple: an app that tries to do everything for everyone ends up cluttered for each of them, so Uplink keeps its core small and lets you add what you want. A lot of what this book has described so far, from the Codes tab to call recording, is a plugin underneath.

There are three kinds, and it helps to keep them apart from the start.

- **Built-in plugins** are made by Uplink and ship with the app. Some are on from the start (the ones that tidy your texts); others you add when you want them (the ones for calls, and anything that reaches an outside service). They can do almost anything the app can do.
- **Plugins from other developers** are files anyone can write and send to the Marketplace, where a person at Uplink reviews each one before it is listed. They are deliberately limited: they read only some of your texts, they cannot reach the internet, and they are not code at all but a description the app follows. The next chapter is about writing one.
- **Circle plugins** are built-in plugins that a circle turns on for all its members at once, so everyone in that circle's spaces has them without adding anything.

Everything a plugin does happens on your device unless its own page says otherwise.

## Settings › Plugins

All plugins live in **Settings › Plugins**, the first row of Settings. On a computer, **Cmd+5** (**Ctrl+5** on a PC) opens it directly. On a phone it opens over Settings' list; on a computer, or a folding phone opened out, it sits beside it.

Its page has **Search plugins** at the top, then:

<figure>
<m-screen title="Plugins" back>
<m-field placeholder="Search plugins"/>
<m-section>
<m-row icon="compass" hue="blue" label="Discover" hint="All plugins" chev tap/>
<m-row icon="check-check" hue="green" label="Added" hint="9 added" chev/>
<m-row icon="download" hue="purple" label="Updates" hint="1 waiting" chev/>
</m-section>
<m-section title="Make your own">
<m-row icon="send" hue="teal" label="Submit a plugin" chev/>
<m-row icon="list-checks" hue="amber" label="My submissions" chev/>
<m-row icon="book-open" hue="slate" label="How to build a plugin" chev/>
</m-section>
</m-screen>
<figcaption>Settings › Plugins, the first row of Settings.</figcaption>
</figure>

- **Discover**: every plugin, with featured ones first, then the ones you have added, then **More to add**, then those for circles. Chips pick a shelf: **All**, **Added**, **For circles**, **From developers**, and each category.
- **Added**: yours.
- **Updates**: shown while an update is waiting.
- **Make your own**: **Submit a plugin**, **My submissions** and **How to build a plugin**.

The search finds a plugin by its name, its words, its tags or who made it. Searching Settings for a plugin, or for one of a plugin's own settings, opens it here too, so you rarely need to remember where a choice lives.

<figure>
<m-screen title="Discover" back>
<m-chips items="All|Added|For circles|From developers" on="All"/>
<m-plugin name="Translate" icon="languages" hue="blue" line="Read texts in other languages" tap="add"/>
<m-plugin name="Codes" icon="key-round" hue="green" line="Sign-in codes in a tab of their own" added/>
<m-plugin name="Trips" icon="ticket" hue="cyan" line="Train, bus and flight texts in a tab of their own" by="maya" reviewed/>
</m-screen>
<figcaption>Discover mixes built-in plugins with reviewed ones from other developers, each marked as which.</figcaption>
</figure>

Press a plugin for its page: what it adds, how it looks, **What it reads and keeps**, and **Add to Uplink** or **Remove**. Once added, its settings are on the same page. A tab that a plugin made leads back to it: press and hold the tab (or right-click it) for **About** and the plugin's name.

Removing a plugin from another developer asks first, and deletes it from that device. Your choices for it are kept, so adding it back later puts things as they were.

### Updates

When a plugin you added has a new version, Settings' ring in the navigation shows a number, Plugins' row says how many, and **Updates** lists each one with what is new and **Update**. **Update all** updates every one that cannot do anything more than before. An update that can do more asks first, *Update Trips?*, listing only what it can now do. Updates are never put in without you, and an update keeps a plugin on or off as you had it.

A plugin withdrawn from the Marketplace switches itself off, and the app tells you; its page gives the reason and offers **Remove**.

### What you are told before adding one

Adding a plugin from another developer brings up a sheet that says everything it can do. That sheet is made by the app from the plugin's own file, not written by the developer and not supplied by any server, so it cannot be dressed up. For a bill-sorting plugin, it might read: *Reads texts from numbers not in your contacts. Sorts texts into its own tabs and kinds. Can mark texts as read. Can't reach the internet. It adds: a Bills tab in the list…* and so on. The same lines are on its page under **What it reads and keeps**.

Such plugins only ever see texts from numbers not in your contacts, on the one device they are added on. Never your contacts' texts, never group texts, never encrypted texts, never your own messages, never chats on other networks, never circles and spaces. While Uplink cannot read your contacts at all, they see nothing, because a stranger could not then be told from a friend. They never act on a text with a sign-in code in it. And they cannot reach the internet: a button you press can open the plugin's own web page in your browser, or copy words to your clipboard, and that is all.

Built-in plugins sort first. A text that Codes, Spam filter or a kind of Kinds of text takes stays theirs. If you want a developer's plugin to have your bills or parcels, switch off that kind in **Kinds of text**.

Plugins from other developers are not on iPhone, because the App Store's rules do not allow apps to add other developers' features.

### For a whole circle

Built-in plugins marked as circle plugins can be turned on for everyone in a circle by whoever may change it, in **Circle settings › Plugins**. Every member then has them in that circle's spaces without adding anything. Some (Notion and Spotify) work only this way. Plugins from other developers are for one device and cannot be turned on for a circle.

<figure>
<m-screen title="Plugins" back caption="Circle settings › Plugins.">
<m-section title="For everyone in the circle">
<m-row icon="circle-dot" hue="coral" label="Record call" switch="on"/>
<m-row icon="type" hue="blue" label="Live captions" switch="off" tap/>
<m-row icon="film" hue="purple" label="Watch together" switch="on"/>
<m-row icon="audio-lines" hue="green" label="Spotify" switch="off"/>
</m-section>
</m-screen>
<figcaption>Turned on in Circle settings, a plugin works for every member in that circle's spaces.</figcaption>
</figure>

## The built-in plugins at a glance

| Plugin | What it does | Starts |
|---|---|---|
| Codes | Sign-in codes in their own tab | On |
| Spam filter | Spam in its own tab | On |
| Kinds of text | Strangers' texts sorted by kind, with a filter | On |
| Unknown numbers | What an unknown number likely is | On |
| Quiet hours | Strangers silent at night | On |
| Link previews | Links as cards | On |
| Quick actions | Buttons for dates, addresses, tracking numbers | On |
| Replies | Suggested replies and reminders | On |
| Cleaner | Delete conversations by kind | On |
| Translate | Texts translated on your phone | Off |
| Performance | What the app is using, in a row at the top | Off |
| Human check | Strangers on chosen networks answer a question first | Off |
| Game activity | What you are playing, beside your name | Off |
| Music activity | What you are listening to, beside your name | Off |
| Wallet | Send and request coins in a chat | Off |
| Record call, Scribe, Live captions, Watch together, Soundboard, Auto leveler | Call tools (previous chapter) | Off; circle too |
| Voice changer | Voice messages in another voice | Off |
| Notion | Notion links opened out | Circle only |
| Spotify | Music in a call | Circle only |

Your other chat networks (WhatsApp, Matrix, Microsoft Teams, Google Chat, Messenger, Instagram, Discord, X and Slack) are listed in the Marketplace as plugins too, each with **Add**. Adding one is the same as switching it on in **Settings › Connections**, and removing it signs you out. Telegram and Signal are the app's own connections and are not listed there.

The rest of this chapter goes through each plugin not already covered in the chapter on call tools.

## The plugins that tidy your texts

The first nine plugins in the table above exist because of one problem: a phone number is something anyone can text, and on most phones the result is a single list where your mother, your bank, a parcel company, a political campaign and a scammer all sit together. These plugins work only on texts (SMS and picture messages), and almost all of them only on texts from numbers not in your contacts. They are on from the start because they make the list readable the moment you install the app. All of them decide on your phone; none sends your texts anywhere.

### Codes

Codes moves sign-in codes, the *your code is 482913* texts, out of your conversations into a **Codes** tab of their own, newest first. Tap one to copy it. A code's notification has a **Copy** button too, so you often never open the app at all.

<figure>
<m-screen title="Messages">
<m-tabs items="Messages|Codes|Spam" active="Codes"/>
<m-row-raw><span class="m-avatar" data-hue="blue">CB</span><span class="m-txt"><b>482 913</b><small>Coinbase · 2 min</small></span><m-btn kind="secondary" icon="copy" tap>Copy</m-btn></m-row-raw>
<m-row-raw><span class="m-avatar" data-hue="orange">DI</span><span class="m-txt"><b>771 204</b><small>Discover · 1 h</small></span><m-btn kind="secondary" icon="copy">Copy</m-btn></m-row-raw>
</m-screen>
<figcaption>The Codes tab, newest first, each code a tap away from your clipboard.</figcaption>
</figure>

What counts as a code: four to eight digits in a text that speaks of a code, a PIN, a password or signing in, from a number not in your contacts. A friend's *the door code is 4417* stays a conversation. Telegram's own sign-in codes go to the Codes tab as well. Press and hold a conversation for **Move to Codes** or **Keep in Messages** when it guesses wrong.

If you use Ghost Keyboard on your phone, **Settings › Ghost Keyboard** can offer it your codes, so the newest is a tap away as you type.

### Spam filter

The spam filter moves texts that look like spam, from numbers not in your contacts, into a **Spam** tab. Nothing is deleted and nothing is blocked: a conversation in Spam opens like any other. **Not spam** on a conversation puts it back in Messages for good, and **Move to Spam** sends any conversation there.

On its page you can switch off any of the **Signs to look for** that catches texts you want. **Go easy on sign-in codes and short codes** makes real codes and company numbers need one sign more. **Where it looks** extends it to group chats with strangers, and to Signal and Telegram chats from people you have not added.

### Kinds of text

Kinds of text sorts texts from numbers not in your contacts by what they are about: deliveries and tracking, food delivery, appointments, payment reminders, notifications and receipts, sales and solicitors, political texts, debt collectors, and likely scams. A filter beside the list's tabs shows or hides each kind in Messages. Tick the kinds you want to see; some, like political texts and debt collectors, start hidden. **All** at the top ticks or unticks every kind.

<figure>
<m-screen>
<m-menu title="Show in Messages">
<m-item icon="list-filter">All</m-item>
<m-item icon="check">Personal &amp; other</m-item>
<m-item icon="check">Deliveries &amp; tracking</m-item>
<m-item icon="minus" tap>Political</m-item>
</m-menu>
</m-screen>
<figcaption>The filter beside the tabs: tick the kinds of text you want to see in Messages.</figcaption>
</figure>

What the filter hides is said at the foot of the list, with a way to see it, so nothing disappears quietly. **Not …** on a conversation (Not political, say) puts it back in Messages for good.

Its page has **How strict** (how many signs it takes), **Kinds** (switch one off to stop sorting into it), **Your own words** (words that sort a stranger's text into a kind), and **Spam before shown kinds**, which keeps a fake *your parcel is held, pay the fee* in Spam rather than in Deliveries.

A hidden kind also stays silent. A text in a kind you hide, or in Spam while Spam is hidden, still arrives and is kept, but its notification is never made, even with the app closed.

### Unknown numbers

Unknown numbers puts a line at the top of a conversation with someone not in your contacts, saying what they likely are (*Not in your contacts · Looks like a delivery company*), with **Save**, **Block** and **Not now**. It is guessed from the number and the words, on your phone.

### Quiet hours

Quiet hours keeps strangers silent at night, and makes sure spam, political texts, debt collectors and sales never make a sound. Its switches: silence those kinds always; quiet from 10 PM to 7 AM for anyone not in your contacts; and, if you want, **Everyone, in those hours**, which quiets your contacts too unless they write words like *urgent*, *emergency* or *call me*. A quiet text is still shown, on its own notification channel; it just does not buzz.

### Link previews

Link previews shows a link in a message as a card, with its picture, its title and who made it. **Previews for every site** is on by default; off, only links to well-known media sites (YouTube, Spotify, SoundCloud, Vimeo, TikTok, X, Reddit and the like) get a card.

The interesting question is who fetches the preview. Your device does not visit the site. Your relay asks the site about the link and fetches its picture, giving it the link and nothing else, so the site sees the relay's address and never yours. The relay keeps strict limits on this: public addresses only, ordinary web ports, small pages and pictures, a rate limit, and nothing logged. A relay that cannot do this gives no preview, rather than your device fetching it directly.

### Quick actions

Quick actions puts a button under a message for things in it:

| Button | For |
|---|---|
| Add to calendar | A day or time: *Friday at 7*, *tomorrow 9:30am*, *Nov 20*. The calendar opens with it filled in. |
| Open in Maps | A street address. |
| Track | A UPS, USPS or FedEx tracking number: the carrier's page for it. |
| Call and Copy | A phone number or a code. |

All found in the message's words, on your phone.

### Replies

Replies offers three short replies over the composer when a text waits for an answer: *Are you still coming tonight?* brings up *Yes, see you there*, *Running late*, *Can't make it*. A message's menu has **Remind me**: pick when, and you are reminded to follow up. After you send something that promises a thing (*I'll send it tomorrow*), it offers a reminder by itself.

Its third switch, **Smarter replies and summaries**, uses a small AI model on the device where there is one: Smart Reply and Gemini Nano on Android, Apple Intelligence on a Mac or iPhone running the 26 releases. Then replies read the conversation rather than only the last line, a tap over the composer sums up a burst of messages you missed, and unread conversations can show a summary in the list. Windows, Linux and the browser have no such model, so they get the simpler replies. Either way, nothing is sent anywhere.

### Cleaner

Cleaner deletes conversations in bulk, by kind: spam, codes, sales, deliveries and the rest. Press the brush in the list's header, tick kinds, and **Delete**. It deletes whole conversations from the phone, for every app that reads them. Archived conversations are left alone.

## Translate

Translate reads messages in other languages for you. The translation is in the bubble, with the words as they were sent in a dimmed card above; tap the card to swap the two. A message's menu has **Translate** and **Copy translation**.

It works on texts, Telegram, Signal and space chats. Only messages that came to you are translated, never your own, and only ones with enough words to tell their language. On a paired computer, your phone does the translating.

It starts off because it downloads language models, about 30 MB each, once, the first time a message needs one. Its page has **Translate texts as they come** (off, you choose Translate from a message's menu instead), **Get languages on Wi-Fi only**, **Your language**, and **Languages you also read**, which are left as they are. Translation is on-device; nothing is sent to a translation service. With Live captions added too, call captions are translated the same way.

## Performance

Performance is a tool for looking into the app, not something to leave on. It puts a small row across the top of the window: how much of a processor core the whole app used over the last two seconds, the memory it holds, how many frames a second it is drawing (zero when nothing on screen changes, as it should be), how many *spikes* there have been, and a little graph of the last three minutes.

A spike is half a core or more of processor, a frame that took a tenth of a second or more, or the app held up for three tenths of a second or more. **Log** reads the log and **Copy** puts it on the clipboard: a line per spike and one a minute summing up. It keeps reading while the app is in the background, more slowly, so the way to find out what Uplink does to your battery is to add Performance, use the phone for an hour, then copy the log and send it in with Share feedback. The log keeps the last 500 lines and is gone when the app closes. Windows and the browser do not tell an app its processor use, so there the row shows a dash for it.

## Notion

Notion opens a Notion link out under its message in a circle's spaces: a page as its icon, title, status and first lines; a database as a board, its rows under the columns of its status. One person sets it up for the circle, and everyone in it sees the cards with nothing to set up.

1. In Notion, open **Settings › Connections › Develop or manage integrations** and make an internal integration. Leave only **Read content** on. Copy its secret, which starts with *ntn_*.
2. On each page or database the circle should see, open **••• › Connections** and add the integration. It can read those pages and the pages inside them, and nothing else.
3. In Uplink, open **Circle settings › Plugins › Notion › Notion token** and paste it. You need *Change the circle* to do this.

Up to three Notion links in one message are opened out, and what was read is shown again for five minutes before Notion is asked again. Each member's device asks Notion itself; the relay is never involved.

That design has a consequence you should understand before setting it up. The token is kept in the circle's own signed page, which every member's device holds. So everyone in the circle, and anyone given its invite, holds the token and could read whatever the integration was shared, whether or not anyone ever linked to it. Share with the integration only what the whole circle may see, give it read access only, and to cut someone off after they leave, delete the integration in Notion and make a new one.

## Discord servers

You can link a Discord server so that its voice channels appear in Uplink as a group of spaces, with who is in each. Press one and you are in that Discord channel from Uplink: Uplink's bot joins it and carries the sound and the chat both ways.

1. Press **New** at the foot of the navigation, then **Add a Discord server**.
2. Press **Add the bot to your server**; Discord opens, and someone who can manage the server picks it and authorises the bot. Skip this if the bot is already there.
3. In any channel of the server, type **/ghost link**. The bot answers with a six-character code only you can see. It works once, for 10 minutes.
4. Back in Uplink, type the code and press **Link the server**.

People in Discord see the bot speak as *Uplink · your name*; messages in the space go to the channel's chat and theirs come back. **/ghost status** says how many Uplink links the server has, and **/ghost unlink** removes them all. The bot sees what any member of a voice channel sees. The link itself is a token kept on your device only.

## Human check

Human check is for the networks where strangers find you: Telegram, WhatsApp, Discord, X and the rest. On the networks you choose, a first message from someone new is held back, out of Messages and without a notification, until they answer a small question.

When such a message arrives, Human check sends one reply in that chat, saying it is an automatic check from your app, with a question: a small sum in words, a word to pick out of a sentence, or a riddle. A right answer lets the chat into Messages, and from then on it is a chat like any other. A wrong answer gets one more try; a second wrong one leaves it held, with nothing more sent. A **Held** row over Messages lists everyone waiting, where you can let a chat in without asking anything more, or block it. Writing in a held chat yourself lets it in too.

<figure>
<m-screen title="Messages">
<m-row icon="user-check" hue="amber" label="Held" hint="2 waiting to answer a question" chev tap/>
<m-convo name="Maya Chen" preview="See you at eight" time="9:41"/>
<m-convo name="Book Club" preview="Jo: chapter 4 tonight?" time="9:12"/>
</m-screen>
<figcaption>A Held row over Messages lists first messages still waiting for an answer.</figcaption>
</figure>

It never holds a chat that was already there when you switched the network on, your contacts on that network, a chat you have written in, the network's own account, or bots (sign-in codes come from those). Groups are left alone unless you switch on **Groups too**. Each network is off until you choose it. The question is made and judged on your device, and two devices on the same account ask the same question, so a stranger is never asked twice. It works on phones and computers alike.

## Game activity and Music activity

These two put what you are doing beside your name, the way some gaming chat apps do.

**Game activity** works on a Mac or a Windows PC. About every 30 seconds it looks for a running game among your programs: anything in Steam's, Epic's, GOG's, Xbox's, Riot's, Ubisoft's or EA's folders, the Mac's game category, a list the app knows, and anything you name in **Also games**. It ignores programs that only look like games, such as wallpaper engines, frame-rate tools, recording software and 3D editors. It shows the game's name and how long you have been playing. **Never show these games** keeps any by name private.

**Music activity** shows the song you are playing, with its artist and a moving progress bar (*00:42 ——— 02:46*), on your profile card, and *Listening to* in members lists. On Windows it reads any music player that appears in Windows' media controls (Spotify, Deezer, Apple Music, TIDAL and others, but not browsers or video players). On a Mac it reads the Spotify app only, which macOS asks you about once. Nothing shows while a song is paused or an ad is playing, and a game you are playing outranks music.

Both have the same two switches: **Tell friends** (friends by username see it on your profile) and **Tell spaces and circles** (people in a space you are in see it there). It is forgotten 12 minutes after your device last mentions it. Phones cannot see what else is running, so they say nothing of their own, but they do show what your friends are playing and hearing whether or not you added the plugins.

## Wallet

The Wallet plugin lets you send coins to a friend from your chat with them. It is off until added, because once used it reaches two outside services: WalletConnect's relay, and the blockchains' public servers (through your relay, so they do not learn your address).

Once added, a chat with a friend by username gains two lines in the composer's **+**: **Send coins** and **Share my wallet address**, and a wallet icon beside Stickers opens a drawer with your balances by network, what the two of you have sent each other, your friend's unpaid requests with **Pay**, and **Send**, **Request** and **My address**. Messages about money are drawn as cards: an ask for an address, an address, a payment (marked sent only once the chain shows it), and a request that is paid with one press and marked **Paid** afterwards.

It works with wallets you already have, connected over WalletConnect: MetaMask, Coinbase Wallet, Phantom, Trust Wallet, Rainbow, Ledger Live and others. It supports ETH and USDC on Ethereum, MON and USDC on Monad, ETH and USDC on Base, and SOL and USDC on Solana. USDC is always named with its network, because USDC on one chain sent to an address on another is lost; a **How to receive** page explains this. Your wallet asks you to approve every transfer, and a transfer once sent cannot be taken back by anyone.

There is also the **Uplink wallet**, made from your account's own recovery words, with nothing to install, which carries MON and Stardust on Monad's test network and signs for the VPN. It, and moving Stardust between the app and the chain, are covered in the chapter on the wallet, Stardust and the VPN.

## Claude in a circle

Claude is not in the Marketplace, but it plugs into a circle the same way: **Circle settings › Plugins › Claude**, set up by an owner or admin with an Anthropic API key that stays in that device's keychain. Members then write *@Claude* in a space and get an answer in a thread, from a member of its own with an AI tag. The chapter on blends and Claude explains it fully, including the permission **Ask Claude** that every role has by default, and the owner-only commands for fixing code from chat.

## Plugins and the App Store build

The iPhone build that goes through the App Store leaves some things out to keep to Apple's rules: plugins from other developers, Claude in circles, and anything to do with Stardust. The built-in plugins that make sense on an iPhone are there.
