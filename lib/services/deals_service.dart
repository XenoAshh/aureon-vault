import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/game_models.dart';
import 'content_filter_service.dart';

class StoreInfo {
  final String id;
  final String name;
  final bool isActive;
  final String bannerUrl;

  const StoreInfo({
    required this.id,
    required this.name,
    required this.isActive,
    required this.bannerUrl,
  });
}

class DealsService {
  static const _userAgent = 'AureonVault/1.0 (flutter-mobile-client)';
  final http.Client _client;
  Map<String, StoreInfo> _storesCache = {};

  DealsService({http.Client? client}) : _client = client ?? http.Client();

  Map<String, String> get _headers => const {
        'User-Agent': _userAgent,
        'Accept': 'application/json',
      };

  Future<Map<String, StoreInfo>> fetchStores() async {
    if (_storesCache.isNotEmpty) return _storesCache;
    try {
      final resp = await _client
          .get(
            Uri.parse('https://www.cheapshark.com/api/1.0/stores'),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>;
        final map = <String, StoreInfo>{};
        for (final item in list.whereType<Map<String, dynamic>>()) {
          final id = item['storeID']?.toString() ?? '';
          final name = item['storeName']?.toString() ?? 'Store';
          final active = item['isActive'] == 1 || item['isActive'] == true;
          final banner = item['images']?['banner']?.toString() ?? '';
          if (id.isNotEmpty) {
            map[id] = StoreInfo(
              id: id,
              name: name,
              isActive: active,
              bannerUrl: banner.isNotEmpty
                  ? 'https://www.cheapshark.com$banner'
                  : '',
            );
          }
        }
        _storesCache = map;
      }
    } catch (_) {}
    return _storesCache;
  }

  /// Searches deeply discounted games across 35+ online stores via CheapShark + GOG + Steam Specials.
  Future<List<GameDeal>> fetchMultiStoreDeals({
    String query = '',
    int minSavingsPercent = 50,
    double? maxPrice,
    String? storeId,
    String sortBy = 'Savings', // Savings, DealRating, Price, Metacritic
    int pageSize = 40,
  }) async {
    final stores = await fetchStores();
    final deals = <GameDeal>[];

    // 1. CheapShark Multi-Store Query (covers Steam, Epic, GOG, Fanatical, GMG, GamersGate, GameBillet, Humble, etc.)
    try {
      final params = <String, String>{
        'onSale': '1',
        'pageSize': '$pageSize',
        'sortBy': sortBy,
      };
      if (query.trim().isNotEmpty) {
        params['title'] = query.trim();
      }
      if (maxPrice != null) {
        params['upperPrice'] = maxPrice.toStringAsFixed(0);
      }
      if (storeId != null && storeId.isNotEmpty && storeId != 'all') {
        params['storeID'] = storeId;
      }
      if (minSavingsPercent > 0 && query.trim().isEmpty) {
        // CheapShark doesn't have a minSavings query param directly; we fetch sorted by Savings/DealRating and filter cleanly.
        params['AAA'] = minSavingsPercent >= 80 ? '0' : '0';
      }

      final uri = Uri.https('www.cheapshark.com', '/api/1.0/deals', params);
      final resp = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 15));

      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>;
        for (final item in list.whereType<Map<String, dynamic>>()) {
          final savings = double.tryParse(item['savings']?.toString() ?? '0')
                  ?.round() ??
              0;
          if (query.trim().isEmpty && savings < minSavingsPercent) continue;

          final sid = item['storeID']?.toString() ?? '';
          final sName = stores[sid]?.name ?? _fallbackStoreName(sid);
          final steamAppId = item['steamAppID']?.toString();
          final thumb = item['thumb']?.toString() ?? '';
          final dealId = item['dealID']?.toString() ?? '';
          final salePrice =
              double.tryParse(item['salePrice']?.toString() ?? '0') ?? 0.0;
          final normalPrice =
              double.tryParse(item['normalPrice']?.toString() ?? '0') ?? 0.0;
          final dealRating =
              double.tryParse(item['dealRating']?.toString() ?? '0') ?? 0.0;
          final metacritic =
              int.tryParse(item['metacriticScore']?.toString() ?? '0') ?? 0;
          final steamPct =
              int.tryParse(item['steamRatingPercent']?.toString() ?? '0') ?? 0;
          final steamText = item['steamRatingText']?.toString() ?? '';

          final betterHeader = (steamAppId != null && steamAppId.isNotEmpty)
              ? 'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$steamAppId/library_600x900.jpg'
              : thumb;

          deals.add(
            GameDeal(
              dealId: dealId,
              title: item['title']?.toString() ?? 'Unknown Title',
              storeName: sName,
              storeId: sid,
              storePlatform: StorePlatformExt.fromString(sName),
              salePrice: salePrice,
              normalPrice: normalPrice,
              savingsPercent: savings,
              dealRating: dealRating,
              metacriticScore: metacritic,
              steamRatingText: steamText,
              steamRatingPercent: steamPct,
              thumbUrl: betterHeader.isNotEmpty ? betterHeader : thumb,
              headerUrl: (steamAppId != null && steamAppId.isNotEmpty)
                  ? 'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$steamAppId/header.jpg'
                  : thumb,
              dealUrl: 'https://www.cheapshark.com/redirect?dealID=$dealId',
              steamAppId: steamAppId,
            ),
          );
        }
      }
    } catch (_) {}

    // 2. Also pull live GOG deep discounts when viewing All Stores or GOG
    if ((storeId == null || storeId == 'all' || storeId == '7') &&
        query.trim().isEmpty) {
      final gogDeals = await _fetchGogDiscounts(minSavingsPercent);
      final existingTitles = deals.map((d) => d.title.toLowerCase()).toSet();
      for (final g in gogDeals) {
        if (!existingTitles.contains(g.title.toLowerCase())) {
          deals.add(g);
        }
      }
    }

    // 3. Also pull Steam live Featured Specials when viewing All Stores or Steam
    if ((storeId == null || storeId == 'all' || storeId == '1') &&
        query.trim().isEmpty &&
        minSavingsPercent <= 75) {
      final steamFeatured = await _fetchSteamFeaturedSpecials(minSavingsPercent);
      final existingTitles = deals.map((d) => d.title.toLowerCase()).toSet();
      for (final s in steamFeatured) {
        if (!existingTitles.contains(s.title.toLowerCase())) {
          deals.add(s);
        }
      }
    }

    // Sort results cleanly according to selected filter
    deals.sort((a, b) {
      if (sortBy == 'Price') {
        return a.salePrice.compareTo(b.salePrice);
      }
      if (sortBy == 'DealRating') {
        return b.dealRating.compareTo(a.dealRating);
      }
      if (sortBy == 'Metacritic') {
        return b.metacriticScore.compareTo(a.metacriticScore);
      }
      final cmp = b.savingsPercent.compareTo(a.savingsPercent);
      if (cmp != 0) return cmp;
      return b.dealRating.compareTo(a.dealRating);
    });

    return deals;
  }

  Future<List<GameDeal>> _fetchGogDiscounts(int minSavingsPercent) async {
    final result = <GameDeal>[];
    try {
      final resp = await _client
          .get(
            Uri.parse(
              'https://catalog.gog.com/v1/catalog?discounted=true&order=desc:discount&limit=20&locale=en-US&currencyCode=USD',
            ),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final products = decoded['products'] as List<dynamic>? ?? [];
        for (final p in products.whereType<Map<String, dynamic>>()) {
          final title = p['title']?.toString() ?? '';
          if (title.isEmpty) continue;
          final price = p['price'] as Map<String, dynamic>? ?? {};
          final discountStr =
              price['discount']?.toString().replaceAll(RegExp(r'[^0-9]'), '') ??
                  '0';
          final pct = int.tryParse(discountStr) ?? 0;
          if (pct < minSavingsPercent) continue;

          final finalStr =
              price['final']?.toString().replaceAll(RegExp(r'[^0-9.]'), '') ??
                  '0';
          final baseStr =
              price['base']?.toString().replaceAll(RegExp(r'[^0-9.]'), '') ??
                  '0';
          final salePrice = double.tryParse(finalStr) ?? 0.0;
          final normalPrice = double.tryParse(baseStr) ?? salePrice;
          final vertical = p['coverVertical']?.toString() ?? '';
          final horiz = p['coverHorizontal']?.toString() ?? vertical;
          final slug = p['slug']?.toString() ?? '';
          final gogId = p['id']?.toString() ?? title;

          result.add(
            GameDeal(
              dealId: 'gog_$gogId',
              title: title,
              storeName: 'GOG',
              storeId: '7',
              storePlatform: StorePlatform.gog,
              salePrice: salePrice,
              normalPrice: normalPrice,
              savingsPercent: pct,
              dealRating: (pct / 10.0).clamp(0, 10),
              thumbUrl: vertical,
              headerUrl: horiz,
              dealUrl: slug.isNotEmpty
                  ? 'https://www.gog.com/en/game/$slug'
                  : 'https://www.gog.com/en/games?discounted=true',
            ),
          );
        }
      }
    } catch (_) {}
    return result;
  }

  Future<List<GameDeal>> _fetchSteamFeaturedSpecials(
      int minSavingsPercent) async {
    final result = <GameDeal>[];
    try {
      final resp = await _client
          .get(
            Uri.parse(
              'https://store.steampowered.com/api/featuredcategories/?cc=US&l=en',
            ),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final items =
            (decoded['specials']?['items'] as List<dynamic>?) ?? [];
        for (final item in items.whereType<Map<String, dynamic>>()) {
          final pct = (item['discount_percent'] as num?)?.toInt() ?? 0;
          if (pct < minSavingsPercent) continue;
          final appId = item['id']?.toString() ?? '';
          final title = item['name']?.toString() ?? '';
          if (appId.isEmpty || title.isEmpty) continue;
          final orig = ((item['original_price'] as num?)?.toDouble() ?? 0) / 100.0;
          final fin = ((item['final_price'] as num?)?.toDouble() ?? 0) / 100.0;

          result.add(
            GameDeal(
              dealId: 'steam_feat_$appId',
              title: title,
              storeName: 'Steam',
              storeId: '1',
              storePlatform: StorePlatform.steam,
              salePrice: fin,
              normalPrice: orig,
              savingsPercent: pct,
              dealRating: (pct / 10.0).clamp(0, 10),
              thumbUrl:
                  'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/library_600x900.jpg',
              headerUrl: item['large_capsule_image']?.toString() ??
                  'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/header.jpg',
              dealUrl: 'https://store.steampowered.com/app/$appId/',
              steamAppId: appId,
            ),
          );
        }
      }
    } catch (_) {}
    return result;
  }

  /// Fetches live active free game giveaways from GamerPower (covers Epic, Steam, GOG, Itch.io, etc.)
  Future<List<FreeDropItem>> fetchGamerPowerFreeDrops({
    bool blockPacksAndDlc = true,
    bool blockAiAndComicSlop = true,
  }) async {
    final drops = <FreeDropItem>[];
    try {
      final resp = await _client
          .get(
            Uri.parse('https://www.gamerpower.com/api/giveaways?type=game'),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>;
        for (final raw in list.whereType<Map<String, dynamic>>()) {
          final status = raw['status']?.toString().toLowerCase() ?? '';
          if (status != 'active') continue;
          final type = raw['type']?.toString().toLowerCase() ?? '';
          if (type != 'game') continue;

          final platforms = raw['platforms']?.toString() ?? '';
          final rawTitle = raw['title']?.toString() ?? '';
          if (rawTitle.isEmpty) continue;

          final cleanTitle = rawTitle
              .replaceAll(
                  RegExp(r'\s*\((Epic Games|Steam|GOG|Mobile)\)\s*Giveaway',
                      caseSensitive: false),
                  '')
              .replaceAll(RegExp(r'\s*Giveaway$', caseSensitive: false), '')
              .trim();
          final desc = raw['description']?.toString() ?? '';

          if (!ContentFilterService.isEligibleFreeGame(
            title: cleanTitle,
            description: desc,
            platforms: platforms,
            blockPacksAndDlc: blockPacksAndDlc,
            blockAiAndComicSlop: blockAiAndComicSlop,
          )) {
            continue;
          }

          final store = _detectStoreFromText('$rawTitle $platforms');
          final worthStr = raw['worth']?.toString() ?? 'N/A';
          final worthUsd = double.tryParse(
                  worthStr.replaceAll(RegExp(r'[^0-9.]'), '')) ??
              0.0;
          final url = (raw['open_giveaway_url'] ?? raw['open_giveaway'] ?? '')
              .toString();
          final endStr = raw['end_date']?.toString() ?? '';

          drops.add(
            FreeDropItem(
              id: 'gp_${raw['id']}',
              title: cleanTitle,
              store: store,
              source: 'GamerPower • $platforms',
              imageUrl: raw['thumbnail']?.toString() ?? '',
              wideImageUrl: raw['image']?.toString() ?? '',
              worthText: worthStr == 'N/A' ? 'FREE' : worthStr,
              worthUsd: worthUsd,
              description: desc,
              instructions: raw['instructions']?.toString() ?? '',
              claimUrl: url,
              endDate: DateTime.tryParse(endStr),
              status: DropClaimStatus.available,
            ),
          );
        }
      }
    } catch (_) {}
    return drops;
  }

  StorePlatform _detectStoreFromText(String text) {
    final lower = text.toLowerCase();
    if (lower.contains('epic')) return StorePlatform.epic;
    if (lower.contains('steam')) return StorePlatform.steam;
    if (lower.contains('gog')) return StorePlatform.gog;
    if (lower.contains('humble')) return StorePlatform.humble;
    if (lower.contains('fanatical')) return StorePlatform.fanatical;
    return StorePlatform.other;
  }

  String _fallbackStoreName(String storeId) {
    switch (storeId) {
      case '1':
        return 'Steam';
      case '2':
        return 'GamersGate';
      case '3':
        return 'GreenManGaming';
      case '7':
        return 'GOG';
      case '11':
        return 'Humble Store';
      case '13':
        return 'Uplay';
      case '15':
        return 'Fanatical';
      case '21':
        return 'WinGameStore';
      case '23':
        return 'GameBillet';
      case '25':
        return 'Epic Games Store';
      default:
        return 'Online Store';
    }
  }
}
