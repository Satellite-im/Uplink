# 13. Roles, permissions and moderation

Every group needs some answer to "who decides?" In a group chat the answer is usually nobody, and that works until someone has to be removed, or the announcements fill up with chatter. A circle gives a fuller answer, modelled on the one Discord servers use: an owner, admins, roles you make and put in order, a short list of permissions, and the power for each space to change the rules for itself. This chapter explains all of it, then the tools for when things go wrong: kicking, banning, reporting. It ends with what happens to the circle's keys when someone leaves, which is where Uplink differs most from a server that can read everything.

## The four layers

| Who | What they can do |
|---|---|
| **Owner** | Everything: give any role, make and unmake admins, and delete the circle. The person who made it, and only ever one. |
| **Admins** | Everything except deleting the circle or making admins. Made by the owner. |
| **Roles** | Whatever each role allows. Roles are in an order; a higher role outranks a lower one. |
| **@everyone** | What everyone in the circle may do, whatever else they have. Always at the bottom. |

Roles are found in **Circle settings › Roles**.

<figure>
<m-screen title="Roles · 3" back wide>
  <m-section>
    <m-row icon="crown" hue="amber" label="Owner" hint="Above every role: can do everything"/>
    <m-row icon="shield-check" hue="rose" label="Moderators" hint="2 people" chev/>
    <m-row icon="badge-check" hue="blue" label="Regulars" hint="6 people" chev/>
    <m-row icon="users" hue="slate" label="@everyone" hint="Everyone in the circle, under every role" chev/>
  </m-section>
  <m-btn kind="primary" icon="plus" tap>New role</m-btn>
</m-screen>
<figcaption>Circle settings › Roles: the owner, the circle's roles in order, and @everyone at the foot.</figcaption>
</figure>

### Why the order matters

The order of roles does two jobs. First, it decides whose colour a name is drawn in: a person's name takes the colour of their highest role that has one. Second, and more important, it limits who can manage whom. **Nobody can manage a role at or above their own highest.** A Moderator can give someone the Member role but can't make anyone a Moderator, or touch the Lead Moderator above them. That one rule is what stops a junior moderator from quietly promoting themselves.

### Why some roles make admins

A circle's description is a signed list: when someone renames a space, their device signs the new list, and every member's app checks that signature against the owner's grant before believing it. So a role that lets people change the circle's description has to let them sign it. In practice this means that a role with **Change the circle**, **Manage spaces** or **Manage roles** also makes its holders admins the owner has granted. Older versions of the app check a description exactly that way, which is why it was kept so.

## The eight permissions

| Permission | Lets people | On for @everyone at first? |
|---|---|---|
| Change the circle | Change its name, picture, colour, icon and banner, its welcome, and turn plugins on for everyone | No |
| Manage spaces | Add, rename, change, arrange and delete spaces; set slow mode and read-only | No |
| Manage roles | Make and change roles, and give them to people | No |
| Invite people | Bring people in, and see the invite link and invite word | Yes |
| Write | Send messages in chat spaces | Yes |
| Talk | Join voice spaces and talk | Yes |
| Share files | Add files in Files spaces | Yes |
| Ask Claude | Mention @Claude for an answer, where the circle has Claude on | Yes |

The first three are the powerful ones, and nobody but the owner has them until the owner says so. The other five are on for everyone, so a new circle works straight away: everyone can invite, write, talk, share files and ask Claude. You then take away what you want to restrict, rather than having to remember to grant everything.

**Ask Claude** is the newest of the eight. A version of the app from before it simply keeps the letter it doesn't know and passes it on unchanged, so mixing versions in one circle doesn't break anything.

## Making a role

1. In **Circle settings › Roles**, press **New role**. It is made at the bottom of the list, just above @everyone.
2. Under **Display**, rename it and pick a colour. You can leave a role colourless, for a role that grants permissions without changing how names look.
3. Under **Permissions**, switch on what the role lets people do. The switches are grouped the way Discord's role page groups them: the circle, members, chat, voice.
4. Under **Members**, tick who has it. Or, from anywhere, press someone in the members panel: their card has their roles, and whoever may manage roles can change them there.

To change a role's place in the order, drag it by its handle, or use **Move up** and **Move down** in its menu.

<figure>
<m-screen title="Moderators" back>
  <m-tabs items="Display|Permissions|Members" active="Permissions"/>
  <m-section>
    <m-row label="Manage spaces" hint="Add, rename, change, arrange and delete spaces" switch="on"/>
    <m-row label="Invite people" hint="Bring people in, and see the invite link" switch="on" tap/>
    <m-row label="Manage roles" hint="Make and change roles, and give them to people" switch="off"/>
  </m-section>
</m-screen>
<figcaption>A role's permissions, each a switch.</figcaption>
</figure>

> **Tip.** Keep the role list short. Most circles need at most three roles: something like Moderator (a colour and Manage spaces), Regular (a colour, nothing extra) and perhaps Guest (no Write in certain spaces). Permissions that only matter in one place are better handled with that space's own permissions, below.

## A space's own permissions

Each space can change the rules for itself. Open the space's settings, then **Permissions**. For each role, and for @everyone, each permission has three settings:

- **Deny**: not here, whatever the circle's roles say;
- **As the circle says**: leave it to the circle's roles, which is the default;
- **Allow**: yes here, even if the circle's roles say no.

The classic example is an Announcements space where only moderators can write: **Deny** Write for @everyone, **Allow** it for Moderators. Everyone can still read and react. Or a voice space for a weekly talk where only speakers may Talk: Deny Talk for @everyone, Allow it for Speakers.

<figure>
<m-screen title="Announcements · Permissions" back>
  <m-section title="@everyone"><m-tri label="Write" on="deny" tap="deny"/></m-section>
  <m-section title="Moderators"><m-tri label="Write" on="allow"/></m-section>
</m-screen>
<figcaption>An Announcements space where only Moderators write: Deny for @everyone, Allow for Moderators.</figcaption>
</figure>

Uplink works a space out the way Discord works a channel out. It starts from what the person may do in the circle as a whole, then applies the space's setting for @everyone, then the space's settings for the person's roles together, where one role's Allow outweighs another role's Deny, and either outweighs @everyone's. The owner and admins (including anyone whose role makes them one) are never held back by a space's permissions: they could take the setting away themselves anyway.

## Admins-only voice spaces

Sometimes a call should be closed, full stop: the moderators' meeting, say. In a voice space's settings, under **Call**, switch on **Admins only**. Everyone still sees the space in the sidebar, with a lock beside its name, but the call is shut to all but the owner and admins (and anyone whose role makes them an admin), whatever any role or space permission says.

This isn't just the app hiding a button. The call's room on the relay is bound to the owner's key and joined with the owner's signed list of admins. The relay refuses anyone else, and if an admin is demoted while in the call, they're put out of it. (On a relay too old to know this, the call is joined as an ordinary one, so keep to Uplink's own relays or an up-to-date one of your own if it matters.)

## Moderation

### Kick

The owner or an admin can kick someone: press them in the members panel or on their card, then **Kick or ban**, then **Kick**. The app asks first: "Kick Alex from Book Club? They leave now, and can come back if someone invites them again." Their app leaves the circle at once, and nobody in it hears them again. If they are invited later, they can come back.

<figure>
<m-screen>
  <m-menu title="Alex Rivera">
    <m-item icon="badge-check">Roles</m-item>
    <m-item icon="crown">Make admin</m-item>
    <m-item icon="log-out" danger tap>Kick from Book Club</m-item>
    <m-item icon="ban" danger>Ban</m-item>
  </m-menu>
</m-screen>
<figcaption>A member's moderation choices, for the owner and admins.</figcaption>
</figure>

### Ban

**Ban** goes further: "They're removed now and can't come back." Invites no longer let them in, from a link, an invite word or a friend. The members list has a **Banned** section, where an admin can **Unban** someone.

Both kick and ban are recorded in the system space, so everyone can see that a moderator acted and on whom.

### Reporting

Not everything is a circle's own business. If someone is abusive, threatening or posting something illegal, report them to Uplink: press and hold the message (or right-click it) and choose **Report**, or use **Report** on the person's card. Pick a reason and add a note if you like. For a message, the report carries that message and a little of the conversation around it, sealed so only Uplink's reviewers can read it. Nobody else in the circle sees that you reported.

Reporting a person also offers to block them. Your reports are listed in **Settings › Privacy › Reports you've made**, on that device. Uplink's terms say reports are acted on within 24 hours. The circle's own moderators can act faster, which is exactly why the circle has them.

### Blocking

Blocking is personal: it hides someone from you everywhere, without affecting anyone else in the circle. It's in **Settings › Privacy › Blocked** and on any person's card. Part Seven covers it with the rest of privacy.

## The circle's key, and when it changes

Here is where a sealed circle is different from a server-run one. On a server that reads everything, removing someone is simple: the server stops sending them messages. In a circle, the relay can't read anything, so it can't decide who may read what. The members' own devices have to make sure a removed person can't keep reading.

### Seeds and keys

Every circle and every space has a secret seed, which every member's app holds; it's part of what an invite gives you. In the early days, a circle's messages were sealed with keys made from those seeds alone. That had a weakness: someone who was banned still had the seeds, and a modified app could have gone on reading everything said after, silently.

### A new key when someone is removed

So now, **when the owner or an admin kicks or bans someone, their device makes the circle a new random key.** It signs a short header naming the key's number (its epoch: 1, 2, 3 and so on) and hands the key to each remaining member's device, sealed for that device alone. Every device keeps a key pair of its own for this, its circle inbox. The person who was removed gets no box.

From then on, everything said in the circle (its description, its joins, every space's chat, call setup, Files entries) is sealed under a key made from both the new epoch's key and the seed. The seed alone opens nothing new, and an older epoch's key opens nothing newer. Anything still arriving sealed the old way is dropped once the newer key is known, after a moment's grace.

The removed person may have kept what was said before they left; nothing can take back what a device already saw. But nothing said afterwards can be read by them, even with an old or altered app.

> **Note.** A device running a version of Uplink from before 26 November 2026 doesn't understand circle keys. Such a device is locked out of a circle at its first removal, until it updates.

### A new key every week

Removals aren't the only risk. If someone copied a device's secrets once, a key that never changes would let them read forever. So circles also renew their key **every week**. The device of an owner or admin, online with the circle open, makes a new key once the newest one is 7 days old and something has been said under it. Larger circles renew less often, because each renewal means a sealed box for every member device:

| Member devices in the circle | Renewed every |
|---|---|
| Up to 1,000 | 7 days |
| Up to 10,000 | 14 days |
| More | 30 days |

Each device also renews its own circle inbox every 7 days, keeping old ones 38 days so late messages still open. Together, these mean a copy of a member's device can read a circle for about two weeks at most before it falls behind.

### Renew it now

Owners and admins can also renew the key on demand: **Circle settings › Overview › Encryption › Renew this circle's key**. The app says "Making a new key…" and then confirms. Old messages stay readable for everyone still in; only what's said next uses the new key. Use it if you suspect a member's device has been compromised, or simply after a tense week.

<figure>
<m-screen title="Overview" back>
  <m-section title="Encryption" foot="A new key now. Old messages stay readable for everyone still in.">
    <m-row icon="key-round" hue="green" label="Renew this circle's key" chev tap/>
  </m-section>
</m-screen>
<figcaption>Owners and admins can give the circle a new key at any time.</figcaption>
</figure>

### Post-quantum boxes

When a circle's new key is handed out, each box is sealed with both ML-KEM-768 and P-256, the same hybrid that protects direct messages (Part Seven explains why). That covers the circle's room, its chats, its call setup and its Files. Devices on older builds or set to Standard encryption get P-256 boxes, and circles above 2,000 member devices use P-256 for everyone, to keep the boxes small.

### Files under the key

A Files space's entries (each file's own key and thumbnail) are sealed under the circle's newest key as well. So someone removed can't open files added after they left. A device on a build before 0.13.23 stops seeing new files once the circle has a key, and the list may briefly show "Waiting for keys…" while a device catches up.

## Moderation in practice

A few habits make a circle easy to run.

- **Give moderators Manage spaces, not Change the circle**, unless they need to edit the welcome or plugins. Manage spaces covers slow mode, read-only and arranging, which is most day-to-day moderation.
- **Use space permissions for one-off rules.** "Only Speakers talk in Stage" belongs on the Stage space, not on a new role.
- **Prefer kick to ban for a first offence.** A kick is a firm message that leaves the door open; a ban closes it.
- **Let the system space be your log.** Joins, kicks, bans and admin changes all land there, and so do circle relay offers. Read it now and then.
- **Renew the key after removing someone you're worried about.** It renews by itself on the removal, but an extra renewal costs nothing.

The next chapter turns to two unusual kinds of space: one you walk around in, and one that reaches people without the app.
