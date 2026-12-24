import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/game_models.dart';

class SteamClaimOutcome {
  final bool claimed;
  final bool alreadyOwned;
  final bool needsInteractive;
  final String message;

  const SteamClaimOutcome({
    this.claimed = false,
    this.alreadyOwned = false,
    this.needsInteractive = false,
    required this.message,
  });
}

class SteamService {
  static const _userAgent = 'AureonVault/1.0 (flutter-mobile-client)';
  final http.Client _client;

  SteamService({http.Client? client}) : _client = client ?? http.Client();

  Map<String, String> _headers([Map<String, String>? cookies]) {
    final headers = <String, String>{
      'User-Agent': _userAgent,
      'Accept': 'application/json, text/html, */*',
    };
    if (cookies != null && cookies.isNotEmpty) {
      headers['Cookie'] =
          cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
    }
    return headers;
  }

  /// Extracts SteamID64 from a `steamLoginSecure` cookie value (`7656119...%7C%7C...`).
  String? extractSteamId64FromCookie(String? steamLoginSecure) {
    if (steamLoginSecure == null || steamLoginSecure.isEmpty) return null;
    final decoded = Uri.decodeComponent(steamLoginSecure);
    final match = RegExp(r'^(\d{17})').firstMatch(decoded);
    return match?.group(1);
  }

  /// Resolves either a 17-digit SteamID64, a vanity URL, or profile URL to SteamID64.
  Future<String?> resolveSteamId64(String input) async {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    final id64Match = RegExp(r'(\d{17})').firstMatch(trimmed);
    if (id64Match != null) {
      return id64Match.group(1);
    }

    var vanity = trimmed;
    final vanityUrlMatch =
        RegExp(r'steamcommunity\.com/id/([^/?#]+)').firstMatch(trimmed);
    if (vanityUrlMatch != null) {
      vanity = vanityUrlMatch.group(1)!;
    }

    try {
      final resp = await _client
          .get(
            Uri.parse('https://steamcommunity.com/id/$vanity/?xml=1'),
            headers: _headers(),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final m =
            RegExp(r'<steamID64>(\d{17})</steamID64>').firstMatch(resp.body);
        if (m != null) return m.group(1);
      }
    } catch (_) {}
    return null;
  }

  /// Fetches nickname and avatar from Steam profile XML (no API key needed).
  Future<({String name, String avatarUrl})> fetchProfileSummary(
    String steamId64, {
    Map<String, String>? cookies,
  }) async {
    try {
      final resp = await _client
          .get(
            Uri.parse('https://steamcommunity.com/profiles/$steamId64/?xml=1'),
            headers: _headers(cookies),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final nameMatch =
            RegExp(r'<steamID><!\[CDATA\[(.*?)\]\]></steamID>')
                .firstMatch(resp.body);
        final avatarMatch =
            RegExp(r'<avatarFull><!\[CDATA\[(.*?)\]\]></avatarFull>')
                .firstMatch(resp.body);
        return (
          name: nameMatch?.group(1)?.trim() ?? 'Steam Player',
          avatarUrl: avatarMatch?.group(1)?.trim() ?? '',
        );
      }
    } catch (_) {}
    return (name: 'Steam #$steamId64', avatarUrl: '');
  }

  /// Fetches Steam owned games via official Steam Web API if an API key is supplied.
  Future<List<LibraryGame>> fetchOwnedGamesViaApi({
    required String steamId64,
    required String apiKey,
  }) async {
    final uri = Uri.parse(
      'https://api.steampowered.com/IPlayerService/GetOwnedGames/v0001/'
      '?key=${Uri.encodeQueryComponent(apiKey)}'
      '&steamid=$steamId64'
      '&include_appinfo=1'
      '&include_played_free_games=1'
      '&format=json',
    );
    final resp = await _client
        .get(uri, headers: _headers())
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200) {
      throw Exception('Steam Web API returned HTTP ${resp.statusCode}');
    }
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final responseObj = decoded['response'] as Map<String, dynamic>? ?? {};
    final gamesList = responseObj['games'] as List<dynamic>? ?? [];
    return gamesList.whereType<Map<String, dynamic>>().map((g) {
      final appId = g['appid'].toString();
      final name = g['name']?.toString() ?? 'Steam App $appId';
      final playtime = (g['playtime_forever'] as num?)?.toInt() ?? 0;
      return buildSteamLibraryGame(
        appId: appId,
        title: name,
        playtimeMinutes: playtime,
      );
    }).toList();
  }

  /// Enriches raw Steam AppIDs (e.g. from dynamicstore/userdata/) into LibraryGame objects.
  Future<List<LibraryGame>> enrichAppIds(
    List<String> appIds, {
    int maxFetch = 40,
  }) async {
    final results = <LibraryGame>[];
    final subset = appIds.take(maxFetch).toList();
    const batchSize = 5;

    for (var i = 0; i < subset.length; i += batchSize) {
      final chunk = subset.sublist(
        i,
        (i + batchSize > subset.length) ? subset.length : i + batchSize,
      );
      final futures = chunk.map((appId) async {
        try {
          final resp = await _client
              .get(
                Uri.parse(
                  'https://store.steampowered.com/api/appdetails?appids=$appId&filters=basic',
                ),
                headers: _headers(),
              )
              .timeout(const Duration(seconds: 8));
          if (resp.statusCode == 200) {
            final data = jsonDecode(resp.body) as Map<String, dynamic>;
            final entry = data[appId] as Map<String, dynamic>?;
            if (entry != null && entry['success'] == true) {
              final info = entry['data'] as Map<String, dynamic>? ?? {};
              final name = info['name']?.toString();
              if (name != null && name.isNotEmpty) {
                return buildSteamLibraryGame(appId: appId, title: name);
              }
            }
          }
        } catch (_) {}
        return buildSteamLibraryGame(appId: appId, title: 'Steam App $appId');
      });
      results.addAll(await Future.wait(futures));
    }
    return results;
  }

  static LibraryGame buildSteamLibraryGame({
    required String appId,
    required String title,
    int playtimeMinutes = 0,
    bool claimedViaSentinel = false,
    DateTime? addedAt,
  }) {
    return LibraryGame(
      id: 'steam_$appId',
      title: title,
      store: StorePlatform.steam,
      steamAppId: appId,
      imageUrl:
          'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/library_600x900.jpg',
      headerUrl:
          'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/header.jpg',
      playtimeMinutes: playtimeMinutes,
      subtitle: playtimeMinutes > 0 ? '' : 'Steam Library',
      genres: const ['Steam PC'],
      storeUrl: 'https://store.steampowered.com/app/$appId/',
      claimedViaSentinel: claimedViaSentinel,
      addedAt: addedAt,
    );
  }

  /// Fetches live 100%-off / Free-to-Keep promotional games on Steam Store.
  Future<List<FreeDropItem>> fetchSteamFreePromotions() async {
    final drops = <FreeDropItem>[];
    try {
      final resp = await _client
          .get(
            Uri.parse(
              'https://store.steampowered.com/search/results/?maxprice=free&specials=1&json=1',
            ),
            headers: _headers(),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final items = decoded['items'] as List<dynamic>? ?? [];
        for (final raw in items.whereType<Map<String, dynamic>>()) {
          final name = raw['name']?.toString() ?? '';
          final logo = raw['logo']?.toString() ?? '';
          final appMatch = RegExp(r'/apps/(\d+)/').firstMatch(logo);
          final appId = appMatch?.group(1);
          if (name.isEmpty || appId == null) continue;

          // Resolve exact package subid & original price from Steam appdetails
          final details = await _fetchSteamAppPackageDetails(appId);
          if (!details.isFreeToKeep && details.subId == null) {
            continue;
          }

          drops.add(
            FreeDropItem(
              id: 'steam_free_$appId',
              title: name,
              store: StorePlatform.steam,
              source: 'Steam 100% Off Special',
              imageUrl:
                  'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/library_600x900.jpg',
              wideImageUrl:
                  'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/header.jpg',
              worthText: details.worthText,
              worthUsd: details.worthUsd,
              description: details.description.isNotEmpty
                  ? details.description
                  : 'Limited-time Steam 100% discount free-to-keep promotion.',
              instructions:
                  'Automatically claims via your authenticated Steam session or 1-tap Add to Account.',
              claimUrl: 'https://store.steampowered.com/app/$appId/',
              steamAppId: appId,
              steamSubId: details.subId,
              status: DropClaimStatus.available,
            ),
          );
        }
      }
    } catch (_) {}
    return drops;
  }

  Future<
      ({
        String? subId,
        bool isFreeToKeep,
        String worthText,
        double worthUsd,
        String description,
      })> _fetchSteamAppPackageDetails(String appId) async {
    try {
      final resp = await _client
          .get(
            Uri.parse(
              'https://store.steampowered.com/api/appdetails?appids=$appId&cc=US&l=en',
            ),
            headers: _headers(),
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final entry = decoded[appId] as Map<String, dynamic>?;
        if (entry != null && entry['success'] == true) {
          final data = entry['data'] as Map<String, dynamic>? ?? {};
          final desc = data['short_description']?.toString() ?? '';
          final priceOverview =
              data['price_overview'] as Map<String, dynamic>?;
          final initialCents =
              (priceOverview?['initial'] as num?)?.toInt() ?? 0;
          final finalCents = (priceOverview?['final'] as num?)?.toInt() ?? 0;
          final discountPct =
              (priceOverview?['discount_percent'] as num?)?.toInt() ?? 0;

          String? freeSubId;
          final groups = data['package_groups'] as List<dynamic>? ?? [];
          for (final grp in groups.whereType<Map<String, dynamic>>()) {
            final subs = grp['subs'] as List<dynamic>? ?? [];
            for (final sub in subs.whereType<Map<String, dynamic>>()) {
              final subFinal =
                  (sub['price_in_cents_with_discount'] as num?)?.toInt() ?? 999;
              if (subFinal == 0) {
                freeSubId = sub['packageid']?.toString();
                break;
              }
            }
            if (freeSubId != null) break;
          }
          if (freeSubId == null) {
            final pkgs = data['packages'] as List<dynamic>? ?? [];
            if (pkgs.isNotEmpty) {
              freeSubId = pkgs.first.toString();
            }
          }

          final worthUsd = initialCents > 0 ? initialCents / 100.0 : 0.0;
          final worthText = worthUsd > 0
              ? '\$${worthUsd.toStringAsFixed(2)}'
              : (data['is_free'] == true ? 'Free Promo' : 'FREE');

          return (
            subId: freeSubId,
            isFreeToKeep:
                discountPct >= 100 || (initialCents > 0 && finalCents == 0),
            worthText: worthText,
            worthUsd: worthUsd,
            description: desc,
          );
        }
      }
    } catch (_) {}
    return (
      subId: null,
      isFreeToKeep: false,
      worthText: 'FREE',
      worthUsd: 0.0,
      description: '',
    );
  }

  /// Claims a free Steam license using authenticated `steamLoginSecure` + `sessionid` cookies.
  Future<SteamClaimOutcome> claimFreeLicense({
    required String appId,
    String? subId,
    required Map<String, String> cookies,
  }) async {
    final steamLoginSecure = cookies['steamLoginSecure'] ?? '';
    final sessionId = cookies['sessionid'] ?? '';
    if (steamLoginSecure.isEmpty || sessionId.isEmpty) {
      return const SteamClaimOutcome(
        needsInteractive: true,
        message: 'Sign in to Steam first to enable automatic license claiming.',
      );
    }

    var resolvedSubId = subId;
    if (resolvedSubId == null || resolvedSubId.isEmpty) {
      final details = await _fetchSteamAppPackageDetails(appId);
      resolvedSubId = details.subId;
    }

    if (resolvedSubId == null || resolvedSubId.isEmpty) {
      return const SteamClaimOutcome(
        needsInteractive: true,
        message: 'Package ID unavailable; tap to claim directly on Steam.',
      );
    }

    try {
      final resp = await _client
          .post(
            Uri.parse(
              'https://store.steampowered.com/checkout/addfreelicense/$resolvedSubId',
            ),
            headers: {
              ..._headers(cookies),
              'Content-Type': 'application/x-www-form-urlencoded',
              'Origin': 'https://store.steampowered.com',
              'Referer': 'https://store.steampowered.com/app/$appId/',
            },
            body: 'action=add_to_cart&sessionid=${Uri.encodeQueryComponent(sessionId)}&ajax=1',
          )
          .timeout(const Duration(seconds: 15));

      final bodyLower = resp.body.toLowerCase();
      if (resp.statusCode == 200) {
        if (bodyLower.contains('already') ||
            bodyLower.contains('you already own')) {
          return const SteamClaimOutcome(
            alreadyOwned: true,
            message: 'Already owned in your Steam library.',
          );
        }
        if (bodyLower.contains('has been added') ||
            bodyLower.contains('your account now has') ||
            bodyLower.contains('"purchaseresultdetail":0') ||
            bodyLower.contains('"success":1') ||
            bodyLower.contains('addfreelicense')) {
          return const SteamClaimOutcome(
            claimed: true,
            message: 'Claimed directly to your Steam account!',
          );
        }
        if (bodyLower.contains('login') || bodyLower.contains('sign in')) {
          return const SteamClaimOutcome(
            needsInteractive: true,
            message: 'Steam session expired. Re-sign in to renew auto-claim.',
          );
        }
      }
      return SteamClaimOutcome(
        needsInteractive: true,
        message: 'Steam returned status ${resp.statusCode}; tap to verify.',
      );
    } catch (e) {
      return SteamClaimOutcome(
        needsInteractive: true,
        message: 'Network check paused: $e',
      );
    }
  }
}
