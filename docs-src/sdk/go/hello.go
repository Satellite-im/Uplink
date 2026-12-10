package main

import (
	"context"
	"fmt"
	"log"

	uplink "github.com/UplinkMessenger/uplink-sdk/go"
)

func main() {
	ctx := context.Background()
	keys, err := uplink.GenerateKeys() // your platform's key: keep keys.ScalarHex() somewhere safe
	if err != nil {
		log.Fatal(err)
	}
	space := uplink.CreateSpace("Lobby", keys) // a space that key owns
	hub, err := uplink.Connect(ctx, "wss://satellite.im/hub", keys, "lobby-bot")
	if err != nil {
		log.Fatal(err)
	}
	chat, err := uplink.OpenChat(ctx, hub, space, "Lobby")
	if err != nil {
		log.Fatal(err)
	}

	chat.On(func(e uplink.ChatEvent) {
		if m, ok := e.(uplink.MessageEvent); ok {
			fmt.Printf("%s: %s\n", m.Message.Name, m.Message.Text)
		}
	})
	if _, err := chat.Send("Welcome to the lobby!"); err != nil {
		log.Fatal(err)
	}
	fmt.Println("Anyone can join at", space.Link())
	<-hub.Done()
}
