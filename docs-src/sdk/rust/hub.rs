use std::time::Duration;

use uplink_core::{ChatEvent, Hub, Keys, Space, SpaceChat};

#[tokio::main]
async fn main() -> Result<(), uplink_core::Error> {
    let keys = Keys::from_hex(&std::env::var("UPLINK_KEY").unwrap_or_default())?;
    let space = Space::from_link(&std::env::var("UPLINK_SPACE").unwrap_or_default())?;

    // #region connect
    let hub = Hub::connect("wss://satellite.im/hub", keys.clone(), "acme-server").await?;
    println!("{}", hub.id() == keys.id()); // true: signed in as the key's name
    // #endregion

    // #region relay
    let url = match &space.relay {
        Some(host) => format!("wss://{host}/hub"),
        None => "wss://satellite.im/hub".to_string(),
    };
    // #endregion

    // #region close
    hub.close();
    // #endregion

    stay(&url, &keys, &space, "Acme").await;
    Ok(())
}

// #region stay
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
// #endregion
