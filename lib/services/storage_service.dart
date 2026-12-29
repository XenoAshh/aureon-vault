import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/game_models.dart';

class StorageService {
  static const _kLibrary = 'aureon_library_v1';
  static const _kDeals = 'aureon_deals_v1';
  static const _kDrops = 'aureon_drops_v1';
  static const _kSteamAccount = 'aureon_steam_account_v1';
  static const _kEpicAccount = 'aureon_epic_account_v1';
  static const _kClaimLogs = 'aureon_claim_logs_v1';
  static const _kSettings = 'aureon_sentinel_settings_v1';
  static const _kSteamCookies = 'aureon_steam_cookies_v1';
  static const _kEpicCookies = 'aureon_epic_cookies_v1';
  static const _kPermissionsHandled = 'aureon_perms_handled_v1';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<List<LibraryGame>> loadLibrary() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_kLibrary);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(LibraryGame.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveLibrary(List<LibraryGame> games) async {
    final prefs = await _prefs;
    await prefs.setString(
      _kLibrary,
      jsonEncode(games.map((g) => g.toJson()).toList()),
    );
  }

  Future<List<GameDeal>> loadDeals() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_kDeals);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(GameDeal.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveDeals(List<GameDeal> deals) async {
    final prefs = await _prefs;
    await prefs.setString(
      _kDeals,
      jsonEncode(deals.take(120).map((d) => d.toJson()).toList()),
    );
  }

  Future<List<FreeDropItem>> loadDrops() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_kDrops);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(FreeDropItem.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveDrops(List<FreeDropItem> drops) async {
    final prefs = await _prefs;
    await prefs.setString(
      _kDrops,
      jsonEncode(drops.map((d) => d.toJson()).toList()),
    );
  }

  Future<LinkedAccount> loadAccount(StorePlatform store) async {
    final prefs = await _prefs;
    final key = store == StorePlatform.steam ? _kSteamAccount : _kEpicAccount;
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return LinkedAccount(store: store);
    try {
      return LinkedAccount.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return LinkedAccount(store: store);
    }
  }

  Future<void> saveAccount(LinkedAccount account) async {
    final prefs = await _prefs;
    final key = account.store == StorePlatform.steam
        ? _kSteamAccount
        : _kEpicAccount;
    await prefs.setString(key, jsonEncode(account.toJson()));
  }

  Future<Map<String, String>> loadCookies(StorePlatform store) async {
    final prefs = await _prefs;
    final key = store == StorePlatform.steam ? _kSteamCookies : _kEpicCookies;
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveCookies(
      StorePlatform store, Map<String, String> cookies) async {
    final prefs = await _prefs;
    final key = store == StorePlatform.steam ? _kSteamCookies : _kEpicCookies;
    await prefs.setString(key, jsonEncode(cookies));
  }

  Future<List<ClaimLogEntry>> loadClaimLogs() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_kClaimLogs);
    if (raw == null || raw.isEmpty) return [];
    try {
      return ClaimLogEntry.decodeList(raw);
    } catch (_) {
      return [];
    }
  }

  Future<void> saveClaimLogs(List<ClaimLogEntry> logs) async {
    final prefs = await _prefs;
    await prefs.setString(
      _kClaimLogs,
      ClaimLogEntry.encodeList(logs.take(150).toList()),
    );
  }

  Future<SentinelSettings> loadSettings() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_kSettings);
    if (raw == null || raw.isEmpty) return const SentinelSettings();
    try {
      return SentinelSettings.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const SentinelSettings();
    }
  }

  Future<void> saveSettings(SentinelSettings settings) async {
    final prefs = await _prefs;
    await prefs.setString(_kSettings, jsonEncode(settings.toJson()));
  }

  static const _kWatchlist = 'aureon_watchlist_v1';
  static const _kLinkedPortals = 'aureon_linked_portals_v1';
  static const _kIgnoredDrops = 'aureon_ignored_drops_v1';
  static const _kClaimedRemovedDrops = 'aureon_claimed_removed_v1';

  Future<bool> hasHandledPermissions() async {
    final prefs = await _prefs;
    return prefs.getBool(_kPermissionsHandled) ?? false;
  }

  Future<void> setHandledPermissions(bool value) async {
    final prefs = await _prefs;
    await prefs.setBool(_kPermissionsHandled, value);
  }

  Future<List<GameDeal>> loadWatchlist() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_kWatchlist);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(GameDeal.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveWatchlist(List<GameDeal> items) async {
    final prefs = await _prefs;
    await prefs.setString(
      _kWatchlist,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  Future<Set<String>> loadLinkedPortals() async {
    final prefs = await _prefs;
    return (prefs.getStringList(_kLinkedPortals) ?? const []).toSet();
  }

  Future<void> saveLinkedPortals(Set<String> ids) async {
    final prefs = await _prefs;
    await prefs.setStringList(_kLinkedPortals, ids.toList());
  }

  static const _kInrRate = 'aureon_inr_rate_v1';

  Future<double> loadInrRate() async {
    final prefs = await _prefs;
    return prefs.getDouble(_kInrRate) ?? 85.0;
  }

  Future<void> saveInrRate(double rate) async {
    final prefs = await _prefs;
    await prefs.setDouble(_kInrRate, rate);
  }

  Future<Set<String>> loadIgnoredDropIds() async {
    final prefs = await _prefs;
    return (prefs.getStringList(_kIgnoredDrops) ?? const []).toSet();
  }

  Future<void> saveIgnoredDropIds(Set<String> ids) async {
    final prefs = await _prefs;
    await prefs.setStringList(_kIgnoredDrops, ids.toList());
  }

  Future<Set<String>> loadClaimedRemovedDropIds() async {
    final prefs = await _prefs;
    return (prefs.getStringList(_kClaimedRemovedDrops) ?? const []).toSet();
  }

  Future<void> saveClaimedRemovedDropIds(Set<String> ids) async {
    final prefs = await _prefs;
    await prefs.setStringList(_kClaimedRemovedDrops, ids.toList());
  }

  static const _kPortalCookiesPrefix = 'aureon_portal_cookies_v1_';

  Future<Map<String, String>> loadPortalCookies(String portalId) async {
    final prefs = await _prefs;
    final raw = prefs.getString('$_kPortalCookiesPrefix$portalId');
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  Future<void> savePortalCookies(
      String portalId, Map<String, String> cookies) async {
    final prefs = await _prefs;
    await prefs.setString('$_kPortalCookiesPrefix$portalId', jsonEncode(cookies));
  }

  Future<String> exportVaultBackupJson() async {
    final portalCookies = <String, Map<String, String>>{};
    for (final site in ClaimPortalSite.allPortals) {
      final c = await loadPortalCookies(site.id);
      if (c.isNotEmpty) {
        portalCookies[site.id] = c;
      }
    }
    final payload = {
      'format': 'aureon_vault_backup_v1',
      'exportedAt': DateTime.now().toIso8601String(),
      'steamAccount': (await loadAccount(StorePlatform.steam)).toJson(),
      'epicAccount': (await loadAccount(StorePlatform.epic)).toJson(),
      'steamCookies': await loadCookies(StorePlatform.steam),
      'epicCookies': await loadCookies(StorePlatform.epic),
      'linkedPortals': (await loadLinkedPortals()).toList(),
      'portalCookies': portalCookies,
      'settings': (await loadSettings()).toJson(),
      'watchlist': (await loadWatchlist()).map((e) => e.toJson()).toList(),
      'ignoredDrops': (await loadIgnoredDropIds()).toList(),
      'claimedRemovedDrops': (await loadClaimedRemovedDropIds()).toList(),
      'library': (await loadLibrary()).map((e) => e.toJson()).toList(),
    };
    return jsonEncode(payload);
  }

  Future<bool> importVaultBackupJson(String rawJson) async {
    try {
      final decoded = jsonDecode(rawJson.trim());
      if (decoded is! Map<String, dynamic>) return false;
      if (decoded['format'] != 'aureon_vault_backup_v1') return false;

      if (decoded['steamAccount'] is Map<String, dynamic>) {
        await saveAccount(
            LinkedAccount.fromJson(decoded['steamAccount'] as Map<String, dynamic>));
      }
      if (decoded['epicAccount'] is Map<String, dynamic>) {
        await saveAccount(
            LinkedAccount.fromJson(decoded['epicAccount'] as Map<String, dynamic>));
      }
      if (decoded['steamCookies'] is Map<String, dynamic>) {
        final sc = (decoded['steamCookies'] as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, v.toString()));
        await saveCookies(StorePlatform.steam, sc);
      }
      if (decoded['epicCookies'] is Map<String, dynamic>) {
        final ec = (decoded['epicCookies'] as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, v.toString()));
        await saveCookies(StorePlatform.epic, ec);
      }
      if (decoded['linkedPortals'] is List<dynamic>) {
        await saveLinkedPortals(
          (decoded['linkedPortals'] as List<dynamic>)
              .map((e) => e.toString())
              .where((id) => id != 'humble' && id != 'fanatical')
              .toSet(),
        );
      }
      if (decoded['portalCookies'] is Map<String, dynamic>) {
        final pc = decoded['portalCookies'] as Map<String, dynamic>;
        for (final entry in pc.entries) {
          if (entry.key == 'humble' || entry.key == 'fanatical') continue;
          if (entry.value is Map<String, dynamic>) {
            await savePortalCookies(
              entry.key,
              (entry.value as Map<String, dynamic>)
                  .map((k, v) => MapEntry(k, v.toString())),
            );
          }
        }
      }
      if (decoded['settings'] is Map<String, dynamic>) {
        await saveSettings(
            SentinelSettings.fromJson(decoded['settings'] as Map<String, dynamic>));
      }
      if (decoded['watchlist'] is List<dynamic>) {
        await saveWatchlist(
          (decoded['watchlist'] as List<dynamic>)
              .whereType<Map<String, dynamic>>()
              .map(GameDeal.fromJson)
              .toList(),
        );
      }
      if (decoded['ignoredDrops'] is List<dynamic>) {
        await saveIgnoredDropIds(
          (decoded['ignoredDrops'] as List<dynamic>)
              .map((e) => e.toString())
              .toSet(),
        );
      }
      if (decoded['claimedRemovedDrops'] is List<dynamic>) {
        await saveClaimedRemovedDropIds(
          (decoded['claimedRemovedDrops'] as List<dynamic>)
              .map((e) => e.toString())
              .toSet(),
        );
      }
      if (decoded['library'] is List<dynamic>) {
        final incomingLib = (decoded['library'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(LibraryGame.fromJson)
            .toList();
        if (incomingLib.isNotEmpty) {
          await saveLibrary(incomingLib);
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static const _kSteamCleanV15 = 'aureon_steam_clean_v15_v1';
  static const _kItchCleanV193 = 'aureon_itch_clean_v193_v1';

  Future<bool> hasSteamCleanV15() async {
    final prefs = await _prefs;
    return prefs.getBool(_kSteamCleanV15) ?? false;
  }

  Future<void> setSteamCleanV15(bool done) async {
    final prefs = await _prefs;
    await prefs.setBool(_kSteamCleanV15, done);
  }

  Future<bool> hasItchCleanV193() async {
    final prefs = await _prefs;
    return prefs.getBool(_kItchCleanV193) ?? false;
  }

  Future<void> setItchCleanV193(bool done) async {
    final prefs = await _prefs;
    await prefs.setBool(_kItchCleanV193, done);
  }
}
