import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/game_models.dart';
import 'content_filter_service.dart';
import 'currency_formatter.dart';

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

  /// Enriches raw Steam AppIDs into LibraryGame objects with real hashed artwork URLs (strictly real games only, no DLCs/tools/videos).
  Future<List<LibraryGame>> enrichAppIds(
    List<String> appIds, {
    int maxFetch = 45,
    bool onlyRealGames = true,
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
                  'https://store.steampowered.com/api/appdetails?appids=$appId&cc=IN&l=en&filters=basic',
                ),
                headers: _headers(),
              )
              .timeout(const Duration(seconds: 8));
          if (resp.statusCode == 200) {
            final data = jsonDecode(resp.body) as Map<String, dynamic>;
            final entry = data[appId] as Map<String, dynamic>?;
            if (entry != null && entry['success'] == true) {
              final info = entry['data'] as Map<String, dynamic>? ?? {};
              final appType = info['type']?.toString().toLowerCase() ?? '';
              if (onlyRealGames && appType.isNotEmpty && appType != 'game') {
                return null;
              }
              final name = info['name']?.toString().trim() ?? '';
              final header = info['header_image']?.toString();
              final capsule = info['capsule_image']?.toString();
              if (name.isNotEmpty &&
                  !ContentFilterService.isSuspiciousOfferTitle(name)) {
                return buildSteamLibraryGame(
                  appId: appId,
                  title: name,
                  resolvedHeaderUrl: header,
                  resolvedCapsuleUrl: capsule,
                );
              }
            }
          }
        } catch (_) {}
        return null;
      });
      final resolved = await Future.wait(futures);
      for (final g in resolved) {
        if (g != null) results.add(g);
      }
    }
    return results;
  }

  static LibraryGame buildSteamLibraryGame({
    required String appId,
    required String title,
    int playtimeMinutes = 0,
    bool claimedViaSentinel = false,
    bool installedOnPc = false,
    String? launchUri,
    String? resolvedHeaderUrl,
    String? resolvedCapsuleUrl,
    DateTime? addedAt,
  }) {
    final portrait =
        'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/library_600x900.jpg';
    final header = resolvedHeaderUrl?.isNotEmpty == true
        ? resolvedHeaderUrl!
        : 'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/header.jpg';
    final fallbacks = <String>[
      if (resolvedHeaderUrl?.isNotEmpty == true) resolvedHeaderUrl!,
      'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/library_600x900_2x.jpg',
      'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/header.jpg',
      if (resolvedCapsuleUrl?.isNotEmpty == true) resolvedCapsuleUrl!,
    ];

    return LibraryGame(
      id: 'steam_$appId',
      title: title,
      store: StorePlatform.steam,
      steamAppId: appId,
      imageUrl: portrait,
      headerUrl: header,
      fallbackUrls: fallbacks,
      playtimeMinutes: playtimeMinutes,
      subtitle: installedOnPc
          ? 'Installed on PC'
          : (playtimeMinutes > 0 ? '' : 'Steam Library'),
      genres: const ['Steam PC'],
      storeUrl: 'https://store.steampowered.com/app/$appId/',
      claimedViaSentinel: claimedViaSentinel,
      installedOnPc: installedOnPc,
      launchUri: launchUri ?? 'steam://rungameid/$appId',
      addedAt: addedAt,
    );
  }

  /// Fetches live 100%-off / Free-to-Keep full games on Steam Store (excluding starter packs, DLCs, and AI slop).
  Future<List<FreeDropItem>> fetchSteamFreePromotions({
    bool blockPacksAndDlc = true,
    bool blockAiAndComicSlop = true,
  }) async {
    final drops = <FreeDropItem>[];
    try {
      final resp = await _client
          .get(
            Uri.parse(
              'https://store.steampowered.com/search/results/?maxprice=free&specials=1&category1=998&json=1',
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

          if (!ContentFilterService.isEligibleFreeGame(
            title: name,
            blockPacksAndDlc: blockPacksAndDlc,
            blockAiAndComicSlop: blockAiAndComicSlop,
          )) {
            continue;
          }

          final details = await _fetchSteamAppPackageDetails(appId);
          if (!details.isFreeToKeep) continue;

          if (!ContentFilterService.isEligibleFreeGame(
            title: name,
            steamAppType: details.appType,
            genres: details.genres,
            description: '${details.description} ${details.fullDisclosureText}',
            blockPacksAndDlc: blockPacksAndDlc,
            blockAiAndComicSlop: blockAiAndComicSlop,
          )) {
            continue;
          }

          final wideArt = details.headerImage.isNotEmpty
              ? details.headerImage
              : 'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/header.jpg';

          drops.add(
            FreeDropItem(
              id: 'steam_free_$appId',
              title: name,
              store: StorePlatform.steam,
              source: 'Steam 100% Off Special',
              imageUrl:
                  'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/library_600x900.jpg',
              wideImageUrl: wideArt,
              worthText: details.worthText,
              worthUsd: details.worthUsd,
              description: details.description.isNotEmpty
                  ? details.description
                  : 'Limited-time Steam 100% discount free-to-keep game.',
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
        String appType,
        List<String> genres,
        String worthText,
        double worthUsd,
        String description,
        String fullDisclosureText,
        String headerImage,
      })> _fetchSteamAppPackageDetails(String appId) async {
    try {
      final resp = await _client
          .get(
            Uri.parse(
              'https://store.steampowered.com/api/appdetails?appids=$appId&cc=IN&l=en',
            ),
            headers: _headers(),
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final entry = decoded[appId] as Map<String, dynamic>?;
        if (entry != null && entry['success'] == true) {
          final data = entry['data'] as Map<String, dynamic>? ?? {};
          final appType = data['type']?.toString() ?? 'game';
          final desc = data['short_description']?.toString() ?? '';
          final detailed = data['detailed_description']?.toString() ?? '';
          final about = data['about_the_game']?.toString() ?? '';
          final headerImg = data['header_image']?.toString() ?? '';
          final genreList = (data['genres'] as List<dynamic>? ?? [])
              .whereType<Map<String, dynamic>>()
              .map((g) => g['description']?.toString() ?? '')
              .where((s) => s.isNotEmpty)
              .toList();

          final priceOverview =
              data['price_overview'] as Map<String, dynamic>?;
          final currencyCode =
              priceOverview?['currency']?.toString().toUpperCase() ?? 'INR';
          final initialMinor =
              (priceOverview?['initial'] as num?)?.toInt() ?? 0;
          final finalMinor = (priceOverview?['final'] as num?)?.toInt() ?? 0;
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

          final minorVal = initialMinor > 0 ? initialMinor / 100.0 : 0.0;
          final worthInr = currencyCode == 'INR'
              ? minorVal
              : CurrencyFormatter.usdToInr(minorVal);
          final worthUsd = currencyCode == 'INR'
              ? minorVal / CurrencyFormatter.inrPerUsd
              : minorVal;
          final worthText = worthInr > 0
              ? CurrencyFormatter.formatInr(worthInr)
              : (data['is_free'] == true ? 'Free Promo' : 'FREE');

          return (
            subId: freeSubId,
            isFreeToKeep:
                discountPct >= 100 || (initialMinor > 0 && finalMinor == 0),
            appType: appType,
            genres: genreList,
            worthText: worthText,
            worthUsd: worthUsd,
            description: desc,
            fullDisclosureText: '$detailed $about',
            headerImage: headerImg,
          );
        }
      }
    } catch (_) {}
    return (
      subId: null,
      isFreeToKeep: false,
      appType: 'unknown',
      genres: const <String>[],
      worthText: 'FREE',
      worthUsd: 0.0,
      description: '',
      fullDisclosureText: '',
      headerImage: '',
    );
  }

  /// Fetches owned Steam app IDs directly from Steam's dynamicstore userdata endpoint.
  Future<Set<String>> fetchOwnedAppIds(Map<String, String> cookies) async {
    if (cookies.isEmpty) return {};
    try {
      final resp = await _client
          .get(
            Uri.parse('https://store.steampowered.com/dynamicstore/userdata/'),
            headers: _headers(cookies),
          )
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final map = jsonDecode(resp.body) as Map<String, dynamic>;
        final owned = map['rgOwnedApps'] as List<dynamic>? ?? [];
        return owned.map((e) => e.toString()).toSet();
      }
    } catch (_) {}
    return {};
  }

  /// Parses Steam's `steamcommunity.com/.../games/?tab=all` HTML (`#gameslist_config` `data-profile-gameslist` or `var rgGames`).
  static List<LibraryGame> parseSteamGamesListConfigHtml(String html) {
    if (html.isEmpty) return [];
    final games = <LibraryGame>[];
    final seen = <String>{};

    void absorbList(List<dynamic> list) {
      for (final raw in list.whereType<Map<String, dynamic>>()) {
        if (raw['family_shared'] == true ||
            raw['is_borrowed'] == true ||
            raw['bIsBorrowed'] == true ||
            raw['shared'] == true ||
            raw['from_family'] == true ||
            (raw['lender_steamid']?.toString().isNotEmpty ?? false)) {
          continue;
        }
        final appId = raw['appid']?.toString().trim() ?? '';
        final title = raw['name']?.toString().trim() ?? '';
        if (appId.isEmpty ||
            !RegExp(r'^\d+$').hasMatch(appId) ||
            title.isEmpty ||
            ContentFilterService.isSuspiciousOfferTitle(title)) {
          continue;
        }
        if (!seen.add(appId)) continue;
        final playtime = (raw['playtime_forever'] as num?)?.toInt() ?? 0;
        games.add(
          buildSteamLibraryGame(
            appId: appId,
            title: title,
            playtimeMinutes: playtime,
          ),
        );
      }
    }

    final attrMatch = RegExp(
      r'''data-profile-gameslist\s*=\s*(?:"([^"]+)"|'([^']+)')''',
      caseSensitive: false,
    ).firstMatch(html);
    if (attrMatch != null) {
      final escaped = attrMatch.group(1) ?? attrMatch.group(2) ?? '';
      if (escaped.isNotEmpty) {
        final jsonText = escaped
            .replaceAll('&quot;', '"')
            .replaceAll('&#34;', '"')
            .replaceAll('&apos;', "'")
            .replaceAll('&#39;', "'")
            .replaceAll('&#x27;', "'")
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .replaceAll('&amp;', '&');
        try {
          final decoded = jsonDecode(jsonText);
          if (decoded is Map<String, dynamic>) {
            final rg = decoded['rgGames'] as List<dynamic>? ?? [];
            absorbList(rg);
          } else if (decoded is List<dynamic>) {
            absorbList(decoded);
          }
        } catch (_) {}
      }
    }

    if (games.isEmpty) {
      final scriptMatch = RegExp(
        r'var\s+rgGames\s*=\s*(\[[\s\S]*?\]);',
        caseSensitive: false,
      ).firstMatch(html);
      if (scriptMatch != null) {
        try {
          final list = jsonDecode(scriptMatch.group(1)!) as List<dynamic>;
          absorbList(list);
        } catch (_) {}
      }
    }

    return games;
  }

  /// Parses Steam's `/games/?tab=all&xml=1` feed into owned `LibraryGame` entries.
  static List<LibraryGame> parseSteamXmlGames(String xml) {
    if (xml.isEmpty || !xml.contains('<game>')) return [];
    final games = <LibraryGame>[];
    final seen = <String>{};
    final blockRe = RegExp(r'<game>([\s\S]*?)</game>', caseSensitive: false);
    final idRe = RegExp(r'<appID>\s*(\d+)\s*</appID>', caseSensitive: false);
    final nameRe = RegExp(
      r'<name>\s*(?:<!\[CDATA\[([\s\S]*?)\]\]>|([^<]*))\s*</name>',
      caseSensitive: false,
    );
    final hrsRe = RegExp(
      r'<hoursOnRecord>\s*([\d.,]+)\s*</hoursOnRecord>',
      caseSensitive: false,
    );

    for (final m in blockRe.allMatches(xml)) {
      final block = m.group(1) ?? '';
      final appId = idRe.firstMatch(block)?.group(1)?.trim() ?? '';
      final nMatch = nameRe.firstMatch(block);
      var title = (nMatch?.group(1) ?? nMatch?.group(2) ?? '').trim();
      title = title
          .replaceAll('&amp;', '&')
          .replaceAll('&apos;', "'")
          .replaceAll('&#39;', "'")
          .replaceAll('&quot;', '"');
      if (appId.isEmpty ||
          title.isEmpty ||
          ContentFilterService.isSuspiciousOfferTitle(title)) {
        continue;
      }
      if (!seen.add(appId)) continue;
      final hrsStr =
          (hrsRe.firstMatch(block)?.group(1) ?? '0').replaceAll(',', '');
      final mins = ((double.tryParse(hrsStr) ?? 0.0) * 60.0).round();
      games.add(
        buildSteamLibraryGame(
          appId: appId,
          title: title,
          playtimeMinutes: mins,
        ),
      );
    }
    return games;
  }

  /// Syncs strictly YOUR OWN owned Steam games (never Steam Family shared games) using cookies and/or API key.
  Future<List<LibraryGame>> fetchOwnedGamesFromCookies(
    Map<String, String> cookies, {
    String? fallbackSteamId64,
    String? fallbackApiKey,
  }) async {
    final steamId =
        extractSteamId64FromCookie(cookies['steamLoginSecure']) ??
            (fallbackSteamId64?.isNotEmpty == true ? fallbackSteamId64 : null);
    if (cookies.isEmpty && (steamId == null || steamId.isEmpty)) {
      return [];
    }

    // `dynamicstore/userdata` `rgOwnedApps` contains ONLY direct account licenses (excludes Steam Family shared games).
    final directOwnedSet =
        cookies.isNotEmpty ? await fetchOwnedAppIds(cookies) : <String>{};

    final byAppId = <String, LibraryGame>{};

    // 1. Official Steam Web API `GetOwnedGames` (strictly own library only, no family-shared games).
    if (steamId != null &&
        steamId.isNotEmpty &&
        fallbackApiKey != null &&
        fallbackApiKey.trim().isNotEmpty) {
      try {
        final apiGames = await fetchOwnedGamesViaApi(
          steamId64: steamId,
          apiKey: fallbackApiKey.trim(),
        );
        for (final g in apiGames) {
          if (g.steamAppId != null &&
              !ContentFilterService.isSuspiciousOfferTitle(g.title)) {
            byAppId[g.steamAppId!] = g;
          }
        }
      } catch (_) {}
    }

    // `store.steampowered.com/account/licenses/` holds ONLY direct account licenses (paid + free like Aimlabs, zero Family Sharing).
    final licenseNames =
        cookies.isNotEmpty ? await fetchAccountLicenseNormalizedNames(cookies) : <String>{};

    bool isDirectOrLicensed(LibraryGame g) {
      final appId = g.steamAppId ?? '';
      if (directOwnedSet.isEmpty && licenseNames.isEmpty) return true;
      if (directOwnedSet.contains(appId)) return true;
      return titleMatchesLicenseSet(g.title, licenseNames);
    }

    // 2. Steam Community XML library list -> cross-filtered against own licenses & rgOwnedApps.
    if (byAppId.isEmpty) {
      final xmlUrl = (steamId != null && steamId.isNotEmpty)
          ? 'https://steamcommunity.com/profiles/$steamId/games/?tab=all&xml=1'
          : 'https://steamcommunity.com/my/games/?tab=all&xml=1';
      try {
        final xmlResp = await _client
            .get(Uri.parse(xmlUrl), headers: _headers(cookies))
            .timeout(const Duration(seconds: 12));
        if (xmlResp.statusCode == 200) {
          for (final g in parseSteamXmlGames(xmlResp.body)) {
            final appId = g.steamAppId;
            if (appId == null || !isDirectOrLicensed(g)) continue;
            byAppId[appId] = g;
          }
        }
      } catch (_) {}
    }

    // 3. Steam Community React `#gameslist_config` JSON -> cross-filtered against own licenses & rgOwnedApps.
    if (byAppId.isEmpty) {
      final htmlUrl = (steamId != null && steamId.isNotEmpty)
          ? 'https://steamcommunity.com/profiles/$steamId/games/?tab=all'
          : 'https://steamcommunity.com/my/games/?tab=all';
      try {
        final htmlResp = await _client
            .get(Uri.parse(htmlUrl), headers: _headers(cookies))
            .timeout(const Duration(seconds: 12));
        if (htmlResp.statusCode == 200) {
          for (final g in parseSteamGamesListConfigHtml(htmlResp.body)) {
            final appId = g.steamAppId;
            if (appId == null || !isDirectOrLicensed(g)) continue;
            byAppId[appId] = g;
          }
        }
      } catch (_) {}
    }

    // 4. Resolve any remaining directOwnedSet games (real `type == game` only, including free games in account).
    if (directOwnedSet.isNotEmpty) {
      final missingIds =
          directOwnedSet.where((id) => !byAppId.containsKey(id)).toList();
      if (missingIds.isNotEmpty) {
        final enriched = await enrichAppIds(
          missingIds,
          maxFetch: 110,
          onlyRealGames: true,
        );
        for (final g in enriched) {
          if (g.steamAppId != null &&
              !ContentFilterService.isSuspiciousOfferTitle(g.title)) {
            byAppId[g.steamAppId!] = g;
          }
        }
      }
    }

    return byAppId.values.toList();
  }

  static String normalizeLicenseTitle(String raw) {
    return raw
        .toLowerCase()
        .replaceAll(
            RegExp(r'\b(complimentary|free on demand|steam store|retail|limited free promotional package)\b'),
            '')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
  }

  static bool titleMatchesLicenseSet(String gameTitle, Set<String> normalizedLicenses) {
    if (normalizedLicenses.isEmpty) return false;
    final norm = normalizeLicenseTitle(gameTitle);
    if (norm.isEmpty) return false;
    if (normalizedLicenses.contains(norm)) return true;
    for (final lic in normalizedLicenses) {
      if (lic == norm ||
          (lic.length >= 4 && lic.startsWith(norm)) ||
          (norm.length >= 4 && norm.startsWith(lic))) {
        return true;
      }
    }
    return false;
  }

  /// Parses Steam's `/account/licenses/` HTML table into normalized owned game/package names (excludes Family Sharing).
  static Set<String> parseAccountLicenseNamesHtml(String html) {
    if (html.isEmpty || !html.contains('account_table')) return {};
    final names = <String>{};
    final rowRe = RegExp(
      r'<tr[^>]*>[\s\S]*?<td[^>]*class="license_date_col"[^>]*>[\s\S]*?</td>\s*<td[^>]*>([\s\S]*?)</td>',
      caseSensitive: false,
    );
    for (final m in rowRe.allMatches(html)) {
      var cell = m.group(1) ?? '';
      // Remove nested action links like "Remove"
      cell = cell
          .replaceAll(RegExp(r'<div[^>]*class="free_license_remove_link"[\s\S]*?</div>', caseSensitive: false), '')
          .replaceAll(RegExp(r'<[^>]+>'), ' ')
          .replaceAll('&amp;', '&')
          .replaceAll('&quot;', '"')
          .replaceAll('&#39;', "'")
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final norm = normalizeLicenseTitle(cell);
      if (norm.length >= 2) {
        names.add(norm);
      }
    }
    return names;
  }

  Future<Set<String>> fetchAccountLicenseNormalizedNames(
      Map<String, String> cookies) async {
    if (cookies.isEmpty) return {};
    try {
      final resp = await _client
          .get(
            Uri.parse('https://store.steampowered.com/account/licenses/'),
            headers: _headers(cookies),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        return parseAccountLicenseNamesHtml(resp.body);
      }
    } catch (_) {}
    return {};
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
        message: 'Sign in to Steam first to auto-claim free games.',
      );
    }

    // Check if already owned before posting
    final ownedBefore = await fetchOwnedAppIds(cookies);
    if (ownedBefore.contains(appId)) {
      return const SteamClaimOutcome(
        alreadyOwned: true,
        message: 'Already owned in your Steam library.',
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
        message: 'Open Steam page to confirm free license.',
      );
    }

    final endpoints = [
      'https://store.steampowered.com/checkout/addfreelicense/$resolvedSubId',
      'https://store.steampowered.com/freelicense/addfreelicense/$resolvedSubId',
    ];

    for (final ep in endpoints) {
      try {
        final resp = await _client
            .post(
              Uri.parse(ep),
              headers: {
                ..._headers(cookies),
                'Content-Type': 'application/x-www-form-urlencoded',
                'Origin': 'https://store.steampowered.com',
                'Referer': 'https://store.steampowered.com/app/$appId/',
              },
              body:
                  'action=add_to_cart&sessionid=${Uri.encodeQueryComponent(sessionId)}&ajax=true',
            )
            .timeout(const Duration(seconds: 12));

        final bodyLower = resp.body.toLowerCase();
        if (resp.statusCode == 200) {
          if (bodyLower.contains('already') ||
              bodyLower.contains('you already own')) {
            return const SteamClaimOutcome(
              alreadyOwned: true,
              message: 'Already owned in your Steam library.',
            );
          }
          if (bodyLower == '[]' ||
              bodyLower.contains('has been added') ||
              bodyLower.contains('your account now has') ||
              bodyLower.contains('"purchaseresultdetail":0') ||
              bodyLower.contains('"success":1')) {
            return const SteamClaimOutcome(
              claimed: true,
              message: 'Claimed directly to your Steam account!',
            );
          }
        }
      } catch (_) {}
    }

    // Re-check dynamicstore userdata to verify if Steam added it silently
    final ownedAfter = await fetchOwnedAppIds(cookies);
    if (ownedAfter.contains(appId)) {
      return const SteamClaimOutcome(
        claimed: true,
        message: 'Verified added to your Steam account!',
      );
    }

    return const SteamClaimOutcome(
      needsInteractive: true,
      message: 'Tap to finish claiming on Steam Store.',
    );
  }

  /// Verifies against live authenticated Steam endpoints whether [appId] or [title]
  /// is currently inside the user's Steam account.
  Future<AccountOwnershipStatus> verifyGameInAccount({
    required String title,
    String? appId,
    required Map<String, String> cookies,
  }) async {
    if ((cookies['steamLoginSecure']?.isEmpty ?? true) ||
        (cookies['sessionid']?.isEmpty ?? true)) {
      return AccountOwnershipStatus.unverifiable;
    }

    var checkedEndpoint = false;
    try {
      final resp = await _client
          .get(
            Uri.parse('https://store.steampowered.com/dynamicstore/userdata/'),
            headers: _headers(cookies),
          )
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200 && resp.body.trimLeft().startsWith('{')) {
        final map = jsonDecode(resp.body) as Map<String, dynamic>;
        final owned = (map['rgOwnedApps'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toSet();
        if (owned.isNotEmpty) {
          checkedEndpoint = true;
          if (appId != null && appId.isNotEmpty && owned.contains(appId)) {
            return AccountOwnershipStatus.confirmedOwned;
          }
        }
      }
    } catch (_) {}

    final licenses = await fetchAccountLicenseNormalizedNames(cookies);
    if (licenses.isNotEmpty) {
      checkedEndpoint = true;
      if (titleMatchesLicenseSet(title, licenses)) {
        return AccountOwnershipStatus.confirmedOwned;
      }
    }

    return checkedEndpoint
        ? AccountOwnershipStatus.confirmedMissing
        : AccountOwnershipStatus.unverifiable;
  }
}
