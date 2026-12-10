# Your profile and number

> Your name, picture, status and username, and verifying your phone number.

Your profile is what friends, and people in your spaces and circles, see of you. It lives in **Settings › Me**.

## Name, picture and status

*Picture of the app: Settings › Me › Profile.*

- **Name** is your username until you give another. Change it any time; your username stays the same.
- **Picture** and **status** (up to 80 characters) go to your friends only, never to the relay server. Your status shows in spaces and circles too. The pictures you had before are kept under your picture, to go back to with a tap.
- **Username** is how people add you as a friend. **Give up @…** lets anyone take it after you; your friends stay your friends.
- **Show friends my number and linked accounts** puts them on the card friends see when they tap your face or @name.

Anyone can tap your face or @name in a space to see your card: picture, status, badges, and buttons to add you or write to you. In a circle, the card also lists that person's roles in their colours. A space remembers usernames said in it, so a card offers **Add as a friend** even for someone who has left it.

*Picture of the app: A profile card.*

## Show me as

Under your picture, **Show me as** chooses the dot friends and contacts see on your picture:

| Choice | What people see |
| --- | --- |
| **Online** | Green while you use the app, away when you put it away. |
| **Away** | Away all the time. |
| **Busy** | A red mark, so people know you're heads down. |
| **Invisible** | Shown as offline. You can still send and get messages. |

## Your add-me link

Your profile has **Your add-me link**: `satellite.im/add/` and your username. Anyone who opens it, or scans its code, can send you a friend request, and you still choose whether to accept. Tap it to copy it, **Share it**, or **Show the QR code** for someone in front of you. The link also carries your account's name after a `#`, so it adds you and nobody else, even if a relay gave your username to someone else.

## Links of your own

Under **Links**, add up to five links of your own, each with a short name: your site, a shop, a portfolio. Friends see them on your card as what you say: "Alex says these are theirs. Nothing checks them." A press on one shows its whole address before anything opens. To link an account in a way that is checked, use [Linked accounts](https://uplinkmessenger.com/docs/profile/#linked) or [Sign a statement](https://uplinkmessenger.com/docs/profile/#account-key).

## Your look, badges and Stardust

Below Show me as, a button opens [the shop](https://uplinkmessenger.com/docs/shop/), and **Look** chooses what you wear: a nameplate behind your name, a name effect, a picture border, a banner, a profile effect and a frame round your card. On a computer, Look opens beside your profile; on a phone, each kind has a page. What you wear is the same on every device. See [The shop and your look](https://uplinkmessenger.com/docs/shop/).

Badges after your name, like **Alpha tester** or **Bug hunter**, are given by the Uplink team. You choose which one shows beside your name; all of them show on your card. A verified number has its own mark. See [Stardust and badges](https://uplinkmessenger.com/docs/stardust/#badges).

## Verify your phone number

Verifying your number lets friends who have it find you, and lets members of a circle with an [SMS space](https://uplinkmessenger.com/docs/sms-spaces/) get its messages by text without anyone adding them. It's optional.

1. **Open Number**

   **Settings › Me › Number** says **Not verified**. Tap it.
2. **Text me a code**

   Check the number and tap **Text me a code**.
3. **The code fills itself in**

   On your phone, the code is read from the text as it arrives; you can type it too. It lasts ten minutes. On a computer, it's verified through your paired phone.

Your number is never shown to anyone unless you switch on **Show friends my number and linked accounts**. Remove it any time: tap **Number**, then **Remove verification**.

## Linked accounts and friends joining

Under **Linked accounts**, link your Discord, Telegram or X account by signing in to it. Then friends who look for that handle can find you. Bluesky, Mastodon and GitHub are (Coming soon).

**Settings › Friends joining** works the other way: add the handles of people you know on Discord, Telegram or X, and you're told when they join Uplink. Those apps don't let another app read your friend list, so you add them yourself.

**Remove everything about me** unlinks every account and your number, and clears your watch list, on the phone and on the server.

## Your account key

Your account is known on the network by a key, the same on every device you use. **Settings › Me › Profile** shows it written as a **did:key**, a standard way to write a key as text, with **Copy** and **Share**. A friend's card shows theirs.

*Picture of the app: Settings › Me › Profile › Your account key.*

- **Sign a statement**: write up to 280 characters, like "I am @alex on Uplink", and you get a block of text to paste in a bio, a post or a page elsewhere. It shows those words came from your account, and when.
- **Check a statement**: paste a block to see whose it is: yours, a friend's, or an account you don't know. Nothing is sent anywhere to check it.
- Anyone can check a statement without the app or our servers: the block names the account's key, and the signature is a standard one (P-256 with SHA-256). The format, and a small script that checks one, are in the app's source.

## When a friend's account gets a new device

When a friend signs in somewhere new, their conversation says so: **Maya's account has a new device**, with **Press to compare the safety number** where you have one. It stays quiet for their first day and after restores, and several in one day are folded into one line. If it surprises you, ask them, and compare your [safety number](https://uplinkmessenger.com/docs/friends/).

Your own devices are watched too: a device on your account that isn't on its list gets you a warning. See [Devices, password and signing out](https://uplinkmessenger.com/docs/account/#manage).

## Vouching for friends

On a friend's card, **Vouch for @name** says their account really is them, for a year. The card says when yours runs out; **Vouch for @name again** renews it for another year, and you can take it back whenever you like.

*Picture of the app: A friend's card, vouched for by two of your friends.*

- A card counts only the vouches of **your own friends**, and tapping the count shows their names. There's no count of everyone. Your vouch reaches your friend's friends with their profile, but nobody else, and each of them counts it only if you are their friend too.
- On a computer paired with your phone, vouching is done on the phone.
- Your vouch goes to that friend, sealed, and travels with their profile to their friends. Each one is signed by your key, so nobody can make one up in your name, the relay included.
- In **Profile › Vouches** you see who vouches for you, and can hide them from your friends. Removing or blocking a friend drops their vouch.

---

This page on the web: https://uplinkmessenger.com/docs/profile/
