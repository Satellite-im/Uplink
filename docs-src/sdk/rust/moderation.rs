use uplink_core::{Hub, Keys, Perm, Role, Space, SpaceChat};

#[tokio::main]
async fn main() -> Result<(), uplink_core::Error> {
    let keys = Keys::from_hex(&std::env::var("UPLINK_KEY").unwrap_or_default())?;
    let space = Space::from_link(&std::env::var("UPLINK_SPACE").unwrap_or_default())?;
    let hub = Hub::connect("wss://satellite.im/hub", keys, "acme-server").await?;
    let chat = SpaceChat::open(&hub, space, "Acme").await?;
    let args: Vec<String> = std::env::args().collect();
    let (id, message_id) = (args[1].as_str(), args[2].as_str());

    // #region read
    let roster = chat.roster();
    println!("{}", roster.role_of(id).name); // Admin, Moderator, Member, or one of the space's own
    println!("{}", roster.can(id, Perm::Chat)); // may they write?
    println!("{} {}", roster.version, roster.sig.is_some()); // signed by the owner or an admin?
    // #endregion

    // #region roles
    chat.set_role(id, Role::MODERATOR)?;
    chat.grant_admin(id)?; // the owner alone
    // #endregion

    // #region ban
    chat.ban(id)?; // out now, and kept out
    chat.unban(id)?;
    chat.remove(id)?; // out now; they may come back
    chat.mute(id, true)?; // their microphone, in the space's calls
    chat.delete(message_id)?; // anyone's message, with manageMessages
    // #endregion

    // #region newcomers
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
    // #endregion

    // #region feed
    chat.update_roster(|r| {
        r.roles.push(Role::new("commenter", "Commenter", 5, [Perm::Invite, Perm::Comment]));
        r.newcomer = "commenter".into(); // whoever comes comments under posts
    })?;
    chat.set_role(id, Role::MEMBER)?; // a leader: posts, and comments too
    let post = chat.send("Long BTC into the close.").await?;
    chat.send_with("Stop under the 4h low.", None, Some(&post.id)).await?; // a comment, under the post
    // #endregion

    // #region announce
    chat.announce_roster()?;
    // #endregion
    Ok(())
}
