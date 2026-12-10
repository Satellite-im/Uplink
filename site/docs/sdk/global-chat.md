# A global chat for your platform

> One space everyone on your platform shares: make it once, keep its key, run a bot and a keeper beside it.

A global chat is one Uplink space that everyone on your platform shares: your players, your users, your community. Your platform owns it with a key of its own, so your platform decides who may write, who moderates and who is banned, and nobody else can take it over. People join from your site or app, from Uplink, or from a browser, and what they say is sealed end to end.

1. **Make the key and the space, once**

   On your own computer, not on a server: the key made here is the space's owner.

   ```ts
   // Once, on your own computer: a key for your platform and a space it owns.
   const owner = Keys.generate();
   const lobby = Space.create('Acme Lobby', owner);
   console.log(`UPLINK_KEY=${owner.scalarHex}`); // into your secrets, never into your code
   console.log(`UPLINK_SPACE=${lobby.link}`); // into your site, your app, your config
   ```

   ```rust
   // Once, on your own computer: a key for your platform and a space it owns.
   let owner = Keys::generate();
   let lobby = Space::create("Acme Lobby", Some(&owner));
   println!("UPLINK_KEY={}", owner.scalar_hex()); // into your secrets, never into your code
   println!("UPLINK_SPACE={}", lobby.link()); // into your site, your app, your config
   ```

   ```go
   // Once, on your own computer: a key for your platform and a space it owns.
   owner, err := uplink.GenerateKeys()
   if err != nil {
   	log.Fatal(err)
   }
   lobby := uplink.CreateSpace("Acme Lobby", owner)
   fmt.Println("UPLINK_KEY=" + owner.ScalarHex()) // into your secrets, never into your code
   fmt.Println("UPLINK_SPACE=" + lobby.Link())    // into your site, your app, your config
   ```

   ```dart
   // Once, on your own computer: a key for your platform and a space it owns.
   final owner = Keys.generate();
   final lobby = Space.create('Acme Lobby', owner);
   print('UPLINK_KEY=${owner.scalarHex}'); // into your secrets, never into your code
   print('UPLINK_SPACE=${lobby.link}'); // into your site, your app, your config
   ```

   Or, with the command line, `uplink new "Acme Lobby"`, which prints the same two lines.
2. **Keep the key secret, share the link**

   `UPLINK_KEY` goes wherever you keep secrets: whoever holds it owns the space and can sign any roster for it. `UPLINK_SPACE` is the space's link: put it in your site, your app or your config. Anyone who has it can join and read, which for a global chat is the point.
3. **Run a bot in it**

   A bot is a program with a key, in the space like anyone else. This one greets whoever comes in and answers `!rules`:

   ```ts
   const keys = Keys.fromHex(process.env.UPLINK_KEY!);
   const space = Space.fromLink(process.env.UPLINK_SPACE!);
   const hub = await Hub.connect('wss://satellite.im/hub', keys, 'lobby-bot');
   const chat = await SpaceChat.open(hub, space, 'Acme');

   const greeted = new Set<string>(); // everyone there says hello to whoever comes, the bot too
   chat.on(async (e) => {
     if (e.type === 'hello' && !greeted.has(e.person.id)) {
       greeted.add(e.person.id);
       await chat.send(`Welcome, ${e.person.name}!`);
     }
     if (e.type === 'message' && e.message.text === '!rules') {
       await chat.send('Be kind. No spam.', { replyTo: e.message.id });
     }
   });
   ```

   ```rust
   let keys = Keys::from_hex(&std::env::var("UPLINK_KEY").expect("UPLINK_KEY"))?;
   let space = Space::from_link(&std::env::var("UPLINK_SPACE").expect("UPLINK_SPACE"))?;
   let hub = Hub::connect("wss://satellite.im/hub", keys, "lobby-bot").await?;
   let chat = SpaceChat::open(&hub, space, "Acme").await?;

   let mut events = chat.events();
   let mut greeted = HashSet::new(); // everyone there says hello to whoever comes, the bot too
   while let Ok(e) = events.recv().await {
       match e {
           ChatEvent::Hello(p) if greeted.insert(p.id.clone()) => {
               chat.send(&format!("Welcome, {}!", p.name)).await?;
           }
           ChatEvent::Message(m) if m.text == "!rules" => {
               chat.send_with("Be kind. No spam.", Some(&m.id), None).await?;
           }
           ChatEvent::Closed { .. } => break,
           _ => {}
       }
   }
   ```

   ```go
   keys, err := uplink.KeysFromHex(os.Getenv("UPLINK_KEY"))
   if err != nil {
   	log.Fatal(err)
   }
   space, err := uplink.SpaceFromLink(os.Getenv("UPLINK_SPACE"))
   if err != nil {
   	log.Fatal(err)
   }
   hub, err := uplink.Connect(ctx, "wss://satellite.im/hub", keys, "lobby-bot")
   if err != nil {
   	log.Fatal(err)
   }
   chat, err := uplink.OpenChat(ctx, hub, space, "Acme")
   if err != nil {
   	log.Fatal(err)
   }

   // Listeners run on the connection's goroutine, so they send from their own.
   greeted := map[string]bool{} // everyone there says hello to whoever comes, the bot too
   chat.On(func(e uplink.ChatEvent) {
   	switch e := e.(type) {
   	case uplink.HelloEvent:
   		if !greeted[e.Person.ID] {
   			greeted[e.Person.ID] = true
   			go chat.Send("Welcome, " + e.Person.Name + "!")
   		}
   	case uplink.MessageEvent:
   		if e.Message.Text == "!rules" {
   			go chat.SendWith("Be kind. No spam.", uplink.SendOptions{ReplyTo: e.Message.ID})
   		}
   	}
   })
   ```

   ```dart
   final keys = Keys.fromHex(Platform.environment['UPLINK_KEY']!);
   final space = Space.fromLink(Platform.environment['UPLINK_SPACE']!);
   final hub = await Hub.connect('wss://satellite.im/hub', keys, 'lobby-bot');
   final chat = await SpaceChat.open(hub, space, 'Acme');

   final greeted = <String>{}; // everyone there says hello to whoever comes, the bot too
   chat.events.listen((e) async {
     if (e is HelloEvent && greeted.add(e.person.id)) {
       await chat.send('Welcome, ${e.person.name}!');
     }
     if (e is MessageEvent && e.message.text == '!rules') {
       await chat.send('Be kind. No spam.', replyTo: e.message.id);
     }
   });
   ```
4. **Keep the owner's key offline**

   A bot that moderates needs to sign rosters, so it must be the owner or an admin. Rather than put the owner's key on a server, give the bot a key of its own and make that key an admin, once, with the owner's:

   ```ts
   // With the owner's key: make the bot's own key an admin, so the owner's can stay offline.
   chat.grantAdmin(process.env.BOT_ID!);
   ```

   ```rust
   // With the owner's key: make the bot's own key an admin, so the owner's can stay offline.
   chat.grant_admin(&std::env::var("BOT_ID").expect("BOT_ID"))?;
   ```

   ```go
   // With the owner's key: make the bot's own key an admin, so the owner's can stay offline.
   chat.GrantAdmin(os.Getenv("BOT_ID"))
   ```

   ```dart
   // With the owner's key: make the bot's own key an admin, so the owner's can stay offline.
   chat.grantAdmin(Platform.environment['BOT_ID']!);
   ```

   With the command line: `uplink role <bot id> admin` as the owner (`uplink id` says a key's id). If the bot's key is ever lost or leaked, the owner takes its admin away again.
5. **Keep the space**

   The relay keeps a space's newest packets, up to a month old, and hands them to whoever joins (a library is handed the newest 300). In a busy space the roster falls out of those, and a newcomer would not know who the moderators are until someone told them. A keeper fixes that: it stays in the space, hands the history and the roster to whoever joins, and says the roster again now and then. On a server:

   ```
   UPLINK_KEY=… UPLINK_SPACE=… uplink keep
   ```

   It comes back by itself when the connection drops. As a systemd service:

   ```
   [Unit]
   Description=Uplink keeper for Acme Lobby
   After=network-online.target
   Wants=network-online.target

   [Service]
   EnvironmentFile=/etc/uplink/lobby.env
   ExecStart=/usr/local/bin/uplink keep --name "Acme"
   Restart=always

   [Install]
   WantedBy=multi-user.target
   ```

   with `UPLINK_KEY` (the bot's key, not the owner's) and `UPLINK_SPACE` in `/etc/uplink/lobby.env`, readable by root alone. A bot of your own can be the keeper instead: it hands over history already, and it can say the roster again every so often with `announceRoster` ([Roles and moderation](https://uplinkmessenger.com/docs/sdk/moderation/#announce)).

## Moderators

Give the people you trust the moderator role by their id: the `from` of their messages, or what `uplink people` lists while they are in the space. A moderator can delete others' messages and remove someone, who may come back. Banning, muting in calls and changing roles are written into the signed roster, so they are for admins and the owner. [Roles and moderation](https://uplinkmessenger.com/docs/sdk/moderation/) has the whole table, and how to add roles of your own.

```
uplink role 3f9a…c2 moderator
uplink ban 77d0…1e
```

## A chat people read before they write

For an announcements space, or one where new people are let in by hand, make newcomers readers: a role without `chat`. They can read, and they write once someone gives them a role that can.

```ts
chat.updateRoster((r) => {
  r.roles.push(new Role({ id: 'reader', name: 'Reader', rank: 5, perms: ['speak'] }));
  r.newcomer = 'reader'; // whoever comes reads, and writes once given a role
});
```

```rust
chat.update_roster(|r| {
    r.roles.push(Role {
        id: "reader".into(),
        name: "Reader".into(),
        rank: 5,
        perms: [Perm::Speak].into(),
        extra: vec![],
        color: None,
        rest: Default::default(),
    });
    r.newcomer = "reader".into(); // whoever comes reads, and writes once given a role
})?;
```

```go
chat.UpdateRoster(func(r *uplink.Roster) {
	r.Roles = append(r.Roles, uplink.Role{
		ID: "reader", Name: "Reader", Rank: 5,
		Perms: map[uplink.Perm]bool{uplink.PermSpeak: true},
	})
	r.Newcomer = "reader" // whoever comes reads, and writes once given a role
})
```

```dart
chat.updateRoster((r) {
  r.roles.add(Role(id: 'reader', name: 'Reader', rank: 5, perms: {Perm.speak}));
  r.newcomer = 'reader'; // whoever comes reads, and writes once given a role
});
```

## In your site or app

Put the chat on your pages with two lines ([Chat on a web page](https://uplinkmessenger.com/docs/sdk/web/)), and run it from [the dashboard](https://uplinkmessenger.com/docs/sdk/dashboard/) with the owner's key. Or link people to the space, since its link opens in Uplink or a browser, or draw the chat yourself with the library: [Chat](https://uplinkmessenger.com/docs/sdk/chat/) has all you need.

> **A link is a key.** Everyone who has a space's link holds what it takes to read it, banned or not. A ban takes a person out and keeps their words out: their own app leaves, and everyone else's drops what they write. But they still have the link. To start again without someone reading, make a new space and share its link instead.

---

This page on the web: https://uplinkmessenger.com/docs/sdk/global-chat/
