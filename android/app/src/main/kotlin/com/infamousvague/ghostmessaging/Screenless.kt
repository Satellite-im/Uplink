package com.infamousvague.ghostmessaging

import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Bundle
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.systemchannels.PlatformChannel

/**
 * The app's host with no screen (Matt, 2026-12-07: "I don't see stuff like "new message from tintin" with a message
 * preview or anything", of the notification a closed app showed: "New message. A friend wrote. Open Uplink to read
 * it."). A closed app could only say that something was held for it at the relay, since opening a message is the
 * app's own Dart's work (lib/net, lib/friends) and Dart ran only under a screen. This answers Dart's calls without
 * one, so the look that finds something held can start the app in the background and let it fetch, open and say the
 * message itself: who wrote, their words, and Reply, Mark as read and Mute (MainActivity.startScreenless, HubPeek.kt).
 *
 * It is [MainActivity] never shown: Android made no screen of it, so it is only ever a way to reach the app's files,
 * choices and services (its base is a context of the app's, a new one of its own so nothing of the app's own is
 * changed by it), and everything that answers Dart is the one code a screen uses. What needs a screen is refused
 * before it is tried (MainActivity.NEEDS_SCREEN), and another screen can't be opened from the background, which
 * Android would refuse anyway. A real screen opened later answers the same engine in its place (MainActivity.wire).
 *
 * Made on the main thread, as any screen is.
 */
class Screenless(app: Context) : MainActivity() {
    companion object {
        /**
         * What Flutter itself asks of a screen (how the bars are drawn, the clipboard, a haptic, a system sound),
         * answered with nothing on [engine]. Flutter's own answerer is made with a screen (PlatformPlugin), and with
         * none it leaves each such call unanswered for good: the app's start waited for ever on the first one it
         * waits for, `SystemChrome.setEnabledSystemUIMode` (lib/main.dart), so an app started here never reached the
         * relay (seen on the emulator, 2026-12-07: the engine up, nothing signed in, "New message" a minute later).
         * A screen opened later puts Flutter's own answerer in this one's place, and Dart asks it again for what only
         * a screen can do (lib/main.dart `_screenCame`).
         */
        fun answerPlatform(engine: FlutterEngine) = engine.platformChannel.setPlatformMessageHandler(object : PlatformChannel.PlatformMessageHandler {
            override fun playSystemSound(soundType: PlatformChannel.SoundType) {}
            override fun vibrateHapticFeedback(feedbackType: PlatformChannel.HapticFeedbackType) {}
            override fun setPreferredOrientations(androidOrientation: Int) {}
            override fun setApplicationSwitcherDescription(description: PlatformChannel.AppSwitcherDescription) {}
            override fun showSystemOverlays(overlays: List<PlatformChannel.SystemUiOverlay>) {}
            override fun showSystemUiMode(mode: PlatformChannel.SystemUiMode) {}
            override fun setSystemUiChangeListener() {}
            override fun restoreSystemUiOverlays() {}
            override fun setSystemUiOverlayStyle(systemUiOverlayStyle: PlatformChannel.SystemChromeStyle) {}
            override fun popSystemNavigator() {}
            override fun getClipboardData(format: PlatformChannel.ClipboardContentFormat?): CharSequence? = null
            override fun setClipboardData(text: String) {}
            override fun clipboardHasStrings(): Boolean = false
            override fun share(text: String) {}
        })
    }

    init {
        attachBaseContext(app.createConfigurationContext(Configuration(app.resources.configuration)))
    }

    override val screenless: Boolean get() = true

    /** No screen to open another from: asked of the app itself, which Android lets through only where it may. */
    override fun startActivity(intent: Intent) {
        try { applicationContext.startActivity(Intent(intent).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) {}
    }

    override fun startActivity(intent: Intent, options: Bundle?) = startActivity(intent)
}
