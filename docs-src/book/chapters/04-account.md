# 3. Your account and your keys

You can use Uplink for months without thinking about how your account works. But a few minutes understanding it now will save you from the one mistake that cannot be undone, and it explains a lot of what the app does later: why signing in on a new device feels the way it does, why nobody can reset your password for you, and why your friends sometimes see a line saying you have a new device.

## Three things: a key, a username, a password

Your Uplink account is made of three things that work together.

| Thing | What it is | What it is for |
|---|---|---|
| **Your key** | A cryptographic key pair, made from your twelve recovery words. | It *is* you. Everything you sign or seal is done with it, and everything sent to you is sealed for it. |
| **Your username** | A name like `@maya`, registered on Uplink's directory. | How people find you. It points at your key. |
| **Your password** | A secret you choose. | It unlocks a sealed backup of your key that the server keeps, so you can sign in with a username and password instead of twelve words. |

The key is the important one. The username is a signpost to it and the password is a convenience for reaching it. Many services work the other way round: the company's database is the account, and the password is just a way of proving you may use it, so the company can always reset it. In Uplink, if the key is lost, nothing can bring it back, because nobody else ever had it.

### The recovery words

The key is made from **twelve recovery words**, chosen at random from a standard list of 2,048 English words when your account is made. The standard (BIP-39) is the same one cryptocurrency wallets use, so the words can be turned back into exactly the same key by any software that follows it.

Twelve words from a list of 2,048 give about 2 to the power of 128 possibilities. That is far too many to guess, even with every computer in the world working for longer than the universe has existed. So the words are perfectly safe as long as nobody sees them. And they are perfectly dangerous if somebody does, because anyone holding them *is* you.

A few rules follow from that.

- **Write them on paper**, in order, and keep the paper somewhere safe. A photo in your camera roll, a note in a cloud service or an email to yourself are all worse than paper, because they can be copied without you knowing.
- **Never type them anywhere except Uplink's own sign-in.** Uplink will never ask for them except to sign in. Neither will anyone from the Uplink team. Anyone who asks for them is trying to take your account.
- **If you skipped writing them down** during the first run, do it now: **Settings › Me › Account › Show recovery words**.

### The password

Installed apps make your account without asking for a password. You can add one at any time in **Settings › Me › Account › Set a password**, whose hint says why you would: *To sign in on another device with your username*. Once you have one, the same row says **Change password**.

A password must be at least 10 characters. Your device *stretches* it before using it: it runs it through a deliberately slow calculation (Argon2id, using 64 MB of memory) that turns it into a key. That is why setting or using a password takes a moment. The slowness costs you a second and costs anyone trying to guess your password the same second for every guess, which makes guessing millions of passwords impractical.

The stretched password seals a backup of your key, and that sealed backup is what the server keeps. The server never sees the password itself. It cannot open the backup, and it cannot tell you your password if you forget it. If you do forget it, you can still sign in with your recovery words and set a new one.

Changing your password seals the backup again under the new one. Your recovery words do not change.

> **Note.** In a web browser, Uplink always asks for a password when you make an account, because the browser cannot safely keep your recovery words. The password is what brings your account back into the browser each time.

### The account address

Your account also has an address starting with `0x`, shown when your account is made and in **Settings › Me › Account**. It is your key's public name written the way crypto wallets write addresses, and it is the same in any wallet app that takes your twelve words. Sharing it is safe; it is like sharing a public phone number for your key. It is not used for money.

There is a twist since 0.13.43. Uplink's **built-in wallet** is made from the same twelve words, but it uses the *next* address along (in wallet-app terms, the second account from those words). So your account address and your wallet's address are different, though one set of words makes both. Part Eight explains the wallet.

## What the server keeps, and what it never sees

| Kept by Uplink's servers | Never sent to them |
|---|---|
| Your username, and the public key it points to | Your recovery words |
| Your sealed backup, which only your password opens | Your password |
| Your verified phone number, if you verify one, to text you codes | What you write, to anyone |
| The list of devices signed in to your account | |
| Your Stardust balance and what you have bought in the shop | Your texts (SMS and picture messages) |

The relays also hold sealed messages for your devices while they are away, for up to 30 days. They can see that a packet is for you, but not what is in it.

## One you, on every device

Every device you sign in on becomes *the same you*. It does not become a separate identity linked to yours; it becomes you. Your friends see one person. A circle sees one member. A message sent to you reaches all your devices, and a message you send from one shows on the others.

Under the surface, each device also has keys of its own, used for sealing and for *forward secrecy*: fresh keys made every few hours and thrown away after about five weeks, so that a key stolen today cannot open old messages. Your account key vouches for each device's keys. That is how your friends' apps know a new device really is yours. Part Seven explains forward secrecy.

### Devices on different relays

Since late November each device picks its own nearest relay, so your phone might be on Frankfurt while your laptop is on London. Since 0.13.39, all of an account's devices also share a private **own room**, which only your devices can join. Copies of your messages, read marks, profile changes, vouches and call signals travel both through your relay and through that room. Copies are re-sent until another of your devices confirms them, for up to half an hour. So whatever relays your devices happen to be on, they stay in step. Both devices need to be on 0.13.39 or newer.

Read marks follow you too. Read a conversation on your phone and it is read on your laptop as well.

## Signing in on another device

On the new device, the sign-in is under **Already have an account?** on the first screen, or later in **Settings › Me › Account › Sign in to your Uplink account**. There are three ways in.

### With your username and password

Type them, and the device fetches your sealed backup, opens it with your password, and becomes you. This only works if you have set a password.

### With your recovery words

Type the twelve words. They are the key itself, so they work even if you never set a password, and even if you have forgotten it.


<figure>
<m-screen title="Sign in" back>
  <m-tabs items="Password|Words|Phone" active="Password"/>
  <m-field label="Username" value="alex"/>
  <m-field label="Password" value="••••••••••••"/>
  <m-btn kind="primary" tap>Sign in</m-btn>
</m-screen>
<figcaption>Signing in on another device: a username and password, your recovery words, or a code your phone scans.</figcaption>
</figure>

### By scanning a code with your phone

If your Android phone is already signed in, it can sign the new device in with nothing to type.

1. On the new device's sign-in screen, choose **Phone**. It shows a QR code. The code contains nothing about your account; it is a one-time meeting point, and a new one replaces it every two minutes.
2. On your phone, open **Settings › Me › Account › Sign in a new device** and point the camera at the code. The scanner in **Settings › Computers** reads it too.
3. Both screens now show **six digits**. If they match, tap **They match, sign it in** on the phone. If they differ, tap **They don't match**, and nothing is sent.
4. The phone asks for its lock first: your Uplink PIN or fingerprint if you lock the app, otherwise the phone's own fingerprint or face. A phone with neither asks for your password.
5. The new device signs in.


<figure>
<m-screen title="Sign in a new device" back>
  <m-p>Do these match the six digits on the new device?</m-p>
  <m-code value="731 084"/>
  <m-btn kind="primary" tap>They match, sign it in</m-btn>
  <m-btn kind="danger">They don't match</m-btn>
</m-screen>
<figcaption>Both screens show six digits; only if they match does the phone sign the new device in.</figcaption>
</figure>

The six digits are the important part. They prove that the code your phone scanned came from the device in front of you, not from someone else's screen. And because saying yes hands over everything of your account, **never do it for a code someone else shows or sends you**, whoever they say they are. A common trick on other messengers is to ask people to "scan this to verify your account". Uplink will never ask you to do that.

For now, both devices need to be on the same relay for scanning, and scanning is done from an Android phone.

### What signing in replaces

Signing in makes the device your account. If the device was already being used as someone else (a new install that made its own account before you remembered you had one, say), that identity is replaced and the app starts again. Your texts are never touched.

### A computer and your phone

A Mac or PC is a device of its own, with its own account. It can be *linked* with your Android phone to show the phone's texts as well (Part Nine), and linking changes nothing else. To be the same you on both, sign both in to one account. With a phone linked, **Settings › Your phone** on the computer says which account the phone is on, and offers **Use @name on this computer too** when it is another. A computer linked before version 0.13.62 may have taken on its phone's identity; it keeps it as its own account.

## The devices list

**Settings › Me › Account › Signed in on these devices** lists every device using your account: phones, computers, and each browser and private window you signed in from. From here you can remove one you no longer have.


<figure>
<m-screen title="Account" back>
  <m-section title="Signed in on these devices">
    <m-row icon="smartphone" hue="green" label="Pixel 9" hint="This device"/>
    <m-row icon="laptop" hue="blue" label="MacBook Air" hint="Last seen today" chev/>
    <m-row icon="globe" hue="slate" label="Firefox on Windows" hint="Last seen 3 weeks ago" chev tap/>
  </m-section>
  <m-section title="Not on your list">
    <m-row icon="triangle-alert" hue="orange" label="A device not on your list" hint="Active for 7 hours" value="It's mine" chev/>
  </m-section>
</m-screen>
<figcaption>Settings › Me › Account: every device on your account, and any that is using it without being on the list.</figcaption>
</figure>

What a removed device does depends on what it is.

- **A browser** is signed out within a few minutes, or as soon as it is next opened.
- **An iPhone, a computer, or a browser** deletes everything of your account from itself the next time it starts: conversations, other networks' sign-ins, call recordings, all of it.
- **An Android phone, or a computer that took on its phone's identity before 0.13.62,** forgets your recovery words and its keys for circles and forward secrecy. It keeps its username, friends and conversation history, because those also belong to the phone's texting life.

### A device that is not on your list

Removing devices only helps if you know about them. So since 0.13.19 Uplink watches for a device using your account that is *not* on your list.

Every 30 minutes, a device that holds your recovery words compares the devices it hears from with the account's list. An unlisted device that has been active for six hours or more, and has made fresh keys, raises a warning:

- a notification on Android;
- a row in **Settings › Me**;
- a section headed **Not on your list** on the devices page.

The section explains: *These use your account but aren't signed in to it.* A common innocent case is a computer that was linked to your phone before 0.13.62 and never signed in. If it is yours, sign in on it, or tap it and choose **It's mine**. If it is not yours, someone has your recovery words, and you should read the section on starting over below.

### What your friends see

The same idea works in the other direction. When a friend's account gains a new device, a line appears in your conversation with them: *{name}'s account has a new device*, with **Press to compare the safety number** where you can. It stays silent for an account's first day, after restores, and for old versions, and several new devices within a day fold into one line. Most of the time the explanation is simply that your friend got a new laptop. The line is there for the rare time it isn't.

## Signing out

**Settings › Me › Account** has two ways to leave.

- **Sign out of this device.** The device becomes someone new. Your friends and circles stay with your account and come back when you sign in again. On an iPhone or a computer, your conversations, spaces and choices stay on the device. On an Android phone your texts and conversations stay.
- **Sign out and delete everything here.** As above, but also deletes everything of your account from the device, signs out of your other networks there, and deletes its call recordings.

In a browser there is only **Sign out of this browser**, and it always deletes everything.

> **Tip.** A browser may keep deleted bytes among its own files for a while after Uplink deletes them. On a shared computer, use a private window, or clear the browser's data for the app afterwards.

## Locking the app

Your account is safe from strangers on the internet, but not from someone who picks up your unlocked phone. **Settings › Security › Lock the app** adds a PIN of 4 to 8 digits, with your fingerprint or face where the device has them, and locks Uplink after a time you choose. Part Seven describes it fully. The PIN guards the screen; it does not encrypt anything.

## If you lose a device

1. Sign in on another device, with your username and password or your recovery words.
2. In **Settings › Me › Account › Signed in on these devices**, remove the lost one. It is signed out the next time it connects. A lost iPhone, computer, or browser then deletes everything of your account from itself; a lost Android phone forgets your recovery words and keys.

If the lost device was not locked and might be in someone's hands, the next section is for you.

## If someone has your words: starting over

For a long time the only advice for someone whose recovery words had leaked was "make a new account and tell your friends". Since 0.13.34 there is a proper way out: **Settings › Security › I think a device of mine was copied**, whose hint reads *Start over with new keys*.

<figure>
<m-screen title="Security" back>
  <m-section>
    <m-row icon="atom" hue="purple" label="Post-quantum encryption" switch="on" chev/>
    <m-row icon="lock-keyhole" hue="blue" label="Lock the app" switch="off" chev/>
    <m-row icon="rotate-ccw-clock" hue="red" label="I think a device of mine was copied" hint="Start over with new keys" chev tap/>
  </m-section>
</m-screen>
<figcaption>Starting over with new keys begins in Settings › Security.</figcaption>
</figure>


In short, it gives your account entirely new keys and new recovery words, and then tells everyone about the move:

- your friends are told, and the move is signed with your old key, so their apps follow you to the new one;
- circles you own are handed to the new keys;
- your files are copied across;
- paired computers are forgotten;
- the old keys are deleted last.

Your other devices see *Your account moved to new keys* in Settings › Me, with **This wasn't me** for 24 hours, in case it was the thief who pressed the button. Part Seven walks through it step by step, including what it cannot yet do.

## Deleting your account

The version prepared for Apple's App Store has a **Delete your account** option, as Apple requires. The versions from satellite.im do not have it as a single button. Instead you give up your username (**Settings › Me › Profile**), remove everything linked to you (**Remove everything about me**), and sign out and delete everything on each device.

---

With your account understood, the next chapter turns to what other people see of you: your profile.
