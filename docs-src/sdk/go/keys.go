package main

import (
	"fmt"
	"log"
	"os"

	uplink "github.com/UplinkMessenger/uplink-sdk/go"
)

func main() {
	// #region make
	keys, err := uplink.GenerateKeys()
	if err != nil {
		log.Fatal(err)
	}
	fmt.Println(keys.ID())        // its name: 32 hex digits, what everyone sees it as
	fmt.Println(keys.ScalarHex()) // its secret: 64 hex digits. Whoever holds these is this name
	// #endregion

	// #region load
	mine, err := uplink.KeysFromHex(os.Getenv("UPLINK_KEY"))
	// #endregion
	if err != nil {
		log.Fatal(err)
	}

	// #region public
	fmt.Println(mine.PublicHex()) // the public key, 66 hex digits: what a space's link names as its owner
	// #endregion
}
