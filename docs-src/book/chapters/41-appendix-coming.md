# Appendix C: What's coming

Uplink is in alpha, and it moves fast: about sixty releases went out in the first eight days of December 2026 alone. This appendix lists what is built but not out yet, out only on some platforms, switched off for now, or running on a test network, as of version 0.13.43. Some of it will be out by the time you read this. The app's What's new, in Settings › About, is always the place to check.

## Platforms

**The iPhone app.** An iPhone version is built, with friends, circles, calls, files, Notes and the rest. Its App Store listing and screenshots are prepared, but it hasn't been submitted for review yet. Two things will always differ from Android:

- **No texts.** Apple doesn't let apps send or read text messages outside the EU, so the iPhone app has no SMS, no encrypted texts and none of the text plugins.
- **No Stardust economy in the store build.** Apple's rules on in-app currencies mean the App Store version leaves out Stardust, the shop, and withdrawing Stardust as a token. Accounts made in the App Store version can be deleted from within the app, as Apple requires.

**Notifications on a closed iPhone.** Waking a closed iPhone needs Apple's push service, and messages arriving while the app is closed are still to come. Until then, an iPhone gets what was held for it the next time the app opens.

**Notifications on Windows and Linux.** The Mac shows native notifications for friends' messages and texts through a paired phone; Windows and Linux don't yet. Networks such as Telegram, and mentions in circles, don't notify on any computer yet.

**Signal and WhatsApp on Windows.** They work on a Mac; Windows is next.

**The Play Store.** Uplink is installed from its own site. Until it is on the Play Store, Android asks you to **Allow restricted settings** before it can be your texting app.

**The browser extension in the Chrome Web Store.** For now it is added from a downloaded folder in developer mode.

<figure>
<m-screen title="VPN" back>
  <m-section foot="Uplink's VPN on this device needs Apple's signed tunnel, which isn't switched on yet.">
    <m-row icon="globe" hue="slate" label="VPN" hint="The VPN is coming soon on this device." switch="off"/>
  </m-section>
</m-screen>
<figcaption>On an iPhone, the VPN page says plainly that it isn't there yet.</figcaption>
</figure>

## Networks

**Bluesky and Mastodon.** Direct messages from both are built into the list of networks, marked Coming soon, and not yet started.

**Linking more accounts to your profile.** Linking Bluesky and Mastodon to your profile, so friends there can find you, is planned beside them.

<figure>
<m-screen title="Plugins" back>
  <m-section title="Networks">
    <m-row icon="send" hue="blue" label="Telegram" hint="Added" chev/>
    <m-row icon="message-circle" hue="teal" label="Matrix" hint="Added" chev/>
    <m-row icon="bird" hue="slate" label="Bluesky" hint="Coming soon"/>
    <m-row icon="message-square" hue="slate" label="Mastodon" hint="Coming soon"/>
  </m-section>
</m-screen>
<figcaption>Networks still to come are listed as Coming soon and can't be started yet.</figcaption>
</figure>

## The VPN

- **On an iPhone**, the VPN needs Apple's signed tunnel extension, which isn't switched on yet. The page says "The VPN is coming soon on this device."
- **In a browser**, it isn't offered.
- **Buying data with money.** More data can be bought with Stardust today. Buying it with money is built but off; the app says "More data can't be bought yet".

## Stardust and the wallet

- **The main network.** The Uplink wallet and the Stardust token are on Monad's test network, where coins have no value, and the token's contracts haven't been audited. There is no main-network token yet.
- **Relay rewards for traffic.** Relays that help the network are paid for being up. Pay for what a relay carries is designed in but not used yet.

## Relays

- **Uplink Relay for Windows and Linux.** The menu bar app is Mac only. A Windows version, and one with a window on Linux, are coming; until then, host a circle relay in Uplink itself on those computers.
- **Circles, spaces and calls across community relays.** Friends can cross between relays that talk to each other, but a circle, a space or a call is a room on one relay, and who's online doesn't cross either.
- **Devices split between relays.** Your devices stay in step through their own room on Uplink's relays. Two gaps remain: a third device sometimes catches up rather than getting copies at once, and devices split between Uplink's relays and a self-hosted relay don't meet in the own room.

## Security

- **Post-quantum everywhere.** Post-quantum encryption covers messages between friends, copies to your devices, groups and circles. Still standard: the sound and picture of calls (sealed by the call itself), texts over SMS and LoRa, and the key that proves who you are.
- **Starting over with new keys** moves friends, circles and My files. Friends on very old versions don't get the new friend request, and Files spaces outside circles aren't moved yet.

## Routes

- **LoRa on an iPhone**, which would need Bluetooth, and **on Windows by USB**. A board on Wi-Fi works from Windows today.
- **Direct and the local network on an iPhone and in a browser.** Both need the app's native core, which those builds don't have; a Straight to friends switch covers calls there.

<figure>
<m-screen title="LoRa" back>
  <m-section foot="A board on your Wi-Fi works from any device; type its address.">
    <m-row icon="waves-horizontal" hue="amber" label="LoRa" hint="No USB board on this device yet" switch="off"/>
    <m-field label="Board address" placeholder="Meshtastic.local"/>
  </m-section>
</m-screen>
<figcaption>Where a board can't be plugged in, one on your Wi-Fi still works by its address.</figcaption>
</figure>

## Plugins and building them

- **The Marketplace for other developers' plugins** has its pages written; the developer docs mark each part Coming soon until the release that opens submissions to everyone.

## Set aside

Not everything weighed is planned. I2P, another anonymity network like Tor, was looked at in December 2026 and left for now. Tor and the relay hop cover the same need.

## Want something not on the list?

Say so in the Alpha testers circle, or with **Share feedback** from anywhere in the app. Many of the features in this book began as one person's request there.
