# Keys

> Who you are to everyone else: make a key, keep it, load it, and the id it gives you.

A key is who you are on Uplink. There is no account to make and nothing to sign up for: whoever holds a key is that name, on every relay. A platform usually has one key that owns its spaces, and a key for each bot or server that speaks in them.

## Make a key

```ts
const keys = Keys.generate();
console.log(keys.id); // its name: 32 hex digits, what everyone sees it as
console.log(keys.scalarHex); // its secret: 64 hex digits. Whoever holds these is this name
```

```rust
let keys = Keys::generate();
println!("{}", keys.id()); // its name: 32 hex digits, what everyone sees it as
println!("{}", keys.scalar_hex()); // its secret: 64 hex digits. Whoever holds these is this name
```

```go
keys, err := uplink.GenerateKeys()
if err != nil {
	log.Fatal(err)
}
fmt.Println(keys.ID())        // its name: 32 hex digits, what everyone sees it as
fmt.Println(keys.ScalarHex()) // its secret: 64 hex digits. Whoever holds these is this name
```

```dart
final keys = Keys.generate();
print(keys.id); // its name: 32 hex digits, what everyone sees it as
print(keys.scalarHex); // its secret: 64 hex digits. Whoever holds these is this name
```

A key is a P-256 key pair. Its **id**, 32 hex digits made from its public key, is the name everyone else sees: in a message's `from`, in who is there, in the roster's roles and bans. Its **secret** (the scalar) is 64 hex digits, and is all there is to it: save that, and you can load the same key anywhere.

## Load a key

```ts
const mine = Keys.fromHex(process.env.UPLINK_KEY ?? '');
```

```rust
let mine = Keys::from_hex(&std::env::var("UPLINK_KEY").unwrap_or_default())?;
```

```go
mine, err := uplink.KeysFromHex(os.Getenv("UPLINK_KEY"))
```

```dart
final mine = Keys.fromHex(Platform.environment['UPLINK_KEY'] ?? '');
```

Keep the secret as you would a password or an API key: in your platform's secrets, an environment variable, or a file only its program can read. Never in your code or your repository. The command line reads it from `UPLINK_KEY` too.

## Its public key

```ts
console.log(mine.publicHex); // the public key, 66 hex digits: what a space's link names as its owner
```

```rust
println!("{}", mine.public_hex()); // the public key, 66 hex digits: what a space's link names as its owner
```

```go
fmt.Println(mine.PublicHex()) // the public key, 66 hex digits: what a space's link names as its owner
```

```dart
print(mine.publicHex); // the public key, 66 hex digits: what a space's link names as its owner
```

A space's link names its owner by this public key, so anyone can check that a roster was signed by the owner without being told anything else.

## Which key for what

| Key | Where it lives | What it does |
| --- | --- | --- |
| The owner's | Offline, or in a secret store few people can reach | Owns the space: names admins, and can sign any roster. |
| A bot's or server's | On the server that runs it | Speaks in the space; made an admin by the owner when it moderates. |
| A person's | Their own device | In Uplink, made by the app. With the library, one per person, kept in their browser or app, never on your server. |

> **A lost key is gone.** Nobody can give a key back, and there is no reset: Uplink's relays never see it. Lose the owner's key and nobody can name admins in its spaces again; leak it and someone else can. Keep a copy somewhere safe.

---

This page on the web: https://uplinkmessenger.com/docs/sdk/keys/
