package main

import (
	"context"
	"fmt"
	"log"
	"os"

	uplink "github.com/UplinkMessenger/uplink-sdk/go"
)

func main() {
	ctx := context.Background()
	keys, err := uplink.KeysFromHex(os.Getenv("UPLINK_KEY"))
	if err != nil {
		log.Fatal(err)
	}
	space, err := uplink.SpaceFromLink(os.Getenv("UPLINK_SPACE"))
	if err != nil {
		log.Fatal(err)
	}
	hub, err := uplink.Connect(ctx, "wss://satellite.im/hub", keys, "acme-server")
	if err != nil {
		log.Fatal(err)
	}
	chat, err := uplink.OpenChat(ctx, hub, space, "Acme")
	if err != nil {
		log.Fatal(err)
	}
	id, messageID := os.Args[1], os.Args[2]

	// #region read
	roster := chat.Roster()
	fmt.Println(roster.RoleOf(id).Name)           // Admin, Moderator, Member, or one of the space's own
	fmt.Println(roster.Can(id, uplink.PermChat))  // may they write?
	fmt.Println(roster.Version, roster.Sig != "") // signed by the owner or an admin?
	// #endregion

	// #region roles
	chat.SetRole(id, uplink.RoleModerator)
	chat.GrantAdmin(id) // the owner alone
	// #endregion

	// #region ban
	chat.Ban(id) // out now, and kept out
	chat.Unban(id)
	chat.Remove(id)        // out now; they may come back
	chat.Mute(id, true)    // their microphone, in the space's calls
	chat.Delete(messageID) // anyone's message, with manageMessages
	// #endregion

	// #region newcomers
	chat.UpdateRoster(func(r *uplink.Roster) {
		r.Roles = append(r.Roles, uplink.Role{
			ID: "reader", Name: "Reader", Rank: 5,
			Perms: map[uplink.Perm]bool{uplink.PermSpeak: true},
		})
		r.Newcomer = "reader" // whoever comes reads, and writes once given a role
	})
	// #endregion

	// #region feed
	chat.UpdateRoster(func(r *uplink.Roster) {
		r.Roles = append(r.Roles, uplink.Role{
			ID: "commenter", Name: "Commenter", Rank: 5,
			Perms: map[uplink.Perm]bool{uplink.PermInvite: true, uplink.PermComment: true},
		})
		r.Newcomer = "commenter" // whoever comes comments under posts
	})
	chat.SetRole(id, uplink.RoleMember) // a leader: posts, and comments too
	post, err := chat.Send("Long BTC into the close.")
	if err != nil {
		log.Fatal(err)
	}
	chat.SendWith("Stop under the 4h low.", uplink.SendOptions{Thread: post.ID}) // a comment, under the post
	// #endregion

	// #region announce
	chat.AnnounceRoster()
	// #endregion
}
