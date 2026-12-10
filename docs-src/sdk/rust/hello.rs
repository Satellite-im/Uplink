use uplink_core::{ChatEvent, Hub, Keys, Space, SpaceChat};

#[tokio::main]
async fn main() -> Result<(), uplink_core::Error> {
    let keys = Keys::generate(); // your platform's key: keep keys.scalar_hex() somewhere safe
    let space = Space::create("Lobby", Some(&keys)); // a space that key owns
    let hub = Hub::connect("wss://satellite.im/hub", keys, "lobby-bot").await?;
    let chat = SpaceChat::open(&hub, space.clone(), "Lobby").await?;

    let mut events = chat.events();
    chat.send("Welcome to the lobby!").await?;
    println!("Anyone can join at {}", space.link());
    while let Ok(e) = events.recv().await {
        if let ChatEvent::Message(m) = e {
            println!("{}: {}", m.name, m.text);
        }
    }
    Ok(())
}
