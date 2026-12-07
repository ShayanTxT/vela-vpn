package dev.velavpn.vela_vpn

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import io.flutter.plugin.common.EventChannel
import io.nekohasekai.libbox.CommandClient
import io.nekohasekai.libbox.CommandClientHandler
import io.nekohasekai.libbox.CommandClientOptions
import io.nekohasekai.libbox.CommandServer
import io.nekohasekai.libbox.CommandServerHandler
import io.nekohasekai.libbox.ConnectionEvents
import io.nekohasekai.libbox.Libbox
import io.nekohasekai.libbox.LogIterator
import io.nekohasekai.libbox.OutboundGroupItemIterator
import io.nekohasekai.libbox.OutboundGroupIterator
import io.nekohasekai.libbox.OverrideOptions
import io.nekohasekai.libbox.SetupOptions
import io.nekohasekai.libbox.StatusMessage
import io.nekohasekai.libbox.StringIterator
import io.nekohasekai.libbox.SystemProxyStatus
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.ServerSocket
import java.net.URL
import java.net.URLEncoder
import java.util.UUID
import java.util.concurrent.Callable
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors

data class SavedLaunchState(
    val configJson: String,
    val profileName: String,
    val clashPort: Int,
)

object VelaVpnBridge {
    private const val PREFS_NAME = "vela_vpn_native"
    private const val KEY_CONFIG = "last_config"
    private const val KEY_PROFILE_NAME = "last_profile_name"
    private const val KEY_CLASH_PORT = "last_clash_port"
    private const val KEY_BOOT_AUTO = "boot_auto_connect"

    @Volatile
    var telemetrySink: EventChannel.EventSink? = null

    @Volatile
    var logSink: EventChannel.EventSink? = null

    @Volatile
    var activeService: VelaVpnService? = null

    @Volatile
    private var libboxInitialized = false

    @Volatile
    var currentStatus: Map<String, Any?> = mapOf(
        "state" to "disconnected",
        "mode" to "tun",
        "upBps" to 0L,
        "downBps" to 0L,
        "uploadTotal" to 0L,
        "downloadTotal" to 0L,
        "uptimeSeconds" to 0L,
        "singBoxVersion" to runCatching { Libbox.version() }.getOrDefault(""),
    )

    @Volatile
    var clashPort: Int = 19090

    val recentLogs = CopyOnWriteArrayList<String>()

    fun ensureLibboxSetup(context: Context) {
        if (libboxInitialized) return
        synchronized(VelaVpnBridge::class.java) {
            if (libboxInitialized) return
            val opts = SetupOptions().apply {
                basePath = context.filesDir.absolutePath
                workingPath = context.filesDir.absolutePath
                tempPath = context.cacheDir.absolutePath
                fixAndroidStack = true
                logMaxLines = 300
                debug = false
                crashReportSource = "android"
            }
            Libbox.setup(opts)
            libboxInitialized = true
        }
    }

    fun saveLaunchState(
        context: Context,
        configJson: String,
        profileName: String,
        clashPort: Int,
        bootAutoConnect: Boolean?,
    ) {
        val editor = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit()
            .putString(KEY_CONFIG, configJson)
            .putString(KEY_PROFILE_NAME, profileName)
            .putInt(KEY_CLASH_PORT, clashPort)
        if (bootAutoConnect != null) {
            editor.putBoolean(KEY_BOOT_AUTO, bootAutoConnect)
        }
        editor.apply()
    }

    fun setBootAutoConnect(context: Context, enabled: Boolean) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_BOOT_AUTO, enabled)
            .apply()
    }

    fun isBootAutoStartEnabled(context: Context): Boolean {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean(KEY_BOOT_AUTO, false)
    }

    fun loadLaunchState(context: Context): SavedLaunchState? {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val cfg = prefs.getString(KEY_CONFIG, null)?.trim()
        if (cfg.isNullOrEmpty()) return null
        return SavedLaunchState(
            configJson = cfg,
            profileName = prefs.getString(KEY_PROFILE_NAME, "Vela VPN") ?: "Vela VPN",
            clashPort = prefs.getInt(KEY_CLASH_PORT, 19090),
        )
    }

    fun emitStatus(status: Map<String, Any?>) {
        currentStatus = status
        telemetrySink?.let { sink ->
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                sink.success(status)
            }
        }
    }

    fun emitLog(line: String) {
        if (recentLogs.size >= 350) {
            recentLogs.removeAt(0)
        }
        recentLogs.add(line)
        logSink?.let { sink ->
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                sink.success(line)
            }
        }
    }

    fun queryClashApi(
        method: String,
        path: String,
        port: Int = clashPort,
        secret: String = "",
        readTimeoutMs: Int = 6000,
    ): String {
        val url = URL("http://127.0.0.1:$port$path")
        val conn = (url.openConnection() as HttpURLConnection).apply {
            requestMethod = method
            connectTimeout = 2500
            readTimeout = readTimeoutMs
            if (secret.isNotEmpty()) {
                setRequestProperty("Authorization", "Bearer $secret")
            }
        }
        return try {
            val stream = if (conn.responseCode in 200..299) conn.inputStream else conn.errorStream
            stream?.bufferedReader()?.use { it.readText() } ?: ""
        } finally {
            conn.disconnect()
        }
    }

    fun testDelay(testUrl: String, timeoutMs: Int): Int {
        val encodedUrl = URLEncoder.encode(testUrl, "UTF-8")
        val raw = queryClashApi("GET", "/proxies/proxy/delay?url=$encodedUrl&timeout=$timeoutMs")
        val match = Regex("\"delay\"\\s*:\\s*(\\d+)").find(raw)
        return match?.groupValues?.getOrNull(1)?.toIntOrNull() ?: -1
    }

    /**
     * Boots an isolated headless libbox instance (no TUN inbound and no gRPC socket)
     * to measure real end-to-end HTTP proxy URLTest delays on Android.
     */
    fun pingBatchReal(
        context: Context,
        nodesJson: String,
        testUrl: String,
        timeoutMs: Int,
    ): Map<String, Int> {
        ensureLibboxSetup(context)
        val rawArray = JSONArray(nodesJson)
        val results = mutableMapOf<String, Int>()
        if (rawArray.length() == 0) return results

        data class ValidNode(val id: String, val tag: String, val body: JSONObject, val isEndpoint: Boolean)
        val validNodes = mutableListOf<ValidNode>()

        for (i in 0 until rawArray.length()) {
            val item = rawArray.getJSONObject(i)
            val id = item.getString("id")
            val isEndpoint = item.optBoolean("isEndpoint", false)
            val body = JSONObject(item.getJSONObject("outbound").toString())
            val tag = "probe-$i"
            body.put("tag", tag)

            val checkCfg = buildProbeConfigJson(listOf(Triple(tag, body, isEndpoint)), 0, "")
            val checkErr = runCatching { Libbox.checkConfig(checkCfg) }.exceptionOrNull()
            if (checkErr != null) {
                results[id] = -1
            } else {
                validNodes.add(ValidNode(id, tag, body, isEndpoint))
            }
        }

        if (validNodes.isEmpty()) return results

        val probePort = ServerSocket(0).use { it.localPort }
        val secret = UUID.randomUUID().toString().replace("-", "").take(16)
        val probeConfig = buildProbeConfigJson(
            validNodes.map { Triple(it.tag, it.body, it.isEndpoint) },
            probePort,
            secret,
        )

        val stubHandler = object : CommandServerHandler {
            override fun serviceStop() {}
            override fun serviceReload() {}
            override fun getSystemProxyStatus(): SystemProxyStatus = SystemProxyStatus().apply {
                available = false
                enabled = false
            }
            override fun setSystemProxyEnabled(enabled: Boolean) {}
            override fun triggerNativeCrash() {}
            override fun writeDebugMessage(message: String) {}
            override fun connectSSHAgent(): Int = 0
        }

        val probeServer = CommandServer(
            stubHandler,
            VelaPlatformInterface(context, activeService, tunEnabled = false),
        )
        try {
            val overrideOpts = OverrideOptions().apply { autoRedirect = false }
            probeServer.startOrReloadService(probeConfig, overrideOpts)

            // Wait briefly for Clash API HTTP listener to bind.
            var ready = false
            for (attempt in 0 until 25) {
                val ok = runCatching {
                    val v = queryClashApi("GET", "/version", port = probePort, secret = secret, readTimeoutMs = 500)
                    v.contains("version")
                }.getOrDefault(false)
                if (ok) {
                    ready = true
                    break
                }
                Thread.sleep(80)
            }
            if (!ready) {
                throw IllegalStateException("Android probe Clash API did not become ready")
            }

            val encodedUrl = URLEncoder.encode(testUrl, "UTF-8")
            val pool = Executors.newFixedThreadPool(validNodes.size.coerceAtMost(5))
            try {
                val tasks = validNodes.map { node ->
                    Callable {
                        val ms = runCatching {
                            val resp = queryClashApi(
                                "GET",
                                "/proxies/${node.tag}/delay?url=$encodedUrl&timeout=$timeoutMs",
                                port = probePort,
                                secret = secret,
                                readTimeoutMs = timeoutMs + 1500,
                            )
                            Regex("\"delay\"\\s*:\\s*(\\d+)").find(resp)
                                ?.groupValues?.getOrNull(1)?.toIntOrNull() ?: -1
                        }.getOrDefault(-1)
                        node.id to ms
                    }
                }
                for (future in pool.invokeAll(tasks)) {
                    val (id, ms) = future.get()
                    results[id] = ms
                }
            } finally {
                pool.shutdownNow()
            }
        } finally {
            runCatching { probeServer.closeService() }
            runCatching { probeServer.close() }
        }
        return results
    }

    private fun buildProbeConfigJson(
        items: List<Triple<String, JSONObject, Boolean>>,
        clashPort: Int,
        secret: String,
    ): String {
        val outbounds = JSONArray()
        val endpoints = JSONArray()
        for ((_, body, isEndpoint) in items) {
            if (isEndpoint) endpoints.put(body) else outbounds.put(body)
        }
        outbounds.put(JSONObject().put("type", "direct").put("tag", "direct"))

        val root = JSONObject()
        root.put("log", JSONObject().put("level", "error"))
        root.put(
            "dns",
            JSONObject().put(
                "servers",
                JSONArray().put(
                    JSONObject()
                        .put("type", "udp")
                        .put("tag", "direct-dns")
                        .put("server", "8.8.8.8"),
                ),
            ),
        )
        root.put("outbounds", outbounds)
        if (endpoints.length() > 0) root.put("endpoints", endpoints)
        root.put(
            "route",
            JSONObject()
                .put("default_domain_resolver", "direct-dns")
                .put("final", "direct"),
        )
        if (clashPort > 0) {
            val clashApi = JSONObject()
                .put("external_controller", "127.0.0.1:$clashPort")
            if (secret.isNotEmpty()) clashApi.put("secret", secret)
            root.put("experimental", JSONObject().put("clash_api", clashApi))
        }
        return root.toString()
    }
}

class VelaVpnService : VpnService(), CommandServerHandler, CommandClientHandler {

    companion object {
        const val ACTION_START = "dev.velavpn.vela_vpn.START"
        const val ACTION_STOP = "dev.velavpn.vela_vpn.STOP"
        const val EXTRA_CONFIG = "config"
        const val EXTRA_PROFILE_NAME = "profileName"
        const val EXTRA_CLASH_PORT = "clashPort"

        private const val CHANNEL_ID = "vela_vpn_channel"
        private const val NOTIFICATION_ID = 7071
    }

    private val executor = Executors.newSingleThreadExecutor()
    private var commandServer: CommandServer? = null
    private var commandClient: CommandClient? = null
    private var tunFd: ParcelFileDescriptor? = null
    private var startedAtMs: Long = 0L
    private var activeProfileName: String = "Vela VPN"
    private var activeConfigJson: String? = null

    override fun onCreate() {
        super.onCreate()
        VelaVpnBridge.activeService = this
        ensureNotificationChannel()
        VelaVpnBridge.ensureLibboxSetup(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                executor.execute { stopInternal() }
                return START_NOT_STICKY
            }

            ACTION_START -> {
                val config = intent.getStringExtra(EXTRA_CONFIG) ?: return START_NOT_STICKY
                activeConfigJson = config
                activeProfileName = intent.getStringExtra(EXTRA_PROFILE_NAME) ?: "Vela VPN"
                VelaVpnBridge.clashPort = intent.getIntExtra(EXTRA_CLASH_PORT, 19090)

                startForeground(NOTIFICATION_ID, buildNotification("Connecting...", ""))
                VelaVpnBridge.emitStatus(
                    VelaVpnBridge.currentStatus + mapOf("state" to "connecting"),
                )

                executor.execute { startInternal(config) }
                return START_STICKY
            }
        }
        return START_NOT_STICKY
    }

    private fun startInternal(configJson: String) {
        try {
            if (commandServer == null) {
                val server = CommandServer(
                    this,
                    VelaPlatformInterface(this, this, tunEnabled = true),
                )
                server.start()
                commandServer = server
            }

            val overrideOpts = OverrideOptions().apply {
                autoRedirect = false
            }
            commandServer?.startOrReloadService(configJson, overrideOpts)
            startedAtMs = System.currentTimeMillis()

            startCommandClient()
            VelaVpnBridge.emitStatus(
                mapOf(
                    "state" to "connected",
                    "mode" to "tun",
                    "upBps" to 0L,
                    "downBps" to 0L,
                    "uploadTotal" to 0L,
                    "downloadTotal" to 0L,
                    "uptimeSeconds" to 0L,
                    "singBoxVersion" to runCatching { Libbox.version() }.getOrDefault(""),
                ),
            )
            updateNotification("Connected", activeProfileName)
            VelaVpnBridge.emitLog("Connected ($activeProfileName)")
        } catch (e: Exception) {
            val msg = e.message ?: e.toString()
            VelaVpnBridge.emitLog("Error: $msg")
            VelaVpnBridge.emitStatus(
                mapOf(
                    "state" to "error",
                    "mode" to "tun",
                    "lastError" to msg,
                ),
            )
            stopInternal(keepErrorState = true)
        }
    }

    private fun startCommandClient() {
        try {
            commandClient?.disconnect()
        } catch (_: Exception) {
        }
        val opts = CommandClientOptions().apply {
            addCommand(Libbox.CommandStatus)
            addCommand(Libbox.CommandLog)
            statusInterval = 1000L * 1000L * 1000L
        }
        val client = Libbox.newCommandClient(this, opts)
        commandClient = client
        try {
            client.connect()
        } catch (_: Exception) {
        }
    }

    private fun stopInternal(keepErrorState: Boolean = false) {
        try {
            commandClient?.disconnect()
        } catch (_: Exception) {
        }
        commandClient = null

        try {
            commandServer?.closeService()
        } catch (_: Exception) {
        }
        try {
            commandServer?.close()
        } catch (_: Exception) {
        }
        commandServer = null

        try {
            tunFd?.close()
        } catch (_: Exception) {
        }
        tunFd = null

        if (!keepErrorState) {
            VelaVpnBridge.emitStatus(
                mapOf(
                    "state" to "disconnected",
                    "mode" to "tun",
                    "upBps" to 0L,
                    "downBps" to 0L,
                    "uploadTotal" to 0L,
                    "downloadTotal" to 0L,
                    "uptimeSeconds" to 0L,
                    "singBoxVersion" to runCatching { Libbox.version() }.getOrDefault(""),
                ),
            )
        }
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    fun attachTunFd(pfd: ParcelFileDescriptor) {
        try {
            tunFd?.close()
        } catch (_: Exception) {
        }
        tunFd = pfd
    }

    override fun onDestroy() {
        if (VelaVpnBridge.activeService === this) {
            VelaVpnBridge.activeService = null
        }
        stopInternal()
        executor.shutdownNow()
        super.onDestroy()
    }

    override fun onRevoke() {
        executor.execute { stopInternal() }
        super.onRevoke()
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Vela VPN Connection",
                NotificationManager.IMPORTANCE_LOW,
            )
            nm.createNotificationChannel(channel)
        }
    }

    private fun updateNotification(title: String, content: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(NOTIFICATION_ID, buildNotification(title, content))
    }

    private fun buildNotification(statusText: String, detailText: String): Notification {
        val openIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val stopIntent = PendingIntent.getService(
            this,
            1,
            Intent(this, VelaVpnService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setContentTitle("Vela VPN • $statusText")
            .setContentText(detailText)
            .setSmallIcon(android.R.drawable.ic_lock_lock)
            .setOngoing(true)
            .setContentIntent(openIntent)
            .addAction(
                Notification.Action.Builder(
                    null,
                    "Disconnect",
                    stopIntent,
                ).build(),
            )
            .build()
    }

    // CommandServerHandler
    override fun serviceStop() {
        stopInternal()
    }

    override fun serviceReload() {
        val cfg = activeConfigJson ?: VelaVpnBridge.loadLaunchState(this)?.configJson ?: return
        executor.execute {
            runCatching {
                val opts = OverrideOptions().apply { autoRedirect = false }
                commandServer?.startOrReloadService(cfg, opts)
                VelaVpnBridge.emitLog("Reloaded sing-box service")
            }.onFailure {
                VelaVpnBridge.emitLog("Reload failed: ${it.message}")
            }
        }
    }

    override fun getSystemProxyStatus(): SystemProxyStatus {
        return SystemProxyStatus().apply {
            available = false
            enabled = false
        }
    }

    override fun setSystemProxyEnabled(enabled: Boolean) {}
    override fun triggerNativeCrash() {}
    override fun writeDebugMessage(message: String) {
        VelaVpnBridge.emitLog(message)
    }

    override fun connectSSHAgent(): Int = 0

    // CommandClientHandler
    override fun connected() {}
    override fun disconnected(message: String) {
        if (message.isNotEmpty()) {
            VelaVpnBridge.emitLog("Client disconnected: $message")
        }
    }

    override fun setDefaultLogLevel(level: Int) {}
    override fun clearLogs() {
        VelaVpnBridge.recentLogs.clear()
    }

    override fun writeLogs(messageList: LogIterator) {
        while (messageList.hasNext()) {
            val entry = messageList.next()
            VelaVpnBridge.emitLog(entry.message)
        }
    }

    override fun writeStatus(message: StatusMessage) {
        val uptimeSec = if (startedAtMs > 0L) (System.currentTimeMillis() - startedAtMs) / 1000L else 0L
        val up = if (message.trafficAvailable) message.uplink else 0L
        val down = if (message.trafficAvailable) message.downlink else 0L
        VelaVpnBridge.emitStatus(
            mapOf(
                "state" to "connected",
                "mode" to "tun",
                "upBps" to up,
                "downBps" to down,
                "uploadTotal" to message.uplinkTotal,
                "downloadTotal" to message.downlinkTotal,
                "uptimeSeconds" to uptimeSec,
                "singBoxVersion" to runCatching { Libbox.version() }.getOrDefault(""),
            ),
        )
        updateNotification(activeProfileName, "↓ ${formatRate(down)}  ↑ ${formatRate(up)}")
    }

    override fun writeGroups(message: OutboundGroupIterator) {}
    override fun writeOutbounds(message: OutboundGroupItemIterator) {}
    override fun initializeClashMode(modeList: StringIterator, currentMode: String) {}
    override fun updateClashMode(newMode: String) {}
    override fun writeConnectionEvents(events: ConnectionEvents) {}

    private fun formatRate(bps: Long): String {
        if (bps <= 0L) return "0 B/s"
        val kb = bps / 1024.0
        if (kb < 1024.0) return String.format("%.1f KB/s", kb)
        return String.format("%.1f MB/s", kb / 1024.0)
    }
}
