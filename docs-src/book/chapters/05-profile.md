# 4. Your profile

Your profile is what other people see of you: in a friend's conversation list, beside your messages in a circle, on the card that opens when someone taps your face. It lives in **Settings › Me › Profile**, and your own picture at the foot of the rail opens it too.

A profile in Uplink does more work than in most apps, for two reasons. First, Uplink has no central company vouching for who people are, so the profile carries its own ways of proving identity: a verified number, linked accounts, signed statements and vouches from friends. Second, Uplink is a social place, and the profile is where you dress up: banners, name effects, nameplates. This chapter covers all of it, apart from the shop's catalogue, which has its own chapter in Part Six.

## Who sees what

Your profile is not one public page. Different parts go to different people, and the relay sees as little as possible.

| Part | Who sees it |
|---|---|
| Username | Anyone. It is how you are found. |
| Name, picture, status | Your friends, sealed. People in your spaces and circles see them when they open your card. Never sent to the relay as plain data. |
| Show me as (online, away, busy, invisible) | Friends and contacts, as a dot on your picture. |
| Number and linked accounts | Only friends, and only if you switch on **Show friends my number and linked accounts**. |
| Links of your own | Friends, on your card. |
| Vouches | Your friends, and their friends who are also your friends. |
| What you wear (nameplate, effects, banner, frame) | Everyone who sees your name or card. |
| Badges | Everyone who sees your card. |

<figure>
<m-screen title="Profile" back>
  <m-section>
    <m-row icon="image" hue="rose" label="Picture" hint="Shown to your friends, and people in your spaces and circles" chev tap/>
    <m-row icon="user-round" hue="blue" label="Name" value="Alex" chev/>
    <m-row icon="smile" hue="amber" label="Status" value="Back at 6" chev/>
    <m-row icon="at-sign" hue="purple" label="Username" value="@alex" chev/>
  </m-section>
  <m-section title="What friends see"><m-row icon="eye" hue="teal" label="Show friends my number and linked accounts" switch="off"/></m-section>
</m-screen>
<figcaption>Settings › Me › Profile, where your name, picture, status and username live.</figcaption>
</figure>

## Name, picture and status

**Name** is the name people see on your messages. After sign-up it is simply your username. Change it whenever you like; your username stays the same, so people can still find you.

**Picture** is your face across the app. Pick one and crop it. The pictures you had before are kept under the current one, so you can go back to an earlier picture with a tap, or **Forget this earlier picture**. **Remove your picture** puts back the plain initials.

**Status** is a line of up to 80 characters: "Reading, back soon", "On holiday until Monday". It shows under your name on your card, and in spaces and circles.

Name, picture and status are sent to your friends sealed, like a message, and travel with your profile to wherever you appear. The relay never holds them as plain data. That has one small consequence: someone who is not your friend sees your picture only once they share a circle or space with you.

## Show me as

Under your picture, **Show me as** chooses the dot that friends and contacts see on your face. The choices follow Discord's.

| Choice | What people see |
|---|---|
| **Online** | Green while you use the app; away when you put it away. The default. |
| **Away** | Away all the time. |
| **Busy** | A red mark, so people know you are heads down. |
| **Invisible** | Shown as offline. You can still send and get messages. |

The dot sits at the bottom corner of your picture wherever it appears. Offline is a plain grey disc; away and invisible are grey discs ringed in the page's colour. The dot is drawn at a size relative to the face, a little smaller in the conversation list and on your own face at the foot of the rail.

Presence also brings in your other networks. If a friend is offline on Uplink but online on Telegram, their dot can show that. Busy or away on Uplink always wins, because that is how they chose to be shown.

## Your username

Your username is your handle, like `@alex`. It is how people add you as a friend, how they mention you in a circle, and what your add-me link carries. It is unique across Uplink's whole network: since the twenty official relays act as one, a username means the same person whichever relay you are on.

- **Change my username** swaps it for another free one. Your friends stay your friends, because they are friends with your key, not your name.
- **Give up @alex** releases it, with the warning *Anyone can take it after. Your friends stay your friends.*

If you reach the profile with no username at all, the top of the page offers **Start from an account you have**: **Sign up with Discord**, **with Telegram** or **with Signal**. Uplink signs in to that account and fills in your username, name, picture and status from what it says about you. Nothing is claimed or sent until you press Continue.

## Your number

Verifying your phone number is optional. It does two things:

- friends who have your number in their contacts can find you;
- if a circle you are in has an SMS space, you can get its messages by text without anyone adding you.

<figure>
<m-screen title="Verify your number" back>
  <m-field label="Your number" value="+1 555 010 0199"/>
  <m-btn kind="primary" tap>Text me a code</m-btn>
  <m-code value="482913"/>
  <m-p>Texted to +1 555 010 0199.</m-p>
</m-screen>
<figcaption>Verifying a number: Uplink texts a six-digit code, which a phone reads by itself.</figcaption>
</figure>

1. **Settings › Me › Number** says **Not verified**. Tap it.
2. Check the number and tap **Text me a code**.
3. On a phone, the code is read from the text as it arrives; you can type it too. It lasts ten minutes. On a computer, the code is checked through your paired phone.

A verified number earns a small mark on your card. It is never shown to anyone unless you switch on **Show friends my number and linked accounts**, and even then only to friends. **Number › Remove verification** takes it off the server.

## Linked accounts and friends joining

**Linked accounts** lets you prove that you are also, say, `@alex` on Discord. Link your **Discord**, **Telegram** or **X** account by signing in to it. Friends who search Uplink for that handle then find you. Linking **Bluesky**, **Mastodon** and **GitHub** is coming soon.

**Settings › Me › Friends joining** works the other way round. Add the handles of people you know on Discord, Telegram or X, and Uplink tells you when any of them join. Those apps do not let another app read your friend list, so you type the handles yourself.

**Remove everything about me** unlinks every account and your number, and clears your watch list, both on the device and on the server.

## Links of your own

Under **Links**, add up to **five** links of your own, each with a short name: your website, a shop, a portfolio. Friends see them on your card. They are your word, not a checked fact, so the card says so: *Alex says these are theirs. Nothing checks them.* Pressing one shows its whole address before anything opens, so nobody can hide a bad link behind a friendly name. For a link that *is* checked, use a linked account or a signed statement.

## Your add-me link

Once you have a username, the profile has **Your add-me link**: an address like `satellite.im/add/alex`, with **Copy**, **Share** and **Show the QR code**. Anyone who opens it gets Uplink's friend request to you, filled in. The link also carries the start of your key after a `#` mark, so whoever opens it adds *your* key and no other, even if a relay tried to point the name somewhere else.

<figure>
<m-screen title="Profile" back>
  <m-section title="Your add-me link">
    <m-row icon="link" hue="blue" label="satellite.im/add/alex" hint="Copy" tap/>
    <m-row icon="share-2" hue="teal" label="Share it" chev/>
    <m-row icon="qr-code" hue="purple" label="Show the QR code" chev/>
  </m-section>
  <m-qr/>
</m-screen>
<figcaption>Your add-me link and its QR code, for adding you in person.</figcaption>
</figure>

## Proving who you are

On most messengers, you trust that a name belongs to a person because the company says so. Uplink has no company in that role, so it gives you tools to prove identity yourself, in ways anyone can check.

### Your account key

**Settings › Me › Profile › Your account key** shows your key written as a **did:key**, a standard way of writing a public key as text, with **Copy** and **Share**. A friend's card shows theirs. The did:key is the most precise name you have. Your username can change and your display name can be anything, but the key is you.

### Signing a statement

**Sign a statement** lets you write up to 280 characters, such as *I am @alex on Uplink*, and get back a block of text that proves those words came from your account, and when. Paste it in a bio, a post or a web page. Anyone who sees it can check it with **Check a statement**: paste the block in, and Uplink says whose it is, whether yours, a friend's, or an account you do not know. Nothing is sent anywhere to check it.

You do not even need Uplink to check one. The block names the account's key, and the signature is a standard one (ECDSA on P-256 with SHA-256). The format, and a short script that checks one, are in Uplink's public source.

<figure>
<m-screen title="Profile" back>
  <m-section title="Your account key">
    <m-row icon="key-round" hue="blue" label="did:key:zDnaerDaTF5B…FU2169" hint="Copy" tap/>
    <m-row icon="share-2" hue="teal" label="Share it" chev/>
    <m-row icon="pen-line" hue="purple" label="Sign a statement" hint="Words to paste anywhere, which show they came from this account" chev/>
    <m-row icon="shield-check" hue="green" label="Check a statement" hint="Paste one to see whose it is" chev/>
  </m-section>
</m-screen>
<figcaption>Your account key, and statements signed with it that anyone can check.</figcaption>
</figure>

### Vouching for friends

A vouch is a friend saying "this account really is this person". On a friend's card, **Vouch for @maya** does that, for a year. The card says when your vouch runs out; **Vouch for @maya again** renews it, and you can take it back whenever you like.

Vouches are designed so they cannot be faked or inflated.

- **A card counts only your own friends' vouches.** "Vouched for by 2 of your friends" means two people *you* know. Tap the count to see their names. There is no global count, so nobody can buy a thousand vouches from strangers.
- **Each vouch is signed with the voucher's key**, so nobody can make one up in your name, the relay included.
- **Vouches travel sealed.** Yours goes to that friend and with their profile to their friends, and each of those counts it only if you are their friend too.

In **Profile › Vouches** you see who vouches for you, and can hide them from your friends. Removing or blocking a friend drops their vouch. On a computer paired with your phone, vouching is done on the phone.

### Safety numbers

The strongest check of all is comparing a **safety number** in person. Every friendship has one: 60 digits in twelve groups of five, made from both of your keys. If the numbers on your two screens match, nobody is sitting in the middle of your conversation. It is in a friend's conversation settings, and Part Two explains it.

## How names are shown

Because people can appear in Uplink in several ways at once (as a friend, as a phone contact, as a member of a circle, as someone on Telegram), it is worth knowing which name you see.

- **In your texts**, a number you have saved in your phone's contacts shows under the name you saved, as in any texting app. A friend on Uplink shows under the name they chose.
- **In a circle**, everyone shows under the name they chose, so the whole circle sees the same name for the same person, whatever is in each member's address book.
- **Names never carry an @.** A person with no display name goes by their username, written plainly: "maya", not "@maya". The @ appears only where a handle is shown as a handle: on a profile, in an add-me link, in a mention.
- **A friend on another relay** that is not one of Uplink's own shows as `maya@their.relay`, so you can tell two people with the same username apart. Friends on any of Uplink's twenty official relays show plain names, because those relays act as one network.

## How your profile reaches people

When you change your name, picture or status, the change is sealed and sent to each of your friends, the way a message is. Friends who are offline get it when they come back. People in your circles get it as they meet you in a space. Your other devices get it through your account's private room, so a picture changed on your phone appears on your laptop too.

This design has a deliberate side effect. There is no public profile page that strangers can look up. Someone who knows only your username can send you a friend request, and see your username, but not your picture or status until you are friends or share a circle. If you are used to social networks where anyone can see your picture, this can be a surprise. It is the point.

## Badges

A few people have badges beside their name: small marks with their own icon and colour. There are six special badges, given by the Uplink team:

| Badge | Given to |
|---|---|
| **Uplink team** | People who make Uplink. Shown as Uplink's speech-bubble logo. |
| **Founder** | Uplink's founders. |
| **Bug hunter** | People who found and reported real bugs. |
| **Alpha tester** | People who tested the alpha. |
| **Helper** | People who help others in the community. |
| **Supporter** | People who support the project. |

If you have more than one, **Settings › Me › Profile › Badge** chooses which one shows beside your name; otherwise your highest is shown. All of them show on your card. On a computer, each badge has a tooltip saying what it is. The verified-number mark is separate from these.

## Your look

Below **Show me as** is a button into the **shop**, and a **Look** section that chooses what you wear. There are six kinds of piece, one of each worn at a time:

- a **nameplate** behind your name, in a circle's members list and its chat;
- a **name effect** on the letters of your name;
- a **picture border** round your face;
- a **banner** across the top of your card;
- a **profile effect** that plays over your whole card;
- a **frame** round your whole profile card.

Some are free. Ten banners and eleven name effects cost nothing, and you can make a banner from your own picture. The rest are bought with Stardust. Everyone who joined during the alpha has the **Alpha pack**: a Space Station picture border and card frame, and the Ion Thruster name effect.

On a computer, Look opens as a panel beside your profile: every kind, with the pieces you own, put on or taken off with a press, and **More in the shop** if anything is still locked. On a phone, each kind has its own page. Whatever you wear is the same on every one of your devices, and a circle keeps showing what each member last wore even after they leave a space.

<figure>
<m-screen title="Look" back>
  <m-section title="Nameplate">
    <m-row icon="sparkles" hue="purple" label="Galaxy" hint="Level 3 · Prismatic wings" value="Worn"/>
    <m-row icon="shapes" hue="teal" label="Brackets" chev tap/>
  </m-section>
  <m-section title="Name effect">
    <m-row icon="flame" hue="orange" label="Flame" hint="Free" chev/>
    <m-row icon="sparkles" hue="indigo" label="Ion Thruster" hint="Alpha pack" chev/>
  </m-section>
</m-screen>
<figcaption>Look chooses what you wear, one piece of each kind.</figcaption>
</figure>

Part Six describes the shop, the prices, the levelled pieces like the Galaxy nameplate, and Stardust itself.

## Activity beside your name

Two plugins can add a line about what you are doing to your card and members lists, if you add them:

- **Game activity** (Mac and Windows) shows the game you are playing.
- **Music activity** shows the song you are listening to, with a moving progress bar.

Each has switches for telling friends and telling circles. Part Five covers them.

## Your profile card

When someone taps your face or your @name, your **card** opens. It shows, from the top:

1. your banner, frame and profile effect, if you wear them;
2. your picture, with its border and presence dot;
3. your name with its effect, your badges and your username;
4. your status, and any game or music activity;
5. in a circle, a **Roles** section listing your roles in their colours;
6. for friends, your number and linked accounts (if you allow it), your links and your vouches;
7. buttons to add you as a friend, write to you, or vouch for you.

<figure>
<m-screen>
  <m-sheet title="Maya Chen">
    <m-p>@maya · Reading, back soon</m-p>
    <m-p>Vouched for by 2 of your friends</m-p>
    <m-btn kind="primary" icon="user-plus" tap>Add a friend</m-btn>
    <m-btn icon="user-check">Vouch for @maya</m-btn>
    <m-field placeholder="Message Maya"/>
  </m-sheet>
</m-screen>
<figcaption>A profile card, opened by tapping someone's face or name.</figcaption>
</figure>

A card for someone you know nothing about beyond their name stays small rather than showing empty panels. A space remembers the usernames said in it, so a person's card can offer **Add as a friend** even after they have left the space.

---

The last chapter of Part One is a tour of the screen itself: where everything is, and the quickest ways between places.
