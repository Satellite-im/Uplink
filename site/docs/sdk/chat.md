# Chat

> Open a space's chat: its history, what happens in it, sending, replying, threads, editing and typing.

A space's chat, opened over a hub: what was said before you came, what is said while you are there, and everything you can do in it. The same chat the app shows, so people in Uplink see your program's messages as anyone's.

## Open it

```ts
const chat = await SpaceChat.open(hub, space, 'Acme');
```

```rust
let chat = SpaceChat::open(&hub, space, "Acme").await?;
```

```go
chat, err := uplink.OpenChat(ctx, hub, space, "Acme")
```

```dart
final chat = await SpaceChat.open(hub, space, 'Acme');
```

The last argument is the name your messages go under, as a person's display name does. Opening joins the space's room on the relay and waits until what the relay kept, and what the others there hand over, has come in.

## What was said before

```ts
for (const m of chat.messages) console.log(m.name, m.text, new Date(m.at));
```

```rust
for m in chat.messages() {
    println!("{} {} {}", m.name, m.text, m.at);
}
```

```go
for _, m := range chat.Messages() {
	fmt.Println(m.Name, m.Text, time.UnixMilli(int64(m.At)))
}
```

```dart
for (final m in chat.messages) {
  print('${m.name} ${m.text} ${DateTime.fromMillisecondsSinceEpoch(m.at)}');
}
```

The messages held, oldest first: what the relay kept (up to a month, the newest 300 packets), and what someone already there handed over, whether a person in Uplink or a keeper. The chat holds up to 5,000 and adds to them as messages come.

## What happens in it

```ts
const stop = chat.on((e) => {
  switch (e.type) {
    case 'message': console.log(`${e.message.name}: ${e.message.text}`); break;
    case 'edited': console.log(`${e.id} now says ${e.text}`); break;
    case 'deleted': console.log(`${e.id} was taken away`); break;
    case 'hello': console.log(`${e.person.name} is here`); break;
    case 'left': console.log(`${e.id} left`); break;
    case 'removed': console.log(e.banned ? 'banned' : 'removed'); break;
    case 'closed': console.log('the connection closed'); break;
  }
});
```

```rust
let mut events = chat.events();
tokio::spawn(async move {
    while let Ok(e) = events.recv().await {
        match e {
            ChatEvent::Message(m) => println!("{}: {}", m.name, m.text),
            ChatEvent::Edited { id, text } => println!("{id} now says {text}"),
            ChatEvent::Deleted { id } => println!("{id} was taken away"),
            ChatEvent::Hello(p) => println!("{} is here", p.name),
            ChatEvent::Left { id } => println!("{id} left"),
            ChatEvent::Removed { banned } => println!("{}", if banned { "banned" } else { "removed" }),
            ChatEvent::Closed { .. } => println!("the connection closed"),
            _ => {}
        }
    }
});
```

```go
stop := chat.On(func(e uplink.ChatEvent) {
	switch e := e.(type) {
	case uplink.MessageEvent:
		fmt.Printf("%s: %s\n", e.Message.Name, e.Message.Text)
	case uplink.EditedEvent:
		fmt.Printf("%s now says %s\n", e.ID, e.Text)
	case uplink.DeletedEvent:
		fmt.Printf("%s was taken away\n", e.ID)
	case uplink.HelloEvent:
		fmt.Printf("%s is here\n", e.Person.Name)
	case uplink.LeftEvent:
		fmt.Printf("%s left\n", e.ID)
	case uplink.RemovedEvent:
		fmt.Println("put out; banned:", e.Banned)
	case uplink.ClosedEvent:
		fmt.Println("the connection closed")
	}
})
```

```dart
final listening = chat.events.listen((e) {
  switch (e) {
    case MessageEvent(:final message):
      print('${message.name}: ${message.text}');
    case EditedEvent(:final id, :final text):
      print('$id now says $text');
    case DeletedEvent(:final id):
      print('$id was taken away');
    case HelloEvent(:final person):
      print('${person.name} is here');
    case LeftEvent(:final id):
      print('$id left');
    case RemovedEvent(:final banned):
      print(banned ? 'banned' : 'removed');
    case ChatClosed():
      print('the connection closed');
    default:
  }
});
```

| Event | When | Holds |
| --- | --- | --- |
| `message` | A message came, or one held came in late. | The message. |
| `edited` | A message was changed by its writer. | Its id and new text. |
| `deleted` | A message was taken away. | Its id. |
| `hello` | Someone is here: they came, or answered your hello. | The person: id, name, username if they have one. |
| `left` | Someone left. | Their id. |
| `typing` | Someone started or stopped typing. | Their id, and whether. |
| `roster` | A newer signed roster was heard: roles, bans or mutes changed. | The roster. |
| `removed` | You were removed, or banned. | Whether it was a ban. |
| `closed` | The connection closed ([Staying connected](https://uplinkmessenger.com/docs/sdk/hub/#stay)). |  |

In Go, a listener runs on the connection's own goroutine: do anything slow, sending included, in a goroutine of its own (`go chat.Send(…)`), or the connection waits for it.

## A message

| Field | What |
| --- | --- |
| `id` | 16 hex digits, made by its writer. |
| `from` | The writer's id: who they are, which the name is not. |
| `name` | The name they wrote under. |
| `text` | What they wrote: 4,000 characters at most. |
| `at` | When, in milliseconds since 1970. |
| `edited` | When it was last changed, or none. |
| `replyTo` | The id of the message it answers, or none. |
| `thread` | The id of the message whose thread it is in, or none. |
| `embeds` | Its cards, or none ([Cards in messages](https://uplinkmessenger.com/docs/sdk/embeds/)). |

Names are chosen by whoever writes, so two people can share one. Act on `from`, never on `name`.

## Send, reply and thread

```ts
const hi = await chat.send('Hello, everyone');
await chat.send('Hello to you', { replyTo: hi.id });
await chat.send('A thread under it', { thread: hi.id });
```

```rust
let hi = chat.send("Hello, everyone").await?;
chat.send_with("Hello to you", Some(&hi.id), None).await?;
chat.send_with("A thread under it", None, Some(&hi.id)).await?;
```

```go
hi, err := chat.Send("Hello, everyone")
if err != nil {
	log.Fatal(err)
}
chat.SendWith("Hello to you", uplink.SendOptions{ReplyTo: hi.ID})
chat.SendWith("A thread under it", uplink.SendOptions{Thread: hi.ID})
```

```dart
final hi = await chat.send('Hello, everyone');
await chat.send('Hello to you', replyTo: hi.id);
await chat.send('A thread under it', thread: hi.id);
```

Sending answers the message as sent, with its id. Cards go under a message the same way ([Cards in messages](https://uplinkmessenger.com/docs/sdk/embeds/)). A reply shows the message it answers above it, in the app as here; a thread's messages hang from their first. Your role must have `chat` ([Roles and moderation](https://uplinkmessenger.com/docs/sdk/moderation/)), or in a thread `comment` ([a feed](https://uplinkmessenger.com/docs/sdk/moderation/#feed)); without it, sending fails.

## Edit and delete

```ts
chat.edit(hi.id, 'Hello, everyone!');
chat.delete(hi.id);
```

```rust
chat.edit(&hi.id, "Hello, everyone!")?;
chat.delete(&hi.id)?;
```

```go
chat.Edit(hi.ID, "Hello, everyone!")
chat.Delete(hi.ID)
```

```dart
chat.edit(hi.id, 'Hello, everyone!');
chat.delete(hi.id);
```

Only its writer can change a message. Its writer can take it away, and so can the owner and anyone whose role has `manageMessages` and ranks above the writer's.

## Typing

```ts
chat.typing(true);
```

```rust
chat.typing(true)?;
```

```go
chat.Typing(true)
```

```dart
chat.typing(true);
```

Shows the others you are writing, until you say `false` or send.

## Who is there

```ts
for (const p of chat.people) console.log(p.id, p.name, p.username ?? '');
```

```rust
for p in chat.people() {
    println!("{} {} {}", p.id, p.name, p.username.unwrap_or_default());
}
```

```go
for _, p := range chat.People() {
	fmt.Println(p.ID, p.Name, p.Username)
}
```

```dart
for (final p in chat.people) {
  print('${p.id} ${p.name} ${p.username ?? ''}');
}
```

Everyone in the space now, from their hellos. Kept up to date by `hello` and `left`.

## Close it

```ts
stop();
chat.close();
hub.close();
```

```rust
chat.close();
hub.close();
```

```go
stop()
chat.Close()
hub.Close()
```

```dart
await listening.cancel();
await chat.close();
await hub.close();
```

---

This page on the web: https://uplinkmessenger.com/docs/sdk/chat/
