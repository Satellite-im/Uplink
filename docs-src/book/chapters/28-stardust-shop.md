# 22. Stardust, badges and the shop

Uplink has a small economy of its own. Its unit is **Stardust**: points you are given, earn and spend inside the app. Stardust buys the pieces people wear on their profiles and beside their names (nameplates, borders, frames, effects), and from 0.13.43 it can also buy extra VPN data and be moved out of the app as a token on a blockchain test network.

This chapter covers where Stardust comes from, how to send it, what the badges beside some names mean, everything the shop sells and at what price, how the pieces you buy are worn, and the rules that decide which Stardust can and can't leave the app. The token, the wallet and the VPN have their own chapter in Part Eight. Here we stay inside the app.

> **Note.** Everything in this chapter is missing from the iPhone App Store build. Apple's rules on in-app currencies and digital goods don't allow points like these to be earned, gifted and spent this way without its own payment system. So that build has no Stardust count, no shop and no gifting. Pieces other people wear are still drawn on their profiles there.

## What Stardust is

Stardust is a number kept for your account by Uplink's relay, the server that carries messages between apps. Your app shows it, but the relay is the one that counts. That matters for two reasons. First, it can't be changed by editing anything on your device. Second, it is the same on every device you use: spend some on your phone and your computer's count goes down too.

Before 30 November 2026, Stardust was called Souls. The rename changed nothing else. Everyone kept what they had, and older messages that say "souls" mean the same thing.

### Where you see it

On a computer, your count sits in the title bar at the top of the window, beside Share feedback, with a small gold star. On a phone it is in the sidebar. The star twinkles now and then, and again whenever the number goes up. Where your device is set to reduce motion it stays still.

Press the count and a sheet opens over the whole app. It says what Stardust is, shows your count and your badges, and has a button into the shop.

<figure>
<m-screen title="Stardust" back>
  <m-p><b>2,340 Stardust</b></m-p>
  <m-p>Uplink's own points. Wear them in the shop, send them to friends, and spend them on VPN data.</m-p>
  <m-section title="Your badges"><m-row icon="flask-conical" hue="purple" label="Alpha tester" hint="Tried it before anyone else"/><m-row icon="bug" hue="coral" label="Bug hunter" hint="Found and reported bugs"/></m-section>
  <m-btn kind="primary" icon="store" tap>Open the shop</m-btn>
</m-screen>
<figcaption>The Stardust sheet: your count, your badges, and the way into the shop.</figcaption>
</figure>

## Where Stardust comes from

### The welcome gift

Everyone new starts with **1,000 Stardust**, given the moment they pick a username. It is described as a "Welcome to Uplink" gift. It is given once per account and once per install, so making a second username on the same phone doesn't give it again. People who were already using Uplink when the gift started in late November didn't receive it.

Since sign-up asks only for a username (no password, no email), this means a new person can open the shop and wear something within a minute of installing the app.

### Gifts from the Uplink team

The team gives Stardust by hand: a bug bounty for a well-reported bug, thanks for help in the testers' circle, a prize. Each gift arrives with its reason, shown as a line like "40 stardust · Bug bounty". A gift that arrives while your app is closed waits as a card and is shown to you the next time you open it.

This is the main reason Share feedback asks whether to include your username with a bug report. Without it, the team can't pay you.

### Gift packs

Some gifts are pieces rather than points. The **Alpha cosmetic pack**, first given to alpha testers and since 0.12.82 to everyone, holds three pieces:

- the **Space Station** border for your profile picture,
- the **Space Station** frame round your whole profile card,
- the **Ion Thruster** name effect, a blue plume of exhaust off the end of your name, the letters fading from white to the flame's blue.

A pack arrives with a one-time sheet saying what you got, with a **Customize** button that takes you straight to wearing it. The team can give packs to everyone or to one person, without an app update.

### Running a relay

People who keep a relay server of their own running, linked into Uplink's network, can be paid in Stardust for it. Open **Settings › Routes › Relay server** and find the section about community relays. It explains how a relay is paid and what its keeper has to set up, lets you claim your own relay (the claim is signed with your account's key, so nobody else can claim it for you), and lists the relays earning now with how each is doing today.

The rules are the relay's to set and can change, and the page always shows the current ones. As built, a relay is checked every ten minutes, and one that answers at least 90% of the day's checks earns a daily amount (20 Stardust by default). There is also a rule for paying by traffic carried. Today the payment is for being up, since that is the part that can be checked honestly from outside. Stardust earned this way is held for 30 days before it counts as fully yours (see "Bound, held and free" below).

## Sending Stardust to a friend

In a chat with a friend, press **+** beside the composer and choose **Send stardust**. Pick an amount, at most **100** in one go, and add a note of up to 80 characters if you like ("for the pizza"). The app asks you to confirm before anything moves.

The gift appears in the chat as a card. It is drawn as sent only once the relay's receipt agrees that it went through, so a card that says sent really was. Under the card the gift is just words, so a friend on an old build that doesn't know the card sees a plain line: "I sent you 20 stardust."

<figure>
<m-screen title="Maya Chen" back>
  <m-bubble from="them" name="Maya">Thanks for the ride home!</m-bubble>
  <m-menu title="Add to your message"><m-item icon="image">Photos</m-item><m-item icon="file">Files</m-item><m-item icon="sparkles" hint="Up to 100 at a time" tap>Send stardust</m-item><m-item icon="wallet">Send coins</m-item></m-menu>
</m-screen>
<figcaption>Sending Stardust from the + beside the composer in a friend's chat.</figcaption>
</figure>

Stardust can be sent between friends on any of Uplink's relays, which act as one network for this.

## Badges

A badge is a small mark beside someone's name that the Uplink team gives for a reason. There are six:

| Badge | Given to |
|---|---|
| Uplink team | the people who make Uplink. Its mark is Uplink's own speech-bubble logo. |
| Founder | those here from the very start |
| Bug hunter | people who found and reported bugs |
| Alpha tester | people who tried Uplink before anyone else |
| Helper | people who help others find their way |
| Supporter | people who support Uplink |

Each has its own icon and colour. If you have several, you choose one to show beside your name. If you haven't chosen, your highest is shown. All of them appear on your profile card, and pointing at any badge, anywhere, gives a short tip saying what it is.

<figure>
<m-screen title="Badges" back>
  <m-section foot="Choose one to show beside your name."><m-row icon="ghost" hue="indigo" label="Uplink team" hint="Makes Uplink"/><m-row icon="crown" hue="amber" label="Founder" hint="Here from the very start"/><m-row icon="bug" hue="coral" label="Bug hunter" hint="Found and reported bugs" value="Shown" tap/><m-row icon="flask-conical" hue="purple" label="Alpha tester" hint="Tried it before anyone else"/><m-row icon="sparkles" hue="teal" label="Helper" hint="Helps others find their way"/><m-row icon="smile" hue="rose" label="Supporter" hint="Supports Uplink"/></m-section>
</m-screen>
<figcaption>The six badges the Uplink team gives, each with its own colour.</figcaption>
</figure>

Badges are not for sale and can't be earned by spending.

The blue verified mark is a different thing again. It means a person has verified a phone number with Uplink (see the chapter on your profile), and says nothing about who they are beyond that.

## The shop

The shop is where Stardust turns into things to wear. Open it from your own profile (there is a button for it there), or by pressing your Stardust count and then the shop button in the sheet.

It is laid out like a small marketplace. At the top is a featured piece. Under it are chips, one for each kind of piece and one marked **Yours** for what you already own. Then comes a grid of cards. Every card plays its piece live, as it would look on you, so you are never buying from a still picture. Press a card to see it large, with its price and **Buy**. The button changes with what you own: **Buy** for something new, **Put on** for something you own but aren't wearing, **Worn** for what you have on, and **Level up** for a levelled piece with levels still to buy.

The relay sets the prices and charges them, sells each piece to you once, and keeps the record of what you own. So a purchase is on your account, not your device: sign in somewhere new and everything you bought is there.

<figure>
<m-screen title="Shop" back>
  <m-chips items="Featured|Nameplates|Name effects|Borders|Frames|Profile effects|Yours" on="Nameplates"/>
  <m-section title="Nameplates"><m-row icon="sparkles" hue="purple" label="Galaxy" hint="Five levels: rails, orb, wings, stars" value="5,000" chev tap/><m-row icon="circle-dot" hue="blue" label="Orbit" hint="Five levels" value="2,500" chev/><m-row icon="braces" hue="slate" label="Brackets" value="500" chev/><m-row icon="spline" hue="teal" label="Squiggle" value="Worn" chev/></m-section>
  <m-btn kind="primary" tap>Buy for 5,000</m-btn>
</m-screen>
<figcaption>The shop: chips for each kind and for what is yours, and a price or state on every piece.</figcaption>
</figure>

## The kinds of piece

A profile wears up to one piece of each kind, at the same time:

| Kind | Where it goes |
|---|---|
| Nameplate | a sculpted plate behind your name, with an emblem and an effect of its own |
| Name effect | your name itself, drawn in light, flame, crystal or another effect |
| Profile picture border | a ring round your picture (in the app's code this is called a decoration) |
| Profile frame | a frame round your whole profile card |
| Banner | the wide picture at the top of your profile card |
| Profile effect | an effect that plays over your whole profile card when someone opens it |

### What is for sale, and what it costs

Most pieces cost **500 Stardust** and are bought once. A few larger pieces cost more and come in levels, each level adding a part.

**Name effects, 500 each.** Twenty-three of them, each drawn by your graphics card as a small shader: Prism, Embers, Nebula, Quantum, Ghost Trail, Gold Drip, Kaleidoscope, Holo Card, Shadow Clones, Spotlight, Hearts, Shards, Blue Flame, God Rays, Rainbow Flame, 1-Bit, Chroma Pulse, Moonlight, Sakura, Crystal, Velvet, Scanner and Demo Plasma. Where your device is set to reduce motion they are drawn still.

**Profile picture borders, 500 each.** Eight: Aurora Ring, Fire Crown, Galaxy Swirl, Glitch, Corona, Saturn, Nebula Ring and Diamond Ring.

**Profile effects, 500 each.** Nine: Aurora, Nebula, Thunderstorm, God Rays, Meteor Shower, Ink Drift, Solar Wind, Fireworks and Love. Each plays when your profile is opened, winds down, rests, and comes back a while later, so it is noticed without being tiring.

**Nameplates.** Four are sold now:

- **Brackets**, 500;
- **Squiggle**, 500;
- **Galaxy**, 5,000, levelled (below);
- **Orbit**, 2,500, levelled.

When nameplates first came in, in 0.13.0, sixty of them were sold at 500 each. Since early December only the ones above are on sale. If you bought one of the other sixty, it is still yours, and you can go on wearing it as long as you like. The team chose to sell fewer, more distinctly Uplink plates rather than a large catalogue.

**Levelled pieces.** These are the showpieces. You buy the first level at the listed price, and each further level in turn:

| Piece | Kind | First level | Level 2 | Level 3 | Level 4 | Level 5 |
|---|---|---|---|---|---|---|
| Galaxy | nameplate | 5,000 | 1,000 | 2,000 | 3,000 | 5,000 |
| Lotus | picture border | 5,000 | 1,000 | 2,000 | 3,000 | 5,000 |
| Star Spine | profile frame | 5,000 | 1,000 | 2,000 | 3,000 | 5,000 |
| Orbit | picture border | 2,500 | 500 | 1,000 | 1,500 | 2,500 |
| Orbit | nameplate | 2,500 | 500 | 1,000 | 1,500 | 2,500 |

So a fully levelled Galaxy plate costs 16,000 Stardust in all, and a fully levelled Orbit plate 8,000.

Each level adds a piece of the same family. The **Galaxy nameplate** begins as a galaxy turning behind your name inside a frame. Level 2 adds silver rails, level 3 a glowing orb at its core, level 4 a pair of wings, and level 5 sparkling stars. In a space's chat, the wings reach toward the sender's picture rather than over the message. The **Lotus** border is built from the same parts round your picture: a silver rail, a core, two pairs of wings opening from under your chin, and stars. The **Star Spine** frame runs a galaxy down the edge of your whole profile card, then adds a galaxy round the card, a core, wings and stars. The **Orbit** set is a lighter take, sold as a border and a plate separately: rails, a core, an orbit circling it, and stars.

Levelled pieces also have choices, made when you wear them:

- the **wings**, from level 3, can be **Prismatic** or **Moonfae**;
- the Galaxy plate's **frame** can be **Uplink** or **Filigree**.

Every nameplate's motion loops in ten seconds, so a members list full of plates moves together in a calm rhythm rather than flickering.

### Free pieces

Not everything costs Stardust. Some pieces are free to everyone:

- ten ready-made **banners**: Midnight fog, Dial-up dusk, Lamplight, Phosphor grid, Aurora, Paper ghosts, Deep space, Sunset dunes, City rain and Forest mist;
- a banner made from **your own picture**;
- eleven simpler **name effects**: Flame, Galaxy, Gold leaf, Ice, Holographic, Toxic, Sunrise, Ocean, Shimmer, Spectral glow and Rainbow.

Pieces from a pack you don't hold appear in your picker locked, marked as being in the shop or in a pack, so you can see what exists.

## Wearing what you own: Profile › Look

You don't need the shop to change what you wear. Your profile has a **Look** section.

On a computer it is a panel beside the profile editor. It lists every kind (nameplate, picture border, name effect, banner, profile effect, frame) with the pieces you own under each. Put one on or take it off with a single press, and press a kind's row on the profile page to jump the panel to that kind. A link to the shop appears while anything is still locked.

On a phone, each kind's row opens a page of its own with the same choices.

In each kind, **None** comes first, then your pieces. For a levelled piece there is a panel with **Level up** and the next level's price, and the chips for its choices (wings, frame).

<figure>
<m-screen title="Look" back>
  <m-section title="Nameplate"><m-row icon="circle-x" hue="slate" label="None"/><m-row icon="sparkles" hue="purple" label="Galaxy" hint="Level 3 of 5" value="Worn"/></m-section>
  <m-section title="Wings"><m-chips items="Prismatic|Moonfae" on="Moonfae" tap="Prismatic"/></m-section>
  <m-section title="Frame"><m-chips items="Uplink|Filigree" on="Uplink"/></m-section>
  <m-btn kind="primary" tap>Level up for 3,000</m-btn>
</m-screen>
<figcaption>Profile › Look: wear a piece, choose its wings and frame, and buy its next level.</figcaption>
</figure>

What you wear is kept for your account, not your device. A device you sign in to later, or one that was switched off while you changed, wears the same things as soon as it catches up.

## Where pieces show

A piece you wear is seen wherever your name and picture are:

- **Nameplates** are drawn behind your name in a circle's members list, over your messages in a space's chat, and on your profile card. In the members list a plate is scaled to the size of the name and never enlarged. Winged plates like Galaxy keep the full line.
- **Name effects** play on your name in chats, member lists and your card.
- **Picture borders** ring your picture beside your messages in a space's chat (all the time by default, or only while pointed at, as the Appearance switch sets; never on a phone), in calls, and on your card.
- **Profile frames, banners and profile effects** are on your profile card, which opens when someone presses your name or picture.

A circle remembers what each member last wore, so your plate and frame are still drawn for you in that circle after you have left a space or moved to another.

Pieces are drawn once and reused, so a busy chat full of nameplates still scrolls smoothly.

## Yours, coming, locked and held

Since 0.13.52, Stardust is a token on Monad's test network, and the token is the only record of it: your Stardust is what your Uplink wallet holds (see the chapter on the wallet and the VPN). Your account's own wallet links itself, so there is nothing to set up. You see one number, with the rest of your Stardust shown beside it by where it stands:

| Kind | What it is | What it can do |
|---|---|---|
| Yours | in your wallet | spends anywhere in the app, and can be sent to friends |
| Coming | earned, on its way to your wallet | arrives by itself, usually within a minute |
| Locked | the welcome gift and invite rewards until their time is up, or anything kept for you until a wallet is linked | shown with the days left, and becomes yours by itself |
| Held | relay rewards, for their first 30 days | waits, and can be taken back if the earning turns out to be faked |

The welcome 1,000 unlocks once your account and your verified phone number are both 30 days old, and invite rewards once the friend you brought has verified a phone number never used on Uplink before.

The reason for all this is fairness rather than bookkeeping. If a welcome gift were yours the moment you joined, someone could make a thousand accounts and collect a thousand gifts. Because a gift waits for a month-old account and phone, and an invite pays only for a phone number never seen before, farming fresh accounts produces nothing.

Uplink pays every fee on Monad, so you never need MON for Stardust. Each purchase or send is one your wallet signs, for one amount and one purpose, and it is done in about a second.

## What Stardust buys besides looks

Two more uses arrived in 0.13.43:

- **VPN data.** Uplink's VPN gives 5 GB free each month. More can be bought in packs of 1, 5 or 20 GB at 200 Stardust a GB, at most 100 GB in any 30 days. The app always asks before spending.
- **The token.** Your Stardust is a token in your Uplink wallet on Monad's test network, and anyone can see its mints, spends and sends on Monad's block explorer.

Both are covered in full in the chapter on the wallet, Stardust as a token and the VPN, in Part Eight.


## Questions people ask

**Can I buy Stardust with money?** Not in the app. Stardust comes from gifts, the welcome, bringing friends and running a relay. Buying VPN data with money is also switched off for now.

**What happens to a piece I bought if it leaves the shop?** It stays yours. The sixty nameplates retired in December are the example: everyone who bought one can still wear it, and it is still drawn for everyone who sees them.

**Do other people need to own a piece to see it on me?** No. Anyone on a build that knows the piece sees it, whether or not they own it. Someone on an older build that doesn't know it yet simply sees your name without it.

**Can I give a piece to a friend?** Not directly. You can send them up to 100 Stardust at a time, and they can buy it themselves.

**Does wearing pieces slow the app down?** Pieces are drawn once and reused, and their motion stops where your device is set to reduce motion. A chat full of nameplates scrolls as smoothly as one without.

**Is anything I wear sent to people outside Uplink?** No. Pieces are drawn only by Uplink, for people using Uplink.

---

The shop is the playful side of Uplink. The next part turns to the serious side: how your messages are sealed, and what you can do to keep your privacy in your own hands.
