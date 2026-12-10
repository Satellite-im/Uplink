# Spotify

> A queue of songs for a circle's call, played from one person's Spotify.

Spotify plays music to a circle's call. One person's own Spotify app plays, everyone in the call hears it in stereo, and everyone who may speak can add songs to one queue.

**Turn it on:** for a whole circle, in **Circle settings › Plugins**. It does nothing outside a circle's spaces.

## Turn it on for a circle

Whoever may change the circle turns it on once, for everyone in it. Nobody else adds or sets up anything.

*Picture of the app: Circle settings › Plugins.*

## Play music to the call

Someone on a Mac or a PC with the Spotify app plays it; here they are called the DJ. Their own Spotify account plays, and Uplink never asks for its password.

1. **Open Spotify on your computer**

   Open the Spotify app and sign in. Choosing which song plays needs Spotify Premium. Put on headphones.
2. **Join the call, and open Spotify in it**

   Press the note in the space's header, or **Spotify** in the call's menu.
3. **Press Start**

   What your Spotify was already playing is what the call hears first. Otherwise it waits for a song.

One person plays at a time: whoever started first, until they press **Stop** or leave the call. Then someone else can start. Stopping pauses a song that came from the queue, and leaves one you chose in Spotify yourself playing for you.

On a stage, or anywhere your role can't speak, you can't play music or choose songs. If a moderator mutes the DJ for everyone, their music stops too.

### On a Mac

macOS 14.4 or later. The first time, macOS asks you two things, and the music needs both:

- **May Uplink control Spotify?** This is what presses Spotify's play, pause and skip. If you said no, turn it on in **System Settings › Privacy & Security › Automation**.
- **May it record system audio?** This is what takes Spotify's sound. Uplink takes the sound of the Spotify app only. If you said no, the music is silent for everyone: turn it on in **System Settings › Privacy & Security › Screen & System Audio Recording**.

### On a Windows PC

Windows 10 version 2004 or later, with Spotify from spotify.com or from the Microsoft Store. Windows asks you nothing.

Windows plays a song by opening it in Spotify, so Spotify may come to the front, and sometimes it shows the song without starting it. Uplink then asks Spotify to play. If that doesn't do it, you are told **Spotify opened but didn't start the song. Press play on it there.** Press play in Spotify and the queue goes on.

## Add songs

In Spotify, on any device, press **Share › Copy Song Link**. Paste it under **Add a song**.

*Picture of the app: The queue, as someone listening sees it.*

- Anyone whose role may speak in the space can add songs, move them up and down, pause, play and skip.
- You can take away a song you added. The DJ can take away any.
- The queue holds 100 songs, at most 20 from each person.
- Albums, playlists and podcasts can't be added: paste a song's link.
- The queue is kept on the DJ's computer, and goes when they stop.
- If the DJ picks another song in Spotify itself, that plays, and the queue goes on after it. When the queue runs out, Spotify is paused.

While music plays, **Spotify** is listed among the people in the call, and a line over the call has the song, pause, skip and **Queue**.

## How loud it is for you

Under **On this device** the music has a loudness of its own, only for you. At 0% it isn't sent to you at all. Deafened, you hear none of it; muting your microphone changes nothing. The DJ hears it from Spotify itself, so they have no slider there.

> **The DJ should wear headphones.** On speakers, their microphone hears the music and sends it a second time.

## Lossless

Everyone hears the music in high quality: stereo, at the highest rate a call's sound has. It can also come without loss, as it was taken from the DJ's Spotify, 48 kHz and 16 bits with nothing left out. You hear high quality first; lossless takes over once it has played cleanly for a second, and high quality is back at once if it stops. Where they cross, you hear a moment of the song again, as lossless is about half a second behind.

*Picture of the app: What you hear, and the switch.*

It plays where all of this is so. Where it isn't, **You hear** says why, in a line.

- **You wear headphones.** On speakers, your microphone would send the music back to the call: a call takes its own sound out of your microphone, and lossless is played beside it. Where your device can't tell, **I'm wearing headphones** is there for you to say so, for what you hear it on now.
- **Your headset isn't in a call.** A Bluetooth headset whose microphone is in use plays everything at a call's quality. Choose another microphone, or wired headphones.
- **You and the DJ are connected directly.** It is never sent through the relay. To find a direct way, the music's connection tries every path first where you can have lossless, so the DJ's device and yours learn each other's internet address, as in a call that isn't relayed.
- **The connection keeps up.** It takes about 1 Mbit/s, and at most 1.5. If it stutters you have high quality for a while, and it is tried again by itself.
- **The DJ can send it.** Up to six people at once have it from one DJ, fewer if their upload can't take it. The DJ sees how many, and what it takes.

The switch **Lossless music** is yours, kept on this device. On a Mac, macOS plays it a little quieter in a call than it plays the call itself.

> **If you are the DJ.** Nobody can hear more than your Spotify plays. Set **Audio quality** to **Lossless** in Spotify's own settings, which needs Premium, and turn off anything there that changes the sound. If your Bluetooth headset's microphone is in use, your computer plays everything at a call's quality, Spotify too, and that is all there is to send: you are told, and another microphone or wired headphones put it right.

## What is and isn't recorded

- The music is never in a [recording](https://uplinkmessenger.com/docs/record-call/) of the call, its [captions](https://uplinkmessenger.com/docs/live-captions/) or [Scribe](https://uplinkmessenger.com/docs/scribe/). Without headphones, though, the DJ's microphone can pick it up, and then it is heard under their voice.
- Nothing of the music is stored anywhere. It goes live from the DJ's computer to each person in the call, encrypted as the call is, and it is Spotify's sound and no other app's.
- What is said of the queue (songs, who added them) goes in the call, sealed as the call is. The relay can't read it.
- The device that adds a song asks Spotify what it is called, and each device in the call loads the covers from Spotify.

## What each device can do

| On | Play music to the call | Listen and queue songs | Hear it lossless |
| --- | --- | --- | --- |
| Mac | Yes, macOS 14.4 or later | Yes | With headphones |
| Windows | Yes, Windows 10 version 2004 or later | Yes | With headphones |
| Linux | No | Yes | No |
| Android | No | Yes | With a wired or USB headset the call plays to |
| iPhone | No | Yes | With headphones |
| Browser | No | Yes, without covers | No |

Someone on a version from before this, or a guest who joined from a space's link in a browser, is in the call as ever and hears no music.

## Spotify's terms

> **For a small private call.** Spotify's terms are for personal use and don't allow rebroadcasting. This is for a few friends in a private call, and the account of whoever plays carries that risk.

## If something is wrong

| What you see | What to do |
| --- | --- |
| There is no Spotify in the call | The circle hasn't turned it on, or the space isn't a circle's. |
| Someone on a Mac or a PC with Spotify can start it | This device can't play to a call. It can listen and add songs once someone starts. |
| Spotify isn't open | Open the Spotify app on the same computer, sign in, and press **Start**. Spotify's web player doesn't work for this. |
| macOS isn't letting Uplink press Spotify's buttons | Turn Spotify on for Uplink in **System Settings › Privacy & Security › Automation**. |
| No sound is coming from Spotify | On a Mac, see [the second permission](https://uplinkmessenger.com/docs/spotify/#mac). On a PC, check Spotify in the Windows volume mixer. On either, check that Spotify plays on this computer and not on a speaker or phone. |
| Spotify opened but didn't start the song | On a PC: press play on it in Spotify. |
| That song couldn't be played | Spotify didn't play it: it may not be there in the DJ's country, or their account can't choose songs. The next one plays; after three in a row the music waits. |
| You hear nothing, and others do | Check **Loudness** under **On this device**, and that you aren't deafened. A connection that drops is made again by itself. |
| You hear says High quality, and you want lossless | The line under it says why. See [Lossless](https://uplinkmessenger.com/docs/spotify/#lossless). |
| Everyone hears the music twice | The DJ's microphone is hearing their speakers: headphones. |

---

This page on the web: https://uplinkmessenger.com/docs/spotify/
