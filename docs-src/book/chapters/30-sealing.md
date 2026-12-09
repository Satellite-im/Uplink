# 23. How your messages are sealed

When you send a message to a friend on Uplink, it leaves your device already sealed. It crosses the internet, passes through a relay, may wait there for days, and is opened only on your friend's devices. Nobody in between can read it: not the relay, not whoever runs it, not someone who breaks into it, and not someone recording the traffic.

That is what "end to end" means, and it is the foundation of everything in this chapter. But "sealed end to end" on its own leaves important questions open. Sealed with what? What if the key leaks? What about a group? What if a device is stolen? This chapter takes those questions one at a time.

## A short vocabulary

A few words come up again and again:

- A **key** is a secret number that seals and opens. Uplink uses keys in pairs: a **public** half you can hand to anyone, and a **private** half that never leaves your device. Anyone with your public half can seal something that only your private half can open.
- **Sealing** here always means two things at once: the message is scrambled so only the right key opens it, and it is stamped so any change in transit is detected and the message thrown away.
- A **device** is one install of Uplink: your phone, your laptop, a browser tab. One account can have several, and each has keys of its own.

## Where your keys come from

When you make an account, Uplink makes twelve **recovery words**. Everything about your account grows from those words. They make your account's own keys, the key your devices use to seal copies to each other, the key to My files, and your account's identity. Write them down and keep them somewhere safe: with them, someone can be you. Without them, and without a password, nobody can bring your account back, not even the Uplink team.

Your account also has an **identity key**, the one that proves to the relay and to everyone you talk to that a message really came from you. It signs things: your vouches, a circle's settings if you own it, the statements that bind a device to your account.

On top of these long-term keys, every device makes short-lived keys of its own, which never leave it and are never made from your words. Those are what give Uplink forward secrecy, described below.

Your account backup, kept by the relay so you can sign in somewhere new with your username and password, is sealed on your device with your password before it is sent. The relay keeps it without being able to open it, and never sees the password.

## Sealing a message to a friend

When you send a message to a friend, your device does roughly this:

1. It makes a fresh random key for this one message and seals the message with it, using AES-256-GCM, a standard, widely trusted cipher.
2. For each of your friend's devices, it seals that message key again, to the newest short-lived key that device has offered.
3. It does the same for each of your own other devices, so your laptop shows what you sent from your phone.
4. It sends one packet holding the sealed message and the sealed copies of its key.

Each device of your friend finds the entry meant for it, opens the message key with its own short-lived key, and opens the message. If your friend has a phone, a laptop and a tablet, each gets its own entry, and each can open the message without the others.

This "per device" sealing is why a new device doesn't see what was sent before it existed, unless one of your other devices catches it up. It is also why a friend's new device is worth knowing about, as we will see.

### Who it really came from

How does your friend's device know the message came from you and not from someone pretending? The sealing of each copy mixes in a key that only the two of you can work out, from your two accounts' identity keys. A stranger, or the relay, cannot make a packet that opens as yours. A packet that has been altered in any way fails to open and is dropped.

## Forward secrecy: why a leak tomorrow doesn't open today

Suppose someone records every packet you send for a year, and then one day gets your recovery words. Could they go back and open everything?

With Uplink, no. This property is called **forward secrecy**, and it comes from the short-lived keys.

Each of your devices makes a new short-lived key, called a **prekey**, every **6 hours** while you are talking. It is random, kept in the device's secret store (the iPhone's or Mac's Keychain, Android's protected vault), never put in your account backup, and impossible to work out from your recovery words. Your devices offer their newest prekey inside every message they send, so friends always have a fresh one to seal to.

The private half of each prekey is deleted **38 days** after it was made. That number is not arbitrary: it is the 7 days in which friends may still seal to it, plus the 30 days the relay may hold a message for someone who is away, plus a day of margin. Once a prekey is gone, nothing sealed to it can ever be opened again, by anyone, with anything. The recovery words don't help, because the prekey was never made from them.

So the recorder with your words, a year later, holds a pile of packets whose keys no longer exist.

The 6-hour cycle also limits a different kind of theft. If someone copies everything on your device at one moment, they hold the prekeys of the last few weeks and can open what was sent to those. But within about 6 hours of you talking again, your device has moved to a new prekey they don't have, and new messages are closed to them. (Before December 2026 the cycle was a day. It was shortened because a copier's window matters.)

> **Note.** Forward secrecy protects messages in transit. It does not protect the history saved on your device: whoever has your unlocked phone can scroll back through your conversations. That is what the app lock in the next chapter is for.

## Post-quantum encryption

The keys that seal your messages today are agreed using elliptic curves (P-256, if you want the name). Nobody can break them today. But a large enough quantum computer, if one is ever built, could work out keys like these from their public halves. Someone could record your messages now and open them in fifteen years. For most conversations that doesn't matter. For some, it does.

**Post-quantum encryption** closes that door. Alongside P-256, Uplink uses **ML-KEM-768**, the United States' standard for post-quantum key agreement (FIPS 203). Every message key is then agreed both ways at once, and opening a message needs both. That design is deliberate: if ML-KEM ever turned out to have a flaw (it is new), P-256 still protects the message exactly as it does now. You lose nothing by having both.

### On by default

From 0.13.18, post-quantum is on for everyone unless they choose otherwise. It is the first switch in **Settings › Security**. Pressing the row itself (not the switch) opens **Encryption method**, which sets the two choices side by side, **Standard** and **Post-quantum**, with what each costs. A device that someone deliberately set to Standard in 0.13.17, when post-quantum was first offered and off by default, stays Standard.

A few rules decide when it is used:

- **Either of you is enough.** Messages between you and a friend are post-quantum if either of you has it on, in both directions. So choosing Standard only saves data with friends who also chose Standard.
- **Every device must understand it.** It is used with a friend once all their devices have a version that can open it (0.13.17 or newer). Until then messages go the standard way, and nothing is lost.
- **One of your devices on post-quantum covers all of them.**

<figure>
<m-screen title="Encryption method" back>
  <m-tabs items="Standard|Post-quantum" active="Post-quantum" tap="Post-quantum"/>
  <m-section title="Post-quantum"><m-row icon="atom" hue="purple" label="ML-KEM-768 beside P-256" hint="Stays sealed even against a quantum computer"/><m-row icon="arrow-up" hue="purple" label="About 1.1 KB more" hint="For each device a message is sealed for"/></m-section>
</m-screen>
<figcaption>Encryption method, opened from Settings › Security: post-quantum is on unless you choose Standard.</figcaption>
</figure>

### What it costs

Only with friends it is in use with, and only in data, not in speed:

| Cost | How much |
|---|---|
| Bigger messages | about 1.1 KB more for each device a message is sealed for. A short text to a friend with a phone and a computer grows from about 0.5 KB to 2.7 KB, still far below the 60 KB the relay will carry. |
| Keys offered | a new post-quantum key travels with the prekeys, re-offered a few times a day per friend, about 6 KB a day. |
| Time | a few more milliseconds per device to seal and open, done in the background, so nothing feels slower. |

For a hundred messages a day with one friend, that is a couple of hundred kilobytes a day more. On a phone plan it is invisible.

### What it covers

- **Covered:** messages with friends and groups of friends, friend requests, the setting up of calls, the copies your devices send each other, and (since 0.13.25) the handing out of circles' keys, which means a circle's chat, its call setup and its files.
- **Not yet:** the live sound and picture of calls, which are sealed by the call itself using DTLS-SRTP, the standard for calls on the web; and texts that go over SMS or LoRa radio, where every byte counts.
- **Who you are** is still proven with P-256. That proof can't open old messages, and no quantum computer exists today to forge it in real time.

## Circles: a key the members share

A circle can have hundreds or thousands of members. Sealing every message separately for each of their devices would be slow and huge. So a circle works differently: its members share a **circle key**, and messages, polls, call setup and files in the circle are sealed with that.

The interesting part is how that key changes.

### A new key when someone is removed

When an owner or admin **bans** or **removes** someone, an owner's or admin's device makes a new circle key and hands it to every device still in the circle, each sealed to that device's own key. The person removed is not handed it. From then on, what is said can't be read by them, even with an old or altered copy of the app. What was said before, they may have kept; nothing can take that back.

### A new key each week

Even without anyone being removed, a circle renews its key. Once the newest key is a week old and something has been said under it, the device of an owner or admin who is online makes a new one. Very large circles renew less often, because handing a key to every device takes time and data: weekly up to 1,000 member devices, every two weeks up to 10,000, and every 30 days beyond that.

Why bother? Because of copied devices again. Each of your devices also keeps a circle **inbox**, a mailbox its new circle keys are delivered to, and it renews that inbox every week too. Together, these mean that a copy someone took of a member's device stops being able to read the circle within about two weeks at most, without anyone having to notice the theft.

Owners and admins can also renew a key at once: **Circle settings › Overview › Encryption › Renew this circle's key**. The app says "Making a new key…" and then confirms. Old messages stay readable to members. Use it after someone leaves on bad terms, or whenever you want to be sure.

<figure>
<m-screen title="Overview" back>
  <m-section title="Encryption" foot="A new key each week. Old messages stay readable."><m-row icon="key-round" hue="purple" label="Renew this circle's key" hint="Make a new key now" chev tap/></m-section>
</m-screen>
<figcaption>Circle settings › Overview: owners and admins can give the circle a new key at once.</figcaption>
</figure>

Since 0.13.25 new circle keys are handed over with post-quantum protection as well, except to devices on older builds or set to Standard, and in circles above 2,000 member devices, where the larger boxes would cost too much.

### Files in a circle

A circle's Files space seals each file under its own random key. Since 0.13.25 the list of files, including each file's key and its thumbnail, is sealed under the circle's newest key. So someone removed from a circle can't open files added after they left. While a device is waiting for a new key it may briefly show "Waiting for keys…".

> **Note.** Members on builds from before 0.13.23 don't see newly added files once a circle has started renewing keys. Updating fixes it.

## Encrypted texts over SMS

Texts sent through your carrier are plain words: the carrier, and anyone with access to its systems, can read them. Uplink can seal them too, with one person at a time, as long as they also use Uplink on Android.

In your conversation with them, open its settings (the cog, or their name) and choose **Encryption**, then **Send my key**. That sends them one text carrying your key. They see it arrive and press **Turn on**. From then on your texts with them are sealed and show a lock, whatever carries them.

Uplink finds out who else has it by sending an invisible hello in a text. If you'd rather it didn't, switch that off in **Settings › Security › Encrypted texts**.

<figure>
<m-screen title="Encryption" back>
  <m-p>Encrypt your texts with Maya so only your two phones can read them. They need Uplink too.</m-p>
  <m-btn kind="primary" icon="key-round" tap>Send my key</m-btn>
</m-screen>
<figcaption>Sealing texts with one person starts with a single text carrying your key.</figcaption>
</figure>

What this covers is your texts with that one person. Group texts aren't sealed, and nor are pictures and voice messages sent as picture messages (MMS). Your carrier still sees who you text and when; only the words are hidden.

If their texts start arriving unsealed (they removed Uplink, perhaps), the app warns you and offers to turn encryption off. You can turn it off yourself from the same page.

### The 30-digit safety number

How do you know the key that arrived is really theirs, and not one someone in the middle swapped in? Compare **safety numbers**. Both phones show the same 30 digits, in six groups of five. Hold them side by side, or read them out on a call. If they match, press **They match: mark as verified**. If their key ever changes (a new phone, or someone else), the app tells you, and the verified mark goes.

## Safety numbers with friends

Friends on Uplink (by username, not by text) have a safety number too, longer because it covers more: **60 digits**, in twelve groups of five. Open your conversation with a friend, its settings, then **Safety number**.

The number is worked out from both of your identity keys, so it is the same on both sides, and different for every pair of people. Compare it in person or on a call. On Android you can also scan the other person's code: a QR code of the number shown under it. A match marks the friend as verified at once. Otherwise mark it by hand once you have compared.

The digits always read left to right, even in Arabic or Hebrew, so two people using the app in different languages can still compare them group by group.

<figure>
<m-screen title="Safety number with Maya" back>
  <m-p><code>48213 77102 39914 60028 11573 90246</code></m-p>
  <m-p><code>05817 66231 90472 18853 27740 61395</code></m-p>
  <m-qr/>
  <m-btn kind="secondary" icon="qr-code">Scan their code</m-btn>
  <m-btn kind="primary" tap>They match: mark as verified</m-btn>
</m-screen>
<figcaption>A friend's safety number: sixty digits and a code to scan, the same on both phones.</figcaption>
</figure>

If your friend's key changes, the verified mark is taken away, and you will want to compare again.

### When does this matter?

For most friends, never. The relay can't swap keys for messages it can't open, and the sealing already proves who a message came from. But there is one attack no software can rule out alone: someone who controls the relay could, at the moment you first add a friend, hand you a key of their own instead of your friend's and sit in the middle. Comparing safety numbers once, in person or by voice, rules that out for good. If you talk to someone about things that matter, do it once.

## A friend's new device

An account can have several devices, and a message is sealed to every one of them. So if someone copied your friend's account and signed it in on a device of their own, they would receive your messages too.

To make that visible, when a friend's account gains a device, their conversation says so: "{name}'s account has a new device." Where you have a safety number with them, the line offers **Press to compare the safety number**. It stays quiet for the first day after you become friends and after a restore, so a friend setting up does not trigger a wall of notices, and several new devices in one day fold into one line.

Most of the time it means exactly what it says: they got a new laptop. If they didn't, tell them.

<figure>
<m-screen title="Maya Chen" back>
  <m-bubble from="them" name="Maya">New laptop finally arrived</m-bubble>
  <m-banner><b>Maya's account has a new device.</b> Press to compare the safety number.</m-banner>
</m-screen>
<figcaption>When a friend's account gains a device, their conversation says so.</figcaption>
</figure>

## A device that isn't on your list

The same question in reverse: what if someone is using your account on a device you don't know about?

Your account keeps a list of its devices. Every 30 minutes, each of your devices that holds your recovery words compares that list with the devices it actually hears from on your account. If one it doesn't recognise has been active for six hours or more, it warns you:

- a notification on Android;
- a row in **Settings › Me**;
- a section **Not on your list** on your devices page, naming the device, with **It's mine** to clear it.

A computer paired with your phone, and devices you have marked as yours, are never flagged. If you don't recognise one, the next chapter explains what to do: removing a device, and if necessary starting over with new keys.

<figure>
<m-screen title="Your devices" back>
  <m-section title="Signed in on these devices"><m-row icon="smartphone" hue="blue" label="Pixel 9" hint="This device"/><m-row icon="laptop" hue="blue" label="MacBook Air" hint="Active now"/></m-section>
  <m-section title="Not on your list" foot="Using your account for 7 hours, but not one of your devices."><m-row icon="triangle-alert" hue="amber" label="Unknown device" hint="Last active 4 minutes ago" danger/></m-section>
  <m-btn kind="secondary" tap>It's mine</m-btn>
</m-screen>
<figcaption>A device using your account that isn't on your list is shown, with It's mine to clear it.</figcaption>
</figure>

## Your phone and your computer

A computer paired with your Android phone (to show your texts on the bigger screen) talks to the phone over its own link. Since 0.13.23 the two agree a fresh key every time they connect, so a recording of one session's traffic can't be opened with what was used in another.

## Calls

A call's sound and picture are sealed between the devices in it using DTLS-SRTP, the standard every browser uses for calls, with keys agreed fresh for each call. The setting up of a call (who is calling whom, and the details needed to connect) travels as an ordinary sealed message, post-quantum where that is on.

Calls go through the relay's call server by default. It passes the sealed sound and picture along without being able to open them. How calls protect your network address is covered in the next chapter.

## What isn't covered

It is as important to know where the seal stops:

- **Who talks to whom, and when.** The relay needs to know where to deliver a packet. It sees which devices talk, when and how much, though not what is said. The next chapter covers ways to hide your address from it.
- **Your device, unlocked.** Everything is stored readable on your device so you can read it. Anyone holding it unlocked can too. Use the app lock.
- **Ordinary texts.** Texts and picture messages through your carrier are sealed only with the encrypted-texts feature, and only one to one.
- **Other networks.** Chats from Telegram, Signal, WhatsApp, Matrix, Slack, Discord and the rest that appear in your inbox are sealed as those networks seal them. They go between your device and that network, never through Uplink's relay.
- **Old builds.** A device on a version from before forward secrecy (before 22 November 2026) on an account with newer devices was still sent copies the old way. From 20 December 2026 it stops being sent anything new and must be updated to read again.

---

The seal is strong. The next chapter is about everything around it: what can still be learned from the outside, and the switches that put that in your hands.
