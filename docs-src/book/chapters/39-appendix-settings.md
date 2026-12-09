# Appendix A: Every setting

This appendix walks through Settings from top to bottom as it stands in version 0.13.43, one line for each place and what it holds. It is meant for looking things up rather than reading straight through. Two things make Settings easier to use than any list:

- **Search.** The field at the top of Settings finds any choice by its name, including choices inside plugins and on pages several levels down. Typing "Tor", "PIN" or "fastest" goes straight to the row.
- **Rows open pages.** Where a row has a switch and also a page of its own, pressing the switch turns it on or off, and pressing the rest of the row opens its page.

Some sections appear only where they make sense. Sections about texts are on an Android phone only. A computer has its own sections in place of **This phone**. Developer and API appear only in developer mode.

<figure>
<m-screen title="Settings">
  <m-field placeholder="Search settings"/>
  <m-section>
    <m-row icon="puzzle" hue="indigo" label="Plugins" hint="Discover, yours, updates" chev/>
    <m-row icon="user-round" hue="blue" label="Me" hint="Profile, number, account" chev/>
    <m-row icon="sun-moon" hue="indigo" label="Appearance" hint="Uplink · dark" chev/>
    <m-row icon="keyboard" hue="slate" label="Keyboard shortcuts" chev/>
  </m-section>
  <m-section>
    <m-row icon="message-square" hue="blue" label="Messages" hint="Enter sends" chev/>
    <m-row icon="shield-check" hue="purple" label="Security" hint="3 of 4 protections on" chev tap/>
    <m-row icon="globe" hue="green" label="VPN" hint="Off" chev/>
    <m-row icon="lock" hue="green" label="Privacy" chev/>
  </m-section>
</m-screen>
<figcaption>The top of Settings, with search above everything; Plugins comes first.</figcaption>
</figure>

## Plugins

The first row of Settings, and a whole page of its own. It used to be a separate Marketplace in the rail.

- **Discover**: plugins you can add, built in or from other developers, on shelves.
- **Yours**: the plugins you have added, each opening its own page of choices.
- **Updates**: new versions of your plugins waiting, with a count on the row.
- **Make your own**: how to build a plugin, and the submission form.
- Each plugin's settings live on its page here: the Wallet, Record call, Scribe, Translate, Spam filter, Human check, Game activity, Music activity, Notion, Spotify, Claude for a circle's admins, the networks such as Telegram and Signal, and the rest. Searching Settings for a plugin, or for one of its choices, opens it.

The Plugins page isn't offered in the browser version of the app.

## Me

- **Me** holds you:
  - **Profile**: your name, picture, banner, status, and your look (nameplate, picture border, name effect, profile effect, frame).
  - **Show me as**: Online, Away, Busy or Invisible.
  - **Your number**: verifying your phone number with a texted code.
  - **Your handle**: your username.
  - **Account**: your password (or **Set a password** if you never chose one), your recovery words (**See the words again**), the devices signed in to your account, and signing out (**Sign out and delete everything here**).
  - **Linked accounts**: Discord, X, Telegram, GitHub and others you have linked, to show on your profile and help friends there find you.
  - **Encryption key** and **Being found**: whether people who have your number can find you on Uplink.
  - **Your data**: **Remove everything about me**.
  - A row saying **Your account moved to new keys** appears after you started over on another device, with "This wasn't me" for 24 hours.
  - A **Not on your list** warning appears if a device holding your words isn't on your account's list.
- **Friends joining**: handles you watch for on other networks, and who among them has joined Uplink.

## Appearance

- **Appearance**:
  - **Look**: Uplink (with its Mist and Lamplight packs) or Sharp; **Make your own look**, **Paste a look's code**, **Open a look from a file**, and **Custom CSS**.
  - **Theme**: System, Light or Dark.
  - **Bubbles**: the colour of your own message bubbles.
  - **Text**: the font (Default, or Readable, drawn in Atkinson Hyperlegible Next) and **Text size**, from 80% to 150% in steps of 5, for every word in the app.
  - **Profile picture borders in chats**: on, or only while the pointer is over a picture.
- **Language**: the app's language, or Automatic to follow the device; 28 languages, four of them drawn right to left.
- **Chat background**: a background for every conversation.
- **Emoji**: the emoji set (this phone's own, Noto, Twemoji, OpenMoji or Outline), and **Large emoji** for messages that are only emoji.
- **Effects**: **Message effects** on or off, and every screen effect to preview.
- **Sounds**: on or off, a **New message** and **Ringing** preview, and **Loudness of the other sounds** with **Hear it**. Everything but ringing and a new message plays at a third of full loudness by default.

## Keyboard shortcuts

Every shortcut in groups (Calls, Go to, Conversations, Writing), each pressable to give it other keys or none, and **Put every shortcut back**. Push to talk is switched on here too. Shortcuts are kept per device.

## Messages

- **Messages**:
  - **RCS** (Android): Set up RCS, the Google Messages connection, and using it on a Mac or PC.
  - **Writing**: **Enter sends**, **Faces to emoji** (turns :D and <3 into emoji, on by default), and **Ask before a slide deletes**.
  - **Summaries**: **Summarize unread conversations**, using the device's own model where it has one.
  - **Reactions**: **Attach reactions to messages**, for texts with people who don't have Uplink.
- **Receipts** (Android): ask for **Delivery reports** and send **Read receipts**, and what the clock, one tick, two ticks and the lock beside a message mean.
- **Notifications** (Android): **Notifications** and **Sound and vibration**, **Message previews**, the **Copy code button** on sign-in codes, **Mentions in spaces**, **Joins in circles**, **Conversation bubbles**, and, beside Google Messages, showing Uplink's notifications in place of Google Messages' and making Google Messages' silent. **While the app is closed** explains keeping Uplink able to be reached.

## Voice and video

- **Devices**: Microphone, Speaker or headset, and Camera.
- **Volume**: **Microphone level** and **Output**.
- **Sound**: **Noise suppression**, **Echo cancellation** (off for headphones only), **Automatic gain**, **Stereo**, **Music mode** (the microphone as it is, for music, with headphones), **Quality** and **Bit rate** (up to 510 kb/s stereo), and **Lower other sounds in calls** where the computer supports it, with **Open Windows' sound settings** on Windows.
- **Video quality**: the most a picture is sent at, up to 4K where the camera and connection allow.
- **Test**: **Hear yourself** through the chosen speaker.
- **Calls with friends**: **Straight to friends**, on devices without the Direct route.

Volume, noise suppression and devices change at once; the rest from the next call.

## Security

One short page: a shield counting the protections that are on (post-quantum, IP masked, hidden from the relay, app lock), then a switch for each. Pressing a row opens its own page.

- **Post-quantum encryption**: on by default; its page, **Encryption method**, sets Post-quantum or Standard side by side, with what each costs.
- **Mask my IP address**: calls and links with friends only through the relay and link helpers, so nobody you talk to learns your address. Its page also holds **Hide it from your relay too** and, while going through another relay, **Two hops**.
- **Route through Tor**: everything Uplink connects to goes through Tor, so your relay doesn't learn your address either. Not in a browser or on an iPhone.
- **Route through another relay**: a second relay carries your connection to yours; its address is typed the first time.
- **Lock the app**: a PIN of 4 to 8 digits, **Unlock with fingerprint or face**, **Lock after** (at once, 1 minute, 5 minutes or 1 hour), **Change PIN** and **Lock now**.
- **I think a device of mine was copied**: **Start over with new keys**.
- **Encrypted texts** (Android): encryption for texts with one person, **Find people who have Uplink**, **This phone's key** and **New key for this phone**.

<figure>
<m-screen title="Security" back>
  <m-section foot="3 of 4 protections on">
    <m-row icon="atom" hue="purple" label="Post-quantum encryption" hint="ML-KEM-768 beside P-256 for every message" switch="on" chev/>
    <m-row icon="eye-off" hue="green" label="Mask my IP address" switch="on" chev/>
    <m-row icon="onion" hue="purple" label="Route through Tor" switch="off" chev/>
    <m-row icon="route" hue="blue" label="Route through another relay" switch="off" chev/>
    <m-row icon="lock-keyhole" hue="amber" label="Lock the app" switch="on" chev/>
  </m-section>
  <m-section>
    <m-row icon="rotate-ccw-clock" hue="rose" label="I think a device of mine was copied" hint="Start over with new keys" chev tap/>
  </m-section>
</m-screen>
<figcaption>Settings › Security: a switch for each protection, and Start over with new keys below.</figcaption>
</figure>

## VPN

Beside Security. The switch and its state, **Exit relay** (where you leave through, with pings), **This month** (data used, when it starts again, and data bought), **Buy more** (1, 5 or 20 GB for Stardust), and **Signed by** (the wallet that signs connections). On Android, Mac, Windows and Linux.

## Privacy

- **Share usage**: whether the app tells Uplink's analytics what you do in it, never what you write. On unless you switch it off.
- **Blocked**: people you have blocked.
- **Reports you've made**: what you reported, and what happened.
- **Archived**: archived conversations.

## This phone

On an Android phone:

- **Texts**: Uplink as your texting app, or beside Google Messages, coming from another texting app, and **Picture messages** with a report to copy when one fails.
- **Android**: default apps, **Allow restricted settings** until the app is on the Play Store, contacts and phone number permissions, and **Android's store of texts**.
- **Ghost Keyboard**: **Offer sign-in codes to Ghost Keyboard**.
- **Computers**: pair and unpair computers, and **Battery use** to keep the phone reachable.

On a computer, this group holds the computer's own section, with pairing to your phone.

## Routes

A summary card, then a switch for each route; each row opens its own page.

- **Relay server**: Uplink's relays with their pings and the map, **Use the fastest relay**, **Your relays** (up to twenty added by address), a relay of your own by address with **Check it and use it** and **Go back to Uplink's relay**, **Show in the title bar**, and **Run a relay, earn Stardust**.
- **Direct**: on or off, and **Only through link helpers**.
- **Local network**: on or off, and what it has found.
- **SMS** (Android): data texts when the relay can't be reached.
- **LoRa**: the board, its port or address (**Use this board**), and the friends heard on the mesh.
- **Checking the relay**: what was checked and when, and **Check now**.
- **People you can reach**: each person with the routes that last carried something each way; press one to send a test.
- **Lately**: how recent messages went.
- **Invite someone by text**.

<figure>
<m-screen title="Routes" back>
  <m-section foot="4 of 5 routes ready · 12 people">
    <m-row icon="network" hue="blue" label="Connected" switch="on"/>
  </m-section>
  <m-section>
    <m-row icon="globe" hue="blue" label="Relay server" hint="Frankfurt · 18 ms" switch="on" chev tap/>
    <m-row icon="link-2" hue="blue" label="Direct" switch="on" chev/>
    <m-row icon="wifi" hue="blue" label="Local network" switch="off" chev/>
  </m-section>
  <m-section>
    <m-row icon="shield-check" hue="blue" label="Checking the relay" chev/>
    <m-row icon="users" hue="blue" label="People you can reach" chev/>
  </m-section>
</m-screen>
<figcaption>Settings › Routes, a short page of switches whose rows open each route's own page.</figcaption>
</figure>

## Host Relay

On a Mac, Windows, Linux and Android. The wizard (storage, traffic, circles, shares, pass phrase) the first time, then the dashboard: chips, six tiles, the chart, your circles and their offers, **Limits** behind **Edit**, activity, and how it is reached. Also **Share with everyone on Uplink**, **Uplink Relay** (**Download Uplink Relay**, **Run it in Uplink Relay**, **Run it in Uplink instead**), **Manage a relay on another device**, and **On the relay map**.

## About

- **About**: **Version** (tap it twelve times for developer mode), **What's new**, the welcome walkthrough again, **Help and docs**, **Privacy policy**, **Terms of use**, and **Licences** for the emoji sets, icons and the rest.
- **Updates**: **Automatic updates**, **Check for updates**, **Update now** when one is waiting, and on Android **Allow installing updates**. On Linux, **Restart to update** or **Copy the install command**.

## Developer

Hidden until twelve taps on Version.

- **Developer mode** switch.
- **Plugins in development**: load a plugin from a file, a link or the clipboard, reload it, and read its errors.
- **Navigation**: how you move around the app: the rail with circles (the default), one dock, or a changing dock.
- **Report**: the app's log, with **Copy the report**, **Share the report** and **Clear the log**.

## API

In developer mode. The app's API on this device (at 127.0.0.1, port 8765, with a token to copy), and through the relay from anywhere, each off until turned on.
