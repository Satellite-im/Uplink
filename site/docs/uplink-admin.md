# Uplink Admin

> An app for looking after your circles and spaces: people, roles, kicks and bans, invites, the automod and the chat. Downloads for a Mac, Windows and Linux, or in a browser.

It shows Uplink's own screens for all of it, so a change you make there is the same signed change you'd make in Uplink. It is for circles you own or help run, and for spaces a website made with the [SDK](https://uplinkmessenger.com/docs/sdk/).

[**Download**For a Mac, Windows or Linux.](https://uplinkmessenger.com/docs/uplink-admin/#download) [**In your browser**Nothing to install: satellite.im/app/admin.](https://satellite.im/app/admin/) [**SDK spaces**A website's space, by its link and its owner's key.](https://uplinkmessenger.com/docs/uplink-admin/#sdk-spaces)

## Download

> **Replace version 0.1.0.** If you downloaded Uplink Admin on 11 December 2026, or before 0.1.1 came out on the 12th, download it again and install it over the old one. The automod's rules and approvals are signed in a new form since Uplink 0.13.62, and 0.1.0 and the newer apps don't take each other's. It can't tell you this itself.

| For | Download |
| --- | --- |
| A Mac (Apple silicon or Intel, macOS 12 or later) | [uplink-admin-mac.dmg](https://uplinkmessenger.com/uplink-admin-mac.dmg) |
| Windows 10 or 11, x64 | [uplink-admin-setup.exe](https://uplinkmessenger.com/uplink-admin-setup.exe) |
| Linux, Ubuntu, Debian and their family, x64 | [uplink-admin-linux.deb](https://uplinkmessenger.com/uplink-admin-linux.deb) |
| Linux, any, x64 | [uplink-admin-linux-x64.tar.gz](https://uplinkmessenger.com/uplink-admin-linux-x64.tar.gz) |
| A browser | [satellite.im/app/admin](https://satellite.im/app/admin/) |

On a Mac, open the disk image and drag Uplink Admin to Applications. On Windows, run the installer. On Ubuntu or Debian, open the .deb; anywhere else, unpack the .tar.gz and run `uplink-admin`. Each file's size and SHA-256 are in [admin-apps.json](https://uplinkmessenger.com/admin-apps.json). Uplink Admin doesn't update itself yet: download it again for a newer version.

## Sign in

1. **Open it and sign in**

   Choose **Sign in with your phone** and scan the code with Uplink on your phone (**Settings › Computers**), or sign in with your username and password, or your recovery words. It is the account you already have: Uplink Admin never makes a new one.
2. **It becomes another device of yours**

   As Uplink on a second computer does. It keeps a folder of its own, apart from Uplink's on the same computer, and starts only what looking after circles needs: no messages from friends come to it. In a browser, sign out when you're done on a computer that isn't yours.

## Overview

The first page has your figures across the top (circles, spaces, people, who is here now, who is banned), every circle you look after as a row with your role and its counts, every space beside them, and who is here and who is banned down the side. Press a row to open it.

## People

Everyone seen in your circles, in one list you can search by name or id, or narrow to those banned. Choose someone to see each circle they're in with their role there, and to **Kick** (they can come back if invited), **Ban** (kept out, and not heard in it) or **Unban** them circle by circle. **Ban from all** bans them from every circle of yours they're in at once. You can't put out a circle's owner, or an admin the owner made unless you are the owner.

## A circle

A circle opens on Uplink's own circle settings: its name, picture and colour, [roles and permissions](https://uplinkmessenger.com/docs/roles/), members, invites and the invite word, the welcome, a paid circle's price, the [automod](https://uplinkmessenger.com/docs/uplink-admin/#automod), and its spaces. **Chats** shows each space's chat, where you delete messages and mute people as in Uplink.

## A space of your own

A space of no circle has four tabs: **People & roles** (roles, bans and who is in it), **Posting** (who may post, and the two lines that put its chat on a web page), **Automod**, and **Chat**.

## The automod

What it blocks and what it holds for a moderator, set for a whole circle in its settings or for a space of its own. Held messages wait in a review list for you to let through or remove. [Roles and permissions](https://uplinkmessenger.com/docs/roles/) says who may change it.

## SDK spaces

A space a website made with the SDK is looked after here too. **Add a space by its link** takes its link and its owner's key, or the key of someone the owner made an admin; it then has the same tabs as a space of your own. **Make a new one** makes a space and its owner's key for your site, and shows both to copy.

> **Keep the owner's key safe.** Whoever has a space's owner's key owns it, and nobody can give it back to you. Uplink Admin keeps the key in its own folder, readable only by you on that computer (in a browser, in that browser's storage for this site). **Forget on this computer** takes it off; the space and everything in it go on.

---

This page on the web: https://uplinkmessenger.com/docs/uplink-admin/
