use uplink_core::{ChatEvent, Hub, Keys, Space, SpaceChat};

#[tokio::main]
async fn main() -> Result<(), uplink_core::Error> {
    let keys = Keys::from_hex(&std::env::var("UPLINK_KEY").unwrap_or_default())?;
    let space = Space::from_link(&std::env::var("UPLINK_SPACE").unwrap_or_default())?;
    let hub = Hub::connect("wss://satellite.im/hub", keys, "acme-server").await?;

    // #region open
    let chat = SpaceChat::open(&hub, space, "Acme").await?;
    // #endregion

    // #region history
    for m in chat.messages() {
        println!("{} {} {}", m.name, m.text, m.at);
    }
    // #endregion

    // #region events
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
    // #endregion

    // #region send
    let hi = chat.send("Hello, everyone").await?;
    chat.send_with("Hello to you", Some(&hi.id), None).await?;
    chat.send_with("A thread under it", None, Some(&hi.id)).await?;
    // #endregion

    // #region edit
    chat.edit(&hi.id, "Hello, everyone!")?;
    chat.delete(&hi.id)?;
    // #endregion

    // #region typing
    chat.typing(true)?;
    // #endregion

    // #region people
    for p in chat.people() {
        println!("{} {} {}", p.id, p.name, p.username.unwrap_or_default());
    }
    // #endregion

    // #region close
    chat.close();
    hub.close();
    // #endregion
    Ok(())
}
