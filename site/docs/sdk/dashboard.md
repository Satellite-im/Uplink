# The dashboard

> A web page to make a space, put it on your site and run it: who may write, roles, bans. Your key stays in the tab.

The dashboard is [Uplink Admin](https://uplinkmessenger.com/docs/uplink-admin/): an app for looking after a space from a computer or a browser. Make one for your site, get the two lines that put it on a page, and run it with the owner's key or an admin's. Download it for a Mac, Windows or Linux, or open it at [satellite.im/app/admin](https://satellite.im/app/admin/) (satellite.im/sdk/admin brings you there).

> **Your key stays with you.** There is no server of ours in between. The key you add a space with is kept on that computer, in Uplink Admin's own folder and readable only by you (in a browser, in that browser's storage for the site), and never sent anywhere: it signs in to the relay and signs the roster where it is, as the library does in a program. **Forget on this computer** takes it off.

## Make a space

Give it a name, and a relay of your own if it should live there ([Spaces and links](https://uplinkmessenger.com/docs/sdk/spaces/#relay)). The dashboard makes a new key and a space it owns, and shows both: the link, which goes on your pages, and the owner's key.

> **Keep the owner's key safe.** Copy the key somewhere safe before you leave the page, such as a password manager. Whoever has it owns the space: they decide who may write, moderate and ban. Nobody can get it back for you, Uplink included.

## Open a space

Paste the space's link and a key: the owner's, or that of someone the owner made an admin. Add the name you write under as the team, and a relay's hub where the link names none and it isn't Uplink's own. Another key opens the space too, but can only read and write, and the dashboard says so.

A key is open in one dashboard at a time. Open it in a second tab or on another computer and the first lets go, and says why.

## Put it on your site

The two lines for a page, with the link filled in. Choose the layout, chat, feed (posts, with their comments) or live (one line a message, as beside a stream), and light, dark or as the visitor's system, then copy them into your page. [Chat on a web page](https://uplinkmessenger.com/docs/sdk/web/) has the rest.

## Who can write

| Choice | What happens |
| --- | --- |
| **Everyone** | Newcomers write as members. For an open chat. |
| **Leaders post, everyone comments** | Newcomers write under posts, in their comments, and nowhere else. Give your leaders Member and they post. For a feed. |
| **Only people given a role** | Newcomers read along and are told so. Give someone Member, or a role of the space's own, and they can write. |

Reading is always open to whoever has the link. The second choice gives newcomers a Commenter role with `comment`, as [A feed](https://uplinkmessenger.com/docs/sdk/moderation/#feed) does in code; the third a Viewer role that can't write, as [Roles of your own, and readers](https://uplinkmessenger.com/docs/sdk/moderation/#newcomers) does.

## People

Who is here now, who has a role and who wrote lately, each with their name and id. For each:

- **Role:** moderator, member, one of the space's own, or admin, which only the owner can give. No one can give a role above their own.
- **Remove:** puts them out now; they may come back.
- **Ban:** puts them out and keeps them out. The banned have a list of their own, to unban.
- **Mute:** in a space with calls, mutes their microphone in its calls for everyone.

Someone who isn't there can be given a role or banned by their id.

## Messages

**Write as the team** sends a message under the name you opened with. **Messages** shows the newest as everyone sees them; delete takes one away for everyone.

## On your own server

The dashboard is two static files, `dist/admin/` once `web/` in [the SDK's repository](https://github.com/UplinkMessenger/uplink-sdk) is built. Serve them from anywhere, your own site included, and they work the same.

---

This page on the web: https://uplinkmessenger.com/docs/sdk/dashboard/
