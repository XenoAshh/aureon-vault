import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/game_models.dart';
import 'content_filter_service.dart';
import 'currency_formatter.dart';

class EpicService {
  static const _userAgent = 'AureonVault/1.3 (flutter-client)';
  final http.Client _client;

  EpicService({http.Client? client}) : _client = client ?? http.Client();

  /// Fetches live currently-free & upcoming free games from Epic Games official storefront API.
  Future<List<FreeDropItem>> fetchEpicFreeGames({
    bool blockPacksAndDlc = true,
    bool blockAiAndComicSlop = true,
  }) async {
    final uri = Uri.parse(
      'https://store-site-backend-static-ipv4.ak.epicgames.com/freeGamesPromotions'
      '?locale=en-US&country=IN&allowCountries=IN',
    );
    try {
      final resp = await _client
          .get(uri, headers: {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 15));

      if (resp.statusCode != 200) {
        return [];
      }

      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final elements = ((decoded['data']?['Catalog']?['searchStore']
            ?['elements']) as List<dynamic>?) ??
        [];

    final drops = <FreeDropItem>[];
    final now = DateTime.now().toUtc();

    for (final raw in elements.whereType<Map<String, dynamic>>()) {
      final title = raw['title']?.toString() ?? '';
      if (title.isEmpty) continue;

      final description = raw['description']?.toString() ?? '';
      final categories = (raw['categories'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map((c) => c['path']?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
      final offerType = raw['offerType']?.toString() ?? '';

      if (offerType == 'DLC' || offerType == 'ADD_ON') continue;
      if (!ContentFilterService.isEligibleFreeGame(
        title: title,
        categories: categories,
        description: description,
        blockPacksAndDlc: blockPacksAndDlc,
        blockAiAndComicSlop: blockAiAndComicSlop,
      )) {
        continue;
      }

      final promotions = raw['promotions'] as Map<String, dynamic>?;
      if (promotions == null) continue;

      final activeGroups =
          promotions['promotionalOffers'] as List<dynamic>? ?? [];
      final upcomingGroups =
          promotions['upcomingPromotionalOffers'] as List<dynamic>? ?? [];

      Map<String, dynamic>? activeOffer;
      for (final grp in activeGroups.whereType<Map<String, dynamic>>()) {
        final offers = grp['promotionalOffers'] as List<dynamic>? ?? [];
        for (final off in offers.whereType<Map<String, dynamic>>()) {
          final pct =
              (off['discountSetting']?['discountPercentage'] as num?)?.toInt();
          if (pct == 0) {
            activeOffer = off;
            break;
          }
        }
        if (activeOffer != null) break;
      }

      Map<String, dynamic>? upcomingOffer;
      if (activeOffer == null) {
        for (final grp in upcomingGroups.whereType<Map<String, dynamic>>()) {
          final offers = grp['promotionalOffers'] as List<dynamic>? ?? [];
          for (final off in offers.whereType<Map<String, dynamic>>()) {
            final pct = (off['discountSetting']?['discountPercentage'] as num?)
                ?.toInt();
            if (pct == 0) {
              upcomingOffer = off;
              break;
            }
          }
          if (upcomingOffer != null) break;
        }
      }

      if (activeOffer == null && upcomingOffer == null) continue;

      final chosen = activeOffer ?? upcomingOffer!;
      final startDate =
          DateTime.tryParse(chosen['startDate']?.toString() ?? '');
      final endDate = DateTime.tryParse(chosen['endDate']?.toString() ?? '');

      final isCurrentlyActive = activeOffer != null &&
          (startDate == null || !now.isBefore(startDate)) &&
          (endDate == null || now.isBefore(endDate));

      final priceInfo =
          raw['price']?['totalPrice'] as Map<String, dynamic>? ?? {};
      final originalPriceMinor =
          (priceInfo['originalPrice'] as num?)?.toInt() ?? 0;
      final discountPriceMinor =
          (priceInfo['discountPrice'] as num?)?.toInt() ?? 0;
      final currencyCode =
          priceInfo['currencyCode']?.toString().toUpperCase() ?? 'USD';
      final minorVal = originalPriceMinor / 100.0;
      final worthInr = currencyCode == 'INR'
          ? minorVal
          : CurrencyFormatter.usdToInr(minorVal);
      final worthUsd = currencyCode == 'INR'
          ? minorVal / CurrencyFormatter.inrPerUsd
          : minorVal;

      // Also skip non-free items unless explicitly 0 discountPrice when active
      if (isCurrentlyActive &&
          discountPriceMinor > 0 &&
          originalPriceMinor > 0) {
        continue;
      }

      String tallImg = '';
      String wideImg = '';
      final keyImages = raw['keyImages'] as List<dynamic>? ?? [];
      for (final img in keyImages.whereType<Map<String, dynamic>>()) {
        final type = img['type']?.toString() ?? '';
        final url = img['url']?.toString() ?? '';
        if (url.isEmpty) continue;
        if (type == 'OfferImageTall' || type == 'Thumbnail') {
          tallImg = url;
        } else if (type == 'OfferImageWide' ||
            type == 'DieselStoreFrontWide' ||
            type == 'VaultClosed') {
          wideImg = url;
        }
      }
      if (tallImg.isEmpty) tallImg = wideImg;
      if (wideImg.isEmpty) wideImg = tallImg;

      var slug = '';
      final mappings =
          raw['catalogNs']?['mappings'] as List<dynamic>? ?? [];
      for (final m in mappings.whereType<Map<String, dynamic>>()) {
        if (m['pageType'] == 'productHome' &&
            (m['pageSlug']?.toString().isNotEmpty ?? false)) {
          slug = m['pageSlug'].toString();
          break;
        }
      }
      if (slug.isEmpty) {
        slug = raw['productSlug']?.toString() ?? '';
      }
      if (slug.isEmpty || slug == '[]') {
        slug = raw['urlSlug']?.toString() ?? '';
      }
      slug = slug.replaceAll('/home', '');
      final claimUrl = slug.isNotEmpty && slug != '[]'
          ? 'https://store.epicgames.com/en-US/p/$slug'
          : 'https://store.epicgames.com/en-US/free-games';

      final offerId = raw['id']?.toString() ?? title;
      final ns = raw['namespace']?.toString() ?? '';

      drops.add(
        FreeDropItem(
          id: 'epic_free_$offerId',
          title: title,
          store: StorePlatform.epic,
          source: 'Epic Games Official Store',
          imageUrl: tallImg,
          wideImageUrl: wideImg,
          worthText: worthInr > 0 ? CurrencyFormatter.formatInr(worthInr) : 'FREE',
          worthUsd: worthUsd,
          description: raw['description']?.toString() ??
              'Free on the Epic Games Store for a limited window.',
          instructions: isCurrentlyActive
              ? 'Active free giveaway on Epic Games Store. Sign in to claim or complete 1-tap order.'
              : 'Upcoming scheduled Epic Games drop. Auto-Sentinel will alert and prepare claim when unlocked.',
          claimUrl: claimUrl,
          epicOfferId: offerId,
          epicNamespace: ns,
          startDate: startDate,
          endDate: endDate,
          status: isCurrentlyActive
              ? DropClaimStatus.available
              : DropClaimStatus.upcoming,
        ),
      );
    }

    // Active drops first, then upcoming
    drops.sort((a, b) {
      if (a.status == b.status) return 0;
      if (a.status == DropClaimStatus.available) return -1;
      return 1;
    });
    return drops;
    } catch (_) {
      return [];
    }
  }

  /// Parses Epic Games order history / library JSON returned by authenticated script or API.
  static List<LibraryGame> parseEpicLibraryPayload(
    List<dynamic> rawEntries,
  ) {
    final seen = <String>{};
    final games = <LibraryGame>[];

    for (final entry in rawEntries.whereType<Map<String, dynamic>>()) {
      final title = (entry['title'] ??
              entry['description'] ??
              entry['appName'] ??
              '')
          .toString()
          .trim();
      if (title.isEmpty || ContentFilterService.isSuspiciousOfferTitle(title)) {
        continue;
      }
      final key = title.toLowerCase();
      if (!seen.add(key)) continue;

      final namespace = entry['namespace']?.toString() ?? '';
      final catalogId =
          (entry['catalogItemId'] ?? entry['offerId'] ?? entry['id'] ?? '')
              .toString();
      final slug = entry['slug']?.toString() ?? '';
      final imageUrl = entry['imageUrl']?.toString() ?? '';
      final subtitle = entry['subtitle']?.toString() ?? 'Epic Games Library';

      games.add(
        LibraryGame(
          id: 'epic_${catalogId.isNotEmpty ? catalogId : key.hashCode}',
          title: title,
          store: StorePlatform.epic,
          epicNamespace: namespace.isNotEmpty ? namespace : null,
          epicCatalogId: catalogId.isNotEmpty ? catalogId : null,
          imageUrl: imageUrl,
          headerUrl: imageUrl,
          subtitle: subtitle,
          genres: const ['Epic Games'],
          storeUrl: slug.isNotEmpty
              ? 'https://store.epicgames.com/en-US/p/$slug'
              : 'https://store.epicgames.com/en-US/free-games',
        ),
      );
    }
    return games;
  }

  /// Fetches owned Epic Games titles directly via saved session cookies using Epic's paginated order history API.
  Future<({String? displayName, String? accountId, List<LibraryGame> games})>
      fetchOwnedGamesFromCookies(Map<String, String> cookies) async {
    if (cookies.isEmpty) {
      return (displayName: null, accountId: null, games: <LibraryGame>[]);
    }

    final cookieHeader =
        cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');

    for (final origin in const [
      'https://accounts.epicgames.com',
      'https://www.epicgames.com',
    ]) {
      final headers = <String, String>{
        'User-Agent': _userAgent,
        'Accept': 'application/json, text/plain, */*',
        'Cookie': cookieHeader,
        'Referer': '$origin/account/transactions/purchases',
        'X-Requested-With': 'XMLHttpRequest',
      };

      String? displayName;
      String? accountId;
      try {
        final accResp = await _client
            .get(Uri.parse('$origin/account/v2/ajaxGetAccountInfo'), headers: headers)
            .timeout(const Duration(seconds: 10));
        if (accResp.statusCode == 200 && accResp.body.trimLeft().startsWith('{')) {
          final accMap = jsonDecode(accResp.body) as Map<String, dynamic>;
          displayName = (accMap['displayName'] ?? accMap['name'])?.toString();
          accountId = (accMap['accountId'] ?? accMap['id'])?.toString();
        }
      } catch (_) {}

      final rawItems = <Map<String, dynamic>>[];
      var pageToken = '';
      var gotOrderResponse = false;

      for (var page = 0; page < 15; page++) {
        try {
          final uri = Uri.parse(
            '$origin/account/v2/payment/ajaxGetOrderHistory'
            '?sortDir=DESC&sortBy=DATE&nextPageToken=${Uri.encodeQueryComponent(pageToken)}&locale=en-US',
          );
          final resp = await _client
              .get(uri, headers: headers)
              .timeout(const Duration(seconds: 12));
          if (resp.statusCode != 200 || !resp.body.trimLeft().startsWith('{')) {
            break;
          }
          gotOrderResponse = true;
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          final orders = data['orders'] as List<dynamic>? ?? [];
          if (orders.isEmpty) break;

          for (final order in orders.whereType<Map<String, dynamic>>()) {
            final orderType = order['orderType']?.toString().toUpperCase() ?? '';
            if (orderType == 'REFUND') continue;
            final items = order['items'] as List<dynamic>? ?? [];
            for (final it in items.whereType<Map<String, dynamic>>()) {
              rawItems.add({
                'title': it['description'] ?? '',
                'namespace': it['namespace'] ?? '',
                'offerId': it['offerId'] ?? '',
                'catalogItemId': it['offerId'] ?? it['id'] ?? '',
                'id': it['offerId'] ?? it['description'] ?? '',
              });
            }
          }

          final nextToken = data['nextPageToken']?.toString() ?? '';
          if (nextToken.isEmpty || nextToken == pageToken) break;
          pageToken = nextToken;
        } catch (_) {
          break;
        }
      }

      if (gotOrderResponse || rawItems.isNotEmpty) {
        return (
          displayName: displayName,
          accountId: accountId,
          games: parseEpicLibraryPayload(rawItems),
        );
      }
    }

    return (displayName: null, accountId: null, games: <LibraryGame>[]);
  }

  /// Verifies against authenticated Epic order history whether [title] or [offerId]
  /// exists in the user's Epic Games account.
  Future<AccountOwnershipStatus> verifyGameInAccount({
    required String title,
    String? offerId,
    required Map<String, String> cookies,
  }) async {
    if (cookies.isEmpty) return AccountOwnershipStatus.unverifiable;

    final fetched = await fetchOwnedGamesFromCookies(cookies);
    if (fetched.games.isEmpty && fetched.accountId == null) {
      return AccountOwnershipStatus.unverifiable;
    }

    final normTarget = _normalizeTitle(title);
    for (final g in fetched.games) {
      if (offerId != null &&
          offerId.isNotEmpty &&
          g.epicCatalogId == offerId) {
        return AccountOwnershipStatus.confirmedOwned;
      }
      final gNorm = _normalizeTitle(g.title);
      if (gNorm.isNotEmpty &&
          (gNorm == normTarget ||
              (normTarget.length >= 5 && gNorm.contains(normTarget)) ||
              (gNorm.length >= 5 && normTarget.contains(gNorm)))) {
        return AccountOwnershipStatus.confirmedOwned;
      }
    }

    return fetched.games.isNotEmpty
        ? AccountOwnershipStatus.confirmedMissing
        : AccountOwnershipStatus.unverifiable;
  }

  static String _normalizeTitle(String raw) => raw
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}
