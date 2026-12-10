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

	// #region connect
	hub, err := uplink.Connect(ctx, "wss://satellite.im/hub", keys, "acme-server")
	if err != nil {
		log.Fatal(err)
	}
	fmt.Println(hub.ID() == keys.ID()) // true: signed in as the key's name
	// #endregion

	// #region relay
	url := "wss://satellite.im/hub"
	if space.Relay != "" {
		url = "wss://" + space.Relay + "/hub"
	}
	// #endregion

	// #region close
	hub.Close()
	// #endregion

	stay(ctx, url, keys, space, "Acme")
}

// #region stay
func stay(ctx context.Context, url string, keys *uplink.Keys, space uplink.Space, name string) {
	wait := time.Second
	for {
		if hub, err := uplink.Connect(ctx, url, keys, "acme-server"); err != nil {
			log.Println("no relay:", err)
		} else if _, err := uplink.OpenChat(ctx, hub, space, name); err != nil {
			log.Println("no chat:", err)
			hub.Close()
		} else {
			wait = time.Second
			<-hub.Done()
		}
		time.Sleep(wait)
		wait = min(wait*2, time.Minute)
	}
}

// #endregion
