# 8. Friends

A text goes through your phone company. A message to a friend doesn't. Friends are people you talk to over Uplink itself: messages go over the internet, sealed end to end on your device, and opened only on theirs. No texting plan is involved, so a friend's message reaches you on Wi-Fi with no signal, on a computer with no phone nearby, or on a tablet with no SIM at all.

Being friends is mutual. One of you asks, the other accepts, and from then on you have a conversation that carries everything Uplink can carry: words, pictures and files at full size, voice messages, calls, reactions, edits, replies, typing, read marks, Stardust and coins. This chapter is about becoming friends, what a friend's conversation can do, and how to be sure a friend is who they say they are.

## Becoming friends by username

Every account has a username. You pick it the first time you open Uplink, and it's how people find you. To add a friend by theirs:

1. Open **Contacts** in the rail and tap **Add a friend**, beside the search.
2. Type their username. It's looked up as you type, and if it exists, their name and picture appear with **Add**.
3. Tap **Add**. Your request waits under **Waiting for them** in your Contacts; tap it there to **Take it back**.

<figure>
<m-screen title="Add a friend" back>
  <m-field label="Their username" value="@maya"/>
  <m-row-raw><span class="m-avatar" data-hue="rose">MC</span><span class="m-txt"><b>Maya Chen</b><small>On Uplink</small></span><m-btn kind="primary" icon="user-plus" tap>Add</m-btn></m-row-raw>
</m-screen>
<figcaption>Contacts › Add a friend: the username is looked up as you type.</figcaption>
</figure>

On their side, your request appears at the top of their Contacts with **Accept** and **Decline**. If you both ask each other, you become friends at once.

<figure>
<m-screen title="Contacts">
  <m-section title="Friend request">
    <m-row-raw><span class="m-avatar" data-hue="blue">AL</span><span class="m-txt"><b>Alex</b><small>@alex</small></span><m-btn kind="secondary">Decline</m-btn><m-btn kind="primary" tap>Accept</m-btn></m-row-raw>
  </m-section>
</m-screen>
<figcaption>A request waiting at the top of Contacts.</figcaption>
</figure>

Friends are listed in Contacts under **On Uplink**. Tap one to write to them. To end a friendship, open your chat's settings or their card and remove them. Either of you can do it, and it ends for both.

> **Tip.** Before you send requests, add your name and picture in **Settings › Me › Profile**, so people recognise you when your request arrives. A request from a username they don't know, with no picture, is easy to decline.


### Your add-me link

Typing a username isn't always convenient, so every account has an **add-me link** and the same link as a QR code, in **Settings › Me**. Send the link to someone, or let them scan the code with their phone, and it opens Uplink on your profile with a button to add you. It's the quickest way to become friends with someone sitting next to you.

### Friends on other relays

Uplink's messages travel through relays: servers that pass sealed messages between devices. Uplink runs twenty of its own around the world, and since 0.13.24 they act as one network. A friend on any of them is just a friend with a plain name, and everything works between you: pictures, files, calls, presence, Stardust and invites. Your phone may be on the London relay while your friend's is on Tokyo's, and neither of you will notice.

Some people run their own relay instead, or use a community one. You can still be friends with someone there: type their username with their relay after it, such as `@maya@relay.example`. Your messages reach them, but some things don't cross to a relay outside Uplink's network, such as calls, presence and Stardust. The chapter on relays and routes says exactly what crosses.

## Friends by number

Someone you already text, who also has Uplink, can become a friend by number. Their number is what proves who they are, so there's no username to look up.

1. Turn on encryption with them in your text conversation (its settings, then **Encryption**). This exchanges keys by text, which proves each number to the other phone.
2. The conversation then offers **Add friend**. Tap it, and they're asked as they would be for a username.

From then on your messages to them go over the internet instead of as texts, sealed the same way. If at some moment no internet route is up, say your phone has no data, a message goes as the encrypted text it would have been, so it still gets there.

## Being found

People who already know you on another network or by your number can find you on Uplink, if you let them. In **Settings › Me**:

- **Verify your number.** A verified number lets people who have it in their contacts see that you're on Uplink. It also adds a small verified mark beside your name.
- **Link your other accounts.** Discord, X, Telegram and other accounts can be linked to your profile, so friends there can find you here.
- **Tell friends I'm here.** With this on, people whose contacts include you are told you've joined.

The other side of that is **Settings › Me › Friends joining**. Add the usernames or handles of people you'd like to know about, and Uplink tells you when they join. It's useful when you've persuaded someone to try it and want to say hello when they arrive.

## Being seen: presence and status

Friends see each other's presence: a small dot on your picture that says whether you're around. You choose what it says in **Settings › Me**, under **Show me as**:

| Choice | What friends see |
|---|---|
| **Online** | A coloured dot while Uplink is open on any of your devices |
| **Away** | A grey dot ringed in the page's colour, so friends know you may be slow to answer |
| **Busy** | A dot that says not to expect an answer now |
| **Invisible** | Nothing: you look offline, though messages still reach you |

Presence is sent only to friends and to members of circles you share, never to strangers. Like typing, it isn't stored: it's passed along while you're connected, and forgotten when you're not. A friend on a relay outside Uplink's network doesn't see it.

Your profile carries the rest of what friends see about you: your name and picture, a status line, a banner, and whatever you wear from the shop, such as a nameplate behind your name or a border round your picture. The chapter on your profile covers these. Two optional activity plugins can add the game you're playing or the song you're listening to beside your name, each with switches for whether friends, circles or both are told.

## Calling a friend

The phone and camera buttons in a friend's conversation start a voice or video call. Every device they're signed in on rings, with **Accept** and **Decline**, and the call is answered on whichever device they pick up. A call with a friend can go directly between your two devices once it's set up, which is faster, but never reveals your address to anyone who isn't your friend. With **Mask my IP address** on, even friends' calls go through the relay. The part on calls covers everything a call can do.

## Groups of friends

**New › New group** makes a group from your friends. It isn't a group text. Messages go over Uplink, sealed for each member, and the group has a name, members and admins. Each group comes with a space of its own for calls, so a group of friends can talk as well as write. Admins can add and remove people and change the name; anyone can leave.

A group of friends is a lighter thing than a circle. It has no sidebar of spaces, no roles beyond admin, and no invite links. When a group grows into a community with several topics, make it a circle instead (Part Three).

## What a friend's conversation carries

A friend's conversation looks like any other, but it carries much more than a text can.

| Thing | How it travels |
|---|---|
| Words, replies, reactions, edits, deletions | Sealed end to end, to every device of theirs |
| Pictures and files | Sealed end to end, at full size, up to five at a time from **+ › Photos** or **+ › Files** |
| Voice messages | Sealed, at full quality |
| Calls, voice and video | Set up sealed; sound and picture sealed by the call itself |
| Typing | Sent only while they're online, never stored |
| Read marks | Sent to them and to your own other devices |
| Stardust | Sent through the relay, which keeps the count |
| Coins | Sent by your wallet, on a blockchain, with a card in the chat |

Messages reach every device a friend is signed in on, and copies of what you send reach your own other devices, so a conversation is the same on your phone and your computer. If a friend is away, offline or with their phone off, the relay keeps their messages for up to 30 days and hands them over when they come back. In that time a device keeps each key it needs for 38 days, so even a message held for a month can still be opened.

Since 0.13.18, messages between friends are sealed with post-quantum encryption by default, so they stay sealed even against a future quantum computer. The chapter on how messages are sealed explains this, and what it costs.

On an Android phone with Uplink closed, a friend's message still arrives as a full notification: their name, their picture, every unread line, and **Reply**, **Mark as read** and **Mute** buttons. A reply typed into the notification is sent without opening the app. Chapter 10 covers notifications.

## Safety numbers

Encryption is only as good as your certainty about whose key you're using. If someone could slip their own key in place of your friend's, they could read your messages and pass them on, and neither of you would notice. A **safety number** is how you rule that out.

Open your conversation with a friend, then its settings, then **Safety number**. You'll see 60 digits in twelve groups of five, and a QR code. The number is worked out from both your keys together, so your friend sees exactly the same number on their side. If the numbers match, nobody is in between.

<figure>
<m-screen title="Safety number with Maya" back>
  <m-p><code>48213 77102 39914 60028 11573 90246 31877 05519 66240 18832 74091 52263</code></m-p>
  <m-qr/>
  <m-btn kind="primary" tap>They match: mark as verified</m-btn>
</m-screen>
<figcaption>Sixty digits and a code: the same on both phones when nobody is in between.</figcaption>
</figure>

There are two ways to compare:

- **In person, or on a call.** Read the groups to each other. It takes about a minute. The groups read left to right even in right-to-left languages, so you're both reading the same order.
- **By scanning.** On Android, scan the code on your friend's phone. A match is checked for you.

When they match, mark the friend as **verified**. If their key ever changes, the mark goes away and the conversation says so, and you can compare again.

Most people never compare safety numbers, and for everyday chat that's reasonable. It matters when the conversation does: when you're talking about something sensitive, or when you have reason to think someone might try to get in between.

> **Note.** Safety numbers for friends by username came in 0.13.25. Encrypted texts with someone by number have their own safety number of 30 digits, in the conversation's Encryption page. A computer that only shows its paired phone's friends doesn't show safety numbers; compare on the phone.

### A friend's new device

When a friend signs in on a new device, their conversation says so: "*Maya's account has a new device*", with **Press to compare the safety number** where there is one. A new phone or a new laptop is normal, and most of the time that's all it is. The line is there so that if your friend hasn't got a new device, you'll notice.

<figure>
<m-screen title="Maya Chen" back>
  <m-bubble from="them" time="9:02">Morning! New laptop is set up.</m-bubble>
  <m-banner><b>Maya's account has a new device.</b> Press to compare the safety number.</m-banner>
</m-screen>
<figcaption>A line in the conversation when a friend's account gains a device.</figcaption>
</figure>

To avoid crying wolf, the notice stays quiet for a friend's first day on Uplink, after a restore, and for friends on old versions, and several new devices within a day are folded into one line.

Your own devices are watched the same way. A device that holds your recovery words checks every 30 minutes that the devices it hears from are on your account's list. One that isn't, and has been active for six hours or more, raises a warning: a notification on Android, a row in **Settings › Me**, and a **Not on your list** section on the devices page, with **It's mine** to clear it. If it isn't yours, the chapter on security covers starting over with new keys.

## Vouching

A friend can vouch that your account is really you, for a year. It's a signed statement, made from their account, that they know you. Your profile then shows that friend's vouch to people who have that friend too. Each person counts only vouches by their own friends, never a count of everyone, so vouches can't be farmed by strangers.

Vouches are on your profile card. **Show friends who vouches for me** in **Settings › Me** decides whether friends see them at all.

## Stardust and coins

Two things in a friend's **+** menu move value from you to them.

**Send Stardust.** Stardust is Uplink's own points (the part on Stardust covers what they are and where they come from). In a friend's chat, **+ › Send Stardust** sends up to 100 at a time, with a note of up to 80 characters. You confirm before it goes. It shows as a card in the chat, drawn as sent only once the relay agrees it went through. A friend on an older version sees a plain line such as "I sent you 20 stardust".

<figure>
<m-screen>
  <m-menu title="Send to Maya">
    <m-item icon="image">Photos</m-item>
    <m-item icon="file">Files</m-item>
    <m-item icon="sparkles" tap>Send Stardust</m-item>
    <m-item icon="wallet">Send coins</m-item>
    <m-item icon="wallet">Share my wallet address</m-item>
  </m-menu>
</m-screen>
<figcaption>The + menu in a friend's chat, with Stardust and coins beside photos and files.</figcaption>
</figure>

**Send coins.** With the Wallet plugin added, **+ › Send coins** sends cryptocurrency such as ETH, USDC, MON or SOL from your wallet, and **Share my wallet address** sends your address. A wallet drawer beside the composer shows your balances, what you've sent each other, and **Send**, **Request** and **My address**. Every transfer is approved in your wallet before it goes. The chapter on the wallet covers this fully.

## Notes to self

At the top of your conversations list is a chat with yourself. Many people use a chat with themselves as a scratchpad: a link to read later, a shopping list, a picture to find again. From 0.13.9 Uplink gave this a proper place as **Notes to self**, a conversation that was the same on every device.

From 0.13.43 it's **Notes**: a single Markdown note in a proper editor, synced line by line between your devices. The first time you open Notes, everything from the old conversation is folded into it, and the old conversation is kept behind **Earlier notes** in its header, read-only. Chapter 10 covers Notes.

## In short

- Friends talk over Uplink, sealed end to end, with no texting plan.
- Add by username in Contacts, by your add-me link or QR code, or by number after turning on encryption.
- Friends on Uplink's twenty relays are one network; friends on other relays get messages but not everything.
- Groups of friends are lighter than circles, each with a space for calls.
- Compare the 60-digit safety number when it matters; watch for new-device notices.
- Vouches, Stardust and coins all live in a friend's conversation.
