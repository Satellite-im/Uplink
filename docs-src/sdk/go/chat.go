package main

import (
	"context"
	"fmt"
	"log"
	"os"
	"time"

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

	// #region open
	chat, err := uplink.OpenChat(ctx, hub, space, "Acme")
	// #endregion
	if err != nil {
		log.Fatal(err)
	}

	// #region history
	for _, m := range chat.Messages() {
		fmt.Println(m.Name, m.Text, time.UnixMilli(int64(m.At)))
	}
	// #endregion

	// #region events
	stop := chat.On(func(e uplink.ChatEvent) {
		switch e := e.(type) {
		case uplink.MessageEvent:
			fmt.Printf("%s: %s\n", e.Message.Name, e.Message.Text)
		case uplink.EditedEvent:
			fmt.Printf("%s now says %s\n", e.ID, e.Text)
		case uplink.DeletedEvent:
			fmt.Printf("%s was taken away\n", e.ID)
		case uplink.HelloEvent:
			fmt.Printf("%s is here\n", e.Person.Name)
		case uplink.LeftEvent:
			fmt.Printf("%s left\n", e.ID)
		case uplink.RemovedEvent:
			fmt.Println("put out; banned:", e.Banned)
		case uplink.ClosedEvent:
			fmt.Println("the connection closed")
		}
	})
	// #endregion

	// #region send
	hi, err := chat.Send("Hello, everyone")
	if err != nil {
		log.Fatal(err)
	}
	chat.SendWith("Hello to you", uplink.SendOptions{ReplyTo: hi.ID})
	chat.SendWith("A thread under it", uplink.SendOptions{Thread: hi.ID})
	// #endregion

	// #region edit
	chat.Edit(hi.ID, "Hello, everyone!")
	chat.Delete(hi.ID)
	// #endregion

	// #region typing
	chat.Typing(true)
	// #endregion

	// #region people
	for _, p := range chat.People() {
		fmt.Println(p.ID, p.Name, p.Username)
	}
	// #endregion

	// #region close
	stop()
	chat.Close()
	hub.Close()
	// #endregion
}
