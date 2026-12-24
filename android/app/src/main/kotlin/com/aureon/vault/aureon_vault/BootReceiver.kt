package com.aureon.vault.aureon_vault

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action == Intent.ACTION_BOOT_COMPLETED ||
            action == Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            val prefs = context.getSharedPreferences(
                AureonSentinelService.PREFS_NAME,
                Context.MODE_PRIVATE
            )
            if (prefs.getBoolean("sentinelEnabled", true)) {
                val stealth = prefs.getBoolean("stealthBackground", true)
                val interval = prefs.getInt("intervalMinutes", 30).coerceIn(15, 1440)
                if (stealth) {
                    SentinelJobService.schedule(context, interval)
                } else {
                    val svcIntent = Intent(context, AureonSentinelService::class.java)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        context.startForegroundService(svcIntent)
                    } else {
                        context.startService(svcIntent)
                    }
                }
            }
        }
    }
}
