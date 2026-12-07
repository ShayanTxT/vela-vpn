package dev.velavpn.vela_vpn

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.net.VpnService
import android.os.Build
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "dev.velavpn.vela_vpn/vpn"
        private const val TELEMETRY_CHANNEL = "dev.velavpn.vela_vpn/telemetry"
        private const val LOGS_CHANNEL = "dev.velavpn.vela_vpn/logs"
        private const val VPN_PERMISSION_REQ = 4201
        private const val NOTIF_PERMISSION_REQ = 4202
    }

    private val bgExecutor = Executors.newCachedThreadPool()
    private var pendingStartArgs: Map<String, Any?>? = null
    private var pendingStartResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, TELEMETRY_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    VelaVpnBridge.telemetrySink = events
                    events?.success(VelaVpnBridge.currentStatus)
                }

                override fun onCancel(arguments: Any?) {
                    VelaVpnBridge.telemetrySink = null
                }
            },
        )

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, LOGS_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    VelaVpnBridge.logSink = events
                }

                override fun onCancel(arguments: Any?) {
                    VelaVpnBridge.logSink = null
                }
            },
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getStatus" -> result.success(VelaVpnBridge.currentStatus)

                "startVpn" -> {
                    val args = call.arguments as? Map<String, Any?>
                    if (args == null) {
                        result.error("INVALID_ARGS", "Missing arguments", null)
                        return@setMethodCallHandler
                    }
                    VelaVpnBridge.saveLaunchState(
                        this,
                        args["config"] as? String ?: "",
                        args["profileName"] as? String ?: "Vela VPN",
                        (args["clashPort"] as? Number)?.toInt() ?: 19090,
                        args["bootAutoConnect"] as? Boolean,
                    )
                    requestNotifPermissionIfNeeded()
                    val prepareIntent = VpnService.prepare(this)
                    if (prepareIntent != null) {
                        pendingStartArgs = args
                        pendingStartResult = result
                        @Suppress("DEPRECATION")
                        startActivityForResult(prepareIntent, VPN_PERMISSION_REQ)
                    } else {
                        launchVpnService(args)
                        result.success(null)
                    }
                }

                "stopVpn" -> {
                    val stopIntent = Intent(this, VelaVpnService::class.java).apply {
                        action = VelaVpnService.ACTION_STOP
                    }
                    startService(stopIntent)
                    result.success(null)
                }

                "setBootAutoConnect" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    VelaVpnBridge.setBootAutoConnect(this, enabled)
                    result.success(null)
                }

                "pingBatchReal" -> {
                    val nodesJson = call.argument<String>("nodesJson") ?: "[]"
                    val testUrl = call.argument<String>("testUrl") ?: "https://www.gstatic.com/generate_204"
                    val timeoutMs = call.argument<Int>("timeoutMs") ?: 4500
                    bgExecutor.execute {
                        val map = runCatching {
                            VelaVpnBridge.pingBatchReal(this, nodesJson, testUrl, timeoutMs)
                        }.getOrDefault(emptyMap())
                        runOnUiThread { result.success(map) }
                    }
                }

                "getInstalledApps" -> {
                    bgExecutor.execute {
                        val apps = loadInstalledApps()
                        runOnUiThread { result.success(apps) }
                    }
                }

                "getConnections" -> {
                    bgExecutor.execute {
                        val raw = runCatching {
                            VelaVpnBridge.queryClashApi("GET", "/connections")
                        }.getOrDefault("")
                        runOnUiThread { result.success(raw) }
                    }
                }

                "closeAllConnections" -> {
                    bgExecutor.execute {
                        runCatching {
                            VelaVpnBridge.queryClashApi("DELETE", "/connections")
                        }
                        runOnUiThread { result.success(null) }
                    }
                }

                "testDelay" -> {
                    val url = call.argument<String>("url") ?: "https://www.gstatic.com/generate_204"
                    val timeoutMs = call.argument<Int>("timeoutMs") ?: 5000
                    bgExecutor.execute {
                        val delay = runCatching {
                            VelaVpnBridge.testDelay(url, timeoutMs)
                        }.getOrDefault(-1)
                        runOnUiThread { result.success(delay) }
                    }
                }

                "getLogs" -> result.success(VelaVpnBridge.recentLogs.toList())

                "clearLogs" -> {
                    VelaVpnBridge.recentLogs.clear()
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun loadInstalledApps(): List<Map<String, Any>> {
        val pm = packageManager
        val list = pm.getInstalledApplications(PackageManager.GET_META_DATA)
        return list
            .filter { it.packageName != packageName }
            .map { info ->
                val isSystem = (info.flags and ApplicationInfo.FLAG_SYSTEM) != 0
                val label = runCatching { pm.getApplicationLabel(info).toString() }
                    .getOrDefault(info.packageName)
                val iconB64 = runCatching { encodeAppIconBase64(pm.getApplicationIcon(info)) }
                    .getOrNull()
                buildMap<String, Any> {
                    put("packageName", info.packageName)
                    put("appName", label)
                    put("isSystem", isSystem)
                    if (iconB64 != null) put("iconBase64", iconB64)
                }
            }
            .sortedWith(
                compareBy<Map<String, Any>> { it["isSystem"] as Boolean }
                    .thenBy { (it["appName"] as String).lowercase() },
            )
    }

    private fun encodeAppIconBase64(drawable: android.graphics.drawable.Drawable): String {
        val size = 48
        val bitmap = if (drawable is BitmapDrawable && drawable.bitmap != null) {
            Bitmap.createScaledBitmap(drawable.bitmap, size, size, true)
        } else {
            val b = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(b)
            drawable.setBounds(0, 0, size, size)
            drawable.draw(canvas)
            b
        }
        val stream = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 85, stream)
        return Base64.encodeToString(stream.toByteArray(), Base64.NO_WRAP)
    }

    private fun requestNotifPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIF_PERMISSION_REQ)
            }
        }
    }

    private fun launchVpnService(args: Map<String, Any?>) {
        val intent = Intent(this, VelaVpnService::class.java).apply {
            action = VelaVpnService.ACTION_START
            putExtra(VelaVpnService.EXTRA_CONFIG, args["config"] as? String ?: "")
            putExtra(VelaVpnService.EXTRA_PROFILE_NAME, args["profileName"] as? String ?: "Vela VPN")
            putExtra(VelaVpnService.EXTRA_CLASH_PORT, (args["clashPort"] as? Number)?.toInt() ?: 19090)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == VPN_PERMISSION_REQ) {
            val res = pendingStartResult
            val args = pendingStartArgs
            pendingStartResult = null
            pendingStartArgs = null
            if (resultCode == Activity.RESULT_OK && args != null) {
                launchVpnService(args)
                res?.success(null)
            } else {
                res?.error("PERMISSION_DENIED", "Android VPN permission denied by user", null)
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        bgExecutor.shutdownNow()
        super.onDestroy()
    }
}
