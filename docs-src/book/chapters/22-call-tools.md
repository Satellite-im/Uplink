# 18. Tools for calls

A call on its own is people talking. The plugins in this chapter turn it into something you can keep, read, watch, play music into or tidy up. Each one is a plugin, which means two things. First, none of them is on until somebody adds it: you, from **Settings › Plugins › Discover**, or, for most of them, whoever may change a circle, from **Circle settings › Plugins**, which turns it on for every member in that circle's spaces without anyone adding anything. Second, each of them does its work on your device unless its own description says otherwise. Where one reaches an outside service, as Voice changer reaches ElevenLabs or Spotify reaches Spotify, that is said plainly.

Spotify is the exception to "you or the circle": it works only when a circle turns it on, because it only makes sense in a circle's call.

## Record call

Record call records a space's call to a single video file, an MP4, with an unusual inside: first a track of everyone together, then each voice on a track of its own, named for the person. You can listen to the whole conversation as it happened, or open one person's voice alone, or edit one person's track without touching the others. Podcasters will recognise this as what they normally need a studio for.

It works on Android, Mac, iPhone and Windows.

### Starting a recording

While you are in a space's call, a **Record** button sits in the space's header beside its settings, and it is in the call's menu too. Press it, and a red line goes over the call for everyone in it.

The important rule is consent. Each person's app asks them whether their voice may be in the recording: *Alex is recording this call. Include your voice?* with **Leave me out** and **Include me**. Until they press Include me, their voice is not in it. A line in the space's chat says a recording has started as well, so even someone on an older version of the app knows. Nobody's voice is ever recorded without their own yes. Laws on recording conversations differ from place to place, and asking is your responsibility as well as the app's; the app simply makes it impossible to skip.

<figure>
<m-screen caption="What everyone else sees.">
<m-banner><b>Alex is recording this call.</b> Include your voice?</m-banner>
<m-row-raw><m-btn kind="secondary">Leave me out</m-btn><m-btn kind="primary" tap>Include me</m-btn></m-row-raw>
</m-screen>
<figcaption>Each person in the call is asked before their voice goes into a recording.</figcaption>
</figure>

### The mixer

On your red line, press **Mixer**. It fills the screen with each voice as a track: its waveform growing as the call goes on, a level meter, and **M** (mute) and **S** (solo) buttons. Switch to the mixer face for a fader per voice, which sets how loud each person is in the "everyone" track. A typical use is bringing up the friend who sits far from their microphone, or bringing down the one who laughs into theirs. Close it with the arrow at the top; it closes by itself when the recording ends.

Press **Stop** (red, in the same place as Record) to end it. The file is made on your device, which takes a moment, and you are told where it went.

### Where recordings go

On your device, always: in **Recordings**, reached from the call's menu, where you can play, share, save a copy or delete each one.

In a circle, a copy also goes into a folder in one of its Files spaces, so everyone in the circle can find it. Until the circle chooses, that is the first Files space, in a folder called *Recordings*. Whoever may change the circle can pick the space and folder in **Circle settings › Plugins › Call recordings**; use a slash for a folder within a folder, such as *Sessions/2026*. If the circle has no Files space, or you cannot add files to it, the recording stays on your device and the app says why.

### Mixing again later

Press a recording, then **Open in the mixer**. It opens just like the mixer during a call, with every voice as a track and a fader each. Press **Play** to hear it as the faders are set, or tap anywhere on the tracks to jump there. **Save mix** keeps your mix as a new recording beside the first, still with each voice on its own track; the original is never changed, and the new one says *mixed again* in the list. The first time you open a recording, each voice takes a moment to prepare; after that it opens at once. On an iPhone a fader can turn a voice down but not up past how it was recorded.

<figure>
<m-screen title="Recordings" back>
<m-section>
<m-row icon="audio-lines" hue="coral" label="Lounge · Nov 19" hint="42:10 · Maya, Jo, Sam" chev tap/>
</m-section>
<m-menu><m-item icon="play">Play</m-item><m-item icon="sliders-horizontal" tap>Open in the mixer</m-item><m-item icon="type">Write out the words</m-item><m-item icon="send">Send to Lounge</m-item></m-menu>
</m-screen>
<figcaption>A recording's menu: play it, mix it again, or have Scribe write out the words.</figcaption>
</figure>

A recording's menu also has **Write out the words**, which needs the next plugin.

## Scribe

Scribe turns a recorded call into text: every line, with who said it and when, made on your device. Because Record call keeps each voice on its own track, Scribe never has to guess who is speaking, which is the part ordinary transcription gets wrong.

It needs Android 13 or later, or a Mac. Add it for yourself or for a circle.

From a recording, press **Write out the words**. When it is done, **Read the words** shows each line, named and timed. You can copy them, or send them into the space with **Send the words to** the space. Where your phone has its own summary model, a line at the top sums up the call. The words also appear as subtitles over the recording in the player. Nothing is sent anywhere to make them.

## Live captions

Live captions shows what everyone in a call says, written out as they speak, each line named. The clever part is where the work happens: each person's words are written out on their own device and then shared with the call as text, so nobody's voice is sent to a transcription server, and your phone is never asked to transcribe a dozen voices at once.

In a call, open the call's menu and press **Show captions**; **Hide captions** turns them off. Captions are for you alone: other people choose for themselves.

With the **Translate** plugin added too, captions in another language are translated into yours, on your device. A shared screen's sound is never captioned, since it does not travel through anyone's microphone.

> **Note.** Captions across many real devices are still being tried. If you use them, the Alpha testers circle is the place to say how they did.

## Watch together

Watch together plays a video or a song from a Files space on everyone's device in a call, in step. Pause it and it pauses for everyone; move through it and everyone moves.

Join the call of a voice space first. Then open a Files space in the same circle, press and hold a video or song, and choose **Watch together in the call**. A line over the call says who is watching what, with **Watch** to join in and **Stop** to end it. Everyone in the call needs to be able to open the Files space the file is in.

Notice that nothing is streamed from one person's screen. Each device plays its own copy of the file from the Files space, and the call only carries "play", "pause" and "jump to here". That is why the picture is sharp for everyone, however poor the person's connection who started it.

## Soundboard

Soundboard puts pads in a call. Press one and everyone in the call hears it: an air horn, applause, a sad trombone, or a sound your circle added.

Join a voice space's call and press the megaphone in the space's header, or **Soundboard** in the call's menu. A line over the call says who played what. There are twelve sounds to start with. Outside a call, pressing a pad plays it only on your device, so you can try them without embarrassment.

<figure>
<m-screen>
<m-banner><b>Alex played Air horn</b></m-banner>
<m-menu title="Lounge"><m-item icon="megaphone" tap>Soundboard</m-item><m-item icon="user-plus">Invite</m-item></m-menu>
</m-screen>
<figcaption>Soundboard sits in the space's menu during a call, and a line says who played what.</figcaption>
</figure>

### A circle's own sounds

Whoever may change a circle can add up to 16 sounds of its own in **Circle settings › Plugins › Soundboard › Its sounds**. Press **Add a sound**, choose an audio file (MP3, WAV, OGG, M4A, AAC, Opus or FLAC, at most 1 MB), and give it a name and a face. A few seconds is plenty; a sound stops after ten. Press and hold one of the circle's pads to rename or remove it. Everyone in the circle gets these sounds under the app's own in that circle's calls.

### What you hear

Under the pads, **On this device** has the soundboard's loudness, and **Hear what others play**. With that off you hear none of it, but still see who played what. Deafened, you hear no sounds either.

Pressing a pad sends only which sound it was; each device plays its own copy. So only the app's sounds and the circle's can be played, nobody can sneak in an arbitrary noise, and nobody can play more than a few in a row.

## Voice changer

Voice changer sends your voice messages in another voice, while keeping how you said it: your timing, your tone, a laugh or a whisper. It uses ElevenLabs, with your own ElevenLabs account.

This is one of the few plugins that sends something off your device, and it is worth being clear about what. While Voice changer is on, each voice message you record goes from your device to ElevenLabs to be changed, and then is sent. That recording is not private to you and the people you send it to, and it counts against your ElevenLabs plan. Uplink's servers never see your key or the recording.

### Setting it up

1. At elevenlabs.io, open **Developers › API keys** and create a key. If you restrict it, let it use Voice Changer and read Voices.
2. In Uplink, open **Settings › Plugins › Discover › Voice changer › ElevenLabs key**, paste it and press **Keep this key**. The app checks it with ElevenLabs first, then keeps it on this device only and never shows it again.
3. You now see every voice in your ElevenLabs account, ElevenLabs' own and any you made or saved there. Press play to hear a sample, and press a voice to choose it.

### Voice messages

Record a voice message as usual in a space or a chat on your Android phone. A line under the recording says whose voice it will go out in. When you send, it takes a few seconds to change, then goes. It works in spaces and in chats on other networks such as Telegram and Signal; voice messages in ordinary texts still go in your own voice.

If a recording cannot be changed, because there is no connection or your plan has run out, it is not sent, and you are told why. It never goes out in your own voice by mistake.

### Live, in calls

Turn on **Change my voice in calls, live**, and everyone in a space's call hears you in the voice you chose. There is a catch built into how voice conversion works: ElevenLabs needs a whole phrase before it can change it, so each thing you say is heard a second or two after you say it, at your pauses, or every four seconds if you keep talking. A line over the call says so: *You sound like Rachel · about 1.8 s behind*.

<figure>
<m-screen title="Voice changer" back>
<m-section title="ElevenLabs">
<m-row icon="key-round" hue="slate" label="ElevenLabs key" value="Kept" chev/>
<m-row icon="audio-lines" hue="purple" label="Voice" value="Rachel" chev/>
<m-row icon="mic" hue="coral" label="Change my voice in calls, live" switch="on" tap/>
</m-section>
</m-screen>
<figcaption>Voice changer's page, with a voice chosen and live changing switched on.</figcaption>
</figure>

Your own voice is never heard in the call while this is on. Between phrases, people hear silence. Nothing is sent while you are muted, and what you say while muted is dropped. If a phrase cannot be changed, the line turns red and says why, and you stay silent rather than being heard as yourself; press **My own voice** to go back. It costs what your ElevenLabs plan charges per minute you talk.

**Forget the key** takes the key, the voice and the voice list off this device. To stop the key working anywhere, delete it in your ElevenLabs account as well.

## Auto leveler

Every group call has the friend who always sounds far away and the one who shouts into their microphone. Auto leveler brings everyone to about the same loudness on your device, so you stop adjusting volumes mid-conversation.

Once someone has talked for a few seconds, it knows how loud they arrive and turns them up or down to match the others. It moves slowly, so a laugh or a cough does not swing anyone, and never more than about 9 dB either way, so a whisper stays a whisper. It changes only what your device plays; nothing is sent, and nobody else hears anything different. Press and hold someone in the call and their sheet says how far Auto leveler has moved them, such as *Auto leveler: up 6 dB*. Your own volume for them still works on top of it.

## Spotify

Spotify plays music into a circle's call. One person's own Spotify app plays, everyone in the call hears it in stereo, and everyone who may speak can add songs to one shared queue. It is turned on for a whole circle, in **Circle settings › Plugins**, by whoever may change the circle; it does nothing outside a circle's spaces.

### The DJ

Someone on a Mac or a Windows PC with the Spotify app plays the music; call them the DJ. Their own Spotify account plays, and Uplink never asks for its password. Choosing which song plays needs Spotify Premium.

1. Open the Spotify app on the same computer and sign in. Put on headphones.
2. In the space, press the note in the header, or **Spotify** in the call's menu, and press **Start**.

What Spotify was already playing is what the call hears first. One person plays at a time: whoever started first, until they press **Stop** or leave. On a stage, or anywhere your role cannot speak, you cannot play music or choose songs, and if a moderator mutes the DJ for everyone, the music stops too.

On a Mac (macOS 14.4 or later), macOS asks two things the first time, and the music needs both: whether Uplink may control Spotify (that is what presses play, pause and skip), and whether it may record system audio (that is what takes Spotify's sound, and only Spotify's). On Windows (Windows 10 version 2004 or later) nothing is asked, but Windows plays a song by opening it in Spotify, so Spotify may jump to the front, and occasionally it shows the song without starting it; Uplink then nudges it, and tells you if you need to press play yourself.

### The queue

In Spotify, on any device, use **Share › Copy Song Link** and paste it under **Add a song**. Anyone whose role may speak can add songs, move them up and down, pause, play and skip. You can remove a song you added; the DJ can remove any. The queue holds 100 songs, at most 20 from each person, and it takes single songs only, not albums, playlists or podcasts. It lives on the DJ's computer and goes when they stop. While music plays, Spotify is listed among the people in the call, and a line over the call has the song, pause, skip and **Queue**.

<figure>
<m-screen title="Spotify" back caption="The queue, as someone listening sees it.">
<m-row-raw><span class="m-avatar" data-hue="purple">♪</span><span class="m-txt"><b>Cut To The Feeling</b><small>Carly Rae Jepsen · From Maya's Spotify</small></span></m-row-raw>
<m-row-raw><m-btn kind="primary">Pause</m-btn><m-btn kind="secondary">Skip</m-btn></m-row-raw>
<m-section title="Add a song">
<m-field label="A song's link" value="https://open.spotify.com/track/…"/>
<m-row icon="plus" label="Add it to the queue" tap/>
</m-section>
<m-section title="Up next · 2">
<m-row label="Never Gonna Give You Up" hint="Added by you"/>
<m-row label="Dancing Queen" hint="Added by Jo"/>
</m-section>
</m-screen>
<figcaption>The shared queue: anyone who may speak can paste a song's link and add it.</figcaption>
</figure>

### Loudness and quality

Under **On this device**, the music has a loudness of its own, for you alone. At 0% it is not sent to you at all. Deafened, you hear none of it; muting your microphone changes nothing.

<figure>
<m-screen title="Spotify" back>
<m-section title="On this device">
<m-row icon="volume-2" label="Loudness" value="60%"/>
<m-row icon="audio-lines" label="You hear" hint="The music as it was captured, 48 kHz, 16 bits, with nothing left out." value="Lossless"/>
<m-row icon="music" label="Lossless music" switch="on"/>
</m-section>
</m-screen>
<figcaption>What you hear, how loud, and the switch for lossless music, all yours alone.</figcaption>
</figure>

Everyone hears the music in high quality: stereo at the highest rate a call's sound has. It can go further and arrive lossless, exactly as it left the DJ's Spotify, at 48 kHz and 16 bits. You hear high quality first, and lossless takes over once it has played cleanly for a second; where the two cross you may hear half a second of the song again, because lossless runs slightly behind. Lossless needs all of these at once:

- You wear headphones. On speakers your microphone would send the music back into the call. Where your device cannot tell, **I'm wearing headphones** lets you say so.
- Your headset is not in call mode. A Bluetooth headset whose microphone is in use plays everything at call quality; choose another microphone or wired headphones.
- You and the DJ are connected directly. Lossless music never goes through the relay, so to find a direct way the music's connection tries every path, which means the DJ's device and yours learn each other's internet address, as in any call that is not relayed.
- The connection keeps up. It takes about 1 Mbit/s and at most 1.5. If it stutters, you get high quality for a while and lossless is tried again.
- The DJ can send it. One DJ can feed up to six people lossless, fewer if their upload cannot take it.

A line, **You hear**, always says which you are getting and, if it is not lossless, why. The **Lossless music** switch is yours and is kept on your device. Nobody can hear better than the DJ's Spotify plays, so for real lossless the DJ sets Audio quality to Lossless in Spotify's own settings, which needs Premium.

| Device | Play to the call | Listen and queue | Hear it lossless |
|---|---|---|---|
| Mac | Yes, macOS 14.4 or later | Yes | With headphones |
| Windows | Yes, Windows 10 version 2004 or later | Yes | With headphones |
| Linux | No | Yes | No |
| Android | No | Yes | With a wired or USB headset |
| iPhone | No | Yes | With headphones |
| Browser | No | Yes, without covers | No |

### What is and is not kept

The music is never in a recording of the call, its captions or Scribe's words, though without headphones the DJ's microphone can pick it up under their voice. Nothing of the music is stored anywhere: it goes live from the DJ's computer to each person, encrypted as the call is. What is said about the queue, songs and who added them, travels in the call, sealed. The device that adds a song asks Spotify what it is called, and each device loads the covers from Spotify.

Spotify's own terms are for personal use and do not allow rebroadcasting. This is built for a few friends in a private call, and the account of whoever plays carries that risk.

> **Tip.** If everyone hears the music twice, the DJ's microphone is hearing their speakers. The fix is always the same: headphones.
