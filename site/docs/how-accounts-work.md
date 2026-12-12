# How your account works

> Recovery words, your password, the account address, and being the same you on every device.

You don't need any of this to use Uplink. It's here for when you want to know what your account is, where it's kept, and what happens when you sign in somewhere else.

## One identity, on every device

Your account is a key that's yours alone, made from your 12 recovery words. Every device you sign in on becomes that same you: your friends see one person, a circle sees one member, and everything sent to you reaches each of your devices.

- **Your username** (like `@alex`) is how friends find you. It points at your key.
- **Your password**, once you set one, unlocks a sealed backup of your key, so you can sign in with a username and password instead of the words. Sign-up doesn't ask for it: set it in **Settings › Me › Account › Set a password** when you want it.
- **Your 12 recovery words** *are* the key. They work without the password, and nothing else can replace them.

## The account address

The address that starts with `0x`, shown when your account is made and in **Settings › Me › Account**, is your account's public name. It's the same in any wallet app that takes your 12 words, because it's made from them in the same standard way. Uplink doesn't use it for money; it's simply the one name your account has everywhere. Sharing it is safe; sharing your words is not.

The [Uplink wallet](https://uplinkmessenger.com/docs/wallet/#own) is the next address made from the same words: in another wallet app that takes your 12 words, it's the second account. That one is for money (on Monad's test network for now), so it has a different address from your account's.

## What the server keeps

Uplink's main server keeps your username and a backup of your key, sealed with your password, which is stretched on your device first. The server can't open it. It never sees your recovery words, your password, or your messages.

| Kept by the server | Never sent to it |
| --- | --- |
| Your username, and the key it points to | Your recovery words |
| Your sealed backup (only your password opens it) | Your password |
| Your verified number, if you verify one, to text you codes | What you write, to anyone |

## A computer and your phone

A Mac or PC is a device of its own, with its own account, whether or not your phone is linked to it for texts. To be the same you on both, sign both in to one account. With a phone linked, **Settings › Your phone** on the computer says whether they are, and offers **Use @name on this computer too** when the phone is on another account. See [One account on both](https://uplinkmessenger.com/docs/pairing/#account).

*Picture of the app: On a computer with a phone linked.*

A computer linked before version 0.13.62 may have taken on its phone's identity; it keeps it as its own account.

## If you lose a device

1. Sign in on another device, with your username and password or your words.
2. In **Settings › Me › Account › Signed in on these devices**, remove the lost one. It's signed out the next time it connects: a lost iPhone, computer or browser then deletes everything of your account from itself, and a lost Android phone forgets your recovery words and its keys.
3. If you think someone has your words, or a device of yours was copied, [start over with new keys](https://uplinkmessenger.com/docs/start-over/): you get new words and keys, and your friends, circles and files come with you.

---

This page on the web: https://uplinkmessenger.com/docs/how-accounts-work/
