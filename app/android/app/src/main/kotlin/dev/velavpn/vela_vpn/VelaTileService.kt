package dev.velavpn.vela_vpn

import android.app.PendingIntent
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

class VelaTileService : TileService() {

    override fun onStartListening() {
        super.onStartListening()
        refreshTile()
    }

    override fun onClick() {
        super.onClick()
        val state = VelaVpnBridge.currentStatus["state"] as? String ?: "disconnected"
        if (state == "connected" || state == "connecting") {
            val stopIntent = Intent(this, VelaVpnService::class.java).apply {
                action = VelaVpnService.ACTION_STOP
            }
            startService(stopIntent)
            updateTileState(Tile.STATE_INACTIVE, "Disconnected")
            return
        }

        val prepareIntent = VpnService.prepare(this)
        val saved = VelaVpnBridge.loadLaunchState(this)
        if (prepareIntent == null && saved != null) {
            val startIntent = Intent(this, VelaVpnService::class.java).apply {
                action = VelaVpnService.ACTION_START
                putExtra(VelaVpnService.EXTRA_CONFIG, saved.configJson)
                putExtra(VelaVpnService.EXTRA_PROFILE_NAME, saved.profileName)
                putExtra(VelaVpnService.EXTRA_CLASH_PORT, saved.clashPort)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(startIntent)
            } else {
                startService(startIntent)
            }
            updateTileState(Tile.STATE_ACTIVE, saved.profileName)
            return
        }

        val openIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        if (Build.VERSION.SDK_INT >= 34) {
            val pi = PendingIntent.getActivity(
                this,
                0,
                openIntent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            startActivityAndCollapse(pi)
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(openIntent)
        }
    }

    private fun refreshTile() {
        val state = VelaVpnBridge.currentStatus["state"] as? String ?: "disconnected"
        val isActive = state == "connected" || state == "connecting"
        val saved = VelaVpnBridge.loadLaunchState(this)
        val subtitle = if (isActive) {
            saved?.profileName ?: "Connected"
        } else {
            "Off"
        }
        updateTileState(if (isActive) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE, subtitle)
    }

    private fun updateTileState(tileState: Int, subtitle: String) {
        val tile = qsTile ?: return
        tile.state = tileState
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            tile.subtitle = subtitle
        }
        tile.updateTile()
    }
}
