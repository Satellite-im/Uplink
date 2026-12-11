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
	chat, err := uplink.OpenChat(ctx, hub, space, "Acme Desk")
	if err != nil {
		log.Fatal(err)
	}

	// #region send
	card := uplink.Embed{
		Kind:        "trade",
		Title:       "Long BTC-PERP",
		Description: "Entry on the retest of the breakout.",
		Link:        "https://trade.example.com/t/42",
		Color:       "#22aa66",
		Fields: []uplink.EmbedField{
			{Name: "Entry", Value: "64,200"},
			{Name: "Stop", Value: "63,100"},
			{Name: "Target", Value: "66,500"},
		},
		Actions: []uplink.EmbedAction{
			{Label: "Open trade", ID: "open"},
			{Label: "Chart", Link: "https://trade.example.com/c/42"},
		},
		Footer: "Acme Desk",
		Data:   map[string]any{"trade": 42, "symbol": "BTC-PERP"},
	}
	if _, err := chat.SendWith("New position: long on the retest", uplink.SendOptions{Embeds: []uplink.Embed{card}}); err != nil {
		log.Fatal(err)
	}
	// #endregion

	// #region read
	chat.On(func(e uplink.ChatEvent) {
		m, ok := e.(uplink.MessageEvent)
		if !ok {
			return
		}
		for _, card := range m.Message.Embeds {
			if data, ok := card.Data.(uplink.Obj); ok && card.Kind == "trade" {
				fmt.Println("trade", data.Get("trade"), card.Title)
			}
		}
	})
	// #endregion

	// #region check
	bad := uplink.Embed{Kind: "trade", Title: "Short ETH", Link: "http://not-https.example"}
	if err := bad.Check(); err != nil {
		fmt.Println(err) // an embed's link is https:// only…
	}
	// #endregion
}
