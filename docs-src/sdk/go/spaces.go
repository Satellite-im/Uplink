package main

import (
	"fmt"
	"log"
	"os"

	uplink "github.com/UplinkMessenger/uplink-sdk/go"
)

func main() {
	owner, err := uplink.KeysFromHex(os.Getenv("UPLINK_KEY"))
	if err != nil {
		log.Fatal(err)
	}
	link := os.Getenv("UPLINK_SPACE")

	// #region create
	space := uplink.CreateSpace("Acme Lobby", owner)
	fmt.Println(space.Link()) // https://satellite.im/join/#…: save it, and share it
	// #endregion

	// #region kinds
	voice := uplink.CreateSpace("Acme Voice", owner).WithKind(uplink.KindVoice)
	ours := uplink.CreateSpace("Acme Lobby", owner).OnRelay("relay.acme.example")
	// #endregion

	// #region from-link
	lobby, err := uplink.SpaceFromLink(link)
	if err != nil {
		log.Fatal(err)
	}
	fmt.Println(lobby.Name, lobby.Kind, lobby.Relay, lobby.OwnerID())
	// #endregion

	fmt.Println(voice, ours)
}
