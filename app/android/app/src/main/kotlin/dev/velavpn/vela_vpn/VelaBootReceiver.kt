package dev.velavpn.vela_vpn

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Build

class VelaBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != "android.intent.action.QUICKBOOT_POWERON"
        ) {
            return
        }

        if (!VelaVpnBridge.isBootAutoStartEnabled(context)) return
        if (VpnService.prepare(context) != null) return

        val saved = VelaVpnBridge.loadLaunchState(context) ?: return
        val startIntent = Intent(context, VelaVpnService::class.java).apply {
            this.action = VelaVpnService.ACTION_START
            putExtra(VelaVpnService.EXTRA_CONFIG, saved.configJson)
            putExtra(VelaVpnService.EXTRA_PROFILE_NAME, saved.profileName)
            putExtra(VelaVpnService.EXTRA_CLASH_PORT, saved.clashPort)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.startForegroundService(startIntent)
        } else {
            context.startService(startIntent)
        }
    }
}
