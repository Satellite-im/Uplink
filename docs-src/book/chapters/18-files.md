# 15. Files

Most messengers treat a file as something attached to a message: it scrolls away with the chat, and a week later nobody can find the spreadsheet. Uplink gives files a home of their own. A **Files space** is a circle's shared folder; **My files** is a drive of your own that follows you to every device. Both are sealed end to end, both play videos without downloading them first, and on a computer both can keep a real folder on your disk in step. This chapter covers them, and the newest piece: sharing a file or folder as a link that anyone can open in a browser, with a watermark and a list of who looked.

## Why files are sealed

Before any of the how, the one idea that shapes all of it. **Every file is sealed on your device before it leaves.** It's cut into pieces, each piece is locked with a key that only the space's members (or, for My files, only you) hold, and only then do the pieces go up to the relay. The relay keeps locked pieces it can't open, and hands them back to whoever asks. It doesn't know what the file is, only how big it is.

That has consequences you'll notice. Uploading a large file takes a moment of work on your device before the upload itself starts, because your device is doing the sealing. A thumbnail you see in the list was made on the uploader's device and sealed like everything else. And because nothing on the relay is readable, a lost key can't be recovered by anyone; the keys come from the circle (for a Files space) or from your recovery words (for My files), which is why those matter so much.

## Files spaces

A Files space is one of the five kinds of space (Chapter 12). Make one with **New space** and choose **Files**. Like every space it has a chat, beside the files, for saying what you put where.

<figure>
<m-screen title="Shared" back actions="search,plus">
  <m-tabs items="List|Grid" active="List"/>
  <m-section>
    <m-row icon="folder" hue="amber" label="Trip" hint="8 files" chev/>
    <m-row icon="file-text" hue="blue" label="menu.pdf" hint="1.2 MB · Maya"/>
    <m-row icon="film" hue="purple" label="Highlights.mp4" hint="840 MB · Jo"/>
  </m-section>
  <m-btn kind="primary" icon="hard-drive-upload" tap>Upload</m-btn>
</m-screen>
<figcaption>A Files space: folders and files, as a list or a grid, with Upload at the foot.</figcaption>
</figure>

### Adding files

Open the space and press **Upload**, or on a computer drag files straight onto it. Big files go up in pieces, and an upload carries on after the app is closed and opened again: close the laptop on a 10 GB video and it resumes where it stopped.

Occasionally an upload stops part way and can't carry on, for example a file sent from a space's chat, or one started before the app was reinstalled. It shows at the top of the space as **Unfinished upload**, with how much of it arrived. It keeps its room in the space until it's removed, or for a day after its last piece arrived. Whoever started it, or the space's owner, can remove it to free the room, then add the file again.

### Folders, moving and renaming

Make a folder with **New folder**; folders can sit inside folders. Press and hold a file or folder (right-click on a computer) for its menu.

<figure>
<m-screen>
  <m-menu title="Highlights.mp4">
    <m-item icon="folder-input">Move to folder</m-item>
    <m-item icon="pencil">Rename</m-item>
    <m-item icon="share-2">Share</m-item>
    <m-item icon="link" tap>Share as a link</m-item>
    <m-item icon="film">Watch together in the call</m-item>
    <m-item icon="trash-2" danger>Delete</m-item>
  </m-menu>
</m-screen>
<figcaption>A file's menu: move, rename, share, share as a link, play it for a call, or delete it.</figcaption>
</figure>

Who may do what follows the circle's roles (Chapter 13). People with **Share files**, which is everyone by default, can add files. Anyone can rename or delete their own. Moderators (those who manage spaces) can rename or delete anyone's.

### Who can open them

A Files space's entries (the list of files, each file's own key and its thumbnail) are sealed under the circle's newest key. When someone is removed from the circle, the circle gets a new key, and files added after that are sealed under it. So the person removed can't open new files, even if they kept the space's address. Files that were there before they left, they may have downloaded already; nothing can undo that.

A member's device that hasn't yet received the newest key shows **Waiting for keys…** for a moment. A device on a build from before 0.13.23 stops seeing new files once the circle has a key at all, until it updates.

## Videos

MP4 and MKV videos play in the app and start straight away, streaming as they play. There's no need to wait for a two-hour film to download before watching the first minute: the player fetches and opens the pieces it needs, in order, as it goes. Seeking jumps the fetching ahead.

Where a file has more than one soundtrack or subtitles, the player lets you choose. A video at full screen fills the screen with just the video; **Esc** leaves it. HEIC photos show as pictures on Android, iPhone and Mac, and Ogg and Opus sound files get the audio player.

In a call with **Watch together** on, any video or sound file in a Files space can be played for everyone in the call at once, in step: choose **Watch together in the call** from its menu. Part Four describes Watch together.

## Downloads

When you open or save a file, it comes down several pieces at a time: 4 MB ranges, two to four at once depending on how many processor cores your device has. A piece that fails is tried again, and a download that is interrupted resumes. In practice this means a big file comes down as fast as your connection allows.

## Sharing in from other apps

On a phone, share a file from another app to Uplink (from Photos, a file manager, a mail attachment) and pick a Files space to put it in. You need a Files space first; if you have none, Uplink says so.

## Room, and where it comes from

Each space shows how much room it has left at the foot of its page. A single file can be large: up to 2 GB on Uplink's own relays, where a Files space holds 5 GB. On a relay of your own with standard settings a file can be 50 GB, and so can a space. Recordings from **Record call** can be saved straight into a Files space.

A circle can have more. When a member hosts a **circle relay** for it (their own computer or server, offering disk space and traffic to the circles they choose), that relay's room is added to the circle's Files spaces, and it keeps their files. A relay a member hosts at home gives a circle's files everything left on its drive after 100 GB for message history and 50 GB for held messages. The chapter on hosting a relay covers how; for this chapter, the point is that a circle's storage can grow with what its members give it, rather than with what a company charges.

## My files

**My files** is a drive of your own, in no circle and no space. It's the row under the search at the top of your conversations, once you're signed in to an Uplink account.

It works like a Files space (upload, folders, videos, share as a link) with nobody else in it: no chat, no invites, no roles.

<figure>
<m-screen title="My files" back actions="search,plus">
  <m-section>
    <m-row icon="refresh-cw" hue="green" label="Sync a folder" hint="Keep a folder on this computer in step" chev tap/>
  </m-section>
  <m-section>
    <m-row icon="folder" hue="amber" label="Taxes 2026" hint="14 files" chev/>
    <m-row icon="image" hue="blue" label="passport-scan.jpg" hint="2.4 MB"/>
    <m-row icon="file-text" hue="purple" label="lease.pdf" hint="380 KB"/>
  </m-section>
</m-screen>
<figcaption>My files, on a computer: your own drive, with Sync a folder at the top.</figcaption>
</figure>

### The same on every device

Every device signed in to your account shows the same files. The drive's keys are made from your account's recovery words, on each device separately, so nothing secret has to pass between your devices for them to agree. This is the same trick that makes your account itself work on several devices (Part One explains recovery words).

One consequence: a computer linked to your phone (paired to show your phone's texts) isn't given your words, so My files opens there only once you sign in to your account on that computer itself.

### Sending a file to a chat

Press and hold a file in My files and choose **Send to a chat**. Pick a friend or a space, and the file is sent into that chat as any file is, sealed for whoever is in it. In a browser, save the file and add it to the chat from there.

### How long it keeps

My files holds as much as one Files space does, shown at the foot of the page. The relay lets go of a drive that no device of yours has opened the app on for ninety days, so if you stop using Uplink altogether, your drive doesn't sit on a server indefinitely.

## Keeping a folder in step

On a computer (Mac, Windows or Linux), **Sync a folder** at the top of My files, or of a Files space, keeps a folder on your disk in step with the drive. It's the feature that makes Uplink feel like a shared drive rather than a chat: put a file in the folder on your desktop, and a moment later it's in the circle's Files space on everyone's phones.

### What goes where

- A file that is new or changed in the folder goes up.
- A file that is new or changed in the drive comes down into the folder, within a moment of being added. You don't need the space open.
- A changed file replaces the older version on the other side.
- What comes down is written under a temporary name first, and renamed only when it is whole and checked, so a half-written file never has the real name.

### Removals, carefully

Deleting is where syncing gets dangerous, so Uplink is careful about it.

- A file the sync had in step and that you remove from the folder is removed from the drive, provided the drive's copy is still the one the sync recorded.
- A file the sync had in step and that someone removes from the drive is moved, on your computer, into a hidden folder called **.ghost-deleted** inside the synced folder. It's never deleted outright, so you can get it back.
- A file the sync never had in step is never removed, on either side.
- If more than 20 files disappear at once, or more than half of those in step, the sync stops and asks. That's what happens when a drive is unplugged or a folder is moved, and you wouldn't want that mirrored as mass deletion. Nothing is done to them until you say so.

### Conflicts

A local file is replaced only where its content is exactly what the sync recorded last time: same size, same time, same fingerprint. If both sides changed, or there's no record, both are kept: the drive's version is written beside yours as "name (from My files).ext", and yours goes up.

### What's left out

Hidden files and folders (a dot first, `desktop.ini`, `Thumbs.db`), links (never followed), files changed in the last few seconds (probably still being written), files too big for the drive or its room, and names another system can't hold. The line under the folder's path says what was left out.

For safety, the sync refuses your home folder itself or anything above it, the top of a disk, and the app's own folders. It never reads or writes outside the folder you chose.

The folder you chose is this computer's alone; your other computers can sync different folders, or none. **Stop syncing** ends it and removes nothing.

> **Tip.** A synced Files space is a good way to share a working folder with a small team: the design files, the band's stems, the family photo archive. Everyone edits in their usual apps, and Uplink moves the changes.

## Sharing as a link

Sometimes the person who needs a file isn't in Uplink, and you'd rather not make them install anything. **Share as a link** turns a file or folder from a Files space into a link anyone can open in a browser, at satellite.im/d/.

### Making a link

Press and hold the file or folder and choose **Share as a link**. Then decide:

- **Open for**: A day, A week, A month, or Until I turn it off.
- **Ask who's viewing**: viewers give their name and email first. You see who opened what, and their name is drawn across every file as a watermark. On by default.
- **Allow downloads**: whether the viewer offers each file to download. Off by default, so files can be read in the browser but not saved from it.

Press **Make the link**, then **Copy the link** and paste it wherever you like.

<figure>
<m-screen title="Share as a link" back>
  <m-section title="What it shares"><m-row icon="folder" hue="amber" label="Trip" hint="8 files"/></m-section>
  <m-section title="Viewers">
    <m-row icon="clock" hue="blue" label="Open for" value="A week" chev/>
    <m-row icon="eye" hue="purple" label="Ask who's viewing" hint="Their name is drawn across every file" switch="on"/>
    <m-row icon="download" hue="green" label="Allow downloads" switch="off"/>
  </m-section>
  <m-btn kind="primary" icon="link" tap>Make the link</m-btn>
</m-screen>
<figcaption>Making a link: how long it's open, whether viewers say who they are, and whether they may download.</figcaption>
</figure>

### Who can read it

The link has the form satellite.im/d/#…, and the part that matters, the key, is after the `#`. A browser never sends that part to any server. The relay keeps only the sealed description of what the link names and when it runs out. So the relay can't open the files, and neither can anyone who intercepts the request: only someone holding the whole link can.

The files themselves aren't sealed or uploaded again; the link points at the space's own sealed pieces, with their keys in its sealed description. Making a link is instant even for a large folder.

### Who opened it

In the Files space, **Shared links** lists the links made on this device. Each one shows **Who opened it**: each viewer's name and email (if you asked), which file they opened, and their browser. Each view is written by the viewer's browser, sealed with the same key, so even this list is unreadable to the relay.

From a link's page you can **Turn the link off** (nobody can open it until you turn it on again), **Turn the link on**, **Open it for another week**, or **Remove the link**, which stops it opening and forgets who opened it; the files stay in the space.

The keys of your links are kept on the device that made them, which alone can turn them off or read their views. Make links from the computer you'll want to manage them from.

### What it's for

The team that built it called it a deal room, and that's the clearest example: a folder of documents for a buyer to read, open for a week, watermarked with the reader's name so a leaked page is traceable, with downloads off. It's equally good for sending a client a set of photos, a landlord a scanned lease, or a family the holiday videos without making them join anything.

## Files, in short

| | Files space | My files |
|---|---|---|
| Who's in it | The circle (or the space's people) | You alone |
| Where | A space in a circle's sidebar | Under the search in Messages |
| Keys from | The circle's keys, renewed weekly | Your recovery words |
| Chat beside it | Yes | No |
| Folder sync on a computer | Yes | Yes |
| Share as a link | Yes | Yes |
| Room | The space's, plus circle relays' | As much as a Files space |

Both make the same promise: what you put there is locked before it leaves your hands, and only the people you meant can open it.
