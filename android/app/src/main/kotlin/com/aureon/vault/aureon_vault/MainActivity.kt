package com.aureon.vault.aureon_vault

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.aureon.vault/sentinel"
    private var pendingOpenUrl: String? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.getStringExtra(AureonSentinelService.EXTRA_OPEN_URL)?.let {
            pendingOpenUrl = it
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        intent?.getStringExtra(AureonSentinelService.EXTRA_OPEN_URL)?.let {
            pendingOpenUrl = it
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                val prefs = getSharedPreferences(
                    AureonSentinelService.PREFS_NAME,
                    Context.MODE_PRIVATE
                )

                when (call.method) {
                    "startSentinel" -> {
                        val interval = call.argument<Int>("intervalMinutes") ?: 30
                        val steamAuto = call.argument<Boolean>("steamAutoClaim") ?: true
                        val epicAuto = call.argument<Boolean>("epicAutoClaim") ?: true
                        val notifyNew = call.argument<Boolean>("notifyNewDrops") ?: true

                        prefs.edit()
                            .putBoolean("sentinelEnabled", true)
                            .putInt("intervalMinutes", interval)
                            .putBoolean("steamAutoClaim", steamAuto)
                            .putBoolean("epicAutoClaim", epicAuto)
                            .putBoolean("notifyNewDrops", notifyNew)
                            .apply()

                        val svc = Intent(this, AureonSentinelService::class.java)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(svc)
                        } else {
                            startService(svc)
                        }
                        result.success(true)
                    }

                    "stopSentinel" -> {
                        prefs.edit().putBoolean("sentinelEnabled", false).apply()
                        stopService(Intent(this, AureonSentinelService::class.java))
                        result.success(true)
                    }

                    "isSentinelRunning" -> {
                        result.success(AureonSentinelService.isRunning)
                    }

                    "syncState" -> {
                        val sls = call.argument<String>("steamLoginSecure") ?: ""
                        val sid = call.argument<String>("steamSessionId") ?: ""
                        val ownedIds = call.argument<List<String>>("ownedSteamAppIds") ?: emptyList()
                        val claimedIds = call.argument<List<String>>("claimedDropIds") ?: emptyList()
                        val interval = call.argument<Int>("intervalMinutes") ?: 30
                        val steamAuto = call.argument<Boolean>("steamAutoClaim") ?: true
                        val epicAuto = call.argument<Boolean>("epicAutoClaim") ?: true
                        val notifyNew = call.argument<Boolean>("notifyNewDrops") ?: true

                        prefs.edit()
                            .putString("steamLoginSecure", sls)
                            .putString("steamSessionId", sid)
                            .putStringSet("ownedSteamAppIds", ownedIds.toSet())
                            .putStringSet("claimedDropIds", claimedIds.toSet())
                            .putInt("intervalMinutes", interval)
                            .putBoolean("steamAutoClaim", steamAuto)
                            .putBoolean("epicAutoClaim", epicAuto)
                            .putBoolean("notifyNewDrops", notifyNew)
                            .apply()
                        result.success(null)
                    }

                    "showNotification" -> {
                        val title = call.argument<String>("title") ?: "Aureon Vault"
                        val body = call.argument<String>("body") ?: ""
                        val url = call.argument<String>("url") ?: ""
                        AureonSentinelService.postAlertNotification(
                            this,
                            title,
                            body,
                            url,
                            (System.currentTimeMillis() % 100000).toInt()
                        )
                        result.success(null)
                    }

                    "isIgnoringBatteryOptimizations" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                            result.success(pm.isIgnoringBatteryOptimizations(packageName))
                        } else {
                            result.success(true)
                        }
                    }

                    "requestIgnoreBatteryOptimizations" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                            if (!pm.isIgnoringBatteryOptimizations(packageName)) {
                                try {
                                    val intent = Intent(
                                        Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                        Uri.parse("package:$packageName")
                                    )
                                    startActivity(intent)
                                    result.success(true)
                                } catch (_: Exception) {
                                    result.success(false)
                                }
                            } else {
                                result.success(true)
                            }
                        } else {
                            result.success(true)
                        }
                    }

                    "pullNativeLogs" -> {
                        val raw = prefs.getString("nativeLogs", "[]") ?: "[]"
                        prefs.edit().remove("nativeLogs").apply()
                        result.success(raw)
                    }

                    "runImmediateCheck" -> {
                        val svc = Intent(this, AureonSentinelService::class.java).apply {
                            action = AureonSentinelService.ACTION_RUN_NOW
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(svc)
                        } else {
                            startService(svc)
                        }
                        result.success(null)
                    }

                    "getPendingOpenUrl" -> {
                        val out = pendingOpenUrl
                        pendingOpenUrl = null
                        result.success(out)
                    }

                    "getWebViewCookies" -> {
                        val url = call.argument<String>("url") ?: ""
                        val cookieStr = CookieManager.getInstance().getCookie(url) ?: ""
                        val map = mutableMapOf<String, String>()
                        if (cookieStr.isNotEmpty()) {
                            cookieStr.split(";").forEach { part ->
                                val idx = part.indexOf('=')
                                if (idx > 0) {
                                    val k = part.substring(0, idx).trim()
                                    val v = part.substring(idx + 1).trim()
                                    map[k] = v
                                }
                            }
                        }
                        result.success(map)
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
