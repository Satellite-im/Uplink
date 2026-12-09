# 16. Blends and Claude

A circle is deliberately a closed room: sealed with its own keys, run by its own owner, invisible to everyone outside. That is right for most of what a circle does. But groups don't live in isolation. Two gaming clans want to play together on Saturday; a band's circle and its fans' circle want a shared listening party; a company's circle and a client's circle need one channel for a project. And sometimes a group wants a very different kind of participant: an assistant who knows things, reads the chat, and answers questions.

This chapter covers the two ways a circle reaches past itself. **Blends** let several circles share one space, without any of them giving up its own keys, members list or moderators. **Claude in a circle** lets members ask an AI model questions right in the chat, paid for with a key the circle's admin provides.

## Blends

A blend is a single space shared by up to **eight circles**, the host included. Everyone in any of those circles is in one chat and one call. Each message, and each person in the call, carries a small tag naming the circle they came in by, in that circle's colour, so you always know who's from where.

The blend's mark is three overlapping circles in red, green and blue, like a colour blend. It's drawn beside the space's name in every circle that has it.

### What each circle keeps

The interesting part of a blend is what it doesn't share. Each circle's description (its seed, its list of spaces, its members, its roles) stays within that circle. Joining a blend doesn't give the other circles a look at your sidebar or your member list. The blend appears in each circle's sidebar as one more space, and that's all.

The blend's chat and call are sealed under a **key of the blend's own**, never one of the circles' keys. No guest holds the host's circle key, and the host holds no guest's. The host circle's admin device announces the blend's key in a signed list, sealed once for each circle under a secret only that circle holds, so each circle opens only its own box. Guests believe that list only if it's signed by the host's owner or an admin the owner granted.

When a circle leaves a blend, or is taken out, the host makes a new key and hands it only to the circles still in. The circle that left reads nothing said afterwards, and keeps what it saw before: the same rule as removing a member from a circle (Chapter 13), applied one level up.

### Opening a space to blend

Any space can be opened to blend by someone in its circle who may manage spaces. Press and hold the space (or right-click it), and choose **Open to blend**. The space doesn't look any different yet: it becomes a blend once another circle is in it.

<figure>
<m-screen>
  <m-menu title="Saturday raid">
    <m-item icon="pencil">Space settings</m-item>
    <m-item icon="shapes" hint="Then invite a circle: it shows as a blend once one is in" tap>Open to blend</m-item>
    <m-item icon="check-check">Mark as read</m-item>
  </m-menu>
</m-screen>
<figcaption>Opening a space to blend, from its menu.</figcaption>
</figure>

### Inviting a circle

Then choose **Invite a circle**. You can send the invite three ways, all from one drawer:

- **One of your own circles**, with a single press. If you're in both circles and may manage spaces in the other, it joins at once.
- **A friend in the app**, who must be able to manage spaces in their circle to accept it.
- **A link**, to hand over any way you like; **Show the link** displays it again.

Invites last a week. Until one is taken up, the drawer shows "One invite is waiting", with **Call it back** to cancel it.

<figure>
<m-screen title="Invite a circle" back>
  <m-section title="Your circles">
    <m-row icon="users" hue="indigo" label="Night Owls" hint="You can add it now" tap/>
  </m-section>
  <m-section title="Elsewhere">
    <m-row icon="user-plus" hue="green" label="A friend" hint="An admin of their circle takes it up" chev/>
    <m-row icon="link" hue="blue" label="Show the link" hint="Anyone who may manage spaces in a circle can use it" chev/>
  </m-section>
  <m-section foot="Up to 8 circles can share one blend, yours among them."></m-section>
</m-screen>
<figcaption>Inviting another circle into a blend: one of yours, a friend's, or a link.</figcaption>
</figure>

### Joining a blend

On the guest circle's side, someone who may manage spaces takes the invite up. From a friend's invite, it arrives as a card. From a link, open the guest circle and choose **New space › Join a blend**, then paste it. The blend is then listed among the guest circle's own spaces, and every member of the guest circle can see it, read it and talk in it, as their roles allow.

Members don't join a blend individually. They come into it with their circle: "People come into a blend with their circle." Add someone to your circle and they're in its blends too; remove them, and they're out.

### Inside a blend

A strip under the blend's name in the chat says it's shared, "Hosted by Book Club", and opens the **blend's drawer**:

- **In the blend**: each circle with who is here from it right now ("Nobody here now", "One here now", or a list).
- **Invite a circle**, for the host's managers.
- **Leave the blend**, for a guest circle's managers.

<figure>
<m-screen title="Saturday raid" back>
  <m-bubble from="them" name="Jo · Night Owls" time="20:02">Ready when you are</m-bubble>
  <m-bubble from="them" name="Sam · Book Club" time="20:03">Two minutes, finding my headset</m-bubble>
  <m-bubble from="me" time="20:03">Starting the call</m-bubble>
</m-screen>
<figcaption>In a blend, each message carries the name of the circle its writer came in by.</figcaption>
</figure>

If you're in more than one of the blend's circles, a **Writing as** chip beside the composer says which circle your messages are tagged with; press it to change. The blend then opens as that circle has it, with that circle's roles applying to you. While someone types, the chip slides to the end of the line so the typing indicator has room.

The call works like any voice space's, with each person's tile tagged by circle.

### Moderating a blend

Each circle's admins moderate their own people in the blend: a Night Owls admin can remove a Night Owls member's message. The **host circle's** admins moderate everyone, and can **Take {circle} out** of the blend entirely.

The host can also **End the blend**, which takes every other circle out at once: "Turning it off takes every other circle out." A guest that has been taken out sees "Your circle is no longer in this blend", with **Remove it from the list** to tidy its sidebar.

### What blends are for

- **Two communities meeting**: a tournament between clans, a joint book club meeting, a collaboration between two open-source projects.
- **A company and its clients**: one blended space per client project, where the client's circle sees that space and nothing else of yours.
- **A network of local groups**: up to eight chapters sharing one announcements or coordination space, each running its own circle.

> **Tip.** Blend a single space, not your General. A dedicated space for the shared purpose keeps each circle's own chat its own, and makes it obvious to everyone where they're talking in front of strangers.

## Claude in a circle

Claude is an AI model made by Anthropic. A circle can bring Claude in as a participant: anyone allowed writes **@Claude** and a question in a space, and Claude answers in the chat, with the conversation so far as its context. It's useful for the questions a group asks itself: what did we decide about the venue, summarise the last hour, how do I fix this error, what's the capital of Burkina Faso.

### Why it works the way it does

A circle is sealed end to end, so Uplink's relay can't read a question and can't answer one. Claude therefore answers **from a member's device**: the device of the owner or admin who set it up. That device reads the question like any member would, sends it with the chat before it to Anthropic, and writes Claude's answer back into the space.

This has three consequences worth understanding:

1. **Questions go to Anthropic.** When someone asks @Claude, the question and as much of the chat before it as fits are sent from the answering device to Anthropic's API. Everyone in a circle with Claude on should know that.
2. **The answering device must be on.** Like an SMS space's texting phone, the device that answers must be running Uplink and connected. A question older than five minutes when that device hears it (because it was asleep, say) is left unanswered rather than answered late.
3. **The circle pays.** The owner or admin provides their own Anthropic API key, and Anthropic bills that key for every answer.

### Setting it up

Whoever has **Change the circle** opens **Circle settings › Plugins › Claude** on the device that should answer.

1. **Anthropic API key**: at console.anthropic.com, open API keys, make a key for Uplink, and paste it. The key is kept on this device alone, in its keychain, never in the circle's description, where every member (and anyone with an invite) could read it and spend it. The settings show only the key's last few characters: "Ends in …".
2. **Claude answers with**: the model. Claude Opus 5.5 is the default, "the most capable"; Claude Sonnet 5.5 is "fast and capable, for less"; Claude Haiku 5.5 is "the fastest, for the least".
3. **Answer from this device**: confirms this device as the one that answers. Only one device in the circle does.
4. **Everyone can ask**: on by default. Off means only roles given the **Ask Claude** permission can.

<figure>
<m-screen title="Claude" back>
  <m-section title="The key" foot="Kept on this device alone, never in the circle's list.">
    <m-row icon="key-round" hue="amber" label="Anthropic API key" value="Ends in 7Qx2" chev/>
    <m-row icon="sparkles" hue="purple" label="Claude answers with" value="Claude Opus 5.5" chev/>
    <m-row icon="laptop" hue="blue" label="Answer from this device" switch="on"/>
  </m-section>
  <m-section>
    <m-row icon="users" hue="green" label="Everyone can ask" hint="Each person can ask 15 questions an hour" switch="on"/>
    <m-row icon="list-checks" hue="slate" label="Feedback board" value="No feedback board" chev/>
  </m-section>
</m-screen>
<figcaption>Circle settings › Plugins › Claude, on the device that answers.</figcaption>
</figure>

Once it's on, the circle says "Claude is in Book Club. Anyone who may ask can write @Claude in its spaces." **Take Claude out** stops it answering and forgets the key on that device.

### Asking

In any space's chat, type **@Claude** (it's in the mention list, like a member) and your question. Claude answers **in the question's thread**: if you asked in the main chat, a thread starts on your message and the answer goes there, so a long answer never floods the chat. Follow-up questions in that thread see Claude's earlier answers as context.

Claude speaks as a member of its own, with its own picture (a clay-coloured spark on ivory) and an **AI** tag beside its name. It has its own key pair, made on the answering device, so its messages are signed as Claude's rather than as the admin's. A member's app draws a message as Claude's only if it comes from the identity the circle's description names, so nobody else can pretend to be Claude.

<figure>
<m-screen title="General" back>
  <m-bubble from="me" time="18:40">@Claude what did we decide about the venue last week?</m-bubble>
  <m-row-raw><m-btn kind="secondary" icon="message-square">1 reply · Claude, now</m-btn></m-row-raw>
</m-screen>
<figcaption>A question to @Claude; the answer arrives in the message's thread.</figcaption>
</figure>

### What Claude knows

- **The chat**: the space's history before the question, as much of what the answering device holds as fits in the model's context.
- **The circle's Notion**, if the circle has the Notion plugin on: Claude can search it and read pages through the circle's Notion connection.
- **A feedback board**: admins can name a Notion database as the circle's **Feedback board**. Claude can then list what's on it and file new bugs and ideas there when someone asks: "@Claude file a bug: the invite link opens the wrong circle".

Claude doesn't see other spaces, private conversations, or anything on members' devices.

### Limits

- **15 questions per person per hour**, so one member can't run up the key's bill.
- **Five minutes' freshness**: questions the answering device hears later than that are skipped.
- **One answering device**, which must be online.
- **Not in the App Store build** of Uplink.

The permission that controls asking is **Ask Claude**, the eighth circle permission, on for @everyone by default. To limit Claude to, say, a Members role, switch Everyone can ask off and give Ask Claude to that role, or deny it in particular spaces.

### Fixes from chat

There's one more part, for an unusual case: a circle of people who work on Uplink's own source code. On a computer, the owner can switch on **Fixes from chat** (Circle settings › Plugins › Claude). Then:

- **@Claude fix** and a description runs Claude Code, Anthropic's coding tool, on that computer, in a fresh copy of the code on a branch of its own. It may read and edit files, run the project's tools and commit; it never pushes anything anywhere.
- **@Claude stop** halts a fix in progress.
- **@Claude land** brings the finished fixes together onto the main line.
- **@Claude release** lands them and runs a release.

The settings choose the code's folder (found automatically, or fetched if empty), whether fixes are taken from one space or any, which devices may ask (the owner and that computer by default), and the most one fix may spend: $5, $10, $25 or $50, with $10 by default. It pays with the circle's key first, and Claude Code's own sign-in only if there's no key.

This is a tool for building Uplink itself, and most circles will never see it. But it shows how far the idea stretches: a group chat where you can describe a bug, and a little later find a fix waiting on a branch.

## Two ways out of the room

Blends and Claude both open a circle's door a little, and both are designed so that opening it doesn't hand anyone the keys. A blend shares one space under a key of its own, and each circle keeps its members and moderators. Claude answers through a single member's device, with a key that never leaves it, and sends only what's asked to Anthropic. Knowing where each door leads is what lets you open it with confidence.
