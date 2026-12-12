# The browser extension

> Sign in to your chat networks once, in your browser, and every device of yours is signed in too.

Some chat networks have no way in for other apps, so Uplink signs in to them with your browser's own sign-in. The **Uplink keys** extension does that part for you: sign in to them as you always do, in Chrome, and every device signed in to your Uplink account is signed in too. No copying anything from one device to the next.

Today that's **Messenger**, **Instagram**, **Discord**, **X**, **Slack** and **Google Messages** (RCS). Networks that sign in this way are added to the extension as Uplink gains them.

**[Download the extension](https://uplinkmessenger.com/uplink-keys.zip)** (for Chrome and browsers built on it; version 0.2.6)

> **Replace a copy older than 0.2.6.** If you added the extension before version 0.2.6, download it again, unzip it over the old folder, and click the reload arrow on its card in `chrome://extensions`, which also shows the version you have. Older copies kept sign-ins on this computer's disk unprotected, and with Stay signed in, the keys to your Uplink account too; the new one removes them the first time you open it. The oldest may no longer be able to sign in to an account. If you add the new one from another folder instead, remove the old copy on that page, which clears what it kept. The extension isn't in a store, so nothing updates it and it can't tell you this itself.

## Add it to Chrome

It isn't in the Chrome Web Store yet, so Chrome adds it from the folder you download. Edge, Brave and other browsers built on Chrome take it the same way.

1. **Download and unzip**

   Download `uplink-keys.zip` above and unzip it. Keep the folder somewhere it'll stay (not your Downloads, if you clear that): Chrome loads the extension from it each time it starts.
2. **Open Chrome's extensions**

   Go to `chrome://extensions` and turn on **Developer mode**, at the top right.
3. **Load it**

   Click **Load unpacked** and choose the folder you unzipped. **Uplink keys** appears in the list; pin it from the puzzle piece in the toolbar so it's at hand.
4. **Sign in to your Uplink account**

   Click the extension and sign in with your Uplink username and password. If your account has a verified phone number, choose **Text me a code** and type the code it sends. That's what lets it seal your sign-ins so only your devices can open them.

## Using it

Sign in to a network in that browser: **Messenger** (messenger.com or facebook.com), **Instagram**, **Discord**, **X** or **Slack**. Discord and Slack need a page of theirs opened once after you sign in, so the extension sees the sign-in they send with each request. Google Messages is set up apart, [below](https://uplinkmessenger.com/docs/browser-extension/#google-messages). A few seconds later the extension seals that sign-in and hands it to Uplink's relay. Each of your devices picks it up, switches on that plugin (**Settings › Connections › Plugins**) and signs in. When the sites refresh your sign-in, it's sent again by itself.

To stop, sign out of the extension or remove it from Chrome. Your devices keep the sign-ins they already have until you sign out of those plugins in Uplink.

## Google Messages (RCS)

Setting up Google Messages by Google account normally means a private window, signing in to Google, and copying a request out of the browser's developer tools. The extension does those for you:

1. **Let it into private windows**

   In `chrome://extensions`, open **Details** on Uplink keys and turn on **Allow in Incognito**. It only ever opens its own private window, for this.
2. **Set up Google Messages**

   In the extension, choose **Set up Google Messages**. A private window opens on Google's sign-in: sign in with the Google account your Google Messages uses. The window closes by itself once Uplink has the sign-in, which keeps it as it was.
3. **Pair in Uplink**

   On the device you want it on, open Google Messages' setup (**Settings › Google Messages**) and choose **Use the Google sign-in from your browser**. Google Messages on your phone asks you to tap an emoji: tap the one Uplink shows. That last tap is Google's, and can't be skipped.

The extension never reads this browser's own Google sign-in: only the private window's, which nothing else uses.

## What it can and can't see

- It reads only the sign-in cookies of Messenger, Instagram, Discord, X and Slack, the sign-in that Discord and Slack send with their own requests (Discord's authorization header, Slack's token), and Google's cookies from the private window it opens when you set up Google Messages: nothing from other sites, and nothing from the pages themselves.
- What it sends is **sealed** with a key made from your account's recovery words. Uplink's relay keeps one sealed copy for your account and can't open it.
- Your password is used the moment you type it and never kept. Unless you tick **Stay signed in**, the extension forgets your account when the browser closes.
- These are your own sign-ins to those services, used the way their websites use them. They don't allow other apps officially, and may sign you out or limit your account.

---

This page on the web: https://uplinkmessenger.com/docs/browser-extension/
