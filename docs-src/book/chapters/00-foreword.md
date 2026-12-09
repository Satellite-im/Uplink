# Before you begin

This book is a long walk through Uplink, from the first screen you see after installing it down to the relays around the world that carry your messages. It is meant to be read from start to finish, the way you might read the manual of a camera you have just bought and want to know properly. By the end you should understand every part of the app: what each thing does, where it lives, why it was built that way, and what it costs you in data, privacy or effort. It is also meant for handing on. If you want someone else to understand Uplink as well as you do, give them this.

It describes **Uplink 0.13.43**, the version released on **8 December 2026**. Uplink changes quickly. In the three weeks before this book was written it went from 0.9.20 to 0.13.43, often with more than one release in a day. So some details here will have moved by the time you read them. The shape of the app changes far more slowly than its details, though, and the shape is what this book is really about. When a detail matters, the book gives the number or the exact place in Settings, so you can check whether it still holds.

## What the book covers

Uplink is one app for the people you talk to. That sounds simple, but it covers a lot of ground, because people talk in a lot of ways. In one app you get:

- your phone's ordinary text messages;
- private conversations with friends who also use Uplink;
- *circles*, which are groups with their own chats, voice rooms and shared files;
- calls with video and screen sharing;
- your chats from Telegram, Signal, WhatsApp, Slack, Discord and others, brought into the same inbox;
- plugins that add to all of the above;
- a points system called Stardust, with a shop for things to wear on your profile;
- a wallet;
- a VPN;
- a network of relays, including ones you can run yourself.

Under all of it sits encryption. Most of what you send is sealed on your device so that only the people it is meant for can open it.

The book takes these one at a time, in nine parts.

| Part | What it covers |
|---|---|
| One: Meeting Uplink | What the app is, installing it, your account and keys, your profile, and how to get around |
| Two: Talking | Texts, writing messages, friends, your other networks, notes, notifications and the dashboard |
| Three: Circles | Circles, spaces, roles, open spaces, SMS spaces, files, blends and Claude |
| Four: Calls | Calls and everything you can do in one |
| Five: Plugins | The plugins that come with Uplink, the Marketplace, and building your own |
| Six: Your look and Stardust | Appearance, Stardust, badges and the shop |
| Seven: Security and privacy | How messages are sealed, hiding where you are, locking the app and starting over |
| Eight: The network | Relays and routes, hosting a relay, the wallet and the VPN |
| Nine: Computers and beyond | The desktop apps, pairing, the browser extension, shortcuts, a look under the hood, and the appendices |

You can skip around if you like. Each chapter stands mostly on its own and says where to look for anything it only mentions. But the parts build on each other a little: the security chapters make more sense once you know what a circle and a relay are, and the network chapters make more sense once you have read about security.


<figure>
<m-screen rail="messages" circles="Book Club:rose|Night Owls:indigo">
  <m-tabs items="Messages|Codes|Circles" active="Messages"/>
  <m-convo name="Maya Chen" preview="See you at 7!" time="4:12" unread="2"/>
  <m-convo name="Book Club" preview="Sam: Chapter 9 tonight?" time="Mon"/>
</m-screen>
<figcaption>Pictures like this one are drawn from the app's own pieces, so they match what you will see.</figcaption>
</figure>

## Which devices

Uplink runs on several kinds of device, and not every feature is on every one. The book says so when it matters, but here is the overall picture.

| Device | What you get |
|---|---|
| **Android phone** | Everything, including your text messages (SMS and picture messages, and RCS business messages through Google Messages). |
| **Mac** | Friends, circles, calls, files, your other networks and plugins. Your texts too, once it is paired with your Android phone. |
| **Windows PC** | The same as the Mac. A few network connections (Signal and WhatsApp) work on the Mac first. |
| **Linux** | The same again, for 64-bit PCs, as a `.deb` package or a folder you unpack. |
| **A web browser** | The app at satellite.im/app, with friends, circles, calls and Files spaces. It keeps less on the device, so it asks for your password more often. |
| **iPhone** | Built but **not out yet**. When it is, it will have friends, circles, calls and files, but not your texts. Apple does not let apps send or read text messages outside the EU. |

## Words used in this book

Uplink has a small vocabulary of its own. You will meet each word properly in its own chapter, but it helps to have them all in one place from the start.

| Word | What it means |
|---|---|
| **Conversation** | Any one-to-one or group chat in your Messages list: a text thread, a friend, a group, or a chat from another network. |
| **Friend** | Someone you talk to over Uplink itself rather than by text. You add a friend by their username. |
| **Username** | The name people find you by, like `@maya`. It is yours alone on Uplink's network. |
| **Circle** | A group of people with a sidebar of spaces, a little like a server on Discord or a workspace on Slack. You can be in as many as you like. |
| **Space** | A room in a circle: a chat with a voice room, a text-only chat, a shared folder of files, an open space you walk around in, or an SMS space for people without the app. |
| **Blend** | One space shared by several circles at once. |
| **Relay** | A server that passes sealed messages between Uplink apps. It cannot read them. Uplink runs twenty around the world, and you can run your own. |
| **Route** | A way a message can travel between two Uplink apps: through a relay, directly, over your local network, by text message, or even by LoRa radio. |
| **Recovery words** | Twelve words that *are* your account. Anyone with them is you; without them, or your password, nobody can get your account back. |
| **Connection** or **network** | Another chat service linked into Uplink, such as Telegram or Slack. |
| **Plugin** | An extra you add from Settings › Plugins, either for yourself or, for some, for everyone in a circle. |
| **Stardust** | Uplink's own points. You get some when you join, can send them to friends, and spend them in the shop or on VPN data. |
| **Sealed** | Encrypted so that only the intended people's devices can open it. The book uses "sealed" because that is the word the app uses. |

## How places in the app are written

When the book tells you where something is, it writes the path with a small arrow, like **Settings › Security › Lock the app**. That means: open Settings, then Security, then the row called Lock the app. On a phone you usually tap; on a computer you click. When something can be done by pressing and holding on a phone, the same thing can almost always be done by right-clicking on a computer. The book usually mentions both, but if it only says one, try the other.


<figure>
<m-screen title="Security" back>
  <m-section>
    <m-row icon="atom" hue="purple" label="Post-quantum encryption" switch="on" chev/>
    <m-row icon="shield-check" hue="green" label="Mask my IP address" switch="off" chev/>
    <m-row icon="lock-keyhole" hue="blue" label="Lock the app" switch="off" chev tap/>
  </m-section>
</m-screen>
<figcaption>Settings › Security › Lock the app: the ringed row is the one to press.</figcaption>
</figure>

Settings has a search box at the top. It finds any choice by its name, including choices buried several pages deep and choices inside plugins. If you ever cannot find something the book describes, search for it.

## What "not out yet" means

Uplink is in its alpha. A few things described here are built but not yet switched on for everyone, or work only on a test network. The book marks these plainly with phrases like *not out yet*, *coming soon* or *testnet only*. In particular:

- the iPhone app is not out yet;
- the Stardust token and the built-in wallet run on Monad's **test** network, where nothing has real money value;
- the VPN is new in 0.13.43, and does not yet run on iPhone or in a browser.


<figure>
<m-screen title="VPN" back>
  <m-section foot="The VPN is coming soon on this device.">
    <m-row icon="globe" hue="teal" label="VPN" hint="Not on iPhone or in a browser yet" switch="off"/>
  </m-section>
</m-screen>
<figcaption>Where something is not out on a device yet, the app says so in place.</figcaption>
</figure>

Where a feature can be turned on or off, the book gives its default: what you get if you never touch the switch.

## A note on tone

Uplink's own words are plain, and this book tries to be plain too. It does not try to sell you anything. Where a feature has a cost, such as more data, less battery, or something a server can see, the book says so. Where Uplink is weaker than another app, the book says that too. The aim is for you to understand the app well enough to make your own choices in it.

---

Now, on to Part One.
