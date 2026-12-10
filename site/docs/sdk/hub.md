# Connecting

> Sign in to a relay's hub, on Uplink's relays or your own, and stay connected.

The hub is a relay's WebSocket: one connection, signed in with your key, that carries every space you open. Open it once and keep it for as long as your program runs.

## Connect

```ts
const hub = await Hub.connect('wss://satellite.im/hub', keys, 'acme-server');
console.log(hub.id === keys.id); // true: signed in as the key's name
```

```rust
let hub = Hub::connect("wss://satellite.im/hub", keys.clone(), "acme-server").await?;
println!("{}", hub.id() == keys.id()); // true: signed in as the key's name
```

```go
hub, err := uplink.Connect(ctx, "wss://satellite.im/hub", keys, "acme-server")
if err != nil {
	log.Fatal(err)
}
fmt.Println(hub.ID() == keys.ID()) // true: signed in as the key's name
```

```dart
final hub = await Hub.connect('wss://satellite.im/hub', keys, 'acme-server');
print(hub.id == keys.id); // true: signed in as the key's name
```

The last argument names this connection, the device: up to 64 characters, such as `lobby-bot` or the server's name. One key may be connected from up to eight devices at once, so a bot can run in more than one place.

Signing in proves you hold the key: the hub sends a challenge and the library answers it with a signature. Your secret never leaves your program.

## Uplink's relays, or yours

`wss://satellite.im/hub` reaches Uplink's relays, which act as one: a space on one is the same space on all. A space whose link names another relay lives there, so connect to that relay's hub for it:

```ts
const url = space.relay ? `wss://${space.relay}/hub` : 'wss://satellite.im/hub';
```

```rust
let url = match &space.relay {
    Some(host) => format!("wss://{host}/hub"),
    None => "wss://satellite.im/hub".to_string(),
};
```

```go
url := "wss://satellite.im/hub"
if space.Relay != "" {
	url = "wss://" + space.Relay + "/hub"
}
```

```dart
final url = space.relay != null ? 'wss://${space.relay}/hub' : 'wss://satellite.im/hub';
```

On your own computer, `ws://127.0.0.1:8787/hub` reaches a relay run there ([Install](https://uplinkmessenger.com/docs/sdk/install/#relay)).

## Staying connected

A connection can drop: a network change, a relay restarting. When it does, the chat says so (its `closed` event) and the hub is done. Connect again and open the chat again: it is handed what was said meanwhile.

```ts
async function stay(name: string) {
  for (let wait = 1_000; ; wait = Math.min(wait * 2, 60_000)) {
    try {
      const hub = await Hub.connect(url, keys, 'acme-server');
      const chat = await SpaceChat.open(hub, space, name);
      wait = 1_000;
      await new Promise<void>((closed) => chat.on((e) => e.type === 'closed' && closed()));
    } catch (e) {
      console.error('no relay:', e);
    }
    await new Promise((r) => setTimeout(r, wait));
  }
}
```

```rust
async fn stay(url: &str, keys: &Keys, space: &Space, name: &str) {
    let mut wait = Duration::from_secs(1);
    loop {
        match Hub::connect(url, keys.clone(), "acme-server").await {
            Ok(hub) => match SpaceChat::open(&hub, space.clone(), name).await {
                Ok(chat) => {
                    wait = Duration::from_secs(1);
                    let mut events = chat.events();
                    while let Ok(e) = events.recv().await {
                        if matches!(e, ChatEvent::Closed { .. }) {
                            break;
                        }
                    }
                }
                Err(e) => eprintln!("no chat: {e}"),
            },
            Err(e) => eprintln!("no relay: {e}"),
        }
        tokio::time::sleep(wait).await;
        wait = (wait * 2).min(Duration::from_secs(60));
    }
}
```

```go
func stay(ctx context.Context, url string, keys *uplink.Keys, space uplink.Space, name string) {
	wait := time.Second
	for {
		if hub, err := uplink.Connect(ctx, url, keys, "acme-server"); err != nil {
			log.Println("no relay:", err)
		} else if _, err := uplink.OpenChat(ctx, hub, space, name); err != nil {
			log.Println("no chat:", err)
			hub.Close()
		} else {
			wait = time.Second
			<-hub.Done()
		}
		time.Sleep(wait)
		wait = min(wait*2, time.Minute)
	}
}
```

```dart
Future<void> stay(String url, Keys keys, Space space, String name) async {
  var wait = const Duration(seconds: 1);
  while (true) {
    try {
      final hub = await Hub.connect(url, keys, 'acme-server');
      final chat = await SpaceChat.open(hub, space, name);
      wait = const Duration(seconds: 1);
      await chat.events.firstWhere((e) => e is ChatClosed);
    } catch (e) {
      stderr.writeln('no relay: $e');
    }
    await Future<void>.delayed(wait);
    wait = wait * 2 > const Duration(minutes: 1) ? const Duration(minutes: 1) : wait * 2;
  }
}
```

Wait a little longer each time it fails, as here, so a relay that is down isn't asked again and again. `uplink keep` does exactly this.

The closed event carries the code the relay closed with, where it gave one. `4409` means a newer connection took this one's place: the same key connected again under the same device name, or from a ninth device. Connecting again would only push that one out in turn, so stop, or connect under another device name.

## Close

```ts
hub.close();
```

```rust
hub.close();
```

```go
hub.Close()
```

```dart
await hub.close();
```

Closing the hub leaves every space opened over it.

---

This page on the web: https://uplinkmessenger.com/docs/sdk/hub/
