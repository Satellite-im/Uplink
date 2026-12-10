# Link previews

> Links shown as cards with their picture and title.

Link previews shows a link in a message as a card, with its picture, its title and who made it.

On from the start, for every site.

## Choices

In **Settings › Plugins › Link previews**:

## How a preview is made, privately

Your device never asks the site itself. As a message with a link is shown, your relay asks the site what the link is and fetches its picture, giving it the link and nothing else. The site sees the relay's address, never yours. What it answers is kept while the app is open.

- The relay asks only public addresses, on the web's usual ports, and fetches at most 512 KB of a page and 8 MB of a picture. It logs nothing.
- A relay that doesn't offer previews (an older one someone runs themselves) gives no card. Nothing is then fetched another way.

---

This page on the web: https://uplinkmessenger.com/docs/link-previews/
