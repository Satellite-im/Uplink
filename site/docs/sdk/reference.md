# Names in each language

> Every call and event, side by side in TypeScript, Rust, Go and Dart.

The same calls in each library, named the way each language names things: camelCase getters in TypeScript and Dart, snake_case methods in Rust, exported names and explicit errors in Go. Every one is described on its own page; this is for finding your way across.

In Rust, `?` marks a call that answers a `Result`. In Go, those calls answer an `error` too, and the ones that wait take a `context.Context` first.

## Keys

|  | TypeScript | Rust | Go | Dart |
| --- | --- | --- | --- | --- |
| Make a key | `Keys.generate()` | `Keys::generate()` | `uplink.GenerateKeys()` | `Keys.generate()` |
| Load one | `Keys.fromHex(hex)` | `Keys::from_hex(hex)?` | `uplink.KeysFromHex(hex)` | `Keys.fromHex(hex)` |
| Its secret | `keys.scalarHex` | `keys.scalar_hex()` | `keys.ScalarHex()` | `keys.scalarHex` |
| Its public key | `keys.publicHex` | `keys.public_hex()` | `keys.PublicHex()` | `keys.publicHex` |
| Its id | `keys.id` | `keys.id()` | `keys.ID()` | `keys.id` |

## Spaces

|  | TypeScript | Rust | Go | Dart |
| --- | --- | --- | --- | --- |
| Make a space | `Space.create(name, keys)` | `Space::create(name, Some(&keys))` | `uplink.CreateSpace(name, keys)` | `Space.create(name, keys)` |
| Another kind | `space.withKind('voice')` | `space.with_kind(SpaceKind::Voice)` | `space.WithKind(uplink.KindVoice)` | `space.withKind(SpaceKind.voice)` |
| On your relay | `space.onRelay(host)` | `space.on_relay(host)` | `space.OnRelay(host)` | `space.onRelay(host)` |
| Its link | `space.link` | `space.link()` | `space.Link()` | `space.link` |
| From a link | `Space.fromLink(link)` | `Space::from_link(link)?` | `uplink.SpaceFromLink(link)` | `Space.fromLink(link)` |
| Its name, kind, relay | `space.name, .kind, .relay` | `space.name, .kind, .relay` | `space.Name, .Kind, .Relay` | `space.name, .kind, .relay` |
| Its owner's id | `space.ownerId` | `space.owner_id()` | `space.OwnerID()` | `space.ownerId` |

## Connecting

|  | TypeScript | Rust | Go | Dart |
| --- | --- | --- | --- | --- |
| Connect | `await Hub.connect(url, keys, device)` | `Hub::connect(url, keys, device).await?` | `uplink.Connect(ctx, url, keys, device)` | `await Hub.connect(url, keys, device)` |
| Signed in as | `hub.id` | `hub.id()` | `hub.ID()` | `hub.id` |
| Wait until it closes | the chat's closed event | the chat's Closed event | `<-hub.Done()` | the chat's ChatClosed event |
| Close | `hub.close()` | `hub.close()` | `hub.Close()` | `await hub.close()` |

## Chat

|  | TypeScript | Rust | Go | Dart |
| --- | --- | --- | --- | --- |
| Open | `await SpaceChat.open(hub, space, name)` | `SpaceChat::open(&hub, space, name).await?` | `uplink.OpenChat(ctx, hub, space, name)` | `await SpaceChat.open(hub, space, name)` |
| Open with a roster held from before | `SpaceChat.open(hub, space, name, { roster })` | `SpaceChat::open_with_roster(&hub, space, name, Some(roster)).await?` | `uplink.OpenChat(ctx, hub, space, name, uplink.WithRoster(r))` | `SpaceChat.open(hub, space, name, roster: r)` |
| Listen | `const stop = chat.on((e) => …)` | `let mut rx = chat.events()` | `off := chat.On(func(e uplink.ChatEvent) {…})` | `chat.events.listen((e) {…})` |
| What is held | `chat.messages` | `chat.messages()` | `chat.Messages()` | `chat.messages` |
| Who is there | `chat.people` | `chat.people()` | `chat.People()` | `chat.people` |
| Your name in it | `chat.name` | `chat.name()` | `chat.Name()` | `chat.name` |
| Change it | `chat.rename(name)` | `chat.rename(name)` | `chat.Rename(name)` | `chat.rename(name)` |
| Send | `await chat.send(text)` | `chat.send(text).await?` | `chat.Send(text)` | `await chat.send(text)` |
| Reply, thread | `chat.send(text, { replyTo, thread })` | `chat.send_with(text, reply_to, thread)` | `chat.SendWith(text, uplink.SendOptions{ReplyTo, Thread})` | `chat.send(text, replyTo:, thread:)` |
| With cards | `chat.send(text, { embeds: [{ kind, title, … }] })` | `chat.send_embeds(text, &[Embed::new(kind).title(…)]).await?` | `chat.SendWith(text, uplink.SendOptions{Embeds: []uplink.Embed{…}})` | `await chat.send(text, embeds: [Embed(kind, title: …)])` |
| Cards, any of the above | `chat.send(text, { embeds, replyTo, thread })` | `chat.send_full(text, &embeds, reply_to, thread).await?` | `chat.SendWith(text, uplink.SendOptions{Embeds, ReplyTo, Thread})` | `chat.send(text, embeds:, replyTo:, thread:)` |
| A message's cards | `message.embeds` | `m.embeds` | `m.Embeds` | `message.embeds` |
| Check a card | `checkEmbed(card)` | `card.check()?` | `card.Check()` | `card.check()` |
| Edit | `chat.edit(id, text)` | `chat.edit(id, text)?` | `chat.Edit(id, text)` | `chat.edit(id, text)` |
| Delete | `chat.delete(id)` | `chat.delete(id)?` | `chat.Delete(id)` | `chat.delete(id)` |
| Typing | `chat.typing(true)` | `chat.typing(true)?` | `chat.Typing(true)` | `chat.typing(true)` |
| Close | `chat.close()` | `chat.close()` | `chat.Close()` | `await chat.close()` |

## Events

|  | TypeScript | Rust | Go | Dart |
| --- | --- | --- | --- | --- |
| A message | `{ type: 'message', message }` | `ChatEvent::Message(m)` | `uplink.MessageEvent{Message}` | `MessageEvent(message)` |
| Edited | `{ type: 'edited', id, text }` | `ChatEvent::Edited { id, text }` | `uplink.EditedEvent{ID, Text}` | `EditedEvent(id, text)` |
| Deleted | `{ type: 'deleted', id }` | `ChatEvent::Deleted { id }` | `uplink.DeletedEvent{ID}` | `DeletedEvent(id)` |
| Someone is here | `{ type: 'hello', person }` | `ChatEvent::Hello(person)` | `uplink.HelloEvent{Person}` | `HelloEvent(person)` |
| Someone left | `{ type: 'left', id }` | `ChatEvent::Left { id }` | `uplink.LeftEvent{ID}` | `LeftEvent(id)` |
| Typing | `{ type: 'typing', id, on }` | `ChatEvent::Typing { id, on }` | `uplink.TypingEvent{ID, On}` | `TypingEvent(id, on)` |
| A newer roster | `{ type: 'roster', roster }` | `ChatEvent::Roster(roster)` | `uplink.RosterEvent{Roster}` | `RosterEvent(roster)` |
| You were put out | `{ type: 'removed', banned }` | `ChatEvent::Removed { banned }` | `uplink.RemovedEvent{Banned}` | `RemovedEvent(banned)` |
| The connection closed | `{ type: 'closed', code }` | `ChatEvent::Closed { code }` | `uplink.ClosedEvent{Code}` | `ChatClosed(code)` |

## Roles and moderation

|  | TypeScript | Rust | Go | Dart |
| --- | --- | --- | --- | --- |
| The roster | `chat.roster` | `chat.roster()` | `chat.Roster()` | `chat.roster` |
| Someone's role | `roster.roleOf(id)` | `roster.role_of(id)` | `roster.RoleOf(id)` | `roster.roleOf(id)` |
| May they? | `roster.can(id, 'chat')` | `roster.can(id, Perm::Chat)` | `roster.Can(id, uplink.PermChat)` | `roster.can(id, Perm.chat)` |
| What writing takes | `permToWrite(inThread)` | `Perm::to_write(in_thread)` | `uplink.PermToWrite(inThread)` | `Perm.toWrite(inThread: …)` |
| A role of your own | `new Role({ id, name, rank, perms })` | `Role::new(id, name, rank, perms)` | `uplink.Role{ID, Name, Rank, Perms}` | `Role(id:, name:, rank:, perms:)` |
| Give a role | `chat.setRole(id, 'moderator')` | `chat.set_role(id, "moderator")?` | `chat.SetRole(id, uplink.RoleModerator)` | `chat.setRole(id, 'moderator')` |
| Name an admin | `chat.grantAdmin(id)` | `chat.grant_admin(id)?` | `chat.GrantAdmin(id)` | `chat.grantAdmin(id)` |
| Ban, unban | `chat.ban(id), chat.unban(id)` | `chat.ban(id)?, chat.unban(id)?` | `chat.Ban(id), chat.Unban(id)` | `chat.ban(id), chat.unban(id)` |
| Remove | `chat.remove(id)` | `chat.remove(id)?` | `chat.Remove(id)` | `chat.remove(id)` |
| Mute in calls | `chat.mute(id, true)` | `chat.mute(id, true)?` | `chat.Mute(id, true)` | `chat.mute(id, on: true)` |
| Change the roster | `chat.updateRoster((r) => …)` | `chat.update_roster(\|r\| …)?` | `chat.UpdateRoster(func(r *uplink.Roster) {…})` | `chat.updateRoster((r) {…})` |
| Say it again | `chat.announceRoster()` | `chat.announce_roster()?` | `chat.AnnounceRoster()` | `chat.announceRoster()` |
| Not allowed | `Error('not allowed: …')` | `Error::NotAllowed` | `uplink.ErrNotAllowed` | `NotAllowed` |

---

This page on the web: https://uplinkmessenger.com/docs/sdk/reference/
