# 11. Files, calls and media

Two kinds of traffic do not fit the packet pattern. Files are large and must resume and be read from the middle, so they travel over HTTPS to a file store beside the relay. Calls are live, so their sound and picture travel over WebRTC, with the relay used to set them up and, when needed, to pass the media along.

## Two more paths

```
                 messages                files                   calls
                 --------                -----                   -----
 app  ->  switchboard -> route    HTTPS file store          WebRTC peer connection
              (packets)           (sealed chunks,           (Opus, video, DTLS-SRTP)
                                   Range requests)               |
                 |                        |              set up through a relay room
              relay hub              relay's file store   media straight, or via TURN
```

All three share the relay's address and its view of the world: it never holds a key, it sees sizes and timing. Part Two covers how files and calls are sealed; here the subject is how the bytes move.

## Files

### The parts

| Part | What it is |
|---|---|
| A space's log | An append-only list of sealed operations (add, rename, move, delete) kept by the relay, read from where the device last got to |
| A blob | One file's sealed bytes, written in pieces, read with HTTP Range |
| A description | A log entry: the file's name, size, SHA-256, its own key, and its nonce prefix, all sealed with the space's files key |
| A live notice | A short sealed word in the space's chat room saying the log has grown |

A Files space's name and access token on the file store are derived from the space's secret, under labels of their own, so they reveal nothing about the space's chat or call. Every request carries the token, and every write is signed by the device.

### Chunks

Each file gets a random 32-byte key and is sealed in chunks of **256 KiB**, each with AES-256-GCM, so each sealed chunk is 16 bytes longer than its plain bytes.

```
sealed file   [chunk 0 + tag][chunk 1 + tag] ... [last chunk + tag]
               256 KiB + 16   256 KiB + 16         up to 256 KiB + 16

chunk nonce   [8 random bytes for this file][chunk number, 4 bytes]
chunk binds   a fixed label, the file's id, the chunk number, "is this the last"
```

Because the chunk number and a last-chunk flag are bound into each chunk, chunks cannot be reordered, swapped between files, or a file cut short without its opening failing. Because every chunk sits at a known offset (its number times 256 KiB plus 16), a player can fetch any part of a video by Range without the rest.

> **Key idea.** Chunking is what makes big files practical: a file never has to be in memory whole, an upload resumes from the last chunk the store has, a download resumes from the last whole chunk on disk, and a video plays while it streams.

### Going up

1. The file is hashed (SHA-256); on a phone it is first copied into the app's folder, since Android's leave to read it ends with the app. The store is asked for room and gives an id.
2. It sends **16 chunks (4 MB) per request**, under the store's 8 MB limit on one request. The next 16 are sealed while the current ones upload, using several cores, but at most two while a call is running so the call keeps its CPU.
3. If the connection breaks, the app asks the store how far it got and carries on from there, sealing the remaining chunks under the same key and nonces. It first checks the file has not changed, because the same nonce must never seal different bytes.
4. When every byte is there, it finishes the blob, adds a description to the space's log, posts a live notice, and writes a line in the space's chat ("Maya added report.pdf (2.1 MB)") so older builds see something.

The upload queue is kept on disk, so a file half sent when the app closes continues when it reopens. An upload that stopped and can never continue holds its room in the space until it is removed, or for a day after its last piece.

### Coming down

1. The app reads in lots of 16 chunks (4 MB), several lots at once by Range: between two and four in parallel depending on the device's cores, and two during a call.
2. Each lot is opened on its own core as it arrives, while others are still coming, and written in order.
3. A cut connection is tried again twice per lot.
4. The finished file is checked against the SHA-256 in its description.

The progress bar follows bytes as they arrive, not lots as they are written. A file already on this device (one it uploaded) is kept as if it had come down, so it opens at once.[^1]

### Sizes

| Limit | Default on a relay | On Uplink's relays (since 2026-12-06) |
|---|---|---|
| One file | 50 GB (plus a few megabytes of sealing room) | 2 GB (plus the same room) |
| One Files space | 50 GB | 5 GB |
| One request | 8 MB | 8 MB |

A relay's keeper can change these. A member who hosts a relay for a circle adds room to its Files spaces.

### My files and folder sync

**My files** is a personal drive that works exactly like a Files space with one member. Its keys are made on each device from the account's recovery words, so nothing passes between devices. The store lets a drive go when no device of its owner has opened the app for ninety days.

**Folder sync**, on a Mac, Windows or Linux computer, keeps a local folder in two-way step with My files or a Files space. The design rule is to be one-way safe, because this touches people's own folders:

| Situation | What happens |
|---|---|
| New or changed on one side | Copied to the other under the same path |
| Changed on the drive and locally | Both kept; the drive's copy written beside it, "name (from My files)" |
| Removed locally, and the sync had it in step | Removed from the drive |
| Removed from the drive, and the sync had it in step | Moved into a hidden folder inside the synced folder, never erased |
| More than 20 files, or more than half, gone at once | Nothing is done until the person says |
| Hidden files, links, files written in the last few seconds, files too big | Left out, and the folder's line says so |

A state file in the app's own folder records each path's local size and time and the drive's id and SHA-256 when last in step, which is how the sync knows which side changed. Downloads are written under a temporary name and renamed when whole. The home folder, anything above it and a disk's top can never be synced.

> **Why it's built this way.** The drive's log has no "replace" operation. A changed file is uploaded as new and the older entry deleted afterwards, which every build already understands, so an older build sees either the new file alone or, for a moment, both: never a broken list, and no change to the relay.

## Calls

### The shape of a call

A call lives in a **room** on the relay. Its name, token and the key its signalling is sealed with all come from the space's (or group's) secret. The relay sees that some devices are in a room; it does not see who they are or anything they say.

```
          relay room (signalling only, sealed)
         /         |          \
      device A  device B   device C          a full mesh:
         \_______/ \________/                each pair has its own
          \___________________/              WebRTC connection
```

- **Signalling** (offers, answers, ways to connect, and each member's name, mute and video state) is sealed with the call's key and sent into the room, naming the member it is for where it is for one.
- **Who offers.** Whoever comes in makes an offer to each member already there; they answer. So two never offer each other at once.
- **Media** goes over one WebRTC connection per pair, each carrying one sound and one picture both ways from the start. Turning video on or off puts the picture in or takes it out with nothing renegotiated.

A **stage** changes the mesh: listeners connect only to speakers, not to each other, so a stage holds far more people than an open call.

### Finding a way through

Many devices sit behind routers that will not let a stranger's packets in. The relay pairs each hub with a TURN server (coturn), which passes WebRTC packets between two devices that cannot reach each other. What it passes is still encrypted end to end between the devices (DTLS-SRTP).

1. When a device joins a room, the relay hands it **TURN credentials** good for **24 hours**: a username made of an expiry time and an id, and a password that is an HMAC of it under a secret the relay and the TURN server share. Nothing about the room goes into them.
2. **Relay first.** A call's connection is made through TURN alone first. That works wherever the relay itself can be reached.
3. **Then direct, only to friends.** If that fails, the side that offered starts over trying every path at once, direct included. But a connection goes direct only to a friend's device, only while Direct is on and "only through link helpers" is off. Anyone else in a call (a stranger in a circle's voice space) always connects through the relay, so they never learn this device's network address.
4. **Only the relay's own STUN.** For finding its public address, a device asks only the STUN service on the relay's TURN server. Public STUN servers were removed on 2026-12-04, because they told a third party the address of every device in every call that might go direct.[^2]

> **Careful.** The Tor, relay-hop and VPN options (chapter 34) do not carry call media: WebRTC makes its own sockets, and Tor cannot carry live sound well. The relay's TURN server sees the device's address for any call it carries. With any of those options on, Direct is off and calls go through the relay alone.

### Keeping a call alive

Calls used to be set up once and never again, so a connection that broke left two people unable to hear each other. Now each call mends itself:

| Timer | Value |
|---|---|
| Every connection looked at | every 2 seconds |
| The member with the lower id offers a new connection after | 3 seconds |
| The other member does, if the first never does | 10 seconds |
| A connection still finding its way is let go and made again after | 15 seconds |

When the relay connection comes back, every call connection is made again. Crossed offers are settled by id, and each member's signalling is handled in order, so a way to connect never overtakes its offer.

### Sound

| Setting | Value |
|---|---|
| Codec | Opus, 48 kHz |
| Bit rate | 510 kb/s by default (the most Opus carries); 256, 128, 64 or 32 to choose |
| Rate control | Constant bit rate |
| Channels | Stereo by default |
| Forward error correction | On |
| Silence suppression | Off |
| Shortest packet time | 10 ms |

The app rewrites each WebRTC offer and answer to ask for these. **Music mode** sends the microphone untouched (no echo cancellation, noise suppression or gain control) at 510 kb/s stereo, for an instrument. Otherwise noise removal can be WebRTC's own, RNNoise, or DeepFilterNet, applied before the sound is sent; a device that cannot run the chosen one falls back to the next best.

> **Note.** There is no lossless audio in a call. WebRTC carries Opus, not FLAC; 510 kb/s Opus is as close as a live call gets, and beyond what people hear as different from the source.

### Picture

| Quality chosen | Camera asked for | Most sent per copy |
|---|---|---|
| 480p | 854 x 480 | 1.5 Mb/s |
| 720p | 1280 x 720 | 4 Mb/s |
| 1080p | 1920 x 1080 | 12 Mb/s |
| 4K | 3840 x 2160 | 25 Mb/s |

A call with one other person gets the whole picture at up to that rate. With more, each copy is sized as it would be from 1080p, so a 4K camera is scaled down further. Resolution is held over frame rate. A shared screen goes out in place of the camera; on a Mac and a Windows PC its sound goes beside the call, never through the microphone.

### Calling a friend

A one-to-one call starts with an envelope of kind `voice` saying "call", sent **urgent**, so if the relay only keeps it the switchboard tries later routes too. It rings on every connected device of the friend for **35 seconds**. Answering on one device tells the friend's other devices, by the relay and the account's own room, so they stop ringing. A ring that has stopped, or been called off, is never sent again. A device in a call can be muted, ended or have the call moved to it from the account's other devices, through controls sent live in the account's own room.

## In short

- Files travel over HTTPS to a store beside the relay, sealed per file in 256 KiB AES-GCM chunks bound to their position, uploaded 4 MB a request and fetched by Range, 2 to 4 lots at once.
- Uploads and downloads resume; a finished download is checked against its SHA-256; one file can be 50 GB by default, 2 GB on Uplink's own relays.
- Folder sync is two-way and one-way safe: nothing it never had in step is removed, and mass disappearances wait for the person.
- Calls are a full mesh of WebRTC connections set up through a sealed relay room, relay (TURN) first, direct only to friends with Direct on.
- Sound is Opus at up to 510 kb/s stereo, constant rate; video up to 4K at 25 Mb/s; connections mend themselves every few seconds.

[^1]: Download speed was reworked after a report that downloads were "way too slow"; the parallel lots are the result. Hashing was reworked for the same reason: the SHA-256 that prepares a file now reads about 100 MB a second in plain software, five times the library before it, and faster than the disk on a Mac or iPhone with hardware SHA instructions. The app's AES-GCM is its own implementation, about ten times faster than the library it replaced.
[^2]: The calls help page ("How a call travels") describes the same policy for users. On an iPhone or in a browser, which have no Direct route, a separate setting under Voice and video makes the same choice for calls with friends.
