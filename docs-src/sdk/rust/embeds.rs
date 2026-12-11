use serde_json::json;
use uplink_core::{ChatEvent, Embed, Hub, Keys, Space, SpaceChat};

#[tokio::main]
async fn main() -> Result<(), uplink_core::Error> {
    let keys = Keys::from_hex(&std::env::var("UPLINK_KEY").unwrap_or_default())?;
    let space = Space::from_link(&std::env::var("UPLINK_SPACE").unwrap_or_default())?;
    let hub = Hub::connect("wss://satellite.im/hub", keys, "acme-server").await?;
    let chat = SpaceChat::open(&hub, space, "Acme Desk").await?;

    // #region send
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
    // #endregion

    // #region read
    let mut events = chat.events();
    tokio::spawn(async move {
        while let Ok(ChatEvent::Message(m)) = events.recv().await {
            for card in m.embeds.iter().filter(|c| c.kind == "trade") {
                let trade = card.data.as_ref().and_then(|d| d.get("trade")).cloned();
                println!("trade {trade:?} {}", card.title);
            }
        }
    });
    // #endregion

    // #region check
    let card = Embed::new("trade").title("Short ETH").link("http://not-https.example");
    if let Err(why) = card.check() {
        println!("{why}"); // an embed's link is https:// only…
    }
    // #endregion
    Ok(())
}
