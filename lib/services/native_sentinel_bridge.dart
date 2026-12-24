import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/game_models.dart';

class NativeSentinelBridge {
  static const MethodChannel _channel =
      MethodChannel('com.aureon.vault/sentinel');

  bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> startSentinel({
    required int intervalMinutes,
    required bool steamAutoClaim,
    required bool epicAutoClaim,
    required bool notifyNewDrops,
    bool stealthBackground = true,
  }) async {
    if (!isAndroid) return false;
    try {
      final res = await _channel.invokeMethod<bool>('startSentinel', {
        'intervalMinutes': intervalMinutes,
        'steamAutoClaim': steamAutoClaim,
        'epicAutoClaim': epicAutoClaim,
        'notifyNewDrops': notifyNewDrops,
        'stealthBackground': stealthBackground,
      });
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> stopSentinel() async {
    if (!isAndroid) return false;
    try {
      final res = await _channel.invokeMethod<bool>('stopSentinel');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isSentinelRunning() async {
    if (!isAndroid) return false;
    try {
      final res = await _channel.invokeMethod<bool>('isSentinelRunning');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> syncStateToNative({
    required Map<String, String> steamCookies,
    required List<String> ownedSteamAppIds,
    required List<String> claimedDropIds,
    required bool epicSignedIn,
    required SentinelSettings settings,
  }) async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod<void>('syncState', {
        'steamLoginSecure': steamCookies['steamLoginSecure'] ?? '',
        'steamSessionId': steamCookies['sessionid'] ?? '',
        'ownedSteamAppIds': ownedSteamAppIds,
        'claimedDropIds': claimedDropIds,
        'epicSignedIn': epicSignedIn,
        'intervalMinutes': settings.checkIntervalMinutes,
        'steamAutoClaim': settings.steamAutoClaim,
        'epicAutoClaim': settings.epicAutoClaim,
        'notifyNewDrops': settings.notifyOnNewFreeDrops,
        'stealthBackground': settings.stealthBackground,
      });
    } catch (_) {}
  }

  Future<void> showNotification({
    required String title,
    required String body,
    String? url,
    bool highPriority = true,
  }) async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod<void>('showNotification', {
        'title': title,
        'body': body,
        'url': url ?? '',
        'highPriority': highPriority,
      });
    } catch (_) {}
  }

  Future<bool> isIgnoringBatteryOptimizations() async {
    if (!isAndroid) return true;
    try {
      final res = await _channel
          .invokeMethod<bool>('isIgnoringBatteryOptimizations');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestIgnoreBatteryOptimizations() async {
    if (!isAndroid) return true;
    try {
      final res = await _channel
          .invokeMethod<bool>('requestIgnoreBatteryOptimizations');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<List<ClaimLogEntry>> pullNativeClaimLogs() async {
    if (!isAndroid) return [];
    try {
      final raw = await _channel.invokeMethod<String>('pullNativeLogs');
      if (raw == null || raw.isEmpty) return [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(ClaimLogEntry.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> runImmediateNativeCheck() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod<void>('runImmediateCheck');
    } catch (_) {}
  }

  Future<String?> getPendingOpenUrl() async {
    if (!isAndroid) return null;
    try {
      final url = await _channel.invokeMethod<String>('getPendingOpenUrl');
      if (url == null || url.isEmpty) return null;
      return url;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, String>> getWebViewCookies(String url) async {
    return getWebViewCookiesForUrls([url]);
  }

  Future<Map<String, String>> getWebViewCookiesForUrls(List<String> urls) async {
    if (!isAndroid || urls.isEmpty) return {};
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getWebViewCookies',
        {'urls': urls},
      );
      if (raw == null) return {};
      return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
    } catch (_) {
      return {};
    }
  }

  Future<void> setWebViewCookiesForUrls(
    List<String> urls,
    Map<String, String> cookies,
  ) async {
    if (!isAndroid || urls.isEmpty || cookies.isEmpty) return;
    try {
      await _channel.invokeMethod<bool>('setWebViewCookies', {
        'urls': urls,
        'cookies': cookies,
      });
    } catch (_) {}
  }

  Future<void> flushWebViewCookies() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('flushWebViewCookies');
    } catch (_) {}
  }

  Future<void> clearWebViewCookiesForUrls(List<String> urls) async {
    if (!isAndroid || urls.isEmpty) return;
    try {
      await _channel.invokeMethod<bool>('clearWebViewCookies', {'urls': urls});
    } catch (_) {}
  }
}
