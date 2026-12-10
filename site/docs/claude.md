# Claude in a circle

> Ask Claude in any space with @Claude, with your circle's own API key.

Turn Claude on in a circle and anyone in it can write **@Claude** and a question in any of its spaces. Claude answers there, in a thread on the question, for everyone to see, with its own face and an **AI** tag.

It's a plugin for a whole circle, off until an owner or admin sets it up with an Anthropic API key. It isn't in the App Store build.

## Set it up

1. **Circle settings › Plugins › Claude**

   Whoever may change the circle opens **Circle settings › Plugins › Claude**.
2. **Give it an API key**

   At console.anthropic.com, open **API keys**, make a key for Uplink and copy it. Paste it under **Anthropic API key** and press **Answer from this device**.
3. **Pick the model**

   **Claude answers with**: Claude Opus 5.5 (the most capable, the default), Claude Sonnet 5.5 (fast and capable, for less) or Claude Haiku 5.5 (the fastest, for the least).

## How it answers

- **From one device.** A circle's spaces are sealed end to end, so the relay can't read a question. Claude answers from the device the key was given on, while Uplink is open there, and every question is paid for with that key. A question asked while that app was closed isn't answered later.
- **The key stays there**, in that device's keychain. It is never in the circle's page, so the circle's members never hold it.
- **What it reads**: the question, and as much of the chat before it as fits, so it knows what you were talking about. They go from that device to Anthropic; the relay sees none of it.
- **In a thread.** Each answer goes into the question's thread, never as a run of messages in the chat. Ask again in the thread to carry on.
- **Only Claude can look like Claude.** A message is drawn as Claude's only if it came from the device the circle names. On an older version of Uplink, answers show as messages from someone called Claude.

## Who can ask

Everyone, out of the box. Switch off **Everyone can ask** and only roles given **Ask Claude** can ([Roles and permissions](https://uplinkmessenger.com/docs/roles/)); a space can change that for itself as for any permission. Each person can ask 15 questions an hour, so nobody can run the bill up.

## With Notion

Where the circle also has [Notion](https://uplinkmessenger.com/docs/notion/) on, Claude can search and read what the circle's Notion integration was shared. Give it a **feedback board**, a Notion database, and it can list what's on it and file new bugs and ideas there when asked. In Notion, add the circle's integration to that database (**••• › Connections**) first.

## Fixes from chat

For the circle's owner, on a computer with Uplink's own source code: **Take fixes from chat** lets **@Claude fix** and what's wrong run Claude Code on that computer, changing Uplink's code on a branch of its own. **@Claude stop** halts a fix, **@Claude land** brings finished fixes together, and **@Claude release** puts out a new version. Only the owner, that computer and devices allowed by hand may ask, and each fix has a most it may spend. It's how Uplink's own team works; most circles won't need it.

## Turn it off

**Take Claude out** at the foot of its page: Claude stops answering, and the key is forgotten on that device.

---

This page on the web: https://uplinkmessenger.com/docs/claude/
