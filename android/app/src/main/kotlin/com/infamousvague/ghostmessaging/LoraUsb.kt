package com.infamousvague.ghostmessaging

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * The LoRa route's link to a Meshtastic board plugged into this phone by USB (lib/net/lora/mesh_link_usb.dart,
 * docs/LORA.md). Dart does everything with the board's frames. This only opens the board's USB serial bridge, sets it to
 * 115200 8N1, and passes bytes both ways: `ghost_messaging/lora_usb` (`list`, `open`, `write`, `close`) and the bytes
 * the board writes on `ghost_messaging/lora_usb/bytes`.
 *
 * Heltec's V2 and V3 boards have a Silicon Labs CP2102 bridge (10c4:ea60), driven here with its vendor requests, as
 * Linux's cp210x driver does. DTR and RTS stay low, so the board's reset circuit leaves it running. Android asks the
 * person once whether Uplink may use the board.
 */
object LoraUsb {
    private const val ACTION_PERMISSION = "com.infamousvague.ghostmessaging.LORA_USB_PERMISSION"
    private const val SILABS = 0x10C4
    private val CP210X = setOf(0xEA60, 0xEA70, 0xEA71)
    private const val REQ_OUT = 0x41
    private const val IFC_ENABLE = 0x00
    private const val SET_LINE_CTL = 0x03
    private const val SET_MHS = 0x07
    private const val SET_BAUDRATE = 0x1E

    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null

    /** Told "attached" or "detached" as a board is plugged in or taken out; one plugged in before Dart listened waits. */
    private var plugSink: EventChannel.EventSink? = null
    private var pendingPlug: String? = null
    private var plugReceiver: BroadcastReceiver? = null
    private var connection: UsbDeviceConnection? = null
    private var iface: UsbInterface? = null
    private var outEp: UsbEndpoint? = null
    private var reader: Thread? = null
    @Volatile private var reading = false

    fun register(context: Context, messenger: BinaryMessenger) {
        val app = context.applicationContext
        MethodChannel(messenger, "ghost_messaging/lora_usb").setMethodCallHandler { call, result ->
            when (call.method) {
                "list" -> result.success(boards(app).map { mapOf("name" to it.deviceName, "label" to label(it)) })
                "open" -> open(app, result)
                "write" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes == null) result.error("args", "no bytes", null) else result.success(write(bytes))
                }
                "close" -> { close(); result.success(true) }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "ghost_messaging/lora_usb/bytes").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) { sink = events }
            override fun onCancel(arguments: Any?) { sink = null }
        })
        EventChannel(messenger, "ghost_messaging/lora_usb/plugged").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                plugSink = events
                pendingPlug?.let { events.success(it) }
                pendingPlug = null
            }
            override fun onCancel(arguments: Any?) { plugSink = null }
        })
        // While the app runs: a board plugged in or taken out is told to Dart at once.
        if (plugReceiver == null) {
            val r = object : BroadcastReceiver() {
                override fun onReceive(c: Context, intent: Intent) { notice(intent) }
            }
            val filter = IntentFilter().apply {
                addAction(UsbManager.ACTION_USB_DEVICE_ATTACHED)
                addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
            }
            if (Build.VERSION.SDK_INT >= 33) app.registerReceiver(r, filter, Context.RECEIVER_EXPORTED) else app.registerReceiver(r, filter)
            plugReceiver = r
        }
    }

    /**
     * A board plugged in or taken out, from the system's broadcast or from the intent that opened the app for it (the
     * manifest's USB_DEVICE_ATTACHED filter, res/xml/lora_usb_boards.xml). Anything else is passed over.
     */
    fun notice(intent: Intent?) {
        val what = when (intent?.action) {
            UsbManager.ACTION_USB_DEVICE_ATTACHED -> "attached"
            UsbManager.ACTION_USB_DEVICE_DETACHED -> "detached"
            else -> return
        }
        @Suppress("DEPRECATION")
        val device: UsbDevice? = if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java) else intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
        if (device == null || device.vendorId != SILABS || device.productId !in CP210X) return
        main.post {
            val s = plugSink
            if (s != null) s.success(what) else pendingPlug = what
        }
    }

    private fun manager(context: Context) = context.getSystemService(Context.USB_SERVICE) as UsbManager

    /** The boards plugged in now that this can drive. */
    private fun boards(context: Context): List<UsbDevice> =
        manager(context).deviceList.values.filter { it.vendorId == SILABS && it.productId in CP210X }

    private fun label(d: UsbDevice): String = listOfNotNull(d.manufacturerName, d.productName).joinToString(" ").ifEmpty { d.deviceName }

    /** Opens the first board, asking the person's leave first where Android hasn't given it. True once it is open. */
    private fun open(context: Context, result: MethodChannel.Result) {
        val device = boards(context).firstOrNull()
        if (device == null) { result.error("none", "No LoRa board is plugged in", null); return }
        val usb = manager(context)
        if (usb.hasPermission(device)) { finishOpen(usb, device, result); return }
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(c: Context, intent: Intent) {
                try { c.unregisterReceiver(this) } catch (_: Exception) {}
                if (intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false) && usb.hasPermission(device)) finishOpen(usb, device, result)
                else result.error("denied", "Uplink was not allowed to use the LoRa board", null)
            }
        }
        val filter = IntentFilter(ACTION_PERMISSION)
        if (Build.VERSION.SDK_INT >= 33) context.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        else context.registerReceiver(receiver, filter)
        val flags = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
        val asked = PendingIntent.getBroadcast(context, 0, Intent(ACTION_PERMISSION).setPackage(context.packageName), flags)
        usb.requestPermission(device, asked)
    }

    @Synchronized
    private fun finishOpen(usb: UsbManager, device: UsbDevice, result: MethodChannel.Result) {
        close()
        val conn = usb.openDevice(device)
        if (conn == null) { result.error("open", "The LoRa board could not be opened", null); return }
        val itf = device.getInterface(0)
        if (!conn.claimInterface(itf, true)) { conn.close(); result.error("open", "The LoRa board is in use", null); return }
        var inEp: UsbEndpoint? = null
        var out: UsbEndpoint? = null
        for (i in 0 until itf.endpointCount) {
            val ep = itf.getEndpoint(i)
            if (ep.type != UsbConstants.USB_ENDPOINT_XFER_BULK) continue
            if (ep.direction == UsbConstants.USB_DIR_IN) inEp = ep else out = ep
        }
        if (inEp == null || out == null) { conn.close(); result.error("open", "The LoRa board's USB bridge is not one this knows", null); return }
        val index = itf.id
        val baud = 115200
        val ok = conn.controlTransfer(REQ_OUT, IFC_ENABLE, 0x0001, index, null, 0, 1000) >= 0 &&
            conn.controlTransfer(REQ_OUT, SET_BAUDRATE, 0, index, byteArrayOf(baud.toByte(), (baud shr 8).toByte(), (baud shr 16).toByte(), (baud shr 24).toByte()), 4, 1000) >= 0 &&
            conn.controlTransfer(REQ_OUT, SET_LINE_CTL, 0x0800, index, null, 0, 1000) >= 0 &&
            // Write both DTR and RTS, both low: the board's auto-reset circuit holds it in reset or in its bootloader otherwise.
            conn.controlTransfer(REQ_OUT, SET_MHS, 0x0300, index, null, 0, 1000) >= 0
        if (!ok) { conn.close(); result.error("open", "The LoRa board's USB bridge could not be set up", null); return }
        connection = conn
        iface = itf
        outEp = out
        reading = true
        val input = inEp
        reader = Thread({
            val buf = ByteArray(maxOf(64, input.maxPacketSize))
            while (reading) {
                val n = conn.bulkTransfer(input, buf, buf.size, 250)
                if (n > 0) {
                    val got = buf.copyOf(n)
                    main.post { sink?.success(got) }
                } else if (n < 0 && !stillThere(usb, device)) {
                    main.post { sink?.endOfStream() }
                    break
                }
            }
        }, "lora-usb").also { it.isDaemon = true; it.start() }
        result.success(true)
    }

    private fun stillThere(usb: UsbManager, device: UsbDevice) = usb.deviceList.values.any { it.deviceName == device.deviceName }

    @Synchronized
    private fun write(bytes: ByteArray): Boolean {
        val conn = connection ?: return false
        val ep = outEp ?: return false
        var at = 0
        while (at < bytes.size) {
            val chunk = bytes.copyOfRange(at, minOf(bytes.size, at + ep.maxPacketSize.coerceAtLeast(64)))
            val n = conn.bulkTransfer(ep, chunk, chunk.size, 1000)
            if (n <= 0) return false
            at += n
        }
        return true
    }

    @Synchronized
    private fun close() {
        reading = false
        reader?.join(500)
        reader = null
        iface?.let { connection?.releaseInterface(it) }
        connection?.close()
        connection = null
        iface = null
        outEp = null
    }
}
