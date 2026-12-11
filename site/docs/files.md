# Files spaces

> Share files with a circle, sealed end to end, and play videos in the app.

A Files space is a circle's shared folder: upload files, put them in folders, and open them on any device. Every file is sealed end to end before it leaves your device, so the server keeps only locked pieces it can't open.

## Add files

Open the Files space and tap **Upload**. On a computer, you can also drag files onto it. Big files go up in pieces and carry on after the app is closed and opened again. Downloads come down several pieces at once, and pick up where they stopped.

An upload that stopped part way and can't carry on (a file sent from a space's chat, or one from before the app was reinstalled) shows at the top of the space as **Unfinished upload**, with how much of it got there. It holds its room in the space until it is removed, or for a day after its last piece. Whoever started it and the space's owner can remove it to free that room, then add the file again.

## Folders, moving and renaming

Press and hold a file or folder for its menu:

Make a folder with **New folder**; folders can sit inside folders. Who may add, rename and delete files is up to the circle's [roles](https://uplinkmessenger.com/docs/roles/): people with **Share files** can add, and moderators can rename or delete anyone's.

**Share as a link** gives anyone a link to a file or a folder, to open in a browser: [Share files as a link](https://uplinkmessenger.com/docs/share-links/).

## Who can open them

A circle's files are sealed under the circle's key, which changes each week and whenever someone is removed ([The circle's keys](https://uplinkmessenger.com/docs/circles/#keys)). So someone removed from the circle can't open files added after they left. A device that hasn't been handed the newest key yet shows **Waiting for keys…** until it has. Versions of Uplink before 0.13.23 don't see files added once a circle has its keys: update them.

## Videos

MP4 and MKV videos play in the app and start straight away, streaming as they play. Where a file has more than one soundtrack or subtitles, the player lets you choose. In a call with [Watch together](https://uplinkmessenger.com/docs/watch-together/) on, a video can play for everyone at once.

## Sharing in from other apps

Share a file from another app to Uplink and pick a Files space to put it in. There needs to be a Files space first.

## My files

**My files** is a drive of your own, in no circle or space. It is the row under the search in your list of conversations, once you are signed in to an Uplink account. It works as a Files space does (upload, folders, videos), and nobody else is in it: it has no chat, no invites and no roles.

Every device signed in to your account shows the same files. The drive's keys are made from your account's recovery words on each device, so nothing has to be passed between your devices, and the server keeps only locked pieces it can't open. A computer linked to a phone is not given the words, so My files opens there once you sign in to your account on it.

To put one of your files in a chat, press and hold it and choose **Send to a chat**, then pick a friend or a space. The file is sent into that chat as any file is. In a browser, save the file and add it to the chat from there.

## Sync a folder

On a computer (Mac, Windows or Linux), **Sync a folder** at the top of My files, or of a Files space you may add files to, keeps a folder of yours in step with it. Each Files space can have a folder of its own; no folder can sit inside another's.

- **New and changed files** go both ways while the app is open, within moments. A file changed on one side replaces the older one on the other.
- **Removals follow too.** A file you remove from the folder is removed from the drive. One removed from the drive is moved into a hidden folder, **.ghost-deleted**, inside your folder, never erased, so you can take it back. Only files the sync itself kept in step are ever removed.
- **Many at once wait for you.** If more than 20 files, or more than half of them, disappear at once (a drive unplugged, a folder moved), nothing is done until you say.
- **Changed on both sides**: both are kept, the other one beside yours as "name (from My files)", or with the space's name.
- **Left out**: hidden files, links, files still being written, and files too big for the drive or its room. The line under the folder's path says so.

The folder is this computer's choice alone; **Stop syncing** ends it and removes nothing.

My files holds as much as one Files space does, shown at the foot of the page. The server lets go of a drive that no device of yours has opened the app on for ninety days.

## Sizes and space

A file can be large (up to 2 GB on Uplink's relays, and up to 50 GB on a relay of your own with standard settings), and each space shows how much room it has left. Recordings from [Record call](https://uplinkmessenger.com/docs/record-call/) can be saved into a Files space by themselves.

A member who hosts a relay for the circle adds room to its Files spaces, on top of what Uplink gives: [Host a relay for your circles](https://uplinkmessenger.com/docs/host-relay/).

---

This page on the web: https://uplinkmessenger.com/docs/files/
