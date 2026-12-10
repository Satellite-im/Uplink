use uplink_core::{Keys, Space, SpaceKind};

fn main() -> Result<(), uplink_core::Error> {
    let owner = Keys::from_hex(&std::env::var("UPLINK_KEY").unwrap_or_default())?;
    let link = std::env::var("UPLINK_SPACE").unwrap_or_default();

    // #region create
    let space = Space::create("Acme Lobby", Some(&owner));
    println!("{}", space.link()); // https://satellite.im/join/#…: save it, and share it
    // #endregion

    // #region kinds
    let voice = Space::create("Acme Voice", Some(&owner)).with_kind(SpaceKind::Voice);
    let ours = Space::create("Acme Lobby", Some(&owner)).on_relay("relay.acme.example");
    // #endregion

    // #region from-link
    let lobby = Space::from_link(&link)?;
    println!("{} {:?} {:?} {:?}", lobby.name, lobby.kind, lobby.relay, lobby.owner_id());
    // #endregion

    println!("{voice:?} {ours:?}");
    Ok(())
}
