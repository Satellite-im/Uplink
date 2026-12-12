# Submit it to the Marketplace

> The submission form, what review looks at, listing it, and sending a new version.

When your plugin works, send it to the Marketplace from **Settings › Plugins › Submit a plugin**. A person at Uplink reviews it, and once it's approved anyone can add it, under your username. You can send new versions, take it off the Marketplace and list it again from **Settings › Plugins › My submissions**.

## What you need first

- **A username**, claimed in **Settings › Me** a week ago or more: your plugin is listed under it ("A username can submit plugins a week after it's claimed.").
- **Your Uplink identity on the device you send from.** A computer linked to its phone before version 0.13.62 that never signed in doesn't have one of its own: on it, use **Settings › Me › Become the same you as your phone**, or send from the phone. Any other computer has its own.
- **The app on Uplink's own server.** Plugins are reviewed there; if **Settings › Routes** has the app on another, **Send for review** says so and waits until you switch back.
- **Not an iPhone**: plugins from other developers aren't on iPhone, so neither is Submit a plugin.

Developer mode isn't needed to submit, though you'll want it to try your plugin first. The Marketplace may also ask for a verified number (**Settings › Me › Number**).

## From your computer to your phone

You'll likely write the file on a computer and send it from your phone. Any of these gets it there:

- `adb push yours.uplinkplugin /sdcard/Download/`, then in the form tap **Choose the plugin file** and pick it from Downloads.
- Load it in Developer mode from a link through `adb reverse` ([how](https://uplinkmessenger.com/docs/plugin-testing/#load)), then tap **Use one in development** in the form.
- Load it with `plugins.devInstall` from your computer ([how](https://uplinkmessenger.com/docs/plugin-testing/#api)), then **Use one in development**.
- Or send it from the computer itself: there, **Settings › Me › Become the same you as your phone**, then **Paste the plugin**, or on a Mac **Choose the plugin file**.

## The form

**Settings › Plugins › Submit a plugin**, from top to bottom. Load your plugin first: everything below it is filled in from the file, and you can change any of it there.

*Picture of the app: The plugin, and how it's listed.*

*Picture of the app: This version, screenshots, and sending it.*

| Field | What it takes |
| --- | --- |
| **The plugin** | **Choose the plugin file** (Android and a Mac), **Paste the plugin**, or **Use one in development** (when one is loaded). A line then says what it found in the file, or its problems. **Try it** is there once it's loaded. |
| **Icon** | **Choose a picture** (not on Windows, which has no picture panel for it) or, on a computer, **Paste a picture**. Any picture: a square PNG is made from its middle, 256 pixels a side. |
| **Name** | 1 to 32 characters, not a built-in plugin's. |
| **Short line** | 1 to 60. |
| **Description** | 1 to 1,500, as many lines as you like. |
| **Category** | Organise, Safety, Messages or Tools. |
| **Colour** | One of the sixteen hues. |
| **Tags** | 1 to 4 of the sixteen: what people search and browse by. |
| **Version** | Three numbers, higher than the version listed now, where it's listed. |
| **What's new** | Up to 500 characters. Needed for a new version of a plugin that's listed. |
| **Help link or email** | An https address or an email address. Shown on your plugin's page for anyone to see. |
| **Screenshots** | Up to four: **Add a screenshot** (not on Windows), **Paste a picture** (on a computer), or **Add a picture of the samples**, which draws the list's rows for the sample texts your plugin sorts. Each is made into a new PNG, at most 2,400 pixels a side and 1 MB. |
| **List it once it's approved** | On: listed as soon as it's approved. Off: approved, it waits for you to list it in My submissions. |
| **Notes** | Up to 1,000 characters, for the reviewer alone. |
| **I made this plugin, and it follows the Marketplace guidelines** | Must be on. **Read the Marketplace guidelines** opens [them](https://uplinkmessenger.com/docs/plugin-guidelines/). |

- **Screenshots are shown to everyone.** Use made-up texts and numbers, never real conversations or anyone's number. **Add a picture of the samples** is made-up already.
- **It's checked as you go.** As soon as your plugin is loaded, and whenever you change its version, the form asks the Marketplace whether it would take it: an id another developer has, a username another developer sends under, a username too new, a version not newer than the one listed, the very same file sent before. Any of these shows under The plugin, before you've filled in the rest. Where the Marketplace couldn't be asked (it was busy, or out of reach), nothing is held back: it's asked again when you send it. Whatever it said, **Ask the Marketplace again** asks once more.
- **The form is kept as you go**, for each plugin: leave it to claim a username or to reload your plugin, and it's all there when you come back. Loading a corrected copy with the same id keeps whatever you changed in the form; a copy with another id asks first whether to start again with it.
- **Send for review** is ready once there are no problems and the switch is on. It says **Sent for review**, and opens My submissions with the new one marked.

## Listing it

- **List it once it's approved**, on by default, lists it as soon as it's approved. Off, it's approved and waits; list it from **Settings › Plugins › My submissions** when you're ready.
- **Take it off the Marketplace**, on its heading in My submissions: "People who added it keep it. Nobody new can add it until you list it again."
- **List it again** puts it back, where you were the one who took it off. Where review took it off, only review can list it again.

## What review looks at

The reviewer reads the whole plugin in the same app you have, with these in front of them:

- **What it can do**: the same lines people will see before they add it, made from the file, and for a new version, what's new in them.
- **Look closely**: every rule that acts on texts, gathered so none hides among the phrases: every number it names, every incoming rule and the switch it needs, every reply it writes and every copy it makes, its link, every phrase with no anchor, and what changed among these since the last version.
- **Checks**: that the file is the very one the Marketplace holds, sent the way the app sends it, and every problem and warning.
- **Try it**, on the samples and on texts of the reviewer's own.
- **The file**, all of it, and what changed since your last version or since changes were asked for.
- Your listing: the screenshots (with no real person's texts or number), what's new, your help link and your notes; and your username's history.

Then it's **Approve and list**, **Ask for changes** or **Reject**, the last two always with a note saying why.

## Where it stands

**Settings › Plugins › My submissions** lists your plugins, each with whether it's listed, and every version you've sent under it:

| Status | What it means |
| --- | --- |
| Waiting for review | Sent; nobody has started on it yet. |
| In review | A reviewer has started on it. |
| Changes asked for | The reviewer's note says what to change. |
| Approved | Approved, with "· listed" or "· not listed" for the version that's current. "Withdrawn by review" and why, where review took an approved version back. |
| Not accepted | Turned down, with a note saying why. |
| Withdrawn | You withdrew it. |
| Replaced by a newer version | You sent another version before this one was decided. |

You don't have to keep looking: when one changes the app tells you, once: "My bills 1.0.0: changes asked for. See Settings › Plugins › My submissions.", "My bills 1.0.0 was approved and is listed." (or "… was approved. List it from My submissions when you're ready."), "My bills 1.0.0 wasn't accepted.", or "My bills was taken off the Marketplace."

## Changes asked for, and new versions

- A submission's page has its notes, the reviewer's and yours, each with the date; what it can do; its screenshots; and **Copy the package**, the file as sent.
- **Submit a new version** opens the form with that file and your listing's words, its screenshots kept, and its version one higher where it was approved (the same where changes were asked for). Load your corrected file, and the form keeps what you'd written in it.
- Sent again after changes, the reviewer sees what changed since they asked, and your note.
- Once a new version of a listed plugin is approved, everyone who has it is offered it as an update, and its screenshots carry over unless you removed them.

## Withdrawing one

- While a submission is waiting, in review or has changes asked for, **Withdraw** on its page takes it back.
- Once a version is approved, take the plugin off the Marketplace instead ([above](https://uplinkmessenger.com/docs/plugin-submit/#listing)): people who have it keep it.
- Review can withdraw a version it approved, if it turns out to break the [guidelines](https://uplinkmessenger.com/docs/plugin-guidelines/). It then switches off on every device that has it, and My submissions says **Withdrawn by review** with the reason.

## What "Reviewed" means

Approving a plugin is a signature, made on the reviewer's own device, over exactly that file: its id, its version and its SHA-256. Every Uplink app carries the reviewer's key and checks that signature when the plugin is added and every time the app starts, so no server, ours included, can pass off a changed file, or one nobody reviewed, as reviewed. A change of one character is a new file that needs a new review.

**Reviewed** on a card, and **Reviewed by Uplink** on a plugin's page, say that a person read that file and its listing, and found it does what it says within the guidelines. It says nothing about who you are.

---

This page on the web: https://uplinkmessenger.com/docs/plugin-submit/
