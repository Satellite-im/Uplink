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

	// #region make
	// Once, on your own computer: a key for your platform and a space it owns.
	owner, err := uplink.GenerateKeys()
	if err != nil {
		log.Fatal(err)
	}
	lobby := uplink.CreateSpace("Acme Lobby", owner)
	fmt.Println("UPLINK_KEY=" + owner.ScalarHex()) // into your secrets, never into your code
	fmt.Println("UPLINK_SPACE=" + lobby.Link())    // into your site, your app, your config
	// #endregion

	// #region bot
	keys, err := uplink.KeysFromHex(os.Getenv("UPLINK_KEY"))
	if err != nil {
		log.Fatal(err)
	}
	space, err := uplink.SpaceFromLink(os.Getenv("UPLINK_SPACE"))
	if err != nil {
		log.Fatal(err)
	}
	hub, err := uplink.Connect(ctx, "wss://satellite.im/hub", keys, "lobby-bot")
	if err != nil {
		log.Fatal(err)
	}
	chat, err := uplink.OpenChat(ctx, hub, space, "Acme")
	if err != nil {
		log.Fatal(err)
	}

	// Listeners run on the connection's goroutine, so they send from their own.
	greeted := map[string]bool{} // everyone there says hello to whoever comes, the bot too
	chat.On(func(e uplink.ChatEvent) {
		switch e := e.(type) {
		case uplink.HelloEvent:
			if !greeted[e.Person.ID] {
				greeted[e.Person.ID] = true
				go chat.Send("Welcome, " + e.Person.Name + "!")
			}
		case uplink.MessageEvent:
			if e.Message.Text == "!rules" {
				go chat.SendWith("Be kind. No spam.", uplink.SendOptions{ReplyTo: e.Message.ID})
			}
		}
	})
	// #endregion

	// #region bot-admin
	// With the owner's key: make the bot's own key an admin, so the owner's can stay offline.
	chat.GrantAdmin(os.Getenv("BOT_ID"))
	// #endregion

	<-hub.Done()
}
