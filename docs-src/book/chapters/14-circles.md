# 11. Circles

If you have used Discord, a circle will feel familiar: a group of people with a sidebar of rooms, some for talking in writing, some for talking out loud, some for sharing files. If you have only used group chats, a circle is what a group chat becomes once it needs more than one thread of talk. The book club wants one place for the reading schedule, another to argue about chapter nine, and a voice room for the Sunday meeting. A circle holds all three, along with everyone in them.

Three things set a circle apart from the group chats you may know.

- **It is sealed end to end.** Every message, every file and every call is locked on the sender's device with a key only the circle's members hold. Uplink's relays carry the locked pieces and can open none of them. Chapter 13 explains the keys, and how they change when someone is removed.
- **It belongs to its members, not to a company's server.** The circle's description (its name, its spaces, its roles, who owns it) is a signed list every member's app holds. The relay passes it around, but no relay decides what it says.
- **It is not tied to one device.** A circle you join on your phone is on your computer as soon as that computer is signed in to your account, and on any other device you add later.

This chapter covers making a circle, getting people into it, what a newcomer sees, and the furniture around the spaces: the members panel, the circle's settings, its picture and banner, and leaving. The spaces themselves have Chapter 12 to themselves.

## What a circle looks like

Down the left edge of the app is the rail. At its top is Home, Uplink's logo, which takes you back to your conversations from wherever you are. Under it, each circle you belong to has a round face: its picture, or its icon on its colour. A small bar beside a face says that circle is open; a dot or a number on one says something in it is unread.

<figure>
<m-screen title="Book Club" back actions="chevron-down" rail="circle" circles="Book Club:rose|Night Owls:indigo" open="Book Club">
  <m-space kind="text" name="General" line="Sam: Chapter 9 tonight?" unread="3"/>
  <m-space kind="voice" name="Lounge" line="Maya and Jo talking"/>
  <m-space kind="files" name="Shared" line="12 files"/>
</m-screen>
<figcaption>A circle open beside the rail: its spaces, with who is talking in the Lounge and three unread in General.</figcaption>
</figure>

Press a circle's face and the circle opens in place of your list of conversations. At the top is its banner, a wide picture across the head of the sidebar, with the circle's name over it. Under that come its spaces, arranged in groupings: perhaps "Text" with General and Announcements, then "Voice" with Lounge and Gaming. Scroll the spaces up and the banner shrinks to a strip with just the name, then grows back when you reach the top again.

A voice space with people in its call lists them right there under its name, each with their picture. If you are in that call too, whoever is talking has a green ring. A camera or a shared screen shows as a small mark beside the person. So you can see at a glance, without opening anything, that four people are in the Lounge and one of them is sharing their screen.

Threads hang under their space as well. Each thread is a row joined to its space by a thin line, named by the start of the message it grew from, with its count of replies. The newest threads come first. Pressing one opens the space with the thread beside it. Chapter 12 has more on threads.

> **Note.** On a phone held upright, a circle takes the whole screen: its sidebar of spaces is a page, and opening a space slides its chat over it. Swipe right from anywhere on the page to go back: from a space to its circle, from a circle to your conversations.

## Making a circle

There are two ways in. Press the circled plus under your circles in the rail and choose **New circle**, or use **New** at the rail's foot, which has New circle among its choices. Either opens the same short form.

<figure>
<m-screen rail="messages" circles="Book Club:rose|Night Owls:indigo" railtap="add-circle">
  <m-menu title="Add a circle"><m-item icon="circle" tap>New circle</m-item><m-item icon="link-2">Join a circle by link</m-item></m-menu>
</m-screen>
<figcaption>The circled plus under your circles in the rail starts a new circle.</figcaption>
</figure>

1. **A name, a colour and an icon.** The name is what everyone sees. The colour and icon make the circle's face in the rail until it has a picture. You can choose a picture now, or later from Circle settings.
2. **First spaces.** The circle starts with a couple of spaces already made, usually a text chat and a voice space. Press one to rename it or change its kind. You can add more now, including a Files space, or come back for them later.
3. **Bring friends.** Your friends are listed with a tick box each. Tick the ones to invite straight away. Anyone else you can invite afterwards.

Press Create, and the circle is made on your device. Its first signed description goes up to the relay, and you are its owner. The owner is a single person, the one who made it, and that matters later: only the owner can delete the circle or make admins.

### A picture and a banner

In **Circle settings**, whoever may change the circle can choose a picture and a banner.

- **Choose a picture** replaces the icon on the circle's face. After choosing a picture from your phone or computer, you position it: drag it, and pinch or scroll to make it larger, until the round window holds the part you want. **Use picture** sets it.
- **Choose a banner** works the same way, with a wide window instead of a round one. The banner is the strip across the top of the circle's sidebar.

What goes up is a copy the app makes at the picture's own size, so the face stays sharp on a large screen. Everyone sees a small copy at once and the full one as soon as it reaches their device. The picture you chose on your own device is left untouched where it was.

If a picture can't be used, the app says why: a file that isn't a picture the device can read (a JPEG or a PNG always works), a full-size copy that didn't reach the relay, or a role that doesn't allow changing the circle. **Use the icon instead** and **Remove the banner** undo them.

## Getting people in

A circle with only its owner is a quiet place. There are four ways to bring people in, and the circle's roles decide who may use them: out of the box, everyone in the circle has the **Invite people** permission.

### Inviting a friend

Open the circle and press its name at the top for the circle's menu, then **Invite people**. Your friends are listed; press **Invite** beside one. They get a card in their Messages saying who invited them to what, with the number of spaces and members, and two buttons: **Join** and **Not now**.

<figure>
<m-screen title="Invite people" back>
  <m-section title="Friends"><m-row-raw><span class="m-avatar" data-hue="rose">MC</span><span class="m-txt"><b>Maya Chen</b><small>@maya</small></span><span class="m-switch on"></span></m-row-raw></m-section>
  <m-section>
    <m-row icon="message-square" hue="green" label="Text an invite" hint="To anyone in your contacts, by text" chev/>
    <m-row icon="link" hue="blue" label="Copy invite link" hint="Anyone with it can join, from the app" tap/>
    <m-row icon="share-2" hue="purple" label="Share link…" hint="Send it with another app"/>
    <m-row icon="qr-code" hue="slate" label="QR code" hint="For someone beside you to scan" chev/>
  </m-section>
</m-screen>
<figcaption>Invite people: friends in the app, a text, a link, or a QR code for someone beside you.</figcaption>
</figure>

This is the gentlest invitation, because it goes only to someone already your friend in Uplink, by their username, and nothing about it is public.

### A link

The same Invite people page has **Copy invite link** and **Share link…**. The link is long and unguessable; it carries what an app needs to find and open the circle. Anyone holding it can join, so it is for people you know, sent the way you would send a house key.

When someone presses the link on a phone with Uplink, the app opens on the invite. If they don't have Uplink yet, the link takes them to a page at satellite.im/join that explains what Uplink is and where to get it. They install it, pick a username, and the app opens the circle for them. Nothing about the circle travels in the clear: the parts that matter are after the `#` in the link, which a browser never sends to any server.

### Texting an invite

**Text an invite** puts a link in a text to anyone in your contacts. It is the same link, sent by your phone as an ordinary text, for the friend who doesn't use any messenger you share.

### An invite word

Long links are hard to say out loud. In **Circle settings › Invites**, whoever may invite people can set an **invite word**, so the circle can be reached as satellite.im/c/bookclub. A word is 3 to 32 characters of letters, digits and hyphens.

It works like a Discord server's vanity invite, and it is just as open: anyone who knows the word can join, exactly as anyone with the link can. The relay keeps the word only as a scrambled fingerprint, beside the circle's link sealed with a key made from the word itself. So the relay can hand the sealed link to anyone who asks with the right word, but can't read a list of words or circles. The web page at /c/ does the same unsealing in the browser.

> **Tip.** Pick an invite word for a public community, and a plain link for a private one. If a word you chose starts getting passed around more than you meant, change it, and the old word stops working.

### Joining

From the other side, joining is always one press.

- **From a friend's invite**, a card shows in Messages. Press **Join**.
- **From a link**, press it and Uplink opens on the invite. Or copy it, then use **New › Join a circle by link**, paste, and press Join.
- **From an invite word**, type the satellite.im/c/ address into a browser, or paste it into Join a circle by link.
- **Without the app yet**, the link's page gets you the app, and the app opens the circle once you have picked a username.

<figure>
<m-screen caption="An invite, waiting in Messages.">
  <m-banner><b>Maya invited you to Book Club</b><br>4 spaces · 9 members</m-banner>
  <m-btn kind="primary" tap>Join</m-btn><m-btn kind="ghost">Not now</m-btn>
</m-screen>
<figcaption>A friend's invite is a card in Messages: one press joins.</figcaption>
</figure>

When you join, your app fetches the circle's signed description, checks the owner's signature, and takes the circle's current key from the boxes the members' devices leave for newcomers. Within a moment the spaces fill in.

### The Alpha testers circle

Uplink's own testers gather in a circle called Alpha testers. A fresh install shows a single banner across the top once it has a username, offering to **Join** it. The banner finds the circle by its invite word, and it shows only once. The same circle is where people ask for features, report bugs and hear about releases. The chapter on installing Uplink tells you more about the alpha.

## What a newcomer sees

The first minutes in a circle set its tone. A circle can shape them in three ways, all in **Circle settings › Welcome**, for whoever has the Change the circle permission.

### The welcome message and space

**Welcome message** is a few words every new member sees at the top of the welcome space. Write `{name}` and each newcomer sees their own name there: "Welcome, {name}! Say hello in #general, and read #rules first."

**Welcome space** answers "Where do new members land?" A newcomer's app opens the circle on that space rather than wherever the sidebar happens to start. Its chat begins with the welcome as a card addressed to the person reading it.

<figure>
<m-screen title="Welcome" back>
  <m-section title="Welcome message" foot="Shown to each new member at the top of the welcome space. Write {name} where their name goes.">
    <m-row icon="message-square" hue="green" label="Welcome message" hint="Welcome, {name}! Introduce yourself" chev/>
    <m-row icon="door-open" hue="blue" label="Welcome space" hint="Where new members land, and where the welcome is shown" value="# welcome" chev/>
    <m-row icon="hand" hue="amber" label="Greet new members" hint="When someone joins, a line in this space asks everyone to say hello" value="# general" chev tap/>
  </m-section>
  <m-section title="System messages">
    <m-row icon="scroll-text" hue="slate" label="System space" value="# log" chev/>
  </m-section>
</m-screen>
<figcaption>Circle settings › Welcome: the welcome, where newcomers land, where they are greeted, and the system space.</figcaption>
</figure>

Nothing is sent to make this happen. The words live in the circle's signed description, and every member's app draws the card from there. That is deliberate: a welcome that depended on an admin being online would be missing for anyone who joined at three in the morning.

### Greeting with Wave

**Greet new members** answers "Where are new members greeted?" When someone joins, a line appears in that space for everyone already there: "Maya just joined. Say hello!", with a **Wave** button beside it. Pressing Wave sends a welcome in your own name, so the newcomer is greeted by real people rather than a bot.

Unless the circle chooses otherwise, greetings appear in the space named General. Choose another space, or **None** to turn greetings off. Wave stays on offer for three days after the join.

Like the welcome card, the line is drawn by each member's app as it hears the join, not sent by anyone. The newcomer's own app draws no greeting about themselves, and an app that joined after someone else does not show a greeting for that earlier join.

### The system space

**System space** answers "Where are system messages written?" It is a read-only space where each member's app writes, for that member alone, the circle's comings and goings: who joined, who was kicked or banned, who was made an admin or stopped being one. When someone offers the circle a relay to host its files and messages (see the chapter on hosting a relay), that offer, its acceptance and its withdrawal are written here too.

Because it is read-only, only the owner and admins can post in it. Many circles use it for short announcements from the moderators as well.

### Read-only spaces

Any space can be made **read-only**: only the owner and admins may write in it, and everyone else reads. The Welcome page lists the circle's read-only spaces, and each space's own settings have the switch (Chapter 12). Read-only is enforced in three places at once:

- the box to write in is not offered to anyone else;
- every member's app drops anything anyone else says there;
- the space's room on the relay is bound to the owner's key, so the relay itself refuses to keep or pass on anyone else's words.

So even a modified app can't post in an Announcements space it shouldn't.

## The members panel

Every circle has a **Members** button. On a computer it toggles a panel at the window's far edge, beside the chat. It stays open as you move between the circle's spaces, so you can keep an eye on who is around.

The panel is grouped the way a Discord server's member list is:

| Group | Who is in it |
|---|---|
| Owner | The circle's owner |
| Admins | Those the owner made admins |
| Each role, in order | Members whose highest displayed role is that one |
| Online | Everyone on who has no displayed role |
| Offline | Everyone away, dimmed |

Each group shows its count. Each row has the person's picture with a small dot for whether they are online, away, busy or invisible, their name in the colour of their highest coloured role, and their status line. Nameplates bought in the shop are drawn behind names here, scaled to fit the line (see the chapter on the shop). A circle keeps showing what each member last wore, even after they leave a space.

Below the members, everyone can see the circle's **Circle relays**: computers or servers members have offered to give the circle disk space and traffic, listed by who hosts them, never by address.

### Where the panel sits

On a wide window it stands beside the chat. You can drag the line between them to make the panel wider or narrower, from 200 points up to whatever still leaves the chat 360. The width is kept per device for all circles, and a double-click on the line resets it. In right-to-left languages the handle is on the mirrored side.

Where the window is narrower than about 1,000 points beyond the rail, such as on an unfolded Galaxy Z Fold, the Members button opens the panel over the page with the chat dimmed behind, as on a phone. On a phone held upright, the members come in from the right edge.

### A member's card

Press anyone in the panel, or their name or face in a chat, for their card. It shows their picture, banner and name with any effects they wear, their status, their badges (each with a tooltip on a computer), and a **Roles** section listing their roles in their colours. Whoever may manage roles can change them right on the card. Admins and the owner see moderation actions there too: Kick, Ban, and Make admin for the owner. Chapter 13 explains each.

If you aren't friends yet, the card offers **Add as a friend**. A space remembers the usernames said in it, so this works even for someone who isn't in the space at the moment.

## Circle settings

Press the circle's name at the top of its sidebar for its menu: Members, Invite people, New space (if your role may), Circle settings and Leave circle. Pressing and holding the circle's face in the rail, or right-clicking it, opens the same menu.

**Circle settings** shows only what you are allowed to change. The owner sees every section. Everyone else sees the sections their roles open:

| Section | What it holds | Needs |
|---|---|---|
| Overview | Name, colour, icon, picture, banner; encryption and Renew this circle's key | Change the circle (admins always see Overview, for the key) |
| Plugins | Built-in plugins for the whole circle; Claude | Change the circle |
| Welcome | Welcome message and space, greetings, system space, read-only spaces | Change the circle |
| Roles | Making, ordering and giving roles | Manage roles |
| Members | Everyone, with their roles | Manage roles |
| Spaces | Adding, arranging and changing spaces | Manage spaces |
| Invites | The invite link and the invite word | Invite people |

Someone with none of these sees a short note saying so, and Leave circle, which is always there. It is a small thing, but it means a new member opening Circle settings sees a calm page rather than a wall of switches that would refuse them anyway.

### Plugins for the whole circle

In **Circle settings › Plugins**, the circle can turn on built-in plugins for everyone in it: Record call, Live captions, Watch together, Soundboard, Spotify, Notion, Claude and others. A plugin on for the circle is offered in its spaces and calls to every member, without each of them adding it. Part Five describes each plugin; Chapter 16 is about Claude.

## Marking things read

A busy circle piles up unread marks fast. Its menu, and the press-and-hold menu of its face in the rail, have **Mark as read**, which clears the whole circle at once, threads included. A single space's menu has **Mark as read** for just that space.

What you read is read on every device of yours. Each space carries a mark that only moves forward, sent to your other devices as it moves, so reading General on the computer clears it on the phone too.

## Leaving, and deleting

In Circle settings, **Leave circle** takes you out. Your app forgets the circle's spaces and keys, and the others see you go in the system space. You can come back with a new invite, if someone sends you one and you haven't been banned.

The owner has one more button: **Delete circle**, which takes the circle away for everyone. Members' apps remove it, and the relay lets go of its rooms. This can't be undone, so the app asks first.

> **Note.** An owner can't leave a circle without handing it on or deleting it. A circle always has exactly one owner. If the owner starts over with new keys (the chapter on starting over), their circles are handed to their new keys along with them.

## A circle's life, in short

Here is the whole arc in a few lines. Maya makes a circle called Book Club with a General chat and a Lounge voice space, ticks three friends, and sets an invite word, `bookclub`. She writes a welcome, "Welcome, {name}! Introduce yourself in General", and leaves greetings in General as they are. Alex joins from the word on his laptop and lands in General with the welcome card at the top. Everyone else sees "Alex just joined. Say hello!" and two of them press Wave. On Sunday, four of them sit in the Lounge, their faces listed under it in everyone's sidebar. Later Maya makes Alex an admin, and the system space records it.

<figure>
<m-screen title="General" back>
  <m-bubble from="them" name="Uplink" time="8:14">Alex just joined. Say hello!</m-bubble>
  <m-btn kind="secondary" icon="hand" tap>Wave</m-btn>
  <m-bubble from="me" time="8:15">Welcome, Alex!</m-bubble>
</m-screen>
<figcaption>A greeting line in General, and the welcome a Wave sends in your own name.</figcaption>
</figure>

None of that needed a server that can read the club's messages. That is the trade a circle makes, and the next three chapters show what you can build on top of it.
