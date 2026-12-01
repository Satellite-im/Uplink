# LoRa: Uplink over Meshtastic radio

Uplink can carry messages by LoRa radio through a Meshtastic board. This is a route like the relay, Direct, the local
network and SMS: it needs no internet and no phone signal, and it reaches a few kilometres from board to board, further
where other boards pass packets on. It is slow and the air is shared, so it carries small things only, when nothing
else reaches.

This page covers the board as it is set up (with the steps to do it again), why the firmware is Meshtastic, how the
route fits the app, what the first slice does, and what comes next.

## 1. The boards

There are two Heltec V3 boards. Both have the same USB bridge and USB serial number (`0001`), so tell them apart by
the chip's MAC (`esptool --port … flash-id`):

| | Board 1 | Board 2 |
|---|---|---|
| MAC | 48:ca:43:39:6b:c4 | f0:f5:bd:4f:b5:08 |
| Node | `!43396bc4` ("6bc4") | `!bd4fb508` ("b508") |
| Screen | Works (shows "6bc4") | Broken. Check everything over serial |
| Firmware before | Heltec factory demo | "lora-uplink 0.2.0" (915 MHz, SF9, 500 kHz). Erased without a backup on Matt's word. No source for it was on this Mac |
| Goes | To Matt's Android phone, over USB OTG | Stays on the Mac, over USB |
| Wi-Fi | Nocturnality, 192.168.18.117 | Off |

Both run Meshtastic 2.7.26 on region US, LongFast, and the default primary channel, so they hear each other. Board 1
heard board 2 at SNR 6 dB, direct, and a direct text from board 2 to board 1 was acked over the air.

Board 1 in detail:

| | |
|---|---|
| Board | Heltec WiFi LoRa 32 **V3** (ESP32-S3 rev 0.2, 8 MB embedded flash, SX1262 radio, CP2102 USB bridge `10c4:ea60`) |
| How it was told apart | V2 is a plain ESP32 with an SX1276. V4 uses the S3's own USB (`303a:…`), not a CP2102. `esptool flash-id` said ESP32-S3 with 8 MB, so this is a V3 |
| Firmware before | Heltec's factory demo (`ESP32ChipID=…` on boot) |
| Firmware now | Meshtastic **2.7.26.54e0d8d** (stable), `heltec-v3` build |
| Node | `!43396bc4` (node number 1127836612), shown as "Meshtastic 6bc4" |
| LoRa | Region **US** (902–928 MHz, US915), preset LongFast, primary channel default |
| Network | Wi-Fi SSID Nocturnality. On 2026-12-01 it had DHCP address 192.168.18.117, with mDNS name `Meshtastic.local` and the client API on **TCP 4403** |
| Bluetooth | Off. Meshtastic on an ESP32 turns Bluetooth off while Wi-Fi is on |

### Steps to do it again

Plug the board in by USB. It shows up as `/dev/cu.usbserial-0001`, or `-XXXX` on another board (board 2 came up as
`/dev/cu.usbserial-5`). Board 2 was set up with steps 1–5 and no Wi-Fi.

1. Install the tools:
   ```bash
   pipx install esptool
   ```
   ```bash
   pipx install meshtastic
   ```
2. Check the chip (this only reads):
   ```bash
   ~/.local/bin/esptool --port /dev/cu.usbserial-0001 flash-id
   ```
3. Get the firmware. The zip is about 170 MB and holds every ESP32-S3 board:
   ```bash
   gh release download v2.7.26.54e0d8d -R meshtastic/firmware -p 'firmware-esp32s3-2.7.26.54e0d8d.zip'
   ```
   ```bash
   unzip firmware-esp32s3-2.7.26.54e0d8d.zip -d fw
   ```
   Check each file's md5 against `fw/firmware-heltec-v3-2.7.26.54e0d8d.mt.json`.
4. Erase and flash. This erases everything on the board. The offsets come from the partition table in the `.mt.json`
   file (app1 is at 0x340000 and spiffs at 0x670000):
   ```bash
   ~/.local/bin/esptool --port /dev/cu.usbserial-0001 erase-flash
   ```
   ```bash
   cd fw && ~/.local/bin/esptool --port /dev/cu.usbserial-0001 --baud 921600 write-flash 0x0 firmware-heltec-v3-2.7.26.54e0d8d.factory.bin 0x340000 mt-esp32s3-ota.bin 0x670000 littlefs-heltec-v3-2.7.26.54e0d8d.bin
   ```
5. Set the region. The radio does not transmit until a region is set:
   ```bash
   ~/.local/bin/meshtastic --port /dev/cu.usbserial-0001 --set lora.region US
   ```
6. Join Wi-Fi. Run this yourself, with your own network name and password:
   ```bash
   ~/.local/bin/meshtastic --port /dev/cu.usbserial-0001 --set network.wifi_enabled true --set network.wifi_ssid 'YOUR_SSID' --set network.wifi_psk 'YOUR_PASSWORD'
   ```
7. Check it is reachable. The board's boot log over USB names the address it got (`Obtained IP address: …`):
   ```bash
   ~/.local/bin/meshtastic --host Meshtastic.local --info
   ```

Worth doing next on the board:

- Give the board a reserved address in the router, so the app's `lora_host` setting doesn't go stale.
- Set aside a private channel for Uplink (see section 5).
- Set the owner name: `--set-owner 'Matt'`.

## 2. Why Meshtastic

- **It runs on this board as it comes.** `heltec-v3` is a tier-1 supported target.
- **It has a client API on every link a device has.** The same protobuf frames go over USB serial, over TCP on 4403
  (Wi-Fi), and over Bluetooth LE (a phone). The app can speak to a board on the desk, on the network, or in a pocket
  with one codec.
- **It is a mesh.** Packets flood across up to seven hops of other people's boards with no infrastructure. There are
  many Meshtastic boards already around, and they carry Uplink's packets without knowing what they are (PRIVATE_APP,
  port 256).
- **It has channel encryption and per-node keys (PKC).** That is a second layer under Uplink's own sealing.

Alternatives considered:

- **Raw LoRa firmware of our own.** Fewer bytes of overhead, but no mesh and no phone apps, and every board would need
  our firmware.
- **MeshCore.** Leaner routing, but a smaller ecosystem, and its companion protocol is less settled.
- **Reticulum/RNode.** A full network stack with its own identity layer that would overlap Uplink's.

Meshtastic's reach and API outweigh the extra bytes it adds to each packet.

## 3. How the route fits the app

Every route in Uplink implements `Carrier` (`lib/net/carrier.dart`). The `Switchboard` (`lib/net/switchboard.dart`)
chooses among routes, seals each `Envelope` with the pair's key, splits packets into parts with `Packet.split`, joins
them on the other side, tells copies apart, and answers. A route only carries bytes. The SMS route
(`lib/net/sms_carrier.dart`) is the closest model: a small route (133 bytes, up to six parts) that is not live.

`LoraCarrier` (`lib/net/lora/lora_carrier.dart`) is the same shape:

| Trait | Value | Why |
|---|---|---|
| `id` | `lora` | |
| `maxPacket` | 200 bytes | A mesh packet holds 233. This leaves headroom |
| `maxParts` | 6 | About 1 KB sealed, roughly 900 characters of text |
| `metered` | false | It costs nothing. It sits **last in the order** (a route not named in `Switchboard.order` comes after those that are), so the switchboard reaches it only when the relay, Direct, LAN and SMS don't reach |
| `live` | false | LongFast takes seconds per packet. Uplink's answer still comes back and completes the send, but the switchboard doesn't hold the next route waiting on it |

Because `maxPacket` is at or below `Switchboard.smallRoute`, packets on this route are **sealed the old way, without
the forward-secrecy prekey**, as on SMS. That keeps a text to one or two packets.

**End to end.** What reaches the board is already an Uplink `Packet`: one byte of version and flags, the sender's
16-byte name, then the envelope sealed with the pair's key. The board adds its channel's AES on top. Every board on
the channel hears every packet. Only the one it was sealed for can open it. Any other install fails `NetCrypto.open`
and drops it silently: no answer, no fsk ask. The test "a text crosses the mesh…" checks this with a third install on
the same mesh.

**Addressing.** A packet's header carries the sender's Uplink name in the clear, so the carrier keeps a map from each
Uplink name to the board it was last heard from. A packet to someone not yet heard from goes to every board
(`to = 0xFFFFFFFF`, no mesh ack). Once they have been heard from, packets go to their board alone, with `want_ack`,
and Meshtastic retries across the mesh itself. The map is only a routing guess. Nothing is trusted because of it,
since everything is still opened with the pair's key.

Meshtastic encrypts a direct packet with the receiving board's public key. A board that hasn't heard the other
board's node info yet refuses to send (`PKI_SEND_FAIL_PUBLIC_KEY`), as board 2 did before board 1 announced itself.
Hearing an Uplink packet doesn't bring that key. So when the mesh refuses or loses a direct packet, the carrier sends
it again to every board and forgets that board until it is heard from again. A test covers this.

**The wire.** `lib/net/lora/meshtastic_wire.dart` is a hand-written subset of Meshtastic's protobufs (ToRadio
packet / want_config / heartbeat; FromRadio packet / my_info / config_complete_id / rebooted / queueStatus; Data;
Routing.error_reason), so the app takes on no protobuf package. The field numbers were checked against the
Meshtastic Python client's generated code. `MeshFramer` cuts `0x94 0xC3 len_hi len_lo` frames out of the stream and
skips the log text the board writes between them.

**Links.** `MeshLink` is the one link layer under the carrier: open, close, write bytes, and a stream of the bytes the
board writes. The carrier above it doesn't know which link it has. `TcpMeshLink` (`mesh_link_io.dart`) is the first one: TCP to
port 4403, with a heartbeat every five minutes. In a browser there is none (`mesh_link_web.dart`). The carrier asks
the board for its config (`want_config_id`), comes up when the matching `config_complete_id` arrives, goes down with a
reason if the board can't be reached or doesn't answer within 20 seconds, and tries again every 15 seconds.

### The link layer, by device

| Link | Device | How | State |
|---|---|---|---|
| `TcpMeshLink` | Any device with dart:io, board on Wi-Fi | TCP 4403, the same frames as serial | Done, checked on board 1 |
| `SerialMeshLink` | Mac, Linux | `/dev/cu.usbserial-*`, `/dev/ttyUSB*` at 115200 8N1, the same frames. Dart's own file reads don't stream a tty (on the V3 they gave a few bytes, then none), so `/bin/sh` holds the port, sets it raw with `stty`, and copies it both ways with `cat`. The app speaks through the shell's stdin and stdout. No package, and the Mac app isn't sandboxed | Done, checked on board 2 |
| `AndroidUsbMeshLink` | Android phone, USB OTG | `LoraUsb.kt`: Android's USB host API with the CP2102's own vendor requests (enable, 115200, 8N1, DTR and RTS low so the reset circuit leaves the board running), and bulk transfers both ways over `ghost_messaging/lora_usb`. Android asks once whether Uplink may use the board. No package | Built and compiles. Not yet run on a phone |
| Windows serial | Windows | `COMn`. Needs a serial package or Win32 FFI | Not built. Windows can use TCP |
| BLE | Phones (iPhone too) | Meshtastic's GATT service `6ba1b218-15a8-461f-9fa8-5dcae273eafd`: write ToRadio protobufs to `f75c76d2-…`, read FromRadio from `2c55e69e-…` until empty, and subscribe to `ed9da18c-…` (FromNum) for "there is more". No frame header. A BLE package such as `flutter_blue_plus` | Later. An iPhone can only use this. Wi-Fi must be off on the board, since Meshtastic turns BLE off while Wi-Fi is on |

Which link to use is a setting per device (`lora_host`, set in Settings › Routes › LoRa board, which also lists the
serial ports or USB board found): an address (`192.168.18.117`, TCP), a serial port (`/dev/cu.usbserial-5`), or `usb`
(the board plugged into this Android phone). `meshLinkFor` makes the link it names, and `Net.setLoraBoard` swaps the
route in place.

Every link starts the same way: 32 bytes of `0xC3` wake a board's serial API, as Meshtastic's own clients do, and then
`want_config`. Choosing the link happens at the setting, and the
carrier is the same on every device.

## 4. The first slice: what works now

- The route, the wire, the TCP link, and the wiring in `Net.start` (`lib/net/net.dart`). Where the kept choice
  `lora_host` (`LoraCarrier.hostChoice`) names a board (`192.168.18.117` or `Meshtastic.local:4403`), the LoRa route
  is added after the relay and SMS. Settings › Routes lists it with its on/off switch, as it does every route.
- `test/lora_test.dart` (15 tests):
  - frames found among log text and across chunks;
  - packets encoded and read back;
  - the route coming up, and going down with a reason;
  - a text crossing a stand-in mesh of three boards to the one it was sealed for, answered, with the words nowhere on
    the air;
  - the first packet broadcast and the next one sent to that board alone, with the mesh's ack;
  - a long text (about 280 characters) crossing in pieces and joined again;
  - a direct packet the board refuses sent again to every board;
  - a text too long even in pieces not sent this way;
  - the board setting choosing TCP, serial or USB, and a serial port that isn't there said so;
  - a `loraHi` finding a friend's board both ways, and Settings told.
- **Checked on the real board** over Wi-Fi from the Dart code: the carrier came up, read node `!43396bc4`, and the
  board accepted a sealed Uplink packet for transmit (QueueStatus `res=0`).
- **A whole exchange over the air, from the app's own code (2026-12-01).** Two Uplink installs ran on the Mac, A
  through board 1 over Wi-Fi and B through board 2 over USB serial:
  - A's sealed text reached B in 2.0 s.
  - B's answer reached A 4.4 s after sending. A then knew B was on `!bd4fb508` and sent there directly.
  - B's long reply (about 200 characters, in pieces) reached A in 5.0 s.
- **Checked over the air between the two boards.** The Dart carrier on the Mac sent Uplink packets of 65 and 195
  bytes through board 1 (Wi-Fi). Board 2 heard all three on PRIVATE_APP from `!43396bc4`, read by Meshtastic's Python
  client over USB.

## 4b. Plugging a board into the phone

Matt asked (2026-12-01): "when i plugin a LoRa32 device into the phone with uplink open it detects this and
automatically enables the plugin and looks for friends who are also connected to the lora network".

- **Detected.** The manifest's `USB_DEVICE_ATTACHED` filter, for the CP210x IDs in `res/xml/lora_usb_boards.xml`,
  offers to open Uplink when a board is plugged in. If the person ticks "always", Uplink may use the board without
  asking again. While the app runs, `LoraUsb.kt` also hears the attach and detach broadcasts. Both reach Dart on
  `ghost_messaging/lora_usb/plugged`. A board already plugged in when the app starts counts too.
- **Enabled.** `Net.loraPlugged` switches the LoRa route on (even if it was switched off) and points it at `usb`.
  It doesn't do this if the person named another board for it, such as an address on the network.
- **Friends looked for.** Each time the route comes up, `Net._lookOnLora` sends a sealed `loraHi` envelope by LoRa
  alone to up to 12 friends, the most recently in touch first, 2 s apart. A friend whose app hears it answers, as every
  build answers anything sealed. A build that doesn't know `loraHi` passes it over and answers anyway. From that
  answer the route learns which board each friend is on.
- **Shown.** Settings › Routes › LoRa board lists the friends heard on the mesh, each with their board (`!bd4fb508`).
  "Maya is on LoRa" appears in the routes' recent events.
- Taking the board out drops the link. The route says why and tries again every 15 s, and plugging the board back in
  starts it at once.

## 4a. The end-to-end test: phone ↔ Mac

```
 Android phone ──USB OTG──▶ board 1 (!43396bc4, screen)  ~~~ LoRa 915 MHz ~~~  board 2 (!bd4fb508) ◀──USB── Mac
 Uplink (account A)                                                                          Uplink (account B)
```

The links and the setting are in. On the phone: plug board 1 in by USB OTG. Uplink takes it by itself (4b), and
Android asks once whether Uplink may use it. On the Mac:
pick `/dev/cu.usbserial-5` (board 2). The phone needs a build with this change. The Mac and the phone must be two
different accounts. A Mac paired to the phone for the phone's own messages runs no routes of its own.

1. A and B are friends who have already exchanged keys over the relay.
2. On both devices, switch off every route but LoRa in Settings › Routes (the relay, Direct, LAN, SMS), or switch
   the phone to airplane mode with USB still working, and the Mac's Wi-Fi off once its board is on USB.
3. A writes to B. The text goes to every board (B's board hasn't been heard yet) and appears on the Mac. B's answer
   comes back over LoRa, and A sees it delivered.
4. A writes again: this time it goes to board 2 alone, with the mesh's ack. Board 2's node list
   (`meshtastic --port /dev/cu.usbserial-5 --nodes`) shows board 1.
5. B writes a long text (about 600 characters). It crosses in pieces and is joined on the phone.
6. Unplug board 2. A writes: the phone shows it sent but never delivered. Plug it back in and the carrier reconnects
   within 15 seconds.
7. With both boards apart (another room, then down the street), note the SNR from `--nodes` and how long each text
   takes.

Success means the texts from steps 3–5 appear on the other device, with nothing going by any route but LoRa (Settings
› Routes says which route each conversation used).

## 5. Next

1. **Run the phone ↔ Mac test in 4a** on a build with the USB link.
2. **Find boards on the network by mDNS** (`_meshtastic._tcp`) for the Settings box, as it already finds serial ports and
   the USB board.
3. **Bluetooth LE link for phones.** Meshtastic's GATT service (`6ba1b218-15a8-461f-9fa8-5dcae273eafd`; toRadio,
   fromRadio and fromNum characteristics) carries the same protobufs without the 4-byte frame header. Android and iOS
   then reach a board in a pocket.
4. **A private channel for Uplink.** On the default LongFast channel, anyone can see an Uplink packet's sender name
   (16 bytes) and size, though not its words. A secondary channel with its own PSK, given to friends with the friend
   invite, hides those from strangers' boards. The carrier already takes a `channel`.
5. **Pacing.** US LongFast moves roughly 1 kbit/s, shared. Queue sends by the board's `QueueStatus.free`, and let
   only what is allowed on a metered route (texts, a first greeting, a call's ring) go by LoRa. A new trait on
   `CarrierTraits`, "scarce", would let the switchboard keep typing indicators and receipts off this route.
6. **Telling a person's board.** Exchange each install's node number in the friend card, so the first packet goes to
   one board, not to every board.
