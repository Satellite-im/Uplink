# 17. Calls

Uplink has two kinds of call, and they turn out to be the same thing underneath. The first is the call that lives in a circle's voice space: it is always open, like a room with the door ajar, and people drift in and out of it. The second is the call you make to a friend: you press a button, their devices ring, and the two of you talk. Everything in this chapter, from muting to screen sharing to the layouts, works the same way in both. Where something differs, it says so.

Before going into the buttons, it helps to know three things about how a call is built, because they explain most of the choices you will meet.

- **Sound and picture are sealed end to end.** A call's audio and video are encrypted between the devices in it, using the same standard (DTLS-SRTP) that browsers use for video calls. Whatever carries the call along the way, the relay included, passes on sealed packets it cannot open.
- **Calls go through the relay first.** Every call starts by going through a TURN server that sits beside Uplink's relay. That is what lets a call get through almost any network: a phone on mobile data, a hotel's Wi-Fi, a school or office network that blocks most things. It is also what keeps your internet address away from people who are not your friends.
- **A call is not a phone call.** Uplink has no push service and no telephone network behind it. A device rings because it is connected to the relay at that moment. That one fact is why Android has a setting to keep the app connected after you close it, which comes up below.

## Joining a space's call

A voice space in a circle (the docs call it a chat-and-voice space) has a call that never ends. Nobody has to start it. You open the space, you see who is already in it above the chat, and you press **Join voice**. On a phone, a space with people already talking opens straight onto its call, since that is almost always why you opened it. On a computer, clicking a voice space in the circle's list joins it at once; if you only want to read its chat without joining, the space's menu has **Open**.

The circle's list of spaces shows who is in each voice space, with small marks for anyone whose camera is on or who is sharing a screen. A stage (more on those below) shows how many are listening instead.

The call is on your screen as soon as you press, before anything is connected, and a line at its top tells you what it is still waiting for. It moves through **Connecting…**, with steps such as *Reaching the relay server*, *Starting the microphone* (which takes a few seconds on a Mac) and *Joining the call*, then *Reaching Maya* until somebody can actually be heard, and finally **Connected** for a moment. People already in the call are drawn in grey until each one is really there for you. If the relay is lost partway through, the same line says **Reconnecting…**, and anyone you were already connected to is still heard while it does.

Some voice spaces carry a small lock by their name. Those are **Admins only** spaces: the call is shut to everyone but the circle's owner and admins, whatever roles or space overrides say. The relay holds the line too, so a member who is not an admin cannot join by any trick, and an admin who is demoted is put out of the call. This is useful for a moderators' room inside a public circle.

<figure>
<m-screen title="Lounge" back actions="shield-check">
<m-row-raw><span class="m-avatar" data-hue="rose">MC</span><span class="m-avatar" data-hue="blue">JO</span><span class="m-txt"><b>Maya and Jo</b><small>In voice</small></span></m-row-raw>
<m-btn kind="primary" icon="headphones" tap>Join voice</m-btn>
</m-screen>
<figcaption>A voice space shows who is already in its call, above the Join voice button.</figcaption>
</figure>

## Calling a friend

Open a chat with a friend you know by username and press the phone or camera icon at its top: **Voice call** or **Video call**. No space is made for this; the call is between the two of you. A group of friends can be called the same way from the group's chat.

The call rings on every device of theirs that is connected, phone, Mac and PC alike, for 35 seconds, with **Answer** and **Decline**. On a locked Android phone it takes the whole screen, the way a phone call does, and a friend's call can be answered or declined from the app's lock screen even when you have Lock the app turned on. Answering on one device stops the others ringing. Afterwards, both of you keep a line in the chat saying what happened: a missed call, a declined one, or no answer.

### Ringing when the app is closed

Here is where the lack of a push service shows. Android disconnects an app soon after you leave it, and a disconnected phone cannot ring. If you want to be rung anyway, switch on **Settings › Notifications › Ring when the app is closed**. The app then stays connected in the background:

- Android shows a small, quiet notification while it does, **Ready for calls**, and it costs some battery.
- Say yes when Android asks whether Uplink may run unrestricted, or press **Run while the phone sleeps** under the switch. Without that, a phone left untouched for a while may hold the app back, and a call can ring late or not at all.
- After the phone restarts, open Uplink once. A notification reminds you.

It is off until you turn it on. With it off, a call made while your app was closed simply shows as a missed call the next time you open the app. A computer rings whenever Uplink is open on it.

## In the call

The controls are few, and they mean the same thing everywhere:

| Control | What it does |
|---|---|
| Mute | Stops your microphone. |
| Deafen | You hear nobody and say nothing. Hear again undoes it. |
| Camera | Turns your video on or off. |
| Share screen | Shows everyone your screen, or one window. |
| Leave | Leaves the call. The space and its chat stay where they are. |

<figure>
<m-screen title="Lounge">
<m-row-raw><span class="m-avatar" data-hue="rose">MC</span><span class="m-avatar" data-hue="blue">JO</span><span class="m-avatar" data-hue="green">YOU</span></m-row-raw>
<m-row-raw><m-btn kind="secondary" icon="mic">Mute</m-btn><m-btn kind="secondary" icon="headphones">Deafen</m-btn><m-btn kind="secondary" icon="video"></m-btn><m-btn kind="secondary" icon="screen-share"></m-btn><m-btn kind="danger" icon="phone-off">Leave</m-btn></m-row-raw>
</m-screen>
<figcaption>The call's controls: mute, deafen, camera, share screen and leave.</figcaption>
</figure>

On a computer, a circle's space shows the call above its chat, and you can drag the line between them to give either more room. If you move to another chat while you are in a call, a small bubble of faces floats on top of everything; tap it to go back.

### Push to talk and the keyboard

On a computer, **Settings › Keyboard shortcuts** has the call's commands: **Mute or unmute**, **Deafen or undeafen**, and **Push to talk**. Push to talk is off until you switch it on; with it on, your microphone stays off in a call unless you are holding its key, which is the backquote key to begin with. You can move any of these to other keys from the same page. Push to talk also plays a soft sound as it opens and closes, part of the app's Satellite HUD sound set.

### Each person's volume, and the two mutes

Press and hold someone in the call (or right-click them on a computer) for their menu: **Mute for me**, **Volume for** them, **Add as a friend** and **Copy name**. The volume is yours alone, kept on your device.

<figure>
<m-screen>
<m-menu title="Jo">
<m-item icon="volume-x" tap>Mute for me</m-item>
<m-item icon="volume-2">Volume for Jo</m-item>
<m-item icon="user-plus">Add as a friend</m-item>
<m-item icon="copy">Copy name</m-item>
</m-menu>
</m-screen>
<figcaption>Pressing and holding someone in a call gives you controls that affect only what you hear.</figcaption>
</figure>

There are two mutes, and it matters that they are different.

- **Mute for me** affects only you. You stop hearing them, they are not told, and nobody else's call changes. Their row shows a crossed speaker and the words *muted for you*.
- **Mute for everyone** is a moderator's tool in a space. It needs a role with *Mute others*, ranked above the other person's. Nobody in the space hears that person, and they cannot unmute themselves: their microphone button shows a lock and says why when they press it. Everyone sees a lock and *muted for everyone* on their row, so it is clear it was not their own choice. It does not depend on the muted person's app behaving: every other app in the call silences them by itself.

A moderator's mute lasts while the person stays in the space. An admin's or the owner's is written into the space's roles, so it still holds when they come back tomorrow.

### A stage: a few speak, many listen

For a talk, a show or a town hall, whoever manages the space can open the call's menu and choose **Make it a stage**. From then on, everyone who joins listens: they hear the speakers and can write in the chat, but their microphone stays off. A listener can **Raise your hand**, which puts a hand by their name. A host presses and holds someone and chooses **Bring up to speak**, or **Move to the audience** to send them back. The menu counts how many are listening and how many hands are up, and **End the stage** lets everyone speak again.

Stages matter for more than manners. In an ordinary call every device connects to every other, which stops scaling somewhere past a dozen people. On a stage, listeners connect only to the speakers, never to each other, so a stage holds far more people.

## How the call looks

The call page is black, in every look the app has. That was a deliberate choice: faces and video read best on black, and a call should not change colour when you change your theme. The chat beside it keeps the app's own colours.

### Layouts and the view button

A call can be drawn four ways. You choose with the **view** button: in a space's call it sits in the header beside the menu button, and in a friend's or group call it sits at the far end of the call's bar.

| Layout | What it does |
|---|---|
| Automatic | Picks for you. This is the default. |
| Grid | Everyone the same size. |
| Speaker | Whoever is talking, large, with the others in a strip. |
| Faces | Round faces, for a big call. |

<figure>
<m-screen>
<m-menu title="Call layout">
<m-item icon="sparkles" hint="Picks the layout for you" tap>Automatic</m-item>
<m-item icon="layout-grid" hint="Everyone the same size">Grid</m-item>
<m-item icon="user-round" hint="Whoever is talking, large">Speaker</m-item>
<m-item icon="users" hint="Round faces, for a big call">Faces</m-item>
</m-menu>
</m-screen>
<figcaption>The view button's menu, with Automatic chosen as it is to begin with.</figcaption>
</figure>

Automatic is not a fifth layout but a rule for choosing one. It starts as a grid of tiles. When a call with no video outgrows its tiles (there would be an overflow count, or tiles narrower than about 110 points), it switches to Faces. On a phone, while someone shares a screen, it switches to Speaker, since a shared screen is unreadable in a small tile.

A few details are worth knowing. In Grid, tiles keep between a 4:3 and a 3:4 shape and never shrink below a minimum size; people who don't fit are gathered into a **+N** tile that opens the full list. In Speaker, the large tile holds on to whoever is talking for a little over a second, so it does not flicker between two people interrupting each other. In Faces, faces shrink from large to small as the call grows. On phones, camera tiles take the shape of the picture they show; on computers with cameras on, every tile is one size, between square and 4:3. Tiles mark a *guest* who joined from a browser, and a bridged origin such as *Discord*. Your choice is kept on the device for every call.

On a computer, when there is video or a shared screen, people sit in a column beside it rather than under it, and the bar over a large screen or camera sits on a dark wash that hides itself when the mouse is still.

### Video and cameras

**Camera** turns your video on. Choose which camera in **Settings › Voice and video** or during the call. Phones have **Flip camera** to switch between front and back. You can pin anyone's video or shared screen so it stays large, and open it full screen.

## Sharing your screen

Open the call's menu (the three dots at its top) and press **Share screen**. It works on Mac, Windows, Linux and Android. On a computer, **Share screen** also sits beside **Leave**.

- **On a computer**, you pick a whole screen or one window. On a Mac, the first time, you have to allow Uplink in System Settings › Privacy & Security › Screen Recording and try again. The picker fills in its thumbnails as they arrive rather than waiting for all of them; on Windows and Linux the list is ready almost at once.
- **Its sound too.** On a Windows PC and a Mac, leave **Share sound too** on and what the computer plays goes with the picture. On a PC that is the window's own sound, or everything the PC plays if you share a whole screen. On a Mac it is everything the Mac plays, whichever you pick (macOS 14.4 or later, and the Mac asks once whether Uplink may record system audio). The call's own voices are always taken out, so nobody hears themselves echoed back. Linux and Android share the picture alone for now.
- **On Android**, the phone asks before it shares, and you can choose one app or the whole screen. A notification says *Sharing your screen* while it is on.

Everyone else sees your screen large and whole, never cropped. **Back to call** puts it away, and a line over the call says who is sharing, with **View** to bring it back. While you share, a line says *You're sharing your screen*, with **Stop**.

Some behaviour here follows from how the share is built. Your screen goes out in place of your camera, so while you share, people see your screen and not your face; your camera returns when you stop. The screen's sound travels beside the call rather than through your microphone, which means muting yourself does not silence it, a recording of the call does not include it, and captions do not write it out. If your role in a space cannot show video, it cannot share a screen either.

Anyone watching a screen shared with sound gets a speaker button beside **Full screen**. It sets how loud that sound is on their own device, from nothing to everything, with a button to silence it. That level is theirs and is kept for the next share. Deafened, they hear none of it.

## Keeping the call with you

A call rarely has your full attention, so Uplink tries hard to keep it within reach while you do other things.

### The popped-out picture

In a call with video or a shared screen, go to another chat, the list or Settings, and the call's picture comes with you, small, floating over the app. It shows the picture that matters most: a shared screen first, then whoever is talking, then the latest camera to come on. Your own camera appears only when it is all there is. In an open space, only a shared screen pops out.

Tap it, or move the pointer over it, for **Back to the call**, **Mute**, **Leave** and **Close**. Drag it to any corner and it snaps there, clear of the title bar and the message box, and stays in that corner next time. On a computer its corner button makes it larger or smaller. **Close** puts the picture away for this call only; the call goes on, and its bar comes back with a **Pop out** button. Pop out is also among the call's own buttons, for leaving the call's page with the picture showing.

On Android, leave the app during a video call or a shared screen (with the home button, or by switching apps) and it shrinks to a picture-in-picture window over everything, with **Mute** and **Leave**. Tap the window to come back.

### The mini window on a computer

The mini window is for playing a game or working full screen while you talk. In a call on a Mac or a Windows PC, choose **Mini window** from the call's dock, or press **Cmd+Shift+O** (**Ctrl+Shift+O** on a PC). The whole app window shrinks to a small one that stays above every other window, a full-screen game's included, showing the call's faces rippling as people talk, with **Mute**, **Deafen** and **Leave**. On a Mac it floats on every Space and beside full-screen apps. Pressing the shortcut again, going back to the full window, or the call ending puts the window back at its old size and place, with everything you had open still open.

Linux does not offer it. Most Linux desktops now run Wayland, where an app cannot keep its own window above others, so it would be a small window that falls behind the game.

### Controlling a call from another device

If you have Uplink on more than one device, a call can be on one of them while you hold another. The device in the call tells your other devices its state (muted, deafened, how loud) and takes their commands. On those other devices, a pill over every page says which device the call is on, with a microphone toggle. Press it for a remote control: a large mute button, **Deafen**, the call's volume on that device, **Leave**, and **Switch to this device**, which moves the call to the one in your hand.

This is useful in more situations than it sounds. You join on your computer, walk to the kitchen, and mute yourself from your phone. Or you join on your phone, sit down at your desk, and press Switch to this device. When a call does move away from a device, that device keeps a note saying so, with **Bring it back here**.

<figure>
<m-screen title="Remote control">
<m-p>In a call on Mac · Lounge</m-p>
<m-btn kind="secondary" icon="mic" tap>Mute on Mac</m-btn>
<m-row-raw><m-btn kind="secondary" icon="headphones">Deafen</m-btn><m-btn kind="danger" icon="phone-off">Leave</m-btn></m-row-raw>
<m-btn kind="primary" icon="smartphone">Switch to this device</m-btn>
</m-screen>
<figcaption>The remote control on your phone while the call itself is on your Mac.</figcaption>
</figure>

## Guests from a browser

Someone without the app can join a space's call from a web browser. Copy the space's link from its menu (**Invite people**) and send it. They open it, choose their microphone and camera, and press **Join** as a guest, or sign up with a username that the browser keeps. Guests are marked as such on their tiles. They are in the call like anyone else: they hear and are heard, and their volume and mute work for you as anyone's do.

The full web app at satellite.im/app is the same idea taken further: an Uplink you can sign in to from any browser, with calls and Files spaces included, though without the things a browser cannot do, such as Tor or the VPN.

## Discord voice, bridged

If someone has linked a Discord server (Chapter 19 explains how), its voice and stage channels appear in Uplink as a group of spaces, with who is in each. Press one and Uplink's bot joins that Discord channel for you, carrying sound and chat both ways. People in Discord see the bot speak as *Uplink · your name*. People in Discord are marked as such in the call, and their volume and mute work for you like anyone else's.

## How a call reaches the other person

This is the part of calls most people never think about, and it is also where Uplink has made its most careful choices about privacy.

### Through the relay first

Every call starts through the relay's TURN server, which relays the sealed packets between you. The relay can see that two devices are talking and roughly how much, but not a word or a frame of what passes. Going through TURN means the people you call never learn your internet address, which would otherwise tell them roughly where you are.

### Direct only with friends

A direct path between two devices is faster and lighter than one through the relay, so Uplink does use one where it is safe: only between friends, and only when both of you allow it. A device may connect straight to a friend's device when **Direct** is on (it is on by default on every device) and you have not chosen **Only through link helpers**. It never connects straight to somebody in a space who is not your friend, and a call that is relay-only and fails is not quietly retried some other way. Calls that may go direct ask only the STUN server that sits beside the relay's own TURN server, and calls that are relay-only ask no STUN server at all, so no outside company is told you are on a call.

On builds that have no Direct route at all, an iPhone or a browser, the same choice lives in **Settings › Voice and video › Calls with friends**, as a switch called **Straight to friends**.

### Mask my IP address

If you would rather nobody learned your address, friends included, switch on **Settings › Security › Mask my IP address**. Every call, friends' too, then goes through TURN. It is the same choice as Direct's *Only through link helpers*, so turning on one turns on the other. The part of this book on security and privacy covers the further steps of hiding your address from the relay itself, with Tor or a second relay; even then, a call's sound still goes through the relay's TURN server, sealed.

## Sound settings

**Settings › Voice and video** holds everything about how you sound and what you hear. The call's menu has **Voice settings…** to reach it in the middle of a call.

- **Microphone and speaker.** On Windows, *System default* means Windows' communications devices, which is usually what you want for a headset.
- **Quality, stereo and music mode.** Music mode is for playing an instrument: it turns off the processing that would otherwise treat a sustained note as noise to be removed.
- **Noise removal.** Two engines, RNNoise and DeepFilterNet, clean background noise off your voice before it is sent. DeepFilterNet is heavier and better at keyboards and fans.
- **Echo cancelling.** On a Mac, calls use WebRTC's own echo cancelling, noise suppression and gain control, with processing at 48 kHz.

### Lower other sounds in calls

When a call starts, Apple's and Microsoft's systems like to turn down everything else the computer is playing. That is handy for a phone call and annoying when you are gaming or listening to music with friends. The switch **Lower other sounds in calls** (shown where the system supports it) is off unless you choose it.

<figure>
<m-screen title="Voice and video" back>
<m-section title="Calls">
<m-row icon="mic" hue="blue" label="Microphone" value="System default" chev/>
<m-row icon="volume-2" hue="blue" label="Speaker" value="System default" chev/>
<m-row icon="audio-lines" hue="purple" label="Noise removal" value="DeepFilterNet" chev/>
<m-row icon="volume-x" hue="amber" label="Lower other sounds in calls" switch="off" tap/>
</m-section>
</m-screen>
<figcaption>Settings › Voice and video, where Lower other sounds in calls is off unless you choose it.</figcaption>
</figure>

On a Mac, with it off, Uplink does not use Apple's voice processing at all, so other apps keep their volume. One consequence is that with it off, a microphone or speaker chosen inside the call is not honoured; the call follows your macOS Sound settings instead. On Windows, the switch only keeps Uplink's own sounds up, because Windows lowers other apps by its own rule. The row **Open Windows' sound settings** takes you to the Communications tab, where *Do nothing* stops it.

### Bluetooth headsets on a Mac

Bluetooth headsets have a well-known problem: when their microphone is in use, they drop into a low-quality call mode, and everything sounds like a phone line. On a Mac, Uplink notices when that has happened (the speaker is a Bluetooth device running below 44.1 kHz, the call is using the system microphone, that microphone is the headset's, and the Mac has a built-in one). It says so in a line under the call's status, and offers one press to make the Mac's own microphone the system input, which restores the headset's full quality for listening. A cross dismisses the line for that headset. Uplink also lets go of a Bluetooth headset's microphone a few seconds after you mute, so the headset can return to full quality while you only listen. Windows cannot tell an app about this, so the line is not shown there.

> **Tip.** If a call sounds thin on a Mac with AirPods, press the line that appears under the call's status. If it does not appear, choose the MacBook's microphone in System Settings › Sound yourself; your AirPods will go back to high-quality sound.

## Plugins that add to calls

Several plugins put more into a call: **Record call**, **Scribe**, **Live captions**, **Watch together**, **Soundboard**, **Voice changer**, **Auto leveler** and **Spotify**. They show in the call's menu, and Record call, Soundboard and Spotify put a button in the space's header as well. The next chapter goes through each of them.
