# Notion

> Notion pages and boards opened out in a circle's chats.

Notion opens a Notion link out under its message in a circle's spaces: a page as its title, status and first lines, a database as a board. One person sets it up for the circle, and everyone in it sees the cards with nothing to set up themselves.

**Add it:** for a circle only, in **Circle settings › Plugins**.

## Set it up for a circle

1. **Make an integration in Notion**

   In Notion, open **Settings › Connections › Develop or manage integrations** and make an **internal** integration. Under its capabilities, leave only **Read content** on. Copy its secret: the token, which starts with `ntn_`.
2. **Share pages with it**

   On each page or database the circle should see, open **••• › Connections** and add the integration. It can read those pages and the pages inside them, and nothing else.
3. **Give the circle the token**

   In Uplink, open **Circle settings › Plugins › Notion › Notion token** and paste it. Notion is asked whether the token is good before it is kept, and the plugin is switched on.

   *Picture of the app: Circle settings › Plugins.*

You need **Change the circle** to do this. Everyone else sees that Notion is set up, and not the token.

## What a link becomes

- **A page:** its icon and title, up to four of its database's properties (status first, then people, dates, choices), and its first lines.
- **A database:** a board. Its rows stand under the columns of its status, or of its first single choice where it has no status. Each column shows its first four rows and how many more there are.
- **A row opened over its database** is drawn as the row.

Tap a card to open it in Notion. Up to three Notion links in one message are opened out. What was read is shown again for five minutes before Notion is asked again.

## Who can read what

The token is kept in the circle's own signed page, which every member's device holds, and each device asks Notion itself. The relay server is never asked and sees none of it.

That means everyone in the circle, and anyone given its invite, holds the token and could read whatever the integration was shared in Notion, whether or not a link to it was ever written here. So:

- Share with the integration only what the whole circle may see.
- Give it read access only.
- To cut someone off after they leave, delete the integration in Notion and make a new one. Taking the token away here stops the cards, but not someone who kept a copy.

## When a card says it can't be read

- **Not shared with this circle's Notion:** the page was not added to the integration. In Notion, open **••• › Connections** on the page and add it.
- **The token was refused:** the integration was deleted or its secret changed. Whoever set it up puts in a new token.
- **Notion is busy:** Notion lets an integration ask about three times a second, shared by everyone in the circle. Try again in a moment.

Notion cards are not drawn in the browser client, or in chats that are not a circle's space. With Claude on in the same circle, [Claude](https://uplinkmessenger.com/docs/claude/) can read the circle's Notion and file requests on a board you choose.

---

This page on the web: https://uplinkmessenger.com/docs/notion/
