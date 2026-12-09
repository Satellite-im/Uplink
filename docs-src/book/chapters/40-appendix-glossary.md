# Appendix B: Glossary

The words this book uses, in alphabetical order. Where a word means something particular in Uplink, the definition gives that meaning.

**Add-me link.** A link, at satellite.im/add/, that adds you as a friend when someone opens it. It carries your account's key after a # sign, which browsers never send to any server, so whoever opens it adds you and nobody else.

**Admin.** A member of a circle given the power to manage most of it: spaces, roles below their own, members, invites. Only the owner is above an admin.

**Admins only.** A setting on a voice space that shuts its call to everyone but the owner and admins. The relay enforces it, not only the app.

**Alpha.** The testing stage Uplink is in. Alpha testers try new versions first and gather in the Alpha testers circle.

**API.** Application programming interface: a way for one program to talk to another. Uplink has two, the app's (to control a running app from a script) and the relay's.

**App lock.** A PIN, and optionally your fingerprint or face, that must be given before the app shows anything. It is a lock on the screen, not on the data.

**Archive.** Where conversations go when you archive them: out of the list but not deleted. A new message brings one back.

**Badge.** A small mark beside someone's name: the verified-number badge, or one of the special badges (Uplink team, Founder, Bug hunter, Alpha tester, Helper, Supporter).

**Blend.** One space shared by up to eight circles: one chat and one call, each person tagged with their circle's name in its colour.

**Bound Stardust.** Stardust you were given (gifts, the welcome 1,000, invite rewards) that can be spent in the app but not withdrawn as a token.

**Bridge (network).** A helper program the app runs beside itself to reach another chat network, such as Signal or WhatsApp.

**Bridge (token).** The contract on Monad's test network that turns a voucher from the relay into Stardust tokens in your wallet.

**Circle.** A group of people with a sidebar of spaces: Uplink's equivalent of a server or a workspace. You make one, invite people, and give them roles.

**Circle key.** The key a circle's chats, calls and files are sealed with. A new one is made each week, and whenever someone is removed or banned.

**Circle relay.** A relay that a member runs on their own computer for the circles they choose, adding history, Files room, and resilience.

**Community relay.** A relay run by someone other than Uplink. It is its own place: friends can cross to it where both relays allow, but circles and calls stay on one relay.

**Cosmetic.** A piece you wear on your profile: a nameplate, a name effect, a picture border, a profile frame, a banner or a profile effect.

**Developer mode.** A hidden part of Settings, opened by tapping Settings › About › Version twelve times, with plugin development tools, the log and the API.

**Direct.** The route that links your device straight to your own other devices and your friends' devices across the internet, without a server in between.

**DM.** Direct message: a conversation with one friend, or a small group of friends, outside any circle.

**Encrypted texts.** SMS texts with one person, sealed end to end between two Android phones that both have Uplink.

**End to end.** Sealed on the sender's device and opened only on the recipient's devices, so nothing in between, the relay included, can read it.

**Exit relay.** The relay your VPN traffic leaves through, which decides the city you appear in.

**Files space.** A kind of space that holds a circle's shared files, sealed end to end, and can sync with a folder on a computer.

**Forward secrecy.** The property that stealing a device's keys today doesn't open messages sent in the past. Uplink seals each message with a key made for it, and devices make fresh keys every six hours of talking.

**Free Stardust.** Stardust that can be withdrawn as a token: earned, not given, and past any holding period.

**Friend.** Someone you and they both said yes to, by username or by number. Only friends can link with your device directly or see your address.

**Glacier.** The kit of buttons, rows and screens Uplink is drawn with.

**Grant.** An accepted offer of a circle relay, lasting ninety days and renewing itself.

**Graphite.** Uplink's own dark look: panels told apart by tone, darker grounds, and accents in the ink colour.

**Grouping.** A heading in a circle's sidebar that gathers spaces together. Spaces and groupings can be dragged to arrange them.

**Guest.** Someone who joins a call from a browser through a link, without an Uplink account.

**Held Stardust.** Stardust a relay earned, which becomes free thirty days later.

**Home.** The Uplink logo at the top of the navigation. Pressing it from anywhere returns to your conversations.

**Hop.** Going through a second relay to reach yours, so your own relay doesn't learn your address. Two hops goes through two.

**Hub.** The part of a relay that apps sign in to and pass packets through, over a connection that stays open.

**Human check.** A plugin that holds first messages from strangers until they answer a question.

**Invite word.** A short word for a circle, like satellite.im/c/bookclub, that anyone can type or open to join.

**Invisible.** Being shown as offline while you are online. Your device makes no direct links with friends while you are invisible.

**Lease.** The 24 hours a signed VPN connection lasts, within which it reconnects without signing again.

**Link helper.** A server that helps two devices find each other across networks and passes their sealed packets when no straight path can be made.

**Local network.** The route that links devices on the same Wi-Fi or wired network, with no server and no internet.

**LoRa.** Long-range, low-power radio. With Meshtastic boards, a route for small messages with no internet or phone signal.

**Look.** The app's overall style: Uplink or Sharp, or one you make and share as a code or a file.

**Marketplace.** Where plugins from other developers are listed after review, now found in Settings › Plugins.

**Mask my IP address.** The setting that keeps your network address from everyone you talk to, by sending calls and links through the relay.

**Meshtastic.** Free software that turns small LoRa radio boards into a mesh where every board passes packets on.

**ML-KEM-768.** The US standard for post-quantum key agreement (FIPS 203), used beside P-256 in post-quantum encryption.

**MON.** The coin of the Monad network, used to pay transaction fees. On the test network it is free from a faucet.

**Monad.** A blockchain network. The Uplink wallet and the Stardust token are on its test network.

**Mini window.** A call shrunk into a small window that floats above every other window on a computer.

**My files.** Your own private storage, sealed end to end, the same on all your devices.

**Nameplate.** A sculpted plate drawn behind your name in a circle's chat and members list.

**Notes.** One Markdown note, the same on every device, merged line by line.

**Official relays.** Uplink's own twenty relays, which act as one network.

**Open space.** A kind of space that is a call you walk around in: you hear people near you and gather in groups.

**Own room.** A private room that only your account's devices can enter, used to keep them in step when they are on different relays.

**P-256.** The elliptic curve Uplink's standard key agreement and account signatures use.

**Pairing.** Linking a computer with an Android phone so the computer shows the phone's texts, confirmed by six matching digits.

**Pass phrase.** The phrase that protects a hosted relay's key, needed to move it to another device.

**Ping.** How long a relay takes to answer, in milliseconds. Lower is nearer.

**Plugin.** An add-on that gives Uplink a new ability, built in or from another developer.

**Post-quantum encryption.** Sealing that stays safe even against a future quantum computer, by needing both ML-KEM-768 and P-256 to open a message. On by default.

**Prekey.** A fresh public key a device offers its friends so they can seal messages to it with forward secrecy.

**Presence.** Whether someone is online, away, busy or invisible, shown as a dot on their picture.

**RCS.** Rich Communication Services, the modern form of texting. Uplink uses it through Google Messages.

**Recovery words.** The twelve words your account's keys are made from. Whoever has them is you; keep them written down and private.

**Relay.** A server program that passes sealed packets between Uplink apps and keeps the meeting places: presence, rooms, the directory and files.

**Role.** A named set of permissions in a circle, with a colour, given to members.

**Route.** One way a message can travel between apps: the relay, Direct, local network, SMS or LoRa.

**Safety number.** Digits worked out from two people's keys; if both see the same, nobody is in between. Sixty digits between friends by username, thirty for encrypted texts.

**Scribe.** A plugin that turns a recorded call into words on your device.

**Shield.** The privacy and relay indicator in a computer's title bar, green while your address is hidden.

**Slow mode.** A limit on how often each person may post in a space, from 5 seconds to an hour.

**SMS space.** A space whose members include people without the app, who take part by text.

**Space.** A room inside a circle: text, voice, open, files or SMS.

**Stardust.** Uplink's own points, earned, given and spent in the app, and on the test network withdrawable as a token.

**Start over with new keys.** Replacing your account's keys and recovery words when you think a device of yours was copied, with friends, circles and files brought along.

**Switchboard.** The part of the app that seals each thing sent and chooses its route.

**System space.** A circle's space that lists joins, kicks, bans, admin changes and relay offers.

**Testnet.** A test version of a blockchain network, where coins have no value. The Uplink wallet and Stardust token are on Monad's.

**Thread.** Replies to one message, kept beside the chat instead of in it.

**TL;DR dashboard.** A page summing up the last 24 hours of your circles, DMs and chats, what you missed first.

**Tor.** A network that hides where your connection comes from by passing it through several volunteers' relays. Uplink can send everything through it.

**TURN.** A call server that passes a call's packets when two devices can't reach each other straight, and hides each person's address.

**Uplink Relay.** The Mac menu bar app that runs a circle relay with Uplink closed.

**Uplink wallet.** The wallet made from your recovery words, built into the app, on Monad's test network.

**Username.** Your @name, how people find you. Kept on the relay as a hash.

**Voucher.** The relay's signed promise that a wallet may claim an amount of Stardust tokens before a deadline.

**VPN.** Virtual private network. Uplink's sends its own connections out through a relay in another city.

**WalletConnect.** The standard way for apps to ask a crypto wallet to sign a transfer.

**WebRTC.** The technology calls are carried by, between devices or through a TURN server.

**WireGuard.** The modern VPN protocol Uplink's VPN uses.
