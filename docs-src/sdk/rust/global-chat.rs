use std::collections::HashSet;

use uplink_core::{ChatEvent, Hub, Keys, Space, SpaceChat};

#[tokio::main]
async fn main() -> Result<(), uplink_core::Error> {
    // #region make
    // Once, on your own computer: a key for your platform and a space it owns.
    let owner = Keys::generate();
    let lobby = Space::create("Acme Lobby", Some(&owner));
    println!("UPLINK_KEY={}", owner.scalar_hex()); // into your secrets, never into your code
    println!("UPLINK_SPACE={}", lobby.link()); // into your site, your app, your config
    // #endregion

    // #region bot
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
    // #endregion

    // #region bot-admin
    // With the owner's key: make the bot's own key an admin, so the owner's can stay offline.
    chat.grant_admin(&std::env::var("BOT_ID").expect("BOT_ID"))?;
    // #endregion
    Ok(())
}
