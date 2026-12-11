# Cards in messages

> Put a card under a message, a trade or an order with its facts and buttons, that opens the thing in your app when tapped.

A message can carry cards: a title, a line or two, facts in a row, buttons, a colour, a link, and data of your app's own. A trading app's channel posts a trade as a card, and a tap on it opens that trade in the trading app; a shop posts an order, a game a match. The app and [the chat on a web page](https://uplinkmessenger.com/docs/sdk/web/) draw them, and the data is sealed with the message like its words.

## Send one

```ts
await chat.send('New position: long on the retest', {
  embeds: [{
    kind: 'trade',
    title: 'Long BTC-PERP',
    description: 'Entry on the retest of the breakout.',
    link: 'https://trade.example.com/t/42',
    color: '#22aa66',
    fields: [
      { name: 'Entry', value: '64,200' },
      { name: 'Stop', value: '63,100' },
      { name: 'Target', value: '66,500' },
    ],
    actions: [
      { label: 'Open trade', id: 'open' },
      { label: 'Chart', link: 'https://trade.example.com/c/42' },
    ],
    footer: 'Acme Desk',
    data: { trade: 42, symbol: 'BTC-PERP' },
  }],
});
```

```rust
let card = Embed::new("trade")
    .title("Long BTC-PERP")
    .description("Entry on the retest of the breakout.")
    .link("https://trade.example.com/t/42")
    .color("#22aa66")
    .field("Entry", "64,200")
    .field("Stop", "63,100")
    .field("Target", "66,500")
    .action("Open trade", None, Some("open"))
    .action("Chart", Some("https://trade.example.com/c/42"), None)
    .footer("Acme Desk")
    .data(json!({"trade": 42, "symbol": "BTC-PERP"}));
chat.send_embeds("New position: long on the retest", &[card]).await?;
```

```go
card := uplink.Embed{
	Kind:        "trade",
	Title:       "Long BTC-PERP",
	Description: "Entry on the retest of the breakout.",
	Link:        "https://trade.example.com/t/42",
	Color:       "#22aa66",
	Fields: []uplink.EmbedField{
		{Name: "Entry", Value: "64,200"},
		{Name: "Stop", Value: "63,100"},
		{Name: "Target", Value: "66,500"},
	},
	Actions: []uplink.EmbedAction{
		{Label: "Open trade", ID: "open"},
		{Label: "Chart", Link: "https://trade.example.com/c/42"},
	},
	Footer: "Acme Desk",
	Data:   map[string]any{"trade": 42, "symbol": "BTC-PERP"},
}
if _, err := chat.SendWith("New position: long on the retest", uplink.SendOptions{Embeds: []uplink.Embed{card}}); err != nil {
	log.Fatal(err)
}
```

```dart
await chat.send('New position: long on the retest', embeds: [
  const Embed(
    'trade',
    title: 'Long BTC-PERP',
    description: 'Entry on the retest of the breakout.',
    link: 'https://trade.example.com/t/42',
    color: '#22aa66',
    fields: [
      EmbedField('Entry', '64,200'),
      EmbedField('Stop', '63,100'),
      EmbedField('Target', '66,500'),
    ],
    actions: [
      EmbedAction('Open trade', id: 'open'),
      EmbedAction('Chart', link: 'https://trade.example.com/c/42'),
    ],
    footer: 'Acme Desk',
    data: {'trade': 42, 'symbol': 'BTC-PERP'},
  ),
]);
```

Up to four cards go under a message, and with cards the words may be empty. Whoever may write in the space may send them ([Roles and moderation](https://uplinkmessenger.com/docs/sdk/moderation/)): a bot that posts each trade as the trade is made, or your server on a leader's behalf.

## What a card holds

| Field | What |
| --- | --- |
| `kind` | Your word for what it is: `trade`, `order`. Lowercase letters, digits and `_ . -`, 32 at most; `card` where none is given. Your screens choose what to do by it. |
| `title` | Its heading: 120 characters at most. |
| `description` | A few lines under it: 1,000 characters at most. |
| `link` | What a tap on the card opens: `https://` only, 1,024 characters at most. |
| `color` | An accent down its edge: `#rrggbb`. |
| `fields` | Up to 8 facts, each a name (40 characters) and a value (200). |
| `actions` | Up to 3 buttons, each a label (40 characters) and a link it opens, an id your app acts on, or both. An id is letters, digits and `_ . : -`, 64 at most. |
| `footer` | A small line at the foot: 120 characters at most. |
| `data` | Yours: a JSON object of 2,048 bytes at most, read back as it was sent. Put in it what your screens need to open the thing: the trade's id, its market. |

A card needs a title, a description, a field or a link. Text is trimmed and long text cut, as a message's is; anything else a reader would leave off (a link that isn't `https://`, a colour that isn't `#rrggbb`, a button with neither a link nor an id) is refused when you send, so you hear of it then rather than your readers seeing less.

## Read them

```ts
chat.on((e) => {
  if (e.type !== 'message') return;
  for (const card of e.message.embeds) {
    if (card.kind === 'trade') console.log('trade', card.data?.trade, card.title, card.actions.map((a) => a.id ?? a.link));
  }
});
```

```rust
let mut events = chat.events();
tokio::spawn(async move {
    while let Ok(ChatEvent::Message(m)) = events.recv().await {
        for card in m.embeds.iter().filter(|c| c.kind == "trade") {
            let trade = card.data.as_ref().and_then(|d| d.get("trade")).cloned();
            println!("trade {trade:?} {}", card.title);
        }
    }
});
```

```go
chat.On(func(e uplink.ChatEvent) {
	m, ok := e.(uplink.MessageEvent)
	if !ok {
		return
	}
	for _, card := range m.Message.Embeds {
		if data, ok := card.Data.(uplink.Obj); ok && card.Kind == "trade" {
			fmt.Println("trade", data.Get("trade"), card.Title)
		}
	}
})
```

```dart
chat.events.listen((e) {
  if (e is! MessageEvent) return;
  for (final card in e.message.embeds.where((c) => c.kind == 'trade')) {
    print('trade ${card.data?['trade']} ${card.title}');
  }
});
```

A message's `embeds` are its cards, as a reader keeps them: in the order sent, with what a reader leaves off left off. A message without cards has none.

## Open the thing in your app

On a web page, and in a web view inside your app, `<uplink-chat>` fires `uplink-embed` when a card or one of its buttons is clicked. Call `preventDefault()` and nothing opens; your page opens the trade itself, in place:

```
chat.addEventListener('uplink-embed', (e) => {
  const { embed, action, link, message, index } = e.detail;
  if (embed.kind !== 'trade') return;           // the chat opens its link in a new tab
  e.preventDefault();
  openTrade(embed.data.trade, action?.id);      // action: the button, or null for the card itself
});
```

Where nothing stops it, the card's or the button's `https://` link opens in a new tab. In the Uplink app a tap opens the link, so make it a link your app answers on phones (a universal link on iOS, an App Link on Android): it opens the trade in your app where it is installed, and your site where it isn't.

To draw the cards your own way, give the element `renderEmbed`: it is called for each card and hands back a node to show in its place, or `null` to leave the card to the chat. See [Chat on a web page](https://uplinkmessenger.com/docs/sdk/web/#cards).

## Readers that don't know cards

A message with cards carries its words beside a line for each card, its title and link, so an older copy of the app shows those lines where a newer one draws the cards. Nothing is needed from you for this.

## Check one before you send it

```ts
const card: EmbedInput = { kind: 'trade', title: 'Short ETH', link: 'http://not-https.example' };
try {
  checkEmbed(card);
} catch (e) {
  console.log((e as Error).message); // an embed's link is https:// only…
}
```

```rust
let card = Embed::new("trade").title("Short ETH").link("http://not-https.example");
if let Err(why) = card.check() {
    println!("{why}"); // an embed's link is https:// only…
}
```

```go
bad := uplink.Embed{Kind: "trade", Title: "Short ETH", Link: "http://not-https.example"}
if err := bad.Check(); err != nil {
	fmt.Println(err) // an embed's link is https:// only…
}
```

```dart
const bad = Embed('trade', title: 'Short ETH', link: 'http://not-https.example');
try {
  bad.check();
} on ArgumentError catch (e) {
  print(e.message); // an embed's link is https:// only…
}
```

Says why a card would be refused, without sending it: for a card your server builds from what a person typed.

## From the command line

```
uplink send "New position" --embed '{"kind":"trade","title":"Long BTC-PERP",
  "link":"https://trade.example.com/t/42","fields":[{"name":"Entry","value":"64,200"}],
  "actions":[{"label":"Open trade","id":"open"}],"data":{"trade":42}}'
```

`--embed` takes a card as JSON with the names above, up to four times. `uplink tail` writes each message's cards the same way.

---

This page on the web: https://uplinkmessenger.com/docs/sdk/embeds/
