package com.infamousvague.ghostmessaging

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import com.wireguard.android.backend.BackendException
import com.wireguard.android.backend.GoBackend
import com.wireguard.android.backend.Tunnel
import com.wireguard.config.BadConfigException
import com.wireguard.config.Config
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedReader
import java.io.StringReader
import java.util.concurrent.Executors

/**
 * The built-in VPN's tunnel on Android (lib/vpn/tunnel.dart): WireGuard's own userspace backend (GoBackend, from
 * com.wireguard.android:tunnel) under Android's VpnService, to an official relay's exit.
 *
 * The channel `ghost/vpn`:
 *  - `prepare` → bool: Android's own "Uplink wants to set up a VPN connection" question, asked once (VpnService.prepare
 *    and the activity's answer); true where it is allowed.
 *  - `up` {config: a wg-quick INI, name} → nothing, or a PlatformException whose code says why (`not_prepared`,
 *    `bad_config`, `vpn_<GoBackend's reason>`, `failed`).
 *  - `down`, `state` → 'off' | 'connecting' | 'on' | 'error', `stats` → {rx, tx} in bytes.
 * The EventChannel `ghost/vpn/state` says the state each time it changes.
 *
 * GoBackend starts its own VpnService (GoBackend.VpnService, declared in the manifest with BIND_VPN_SERVICE). Android
 * 14 wants a running VPN shown, and GoBackend's service is not a foreground one, so [VpnKeep] is: an ongoing
 * notification, "VPN on", with Turn off, for as long as the tunnel is up.
 */
object VpnTunnel {
    const val REQUEST = 47

    private val main = Handler(Looper.getMainLooper())
    /** GoBackend's calls block (the Go side brings the interface up and down): one at a time, off the main thread. */
    private val work = Executors.newSingleThreadExecutor()

    private var backend: GoBackend? = null
    private var tunnel: Named? = null
    @Volatile private var state = "off"
    private var sink: EventChannel.EventSink? = null
    private var asking: MethodChannel.Result? = null
    private var app: Context? = null

    /** A tunnel as GoBackend knows one: its name, and told when it goes up or down. */
    private class Named(private val name: String) : Tunnel {
        override fun getName() = name
        override fun onStateChange(newState: Tunnel.State) {
            // Down without being asked (another VPN took over, or the person revoked it in Settings).
            if (newState == Tunnel.State.DOWN && state == "on") { app?.let { VpnKeep.stop(it) }; set("off") }
        }
    }

    fun register(activity: Activity, messenger: BinaryMessenger) {
        val context = activity.applicationContext
        app = context
        EventChannel(messenger, "ghost/vpn/state").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) { sink = events; events.success(state) }
            override fun onCancel(arguments: Any?) { sink = null }
        })
        MethodChannel(messenger, "ghost/vpn").setMethodCallHandler { call, result ->
            when (call.method) {
                "prepare" -> prepare(activity, result)
                "up" -> {
                    val config = call.argument<String>("config")
                    if (config == null) result.error("bad_config", "no config", null)
                    else up(context, config, call.argument<String>("name") ?: "uplink", result)
                }
                "down" -> work.execute { down(context); main.post { result.success(null) } }
                "state" -> result.success(state)
                "stats" -> work.execute {
                    val s = stats()
                    main.post { result.success(s) }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun prepare(activity: Activity, result: MethodChannel.Result) {
        val ask = try { VpnService.prepare(activity) } catch (e: Exception) {
            DevLog.add(activity, "vpn", "prepare: ${e.message}"); result.success(false); return
        }
        if (ask == null) { result.success(true); return }
        asking?.success(false)
        asking = result
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(ask, REQUEST)
        } catch (e: Exception) {
            DevLog.add(activity, "vpn", "prepare: ${e.message}")
            asking = null
            result.success(false)
        }
    }

    /** The activity's answer to [prepare]'s question (MainActivity.onActivityResult). */
    fun answered(resultCode: Int) {
        asking?.success(resultCode == Activity.RESULT_OK)
        asking = null
    }

    private fun up(context: Context, ini: String, name: String, result: MethodChannel.Result) {
        val config = try { Config.parse(BufferedReader(StringReader(ini))) } catch (e: BadConfigException) {
            result.error("bad_config", "${e.section} ${e.location}: ${e.reason}", null); return
        } catch (e: Exception) {
            result.error("bad_config", e.message, null); return
        }
        if (VpnService.prepare(context) != null) { result.error("not_prepared", "VPN permission not given", null); return }
        set("connecting")
        work.execute {
            try {
                val b = backend ?: GoBackend(context).also { backend = it }
                // A tunnel of another name (another relay) is taken down first: GoBackend holds one at a time.
                val clean = name.replace(Regex("[^a-zA-Z0-9_=+.-]"), "").take(15).ifEmpty { "uplink" }
                tunnel?.takeIf { it.name != clean }?.let { b.setState(it, Tunnel.State.DOWN, null) }
                val t = tunnel?.takeIf { it.name == clean } ?: Named(clean)
                tunnel = t
                // Up again over a tunnel already up gives it the new config (a new lease's keys or address).
                b.setState(t, Tunnel.State.UP, config)
                VpnKeep.start(context, clean)
                set("on")
                main.post { result.success(null) }
            } catch (e: BackendException) {
                DevLog.add(context, "vpn", "up: ${e.reason} ${e.format.joinToString()}")
                set("error")
                main.post { result.error("vpn_" + e.reason.name.lowercase(), e.reason.name, e.format.map { it.toString() }) }
            } catch (e: Exception) {
                DevLog.add(context, "vpn", "up: ${e.message}")
                set("error")
                main.post { result.error("failed", e.message, null) }
            }
        }
    }

    /** Takes the tunnel down, from [work]. Also from the notification's Turn off ([VpnKeep]). */
    private fun down(context: Context) {
        try {
            val t = tunnel
            if (t != null) backend?.setState(t, Tunnel.State.DOWN, null)
        } catch (e: Exception) {
            DevLog.add(context, "vpn", "down: ${e.message}")
        }
        VpnKeep.stop(context)
        set("off")
    }

    fun turnOff(context: Context) = work.execute { down(context.applicationContext) }

    private fun stats(): Map<String, Long> {
        val t = tunnel ?: return mapOf("rx" to 0L, "tx" to 0L)
        return try {
            val s = backend!!.getStatistics(t)
            mapOf("rx" to s.totalRx(), "tx" to s.totalTx())
        } catch (_: Exception) { mapOf("rx" to 0L, "tx" to 0L) }
    }

    private fun set(next: String) {
        if (state == next) return
        state = next
        main.post { sink?.success(next) }
    }
}

/**
 * Shows the VPN as on, as Android 14 asks of a running VPN, with Turn off: a foreground service with nothing else to
 * do, started as the tunnel goes up and stopped as it goes down ([VpnTunnel]). Of the "system exempted" kind, which
 * Android allows a VPN app; of the "special use" kind where a phone refuses that.
 */
class VpnKeep : Service() {
    companion object {
        private const val CHANNEL = "vpn"
        private const val NOTIFICATION = 7402
        private const val OFF = "com.infamousvague.ghostmessaging.VPN_OFF"

        fun start(context: Context, name: String) {
            try {
                context.startForegroundService(Intent(context, VpnKeep::class.java).putExtra("name", name))
            } catch (e: Exception) {
                DevLog.add(context, "vpn", "the VPN's notification did not start: ${e.message}")
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, VpnKeep::class.java))
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == OFF) {
            VpnTunnel.turnOff(this)
            return START_NOT_STICKY
        }
        val n = notification()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                try {
                    startForeground(NOTIFICATION, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED)
                } catch (e: Exception) {
                    DevLog.add(this, "vpn", "system exempted refused: ${e.message}")
                    startForeground(NOTIFICATION, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
                }
            } else {
                startForeground(NOTIFICATION, n)
            }
        } catch (e: Exception) {
            DevLog.add(this, "vpn", "the VPN's notification was refused: ${e.message}")
            stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun notification(): Notification {
        val nm = getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "VPN", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Shown while Uplink's VPN is on."
                setShowBadge(false)
            })
        }
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE)
        val off = PendingIntent.getService(this, 1, Intent(this, VpnKeep::class.java).setAction(OFF), PendingIntent.FLAG_IMMUTABLE)
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_ghost)
            .setContentTitle("VPN on")
            .setContentText("Your traffic goes through an Uplink relay.")
            .setOngoing(true)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setContentIntent(open)
            .addAction(Notification.Action.Builder(null, "Turn off", off).build())
            .build()
    }
}
