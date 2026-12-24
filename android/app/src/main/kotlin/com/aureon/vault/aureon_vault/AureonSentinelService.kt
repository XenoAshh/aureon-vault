package com.aureon.vault.aureon_vault

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import org.json.JSONArray
import org.json.JSONObject
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.TimeUnit
import java.util.regex.Pattern

class AureonSentinelService : Service() {

    companion object {
        const val PREFS_NAME = "aureon_sentinel_native"
        const val CHANNEL_STATUS_LEGACY = "aureon_sentinel_status"
        const val CHANNEL_STATUS = "aureon_sentinel_status_v2"
        const val CHANNEL_DROPS = "aureon_free_drops"
        const val STATUS_NOTIF_ID = 7001
        const val SUMMARY_DROP_NOTIF_ID = 7002

        const val ACTION_RUN_NOW = "com.aureon.vault.RUN_NOW"
        const val EXTRA_OPEN_URL = "open_url"

        private val PACK_OR_DLC_REGEX = Pattern.compile(
            "\\b(starter\\s*pack|character\\s*pack|train\\s*pack|upgrade\\s*pack|founder.?s?\\s*pack|supporter\\s*pack|costume\\s*pack|skin\\s*pack|weapon\\s*pack|bundle|dlc|add-on|addon|season\\s*pass|expansion|soundtrack|ost|artbook|currency|coins|gems|loot\\s*box|demo|playtest|beta\\s*access|prologue|trailer|train\\s*sim\\s*world.*:)\\b",
            Pattern.CASE_INSENSITIVE
        )

        private val AI_OR_SLOP_REGEX = Pattern.compile(
            "(ai[- ]generated|artificial\\s+intelligence|generative\\s+ai|midjourney|stable\\s+diffusion|dall-e|chatgpt|made\\s+with\\s+ai|visual\\s*novel|dating\\s*sim|hentai|waifu|mahjong|solitaire|jigsaw|coloring\\s*book|comic\\s*book|interactive\\s*fiction|ecchi|nsfw|furry|pinlody|wondering\\s*heart)",
            Pattern.CASE_INSENSITIVE
        )

        @Volatile
        var isRunning: Boolean = false
            private set

        fun isEligibleGame(title: String, appType: String?, description: String): Boolean {
            if (appType != null && appType.isNotEmpty() && !appType.equals("game", ignoreCase = true)) {
                return false
            }
            if (PACK_OR_DLC_REGEX.matcher(title).find()) return false
            if (AI_OR_SLOP_REGEX.matcher("$title $description").find()) return false
            return true
        }

        fun createChannels(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                try {
                    nm.deleteNotificationChannel(CHANNEL_STATUS_LEGACY)
                } catch (_: Exception) {}
                val statusChannel = NotificationChannel(
                    CHANNEL_STATUS,
                    "Aureon Background Guard (Quiet)",
                    NotificationManager.IMPORTANCE_MIN
                ).apply {
                    description = "Optional minimal guard banner without status bar icon clutter"
                    setShowBadge(false)
                }
                val dropsChannel = NotificationChannel(
                    CHANNEL_DROPS,
                    "Free Game Summary Alerts",
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply {
                    description = "Single summary alert when new free full games are claimed or ready"
                }
                nm.createNotificationChannel(statusChannel)
                nm.createNotificationChannel(dropsChannel)
            }
        }

        fun postAlertNotification(
            context: Context,
            title: String,
            body: String,
            openUrl: String,
            id: Int = SUMMARY_DROP_NOTIF_ID
        ) {
            createChannels(context)
            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                if (openUrl.isNotEmpty()) {
                    putExtra(EXTRA_OPEN_URL, openUrl)
                }
            }
            val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
            val pendingIntent = PendingIntent.getActivity(context, id, intent, pendingFlags)

            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, CHANNEL_DROPS)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }

            val notif = builder
                .setContentTitle(title)
                .setContentText(body)
                .setSmallIcon(R.drawable.ic_vault_notify)
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)
                .build()

            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(id, notif)
        }

        fun buildStatusNotification(context: Context, subtitle: String): Notification {
            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
            val pi = PendingIntent.getActivity(context, 100, intent, flags)

            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, CHANNEL_STATUS)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }

            return builder
                .setContentTitle("Aureon Vault • Sentinel Active")
                .setContentText(subtitle)
                .setSmallIcon(R.drawable.ic_vault_notify)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setContentIntent(pi)
                .build()
        }

        fun performScanCycle(context: Context, updateOngoingStatus: Boolean) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val steamAuto = prefs.getBoolean("steamAutoClaim", true)
            val epicAuto = prefs.getBoolean("epicAutoClaim", true)
            val notifyNew = prefs.getBoolean("notifyNewDrops", false)
            val steamLoginSecure = prefs.getString("steamLoginSecure", "") ?: ""
            val steamSessionId = prefs.getString("steamSessionId", "") ?: ""

            val seenSet = (prefs.getStringSet("seenDropIds", emptySet()) ?: emptySet()).toMutableSet()
            val ownedSteamSet = prefs.getStringSet("ownedSteamAppIds", emptySet()) ?: emptySet()
            val claimedSet = (prefs.getStringSet("claimedDropIds", emptySet()) ?: emptySet()).toMutableSet()

            val claimedNames = mutableListOf<String>()
            val epicReadyNames = mutableListOf<String>()

            // 1. Check Steam 100% Off Full Games Only (category1=998)
            if (steamAuto && steamLoginSecure.isNotEmpty() && steamSessionId.isNotEmpty()) {
                try {
                    val jsonStr = httpGet("https://store.steampowered.com/search/results/?maxprice=free&specials=1&category1=998&json=1")
                    val obj = JSONObject(jsonStr)
                    val items = obj.optJSONArray("items") ?: JSONArray()
                    val appPattern = Pattern.compile("/apps/(\\d+)/")
                    for (i in 0 until items.length()) {
                        val item = items.optJSONObject(i) ?: continue
                        val name = item.optString("name", "")
                        val logo = item.optString("logo", "")
                        val m = appPattern.matcher(logo)
                        if (!m.find() || name.isEmpty()) continue
                        val appId = m.group(1) ?: continue
                        val dropId = "steam_free_$appId"
                        if (ownedSteamSet.contains(appId) || claimedSet.contains(dropId)) continue
                        if (!isEligibleGame(name, null, "")) continue

                        val subId = fetchFreeSteamSubIdIfEligible(appId) ?: continue
                        val claimed = postSteamAddFreeLicense(appId, subId, steamLoginSecure, steamSessionId)
                        if (claimed) {
                            claimedNames.add(name)
                            claimedSet.add(dropId)
                            seenSet.add(dropId)
                            appendNativeLog(
                                context = context,
                                id = "${dropId}_${System.currentTimeMillis()}",
                                title = name,
                                store = "steam",
                                outcome = "claimed",
                                message = "Auto-claimed full game in background Sentinel",
                                worthUsd = 0.0,
                                url = "https://store.steampowered.com/app/$appId/"
                            )
                        }
                    }
                } catch (_: Exception) {}
            }

            // 2. Check Epic Official Free Full Games (no packs/DLCs, no AI/comic slop)
            if (epicAuto) {
                try {
                    val epicStr = httpGet(
                        "https://store-site-backend-static-ipv4.ak.epicgames.com/freeGamesPromotions?locale=en-US&country=IN&allowCountries=IN"
                    )
                    val root = JSONObject(epicStr)
                    val elements = root.optJSONObject("data")
                        ?.optJSONObject("Catalog")
                        ?.optJSONObject("searchStore")
                        ?.optJSONArray("elements") ?: JSONArray()

                    for (i in 0 until elements.length()) {
                        val el = elements.optJSONObject(i) ?: continue
                        val title = el.optString("title", "")
                        val desc = el.optString("description", "")
                        val offerType = el.optString("offerType", "")
                        if (offerType == "DLC" || offerType == "ADD_ON") continue
                        if (!isEligibleGame(title, null, desc)) continue

                        val id = el.optString("id", title)
                        val dropId = "epic_free_$id"
                        val promos = el.optJSONObject("promotions") ?: continue
                        val activeArr = promos.optJSONArray("promotionalOffers") ?: continue
                        if (activeArr.length() == 0) continue

                        var isFreeActive = false
                        for (g in 0 until activeArr.length()) {
                            val offers = activeArr.optJSONObject(g)?.optJSONArray("promotionalOffers") ?: continue
                            for (o in 0 until offers.length()) {
                                val pct = offers.optJSONObject(o)
                                    ?.optJSONObject("discountSetting")
                                    ?.optInt("discountPercentage", -1) ?: -1
                                if (pct == 0) {
                                    isFreeActive = true
                                    break
                                }
                            }
                        }
                        if (!isFreeActive) continue

                        if (!seenSet.contains(dropId) && !claimedSet.contains(dropId)) {
                            seenSet.add(dropId)
                            epicReadyNames.add(title)
                            val slug = el.optString("urlSlug", "")
                            val url = if (slug.isNotEmpty()) {
                                "https://store.epicgames.com/en-US/p/$slug"
                            } else {
                                "https://store.epicgames.com/en-US/free-games"
                            }
                            appendNativeLog(
                                context = context,
                                id = "epic_bg_${id}_${System.currentTimeMillis()}",
                                title = title,
                                store = "epic",
                                outcome = "needs_verify",
                                message = "New full Epic game free right now",
                                worthUsd = 0.0,
                                url = url
                            )
                        }
                    }
                } catch (_: Exception) {}
            }

            prefs.edit()
                .putStringSet("seenDropIds", seenSet)
                .putStringSet("claimedDropIds", claimedSet)
                .putLong("lastScanEpochMs", System.currentTimeMillis())
                .apply()

            if (notifyNew && (claimedNames.isNotEmpty() || epicReadyNames.isNotEmpty())) {
                val parts = mutableListOf<String>()
                if (claimedNames.isNotEmpty()) {
                    parts.add("Claimed: ${claimedNames.joinToString(", ")}")
                }
                if (epicReadyNames.isNotEmpty()) {
                    parts.add("Epic Free: ${epicReadyNames.joinToString(", ")}")
                }
                postAlertNotification(
                    context,
                    "Aureon Vault • Free Games",
                    parts.joinToString(" · "),
                    "",
                    SUMMARY_DROP_NOTIF_ID
                )
            }

            if (updateOngoingStatus) {
                val timeStr = SimpleDateFormat("h:mm a", Locale.US).format(Date())
                val summary = when {
                    claimedNames.isNotEmpty() -> "Last check $timeStr • Claimed ${claimedNames.size} Steam game(s)"
                    epicReadyNames.isNotEmpty() -> "Last check $timeStr • ${epicReadyNames.size} Epic game(s) ready"
                    else -> "Last check $timeStr • Watching full Steam & Epic games"
                }
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                nm.notify(STATUS_NOTIF_ID, buildStatusNotification(context, summary))
            }
        }

        private fun fetchFreeSteamSubIdIfEligible(appId: String): String? {
            val raw = httpGet("https://store.steampowered.com/api/appdetails?appids=$appId&cc=IN&l=en")
            val root = JSONObject(raw)
            val entry = root.optJSONObject(appId) ?: return null
            if (!entry.optBoolean("success", false)) return null
            val data = entry.optJSONObject("data") ?: return null
            val appType = data.optString("type", "game")
            val name = data.optString("name", "")
            val desc = "${data.optString("short_description", "")} ${data.optString("detailed_description", "")}"
            if (!isEligibleGame(name, appType, desc)) return null

            val po = data.optJSONObject("price_overview")
            if (po != null) {
                val pct = po.optInt("discount_percent", 0)
                val fin = po.optInt("final", 999)
                if (pct < 100 && fin > 0) return null
            }
            val groups = data.optJSONArray("package_groups") ?: JSONArray()
            for (i in 0 until groups.length()) {
                val subs = groups.optJSONObject(i)?.optJSONArray("subs") ?: continue
                for (j in 0 until subs.length()) {
                    val sub = subs.optJSONObject(j) ?: continue
                    if (sub.optInt("price_in_cents_with_discount", 999) == 0) {
                        return sub.opt("packageid")?.toString()
                    }
                }
            }
            val pkgs = data.optJSONArray("packages")
            if (pkgs != null && pkgs.length() > 0) {
                return pkgs.opt(0)?.toString()
            }
            return null
        }

        private fun postSteamAddFreeLicense(
            appId: String,
            subId: String,
            steamLoginSecure: String,
            sessionId: String
        ): Boolean {
            val endpoints = listOf(
                "https://store.steampowered.com/checkout/addfreelicense/$subId",
                "https://store.steampowered.com/freelicense/addfreelicense/$subId"
            )
            for (ep in endpoints) {
                try {
                    val conn = (URL(ep).openConnection() as HttpURLConnection).apply {
                        requestMethod = "POST"
                        connectTimeout = 12000
                        readTimeout = 12000
                        doOutput = true
                        setRequestProperty("User-Agent", "AureonVault/1.3 (android-sentinel)")
                        setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
                        setRequestProperty("Origin", "https://store.steampowered.com")
                        setRequestProperty("Referer", "https://store.steampowered.com/app/$appId/")
                        setRequestProperty("Cookie", "steamLoginSecure=$steamLoginSecure; sessionid=$sessionId")
                    }
                    OutputStreamWriter(conn.outputStream).use {
                        it.write("action=add_to_cart&sessionid=${URLEncoder.encode(sessionId, "UTF-8")}&ajax=true")
                    }
                    val code = conn.responseCode
                    val body = (if (code in 200..299) conn.inputStream else conn.errorStream)
                        ?.bufferedReader()?.readText()?.lowercase(Locale.US) ?: ""
                    if (code == 200 && (
                        body == "[]" ||
                            body.contains("has been added") ||
                            body.contains("your account now has") ||
                            body.contains("addfreelicense")
                        )
                    ) {
                        return true
                    }
                } catch (_: Exception) {}
            }
            return false
        }

        private fun httpGet(urlStr: String): String {
            val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 12000
                readTimeout = 12000
                setRequestProperty("User-Agent", "AureonVault/1.3 (android-sentinel)")
            }
            return conn.inputStream.bufferedReader().use { it.readText() }
        }

        private fun appendNativeLog(
            context: Context,
            id: String,
            title: String,
            store: String,
            outcome: String,
            message: String,
            worthUsd: Double,
            url: String
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val existingRaw = prefs.getString("nativeLogs", "[]") ?: "[]"
            val arr = try {
                JSONArray(existingRaw)
            } catch (_: Exception) {
                JSONArray()
            }
            val iso = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).apply {
                timeZone = TimeZone.getTimeZone("UTC")
            }.format(Date())

            val entry = JSONObject().apply {
                put("id", id)
                put("title", title)
                put("store", store)
                put("timestamp", iso)
                put("outcome", outcome)
                put("message", message)
                put("worthUsd", worthUsd)
                put("url", url)
            }
            val next = JSONArray().apply {
                put(entry)
                for (i in 0 until minOf(arr.length(), 40)) {
                    put(arr.get(i))
                }
            }
            prefs.edit().putString("nativeLogs", next.toString()).apply()
        }
    }

    private var scheduler: ScheduledExecutorService? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createChannels(this)
        isRunning = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        isRunning = true
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val intervalMinutes = prefs.getInt("intervalMinutes", 30).coerceIn(15, 1440)
        val intervalLabel = if (intervalMinutes >= 60 && intervalMinutes % 60 == 0) {
            "${intervalMinutes / 60}h"
        } else {
            "${intervalMinutes}m"
        }

        val statusNotif = buildStatusNotification(
            this,
            "Watching full games on Steam & Epic every $intervalLabel"
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                STATUS_NOTIF_ID,
                statusNotif,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
            )
        } else {
            startForeground(STATUS_NOTIF_ID, statusNotif)
        }

        if (intent?.action == ACTION_RUN_NOW) {
            Executors.newSingleThreadExecutor().execute {
                performScanCycle(applicationContext, updateOngoingStatus = true)
            }
        } else {
            restartSchedule(intervalMinutes)
        }

        return START_STICKY
    }

    private fun restartSchedule(intervalMinutes: Int) {
        scheduler?.shutdownNow()
        scheduler = Executors.newSingleThreadScheduledExecutor()
        scheduler?.scheduleWithFixedDelay(
            { performScanCycle(applicationContext, updateOngoingStatus = true) },
            1,
            intervalMinutes.toLong(),
            TimeUnit.MINUTES
        )
    }

    override fun onDestroy() {
        isRunning = false
        scheduler?.shutdownNow()
        super.onDestroy()
    }
}
