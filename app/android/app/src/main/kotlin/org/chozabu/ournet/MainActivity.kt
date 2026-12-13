package org.chozabu.ournet

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import androidx.core.content.pm.ShortcutManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private var folders: FolderAccess? = null
    private var channel: MethodChannel? = null
    // "Pixel 8 Pro", "Blackview BV8800": the maker is left out where the
    // model already names it, or is Google's own Pixel line.
    private fun deviceModel(): String {
        val maker = android.os.Build.MANUFACTURER.orEmpty().replaceFirstChar { it.uppercase() }
        val model = android.os.Build.MODEL.orEmpty()
        return if (maker.isEmpty() || maker == "Google" || model.startsWith(maker, ignoreCase = true)) model
        else "$maker $model"
    }

    // For relaying for friends: plugged in, battery or data saver on, and
    // a metered network (docs/FRIEND_RELAY.md).
    private fun powerState(): Map<String, Boolean> {
        val power = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
        val net = getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
        val battery = registerReceiver(null, android.content.IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val plugged = (battery?.getIntExtra(android.os.BatteryManager.EXTRA_PLUGGED, 0) ?: 0) != 0
        val dataSaver = net.restrictBackgroundStatus ==
            android.net.ConnectivityManager.RESTRICT_BACKGROUND_STATUS_ENABLED
        return mapOf(
            "mains" to plugged,
            "saver" to (power.isPowerSaveMode || dataSaver),
            "metered" to net.isActiveNetworkMetered,
        )
    }

    // Many Wi-Fi drivers drop broadcast packets unless an app holds this, so
    // an open Add device screen would never hear a new device's probe.
    private var multicast: android.net.wifi.WifiManager.MulticastLock? = null
    private fun lanDiscovery(on: Boolean) {
        if (on && multicast == null) {
            val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as? android.net.wifi.WifiManager
            multicast = wifi?.createMulticastLock("ournet-discovery")?.apply {
                setReferenceCounted(false)
                runCatching { acquire() }
            }
        } else if (!on) {
            multicast?.let { if (it.isHeld) it.release() }
            multicast = null
        }
    }

    // The primary clip's first image, copied to the cache so Dart reads a file
    // rather than receiving the bytes over the channel. Null when it has none.
    private fun clipboardImage(): String? {
        val manager = getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
        val item = manager.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0) ?: return null
        val uri = item.uri ?: return null
        if (contentResolver.getType(uri)?.startsWith("image/") != true) return null
        val out = File(cacheDir, "clip-${UUID.randomUUID()}")
        try {
            val input = contentResolver.openInputStream(uri) ?: return null
            input.use { source ->
                out.outputStream().use { sink ->
                    val buffer = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        val n = source.read(buffer)
                        if (n < 0) break
                        total += n
                        if (total > 8L * 1024 * 1024) throw IllegalStateException("Clipboard image limit is 8 MiB")
                        sink.write(buffer, 0, n)
                    }
                }
            }
            return out.path
        } catch (e: Throwable) {
            out.delete()
            throw e
        }
    }

    private val queueDir get() = File(filesDir, "share-inbox").apply { mkdirs() }

    // Android may recreate the activity for configuration changes we do not
    // declare (e.g. resource/overlay updates right after install). A new engine
    // would run main() a second time while the first is still opening the
    // identity, and concurrent flutter_secure_storage workers delete each
    // other's keystore keys. Hand the running engine to the new activity.
    // While OurNet stays connected, the engine outlives every activity (see
    // ConnectionService), and each new activity attaches to it.
    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        val cache = FlutterEngineCache.getInstance()
        return cache.get(RELAUNCH_ENGINE)?.also { cache.remove(RELAUNCH_ENGINE) }
            ?: cache.get(ConnectionService.ENGINE)
    }

    override fun shouldDestroyEngineWithHost() =
        !isChangingConfigurations && !ConnectionService.enabled(this)

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        // Before the window shows, so a ringing call opened by its
        // full-screen intent appears over the lock screen.
        CallScreen.attach(this)
        IncomingCall.opened(applicationContext, intent)
        super.onCreate(savedInstanceState)
    }

    override fun onDestroy() {
        CallScreen.detach(this)
        folders?.close()
        lanDiscovery(false)
        val cache = FlutterEngineCache.getInstance()
        if (isChangingConfigurations) flutterEngine?.let { cache.put(RELAUNCH_ENGINE, it) }
        else if (shouldDestroyEngineWithHost() && cache.get(ConnectionService.ENGINE) === flutterEngine) {
            cache.remove(ConnectionService.ENGINE)
        }
        super.onDestroy()
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        ConnectionService.attach(applicationContext, engine)
        PushWake.attach(applicationContext, engine)
        DeviceLocation.attach(applicationContext, engine)
        if (ConnectionService.enabled(this)) {
            FlutterEngineCache.getInstance().put(ConnectionService.ENGINE, engine)
        }
        folders = FolderAccess(this, MethodChannel(engine.dartExecutor.binaryMessenger, "ournet/folders"))
        WidgetStore.attach(applicationContext, MethodChannel(engine.dartExecutor.binaryMessenger, "ournet/widgets"))
        WidgetStore.receiveLaunch(applicationContext, intent)
        SystemSpeech.attach(applicationContext, MethodChannel(engine.dartExecutor.binaryMessenger, "ournet/speech"))
        FriendVpn.attach(this, MethodChannel(engine.dartExecutor.binaryMessenger, "ournet/vpn"))
        DesktopDecoder.attach(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "ournet/clipboard").setMethodCallHandler { call, result ->
            if (call.method != "image") result.notImplemented()
            else worker.execute {
                val outcome = runCatching { clipboardImage() }
                runOnUiThread {
                    outcome.onSuccess { result.success(it) }
                        .onFailure { result.error("clipboard", it.message, null) }
                }
            }
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "ournet/device").setMethodCallHandler { call, result ->
            when (call.method) {
                "model" -> result.success(deviceModel())
                "power" -> result.success(powerState())
                "lanDiscovery" -> {
                    lanDiscovery(call.arguments == true)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "ournet/share")
        channel!!.setMethodCallHandler { call, result ->
            when (call.method) {
                "pending" -> worker.execute {
                    val pending = queueDir.listFiles()?.filter { it.extension == "json" }?.map {
                        val json = JSONObject(it.readText())
                        mapOf("id" to json.getString("id"), "text" to json.optString("text"),
                            "files" to (0 until json.getJSONArray("files").length()).map { i ->
                                val file = json.getJSONArray("files").getJSONObject(i)
                                mapOf("path" to file.getString("path"), "name" to file.getString("name"))
                            }, "error" to json.optString("error"),
                            "destination" to json.optString("destination"),
                            "shortcut" to json.optString("shortcut"))
                    } ?: emptyList()
                    runOnUiThread { result.success(pending) }
                }
                "ack" -> {
                    val id = call.argument<String>("id") ?: ""
                    if (!Regex("^[a-f0-9-]{36}$").matches(id)) { result.error("id", "Invalid share ID", null) }
                    else worker.execute {
                        File(queueDir, "$id.json").delete()
                        File(queueDir, id).deleteRecursively()
                        runOnUiThread { result.success(null) }
                    }
                }
                else -> result.notImplemented()
            }
        }
        ShareShortcuts.attach(applicationContext,
            MethodChannel(engine.dartExecutor.binaryMessenger, "ournet/shortcuts"), worker)
        receive(intent)
    }
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (folders?.activityResult(requestCode, resultCode, data) == true) return
        if (FriendVpn.activityResult(requestCode, resultCode)) return
        super.onActivityResult(requestCode, resultCode, data)
    }
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        IncomingCall.opened(applicationContext, intent)
        WidgetStore.receiveLaunch(applicationContext, intent)
        receive(intent)
    }
    // Shares wait in queueDir for the Dart side (ShareInbox), which decides
    // where they go: "OurNet → Notes" (the ShareToNotes alias) goes straight
    // to Notes, a conversation picked in the share sheet (Direct Share) to
    // that chat, anything else to its "Share to…" sheet. A conversation
    // shortcut tapped in the launcher queues an empty share that opens it.
    @Suppress("DEPRECATION")
    private fun receive(intent: Intent?) {
        if (intent == null) return
        val action = intent.action
        if (action == ShareShortcuts.OPEN_CHAT) {
            val chat = intent.getStringExtra(ShareShortcuts.EXTRA_CHAT) ?: return
            intent.action = Intent.ACTION_MAIN
            worker.execute {
                enqueue(JSONObject().put("id", UUID.randomUUID().toString()).put("text", "")
                    .put("files", JSONArray()).put("destination", "open").put("shortcut", chat))
            }
            return
        }
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return
        val share = Intent(intent)
        intent.action = Intent.ACTION_MAIN
        val toNotes = share.component?.className?.endsWith(".ShareToNotes") == true
        val shortcut = share.getStringExtra(ShortcutManagerCompat.EXTRA_SHORTCUT_ID) ?: ""
        worker.execute {
            val id = UUID.randomUUID().toString()
            val folder = File(queueDir, id).apply { mkdirs() }
            val json = JSONObject().put("id", id).put("text", share.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() ?: "")
                .put("destination", if (toNotes) "notes" else "")
                .put("shortcut", if (toNotes) "" else shortcut)
            val files = JSONArray()
            try {
                val uris = if (share.action == Intent.ACTION_SEND_MULTIPLE)
                    share.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM) ?: arrayListOf()
                else listOfNotNull(share.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
                require(uris.size <= 32) { "Share up to 32 files at a time" }
                for ((i, uri) in uris.withIndex()) {
                    require(uri.scheme == "content") { "Only content-provider files can be shared" }
                    var name = "Shared file"
                    contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                        if (it.moveToFirst()) name = it.getString(0) ?: name
                    }
                    name = name.replace(Regex("[/\\\\\\x00-\\x1f]"), "_").take(255)
                    val target = File(folder, "$i.bin")
                    contentResolver.openInputStream(uri).use { input ->
                        requireNotNull(input) { "Cannot read shared file" }
                        target.outputStream().use { output ->
                            val buffer = ByteArray(131072)
                            var total = 0L
                            var checked = 0L
                            while (true) {
                                val count = input.read(buffer)
                                if (count < 0) break
                                // No size limit: stop only when the disk is nearly full.
                                if (total >= checked) {
                                    require(folder.usableSpace > 64L * 1024 * 1024) {
                                        "Not enough free space on this phone to import the shared file"
                                    }
                                    checked = total + 8L * 1024 * 1024
                                }
                                total += count
                                output.write(buffer, 0, count)
                            }
                        }
                    }
                    files.put(JSONObject().put("path", target.absolutePath).put("name", name))
                }
            } catch (e: Exception) { json.put("error", e.message ?: "Unable to import share") }
            json.put("files", files)
            enqueue(json)
        }
    }

    // On the worker: writes a share's record atomically and tells Dart.
    private fun enqueue(json: JSONObject) {
        val id = json.getString("id")
        val temp = File(queueDir, "$id.tmp")
        temp.writeText(json.toString())
        temp.renameTo(File(queueDir, "$id.json"))
        runOnUiThread { channel?.invokeMethod("changed", null) }
    }

    private companion object {
        const val RELAUNCH_ENGINE = "ournet-relaunch"
    }
}
