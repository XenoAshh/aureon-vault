package com.aureon.vault.aureon_vault

import android.app.NotificationManager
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
import java.util.concurrent.Executors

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
        CookieManager.getInstance().setAcceptCookie(true)
        AureonSentinelService.createChannels(this)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                val prefs = getSharedPreferences(
                    AureonSentinelService.PREFS_NAME,
                    Context.MODE_PRIVATE
                )

                when (call.method) {
                    "startSentinel" -> {
                        val interval = (call.argument<Int>("intervalMinutes") ?: 30).coerceIn(15, 1440)
                        val steamAuto = call.argument<Boolean>("steamAutoClaim") ?: true
                        val epicAuto = call.argument<Boolean>("epicAutoClaim") ?: true
                        val notifyNew = call.argument<Boolean>("notifyNewDrops") ?: false
                        val stealth = call.argument<Boolean>("stealthBackground") ?: true

                        prefs.edit()
                            .putBoolean("sentinelEnabled", true)
                            .putInt("intervalMinutes", interval)
                            .putBoolean("steamAutoClaim", steamAuto)
                            .putBoolean("epicAutoClaim", epicAuto)
                            .putBoolean("notifyNewDrops", notifyNew)
                            .putBoolean("stealthBackground", stealth)
                            .apply()

                        if (stealth) {
                            stopService(Intent(this, AureonSentinelService::class.java))
                            (getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager)
                                ?.cancel(AureonSentinelService.STATUS_NOTIF_ID)
                            SentinelJobService.schedule(this, interval)
                        } else {
                            SentinelJobService.cancel(this)
                            val svc = Intent(this, AureonSentinelService::class.java)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                startForegroundService(svc)
                            } else {
                                startService(svc)
                            }
                        }
                        result.success(true)
                    }

                    "stopSentinel" -> {
                        prefs.edit().putBoolean("sentinelEnabled", false).apply()
                        SentinelJobService.cancel(this)
                        stopService(Intent(this, AureonSentinelService::class.java))
                        (getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager)
                            ?.cancel(AureonSentinelService.STATUS_NOTIF_ID)
                        result.success(true)
                    }

                    "isSentinelRunning" -> {
                        val active = AureonSentinelService.isRunning ||
                            SentinelJobService.isScheduled(this)
                        result.success(active)
                    }

                    "syncState" -> {
                        val sls = call.argument<String>("steamLoginSecure") ?: ""
                        val sid = call.argument<String>("steamSessionId") ?: ""
                        val ownedIds = call.argument<List<String>>("ownedSteamAppIds") ?: emptyList()
                        val claimedIds = call.argument<List<String>>("claimedDropIds") ?: emptyList()
                        val interval = (call.argument<Int>("intervalMinutes") ?: 30).coerceIn(15, 1440)
                        val steamAuto = call.argument<Boolean>("steamAutoClaim") ?: true
                        val epicAuto = call.argument<Boolean>("epicAutoClaim") ?: true
                        val notifyNew = call.argument<Boolean>("notifyNewDrops") ?: false
                        val stealth = call.argument<Boolean>("stealthBackground") ?: true

                        prefs.edit()
                            .putString("steamLoginSecure", sls)
                            .putString("steamSessionId", sid)
                            .putStringSet("ownedSteamAppIds", ownedIds.toSet())
                            .putStringSet("claimedDropIds", claimedIds.toSet())
                            .putInt("intervalMinutes", interval)
                            .putBoolean("steamAutoClaim", steamAuto)
                            .putBoolean("epicAutoClaim", epicAuto)
                            .putBoolean("notifyNewDrops", notifyNew)
                            .putBoolean("stealthBackground", stealth)
                            .apply()
                        if (prefs.getBoolean("sentinelEnabled", true) && stealth) {
                            stopService(Intent(this, AureonSentinelService::class.java))
                            (getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager)
                                ?.cancel(AureonSentinelService.STATUS_NOTIF_ID)
                            SentinelJobService.schedule(this, interval)
                        }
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
                            AureonSentinelService.SUMMARY_DROP_NOTIF_ID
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
                        val stealth = prefs.getBoolean("stealthBackground", true)
                        if (stealth) {
                            Executors.newSingleThreadExecutor().execute {
                                AureonSentinelService.performScanCycle(applicationContext, false)
                            }
                        } else {
                            val svc = Intent(this, AureonSentinelService::class.java).apply {
                                action = AureonSentinelService.ACTION_RUN_NOW
                            }
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                startForegroundService(svc)
                            } else {
                                startService(svc)
                            }
                        }
                        result.success(null)
                    }

                    "getPendingOpenUrl" -> {
                        val out = pendingOpenUrl
                        pendingOpenUrl = null
                        result.success(out)
                    }

                    "getWebViewCookies" -> {
                        val cm = CookieManager.getInstance()
                        cm.setAcceptCookie(true)
                        val urlsArg = call.argument<List<String>>("urls")
                        val singleUrl = call.argument<String>("url")
                        val urls = when {
                            !urlsArg.isNullOrEmpty() -> urlsArg
                            !singleUrl.isNullOrEmpty() -> listOf(singleUrl)
                            else -> emptyList()
                        }
                        val map = mutableMapOf<String, String>()
                        urls.forEach { url ->
                            val cookieStr = cm.getCookie(url) ?: ""
                            if (cookieStr.isNotEmpty()) {
                                cookieStr.split(";").forEach { part ->
                                    val idx = part.indexOf('=')
                                    if (idx > 0) {
                                        val k = part.substring(0, idx).trim()
                                        val v = part.substring(idx + 1).trim()
                                        if (k.isNotEmpty()) map[k] = v
                                    }
                                }
                            }
                        }
                        result.success(map)
                    }

                    "setWebViewCookies" -> {
                        val cm = CookieManager.getInstance()
                        cm.setAcceptCookie(true)
                        val urlsArg = call.argument<List<String>>("urls")
                        val singleUrl = call.argument<String>("url")
                        val urls = when {
                            !urlsArg.isNullOrEmpty() -> urlsArg
                            !singleUrl.isNullOrEmpty() -> listOf(singleUrl)
                            else -> emptyList()
                        }
                        val cookies = call.argument<Map<String, Any?>>("cookies") ?: emptyMap()
                        if (urls.isNotEmpty() && cookies.isNotEmpty()) {
                            urls.forEach { url ->
                                val secureFlag = if (url.startsWith("https://")) "; Secure" else ""
                                cookies.forEach { (k, v) ->
                                    val valStr = v?.toString() ?: ""
                                    if (k.isNotEmpty() && valStr.isNotEmpty()) {
                                        cm.setCookie(url, "$k=$valStr; Path=/$secureFlag")
                                    }
                                }
                            }
                            cm.flush()
                        }
                        result.success(true)
                    }

                    "flushWebViewCookies" -> {
                        val cm = CookieManager.getInstance()
                        cm.setAcceptCookie(true)
                        cm.flush()
                        result.success(true)
                    }

                    "clearWebViewCookies" -> {
                        val cm = CookieManager.getInstance()
                        val urlsArg = call.argument<List<String>>("urls")
                        val singleUrl = call.argument<String>("url")
                        val urls = when {
                            !urlsArg.isNullOrEmpty() -> urlsArg
                            !singleUrl.isNullOrEmpty() -> listOf(singleUrl)
                            else -> emptyList()
                        }
                        if (urls.isEmpty()) {
                            cm.removeAllCookies { cm.flush() }
                        } else {
                            urls.forEach { url ->
                                val existing = cm.getCookie(url) ?: ""
                                existing.split(";").forEach { part ->
                                    val idx = part.indexOf('=')
                                    if (idx > 0) {
                                        val k = part.substring(0, idx).trim()
                                        if (k.isNotEmpty()) {
                                            cm.setCookie(url, "$k=; Max-Age=0; Path=/")
                                        }
                                    }
                                }
                            }
                            cm.flush()
                        }
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
