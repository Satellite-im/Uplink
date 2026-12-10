# Roles and moderation

> The signed roster: roles, permissions, banning, removing, muting, and read-only newcomers.

Who may do what in a space is written in its **roster**: the roles, who has which, who is banned and who is muted. Every roster is signed, by the owner or an admin the owner named, and every app and library checks the signature against the owner in the space's link before believing it. A relay can't change it, and nor can anyone in the space without that standing.

## Read it

```ts
const roster = chat.roster;
console.log(roster.roleOf(id).name); // Admin, Moderator, Member, or one of the space's own
console.log(roster.can(id, 'chat')); // may they write?
console.log(roster.version, roster.sig !== null); // signed by the owner or an admin?
```

```rust
let roster = chat.roster();
println!("{}", roster.role_of(id).name); // Admin, Moderator, Member, or one of the space's own
println!("{}", roster.can(id, Perm::Chat)); // may they write?
println!("{} {}", roster.version, roster.sig.is_some()); // signed by the owner or an admin?
```

```go
roster := chat.Roster()
fmt.Println(roster.RoleOf(id).Name)           // Admin, Moderator, Member, or one of the space's own
fmt.Println(roster.Can(id, uplink.PermChat))  // may they write?
fmt.Println(roster.Version, roster.Sig != "") // signed by the owner or an admin?
```

```dart
final roster = chat.roster;
print(roster.roleOf(id).name); // Admin, Moderator, Member, or one of the space's own
print(roster.can(id, Perm.chat)); // may they write?
print('${roster.version} ${roster.sig != null}'); // signed by the owner or an admin?
```

## The roles a space starts with

| Role | Rank | May |
| --- | --- | --- |
| **Admin** | 30 | Everything, and change the roster. Named by the owner alone. |
| **Moderator** | 20 | `speak`, `video`, `chat`, `invite`, `muteOthers`, `removeMembers`, `manageMessages` |
| **Member** | 10 | `speak`, `video`, `chat`, `invite` |

In a files space, members and moderators have `uploadFiles` too, and moderators `manageFiles`. Whoever has no role is a newcomer, given the role the roster names for newcomers: Member, unless you change it. The owner is above every role.

| Permission | Lets them |
| --- | --- |
| `chat` | Write in the chat. |
| `speak`, `video` | Talk and show their camera in the space's calls. |
| `invite` | Share the space with others, in the app. |
| `manageMessages` | Delete the messages of people ranked below them. |
| `removeMembers` | Remove people ranked below them. |
| `muteOthers` | Mute people ranked below them in calls. |
| `ban` | Ban people ranked below them. |
| `uploadFiles`, `manageFiles` | Add files to a files space, and take anyone's away. |

## Give a role

```ts
chat.setRole(id, 'moderator');
chat.grantAdmin(id); // the owner alone
```

```rust
chat.set_role(id, Role::MODERATOR)?;
chat.grant_admin(id)?; // the owner alone
```

```go
chat.SetRole(id, uplink.RoleModerator)
chat.GrantAdmin(id) // the owner alone
```

```dart
chat.setRole(id, Role.moderator);
chat.grantAdmin(id); // the owner alone
```

The owner and admins give roles. Only the owner names admins, because an admin's standing is the owner's own signature over their id.

## Ban, remove, mute and delete

```ts
chat.ban(id); // out now, and kept out
chat.unban(id);
chat.remove(id); // out now; they may come back
chat.mute(id, true); // their microphone, in the space's calls
chat.delete(messageId); // anyone's message, with manageMessages
```

```rust
chat.ban(id)?; // out now, and kept out
chat.unban(id)?;
chat.remove(id)?; // out now; they may come back
chat.mute(id, true)?; // their microphone, in the space's calls
chat.delete(message_id)?; // anyone's message, with manageMessages
```

```go
chat.Ban(id) // out now, and kept out
chat.Unban(id)
chat.Remove(id)        // out now; they may come back
chat.Mute(id, true)    // their microphone, in the space's calls
chat.Delete(messageID) // anyone's message, with manageMessages
```

```dart
chat.ban(id); // out now, and kept out
chat.unban(id);
chat.remove(id); // out now; they may come back
chat.mute(id, on: true); // their microphone, in the space's calls
chat.delete(messageId); // anyone's message, with manageMessages
```

| Call | What happens | Who may |
| --- | --- | --- |
| Ban | Written in the roster: they are put out, and everyone's apps drop what they write from then on. | The owner and admins. |
| Remove | They are put out now, and may come back. | Those with `removeMembers`: moderators up. |
| Mute | Written in the roster: their microphone is off in the space's calls until unmuted. They can still write. | The owner and admins. |
| Delete | The message is taken away for everyone. | Its writer; those with `manageMessages`: moderators up. |

Each acts only on someone ranked below you. A call that isn't allowed fails at once and says nothing to the space.

## Roles of your own, and readers

```ts
chat.updateRoster((r) => {
  r.roles.push(new Role({ id: 'reader', name: 'Reader', rank: 5, perms: ['speak'] }));
  r.newcomer = 'reader'; // whoever comes reads, and writes once given a role
});
```

```rust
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
```

```go
chat.UpdateRoster(func(r *uplink.Roster) {
	r.Roles = append(r.Roles, uplink.Role{
		ID: "reader", Name: "Reader", Rank: 5,
		Perms: map[uplink.Perm]bool{uplink.PermSpeak: true},
	})
	r.Newcomer = "reader" // whoever comes reads, and writes once given a role
})
```

```dart
chat.updateRoster((r) {
  r.roles.add(Role(id: 'reader', name: 'Reader', rank: 5, perms: {Perm.speak}));
  r.newcomer = 'reader'; // whoever comes reads, and writes once given a role
});
```

Change the roster with a function: it is handed a copy of the one held, and what it leaves is signed and said to the space. Here a Reader role without `chat` is added, and made what newcomers are: people can read, and write once a moderator gives them Member.

## Keep the roster where newcomers find it

```ts
chat.announceRoster();
```

```rust
chat.announce_roster()?;
```

```go
chat.AnnounceRoster()
```

```dart
chat.announceRoster();
```

Someone joining learns the roster from what the relay kept, or from someone there. In a busy space the roster can fall out of what the relay hands over, so whoever runs the space says it again now and then: the same signed roster, so it changes nothing. `uplink keep` does this for you.

> **Change it from the newest.** Every roster has a version, and apps take only one newer than they hold. Change it once the newest has been heard (the `roster` event, or `uplink roster`): a change made from an older one carries a version the others are already past, so whoever heard the newest ignores it.

---

This page on the web: https://uplinkmessenger.com/docs/sdk/moderation/
