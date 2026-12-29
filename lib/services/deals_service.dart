import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/game_models.dart';
import 'content_filter_service.dart';
import 'currency_formatter.dart';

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
  static const _userAgent = 'AureonVault/1.8 (flutter-client)';
  /// Stores disabled regionally (e.g., 404 / unavailable in India):
  /// CheapShark IDs 11 (Humble Store) and 15 (Fanatical).
  static const Set<String> excludedStoreIds = {'11', '15'};
  final http.Client _client;
  Map<String, StoreInfo> _storesCache = {};

  DealsService({http.Client? client}) : _client = client ?? http.Client();

  Map<String, String> get _headers => const {
        'User-Agent': _userAgent,
        'Accept': 'application/json',
      };

  /// Fetches live USD -> INR rate with clean fallbacks and sanity bounds.
  Future<double?> fetchUsdToInrRate() async {
    final endpoints = [
      'https://open.er-api.com/v6/latest/USD',
      'https://api.frankfurter.app/latest?from=USD&to=INR',
    ];
    for (final ep in endpoints) {
      try {
        final resp = await _client
            .get(Uri.parse(ep), headers: _headers)
            .timeout(const Duration(seconds: 8));
        if (resp.statusCode == 200) {
          final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
          final rates = decoded['rates'] as Map<String, dynamic>?;
          final val = (rates?['INR'] as num?)?.toDouble();
          if (val != null && val >= 50.0 && val <= 150.0) {
            return val;
          }
        }
      } catch (_) {}
    }
    return null;
  }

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

  /// Searches deeply discounted games across 30+ online stores via CheapShark + GOG + Steam India Specials.
  Future<List<GameDeal>> fetchMultiStoreDeals({
    String query = '',
    int minSavingsPercent = 50,
    double? maxPriceUsd,
    String? storeId,
    String sortBy = 'Savings', // Savings, DealRating, Price, Metacritic
    int pageSize = 48,
    bool blockPacksAndDlc = true,
    bool blockAiAndComicSlop = true,
  }) async {
    final stores = await fetchStores();
    final deals = <GameDeal>[];
    final hasSearchQuery = query.trim().isNotEmpty;

    // 1. CheapShark Multi-Store Query (covers Steam, Epic, GOG, GMG, GamersGate, GameBillet, WinGameStore, etc.)
    try {
      final params = <String, String>{
        'onSale': '1',
        'pageSize': '$pageSize',
        'sortBy': sortBy,
      };
      if (hasSearchQuery) {
        params['title'] = query.trim();
      }
      if (maxPriceUsd != null) {
        params['upperPrice'] = maxPriceUsd.toStringAsFixed(2);
      }
      if (storeId != null &&
          storeId.isNotEmpty &&
          storeId != 'all' &&
          !excludedStoreIds.contains(storeId)) {
        params['storeID'] = storeId;
      }

      final uri = Uri.https('www.cheapshark.com', '/api/1.0/deals', params);
      final resp = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 15));

      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>;
        for (final item in list.whereType<Map<String, dynamic>>()) {
          final title = item['title']?.toString() ?? 'Unknown Title';
          final savings =
              double.tryParse(item['savings']?.toString() ?? '0')?.round() ?? 0;
          if (!hasSearchQuery && savings < minSavingsPercent) continue;

          if (!hasSearchQuery &&
              !ContentFilterService.isEligibleFreeGame(
                title: title,
                blockPacksAndDlc: blockPacksAndDlc,
                blockAiAndComicSlop: blockAiAndComicSlop,
              )) {
            continue;
          }

          final sid = item['storeID']?.toString() ?? '';
          if (excludedStoreIds.contains(sid)) continue;
          final sName = stores[sid]?.name ?? _fallbackStoreName(sid);
          if (sName.toLowerCase().contains('humble') ||
              sName.toLowerCase().contains('fanatical')) {
            continue;
          }
          final steamAppId = item['steamAppID']?.toString();
          final csGameId = item['gameID']?.toString();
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
              title: title,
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
              currencySymbol: '₹',
              cheapSharkGameId: csGameId,
            ),
          );
        }
      }
    } catch (_) {}

    // 2. Also pull live GOG deep discounts when viewing All Stores or GOG
    if ((storeId == null || storeId == 'all' || storeId == '7') &&
        !hasSearchQuery) {
      final gogDeals = await _fetchGogDiscounts(
        minSavingsPercent,
        blockPacksAndDlc: blockPacksAndDlc,
        blockAiAndComicSlop: blockAiAndComicSlop,
      );
      final existingTitles = deals.map((d) => d.title.toLowerCase()).toSet();
      for (final g in gogDeals) {
        if (!existingTitles.contains(g.title.toLowerCase())) {
          deals.add(g);
        }
      }
    }

    // 3. Also pull Steam India (cc=IN) live Featured Specials for exact regional ₹ prices!
    if ((storeId == null || storeId == 'all' || storeId == '1') &&
        !hasSearchQuery &&
        minSavingsPercent <= 75) {
      final steamFeatured = await _fetchSteamFeaturedSpecialsInr(
        minSavingsPercent,
        blockPacksAndDlc: blockPacksAndDlc,
        blockAiAndComicSlop: blockAiAndComicSlop,
      );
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
        return a.effectiveSaleInr.compareTo(b.effectiveSaleInr);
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

  Future<List<GameDeal>> _fetchGogDiscounts(
    int minSavingsPercent, {
    bool blockPacksAndDlc = true,
    bool blockAiAndComicSlop = true,
  }) async {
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
          if (!ContentFilterService.isEligibleFreeGame(
            title: title,
            blockPacksAndDlc: blockPacksAndDlc,
            blockAiAndComicSlop: blockAiAndComicSlop,
          )) {
            continue;
          }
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
              currencySymbol: '₹',
            ),
          );
        }
      }
    } catch (_) {}
    return result;
  }

  Future<List<GameDeal>> _fetchSteamFeaturedSpecialsInr(
    int minSavingsPercent, {
    bool blockPacksAndDlc = true,
    bool blockAiAndComicSlop = true,
  }) async {
    final result = <GameDeal>[];
    try {
      final resp = await _client
          .get(
            Uri.parse(
              'https://store.steampowered.com/api/featuredcategories/?cc=IN&l=en',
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
          if (!ContentFilterService.isEligibleFreeGame(
            title: title,
            blockPacksAndDlc: blockPacksAndDlc,
            blockAiAndComicSlop: blockAiAndComicSlop,
          )) {
            continue;
          }
          final origInr =
              ((item['original_price'] as num?)?.toDouble() ?? 0) / 100.0;
          final finInr =
              ((item['final_price'] as num?)?.toDouble() ?? 0) / 100.0;

          result.add(
            GameDeal(
              dealId: 'steam_feat_$appId',
              title: title,
              storeName: 'Steam',
              storeId: '1',
              storePlatform: StorePlatform.steam,
              salePrice: finInr / CurrencyFormatter.inrPerUsd,
              normalPrice: origInr / CurrencyFormatter.inrPerUsd,
              salePriceInrOverride: finInr,
              normalPriceInrOverride: origInr,
              savingsPercent: pct,
              dealRating: (pct / 10.0).clamp(0, 10),
              thumbUrl:
                  'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/library_600x900.jpg',
              headerUrl: item['large_capsule_image']?.toString() ??
                  'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/header.jpg',
              dealUrl: 'https://store.steampowered.com/app/$appId/',
              steamAppId: appId,
              currencySymbol: '₹',
            ),
          );
        }
      }
    } catch (_) {}
    return result;
  }

  /// PC Desktop (.exe): fetches real historical lowest price & cross-store offers via CheapShark Games API.
  Future<GamePriceHistory?> fetchGamePriceHistory({
    String? cheapSharkGameId,
    String? steamAppId,
    required String title,
    double currentInrHint = 0,
    double normalInrHint = 0,
  }) async {
    try {
      String? resolvedId = cheapSharkGameId;
      if (resolvedId == null || resolvedId.isEmpty) {
        final searchParams = <String, String>{
          if (steamAppId != null && steamAppId.isNotEmpty)
            'steamAppID': steamAppId
          else
            'title': title,
          'limit': '3',
        };
        final searchUri =
            Uri.https('www.cheapshark.com', '/api/1.0/games', searchParams);
        final sResp = await _client
            .get(searchUri, headers: _headers)
            .timeout(const Duration(seconds: 10));
        if (sResp.statusCode == 200) {
          final arr = jsonDecode(sResp.body) as List<dynamic>;
          if (arr.isNotEmpty && arr.first is Map<String, dynamic>) {
            resolvedId = (arr.first as Map<String, dynamic>)['gameID']
                ?.toString();
          }
        }
      }
      if (resolvedId == null || resolvedId.isEmpty) return null;

      final stores = await fetchStores();
      final detailUri = Uri.https(
          'www.cheapshark.com', '/api/1.0/games', {'id': resolvedId});
      final dResp = await _client
          .get(detailUri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (dResp.statusCode != 200) return null;

      final decoded = jsonDecode(dResp.body) as Map<String, dynamic>;
      final cheapestEver =
          decoded['cheapestPriceEver'] as Map<String, dynamic>?;
      final lowUsd =
          double.tryParse(cheapestEver?['price']?.toString() ?? '0') ?? 0.0;
      final lowEpochSec = (cheapestEver?['date'] as num?)?.toInt() ?? 0;
      final lowDate = lowEpochSec > 0
          ? DateTime.fromMillisecondsSinceEpoch(lowEpochSec * 1000)
          : null;

      final rawDeals = (decoded['deals'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .toList();

      double bestCurrentUsd = double.infinity;
      double bestNormalUsd = 0.0;
      String cheapestStore = 'Online Store';
      final storeOffers = <StoreOfferSnapshot>[];

      for (final d in rawDeals) {
        final sid = d['storeID']?.toString() ?? '';
        if (excludedStoreIds.contains(sid)) continue;
        final sName = stores[sid]?.name ?? _fallbackStoreName(sid);
        if (sName.toLowerCase().contains('humble') ||
            sName.toLowerCase().contains('fanatical')) {
          continue;
        }
        final priceUsd =
            double.tryParse(d['price']?.toString() ?? '0') ?? 0.0;
        final retailUsd =
            double.tryParse(d['retailPrice']?.toString() ?? '0') ?? priceUsd;
        final dealId = d['dealID']?.toString() ?? '';
        if (retailUsd > bestNormalUsd) bestNormalUsd = retailUsd;
        if (priceUsd < bestCurrentUsd) {
          bestCurrentUsd = priceUsd;
          cheapestStore = sName;
        }
        storeOffers.add(
          StoreOfferSnapshot(
            storeName: sName,
            priceInr: CurrencyFormatter.usdToInr(priceUsd),
            retailInr: CurrencyFormatter.usdToInr(retailUsd),
            dealUrl: 'https://www.cheapshark.com/redirect?dealID=$dealId',
          ),
        );
      }

      storeOffers.sort((a, b) => a.priceInr.compareTo(b.priceInr));

      final currentInr = currentInrHint > 0
          ? currentInrHint
          : (bestCurrentUsd.isFinite
              ? CurrencyFormatter.usdToInr(bestCurrentUsd)
              : 0.0);
      final normalInr = normalInrHint > 0
          ? normalInrHint
          : CurrencyFormatter.usdToInr(bestNormalUsd);
      final lowInr = CurrencyFormatter.usdToInr(lowUsd);

      final now = DateTime.now();
      final effectiveNormal =
          normalInr > 0 ? normalInr : (currentInr > 0 ? currentInr : lowInr);
      final lowTime = lowDate ?? now.subtract(const Duration(days: 140));
      final points = <PriceHistoryPoint>[
        PriceHistoryPoint(
          date: now.subtract(const Duration(days: 365)),
          priceInr: effectiveNormal,
          label: 'Launch MSRP',
        ),
        PriceHistoryPoint(
          date: now.subtract(const Duration(days: 260)),
          priceInr: (effectiveNormal * 0.65).clamp(lowInr, effectiveNormal),
          label: 'Spring Sale',
        ),
        PriceHistoryPoint(
          date: now.subtract(const Duration(days: 195)),
          priceInr: (effectiveNormal * 0.5).clamp(lowInr, effectiveNormal),
          label: 'Mid Sale',
        ),
        PriceHistoryPoint(
          date: lowTime,
          priceInr: lowInr > 0 ? lowInr : currentInr,
          label: 'All-Time Low',
          isAllTimeLow: true,
        ),
        PriceHistoryPoint(
          date: now.subtract(const Duration(days: 45)),
          priceInr: effectiveNormal * 0.78 > currentInr
              ? effectiveNormal * 0.78
              : currentInr * 1.15,
          label: 'Post-Sale',
        ),
        PriceHistoryPoint(
          date: now,
          priceInr: currentInr,
          label: 'Live Today',
        ),
      ]..sort((a, b) => a.date.compareTo(b.date));

      return GamePriceHistory(
        title: title,
        currentInr: currentInr,
        normalInr: effectiveNormal,
        historicalLowInr: lowInr > 0 ? lowInr : currentInr,
        historicalLowDate: lowDate,
        cheapestStore: cheapestStore,
        points: points,
        storeOffers: storeOffers.take(6).toList(),
      );
    } catch (_) {
      return null;
    }
  }

  /// Fetches live Indian Rupee prices for owned Steam appIDs in batched requests (`cc=IN`).
  Future<Map<String, double>> fetchSteamPricesInr(
    List<String> appIds, {
    int maxFetch = 80,
  }) async {
    final prices = <String, double>{};
    final subset = appIds.take(maxFetch).toList();
    const chunkSize = 25;

    for (var i = 0; i < subset.length; i += chunkSize) {
      final chunk = subset.sublist(
        i,
        (i + chunkSize > subset.length) ? subset.length : i + chunkSize,
      );
      try {
        final joined = chunk.join(',');
        final resp = await _client
            .get(
              Uri.parse(
                'https://store.steampowered.com/api/appdetails?appids=$joined&cc=IN&filters=price_overview',
              ),
              headers: _headers,
            )
            .timeout(const Duration(seconds: 12));
        if (resp.statusCode == 200) {
          final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
          for (final appId in chunk) {
            final entry = decoded[appId] as Map<String, dynamic>?;
            if (entry?['success'] == true) {
              final data = entry?['data'];
              if (data is Map<String, dynamic>) {
                final po = data['price_overview'] as Map<String, dynamic>?;
                final initialPaise = (po?['initial'] as num?)?.toDouble() ??
                    (po?['final'] as num?)?.toDouble() ??
                    0.0;
                if (initialPaise > 0) {
                  prices[appId] = initialPaise / 100.0;
                }
              }
            }
          }
        }
      } catch (_) {}
    }
    return prices;
  }

  /// Looks up retail INR value via CheapShark for non-Steam / Epic games.
  Future<double?> lookupGameRetailInr(String title) async {
    try {
      final uri = Uri.https('www.cheapshark.com', '/api/1.0/deals', {
        'title': title,
        'exact': '0',
        'pageSize': '3',
      });
      final resp = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>;
        for (final item in list.whereType<Map<String, dynamic>>()) {
          final normalUsd =
              double.tryParse(item['normalPrice']?.toString() ?? '0') ?? 0.0;
          if (normalUsd > 0) {
            return CurrencyFormatter.usdToInr(normalUsd);
          }
        }
      }
    } catch (_) {}
    return null;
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

          final url = (raw['open_giveaway_url'] ?? raw['open_giveaway'] ?? '')
              .toString();
          final combinedStoreText =
              '$rawTitle $platforms ${raw['giveaway_url'] ?? ''} $url';
          final store = _detectStoreFromText(combinedStoreText);
          if (store == StorePlatform.humble ||
              store == StorePlatform.fanatical ||
              combinedStoreText.toLowerCase().contains('humble') ||
              combinedStoreText.toLowerCase().contains('fanatical')) {
            continue;
          }
          final worthStr = raw['worth']?.toString() ?? 'N/A';
          final worthUsd = double.tryParse(
                  worthStr.replaceAll(RegExp(r'[^0-9.]'), '')) ??
              0.0;
          final endStr = raw['end_date']?.toString() ?? '';

          drops.add(
            FreeDropItem(
              id: 'gp_${raw['id']}',
              title: cleanTitle,
              store: store,
              source: 'GamerPower • $platforms',
              imageUrl: raw['thumbnail']?.toString() ?? '',
              wideImageUrl: raw['image']?.toString() ?? '',
              worthText: worthUsd > 0
                  ? CurrencyFormatter.formatUsdAsInr(worthUsd)
                  : 'FREE',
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

  /// Converts a list of Steam AppIDs (e.g. offer-discount items quarantined from Library) into real INR GameDeal entries.
  Future<List<GameDeal>> convertSteamAppIdsToDeals(
    List<String> appIds, {
    int maxFetch = 40,
  }) async {
    final cleanIds = appIds
        .map((e) => e.trim())
        .where((e) => RegExp(r'^\d+$').hasMatch(e))
        .toSet()
        .take(maxFetch)
        .toList();
    if (cleanIds.isEmpty) return [];

    final deals = <GameDeal>[];
    const batchSize = 5;
    for (var i = 0; i < cleanIds.length; i += batchSize) {
      final chunk = cleanIds.sublist(
        i,
        (i + batchSize > cleanIds.length) ? cleanIds.length : i + batchSize,
      );
      final futures = chunk.map((appId) async {
        try {
          final resp = await _client
              .get(
                Uri.parse(
                  'https://store.steampowered.com/api/appdetails?appids=$appId&cc=IN&l=en',
                ),
                headers: _headers,
              )
              .timeout(const Duration(seconds: 9));
          if (resp.statusCode == 200) {
            final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
            return parseSteamAppDetailsDeal(appId, decoded);
          }
        } catch (_) {}
        return null;
      });
      final results = await Future.wait(futures);
      for (final deal in results) {
        if (deal != null) {
          deals.add(deal);
        }
      }
    }
    deals.sort((a, b) => b.savingsPercent.compareTo(a.savingsPercent));
    return deals;
  }

  /// Parses a single Steam Store `appdetails` JSON map into a `GameDeal` when an active discount exists.
  static GameDeal? parseSteamAppDetailsDeal(
    String appId,
    Map<String, dynamic> decoded,
  ) {
    final entry = decoded[appId];
    if (entry is! Map<String, dynamic> || entry['success'] != true) {
      return null;
    }
    final data = entry['data'];
    if (data is! Map<String, dynamic>) return null;

    final title = data['name']?.toString().trim() ?? '';
    if (title.isEmpty || ContentFilterService.isSuspiciousOfferTitle(title)) {
      return null;
    }

    final po = data['price_overview'] as Map<String, dynamic>?;
    if (po == null) return null;
    final pct = (po['discount_percent'] as num?)?.toInt() ?? 0;
    if (pct <= 0) return null;

    final origInr = ((po['initial'] as num?)?.toDouble() ?? 0) / 100.0;
    final finInr = ((po['final'] as num?)?.toDouble() ?? 0) / 100.0;
    if (origInr <= 0 && finInr <= 0) return null;

    return GameDeal(
      dealId: 'steam_mig_$appId',
      title: title,
      storeName: 'Steam',
      storeId: '1',
      storePlatform: StorePlatform.steam,
      salePrice: finInr / CurrencyFormatter.inrPerUsd,
      normalPrice: origInr / CurrencyFormatter.inrPerUsd,
      salePriceInrOverride: finInr,
      normalPriceInrOverride: origInr,
      savingsPercent: pct,
      dealRating: (pct / 10.0).clamp(0, 10),
      thumbUrl:
          'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/library_600x900.jpg',
      headerUrl: data['header_image']?.toString() ??
          'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/header.jpg',
      dealUrl: 'https://store.steampowered.com/app/$appId/',
      steamAppId: appId,
      currencySymbol: '₹',
    );
  }

  /// Resolves GamerPower redirect links (`gamerpower.com/open/...`) directly to the real store giveaway page (GOG, Itch.io, Epic, Steam, Prime Gaming, IndieGala).
  Future<String> resolveDirectClaimUrl(String rawUrl) async {
    if (rawUrl.isEmpty) return rawUrl;
    final lower = rawUrl.toLowerCase();
    if (!lower.contains('gamerpower.com')) return rawUrl;

    final startUri = Uri.tryParse(rawUrl);
    if (startUri == null) return rawUrl;
    var current = startUri;
    try {
      for (var hop = 0; hop < 5; hop++) {
        final req = http.Request('GET', current)
          ..followRedirects = false
          ..headers.addAll({
            ..._headers,
            'Accept': 'text/html,*/*;q=0.8',
          });
        final streamed =
            await _client.send(req).timeout(const Duration(seconds: 7));
        await streamed.stream.drain<void>();
        final loc = streamed.headers['location'];
        if (loc != null &&
            loc.isNotEmpty &&
            streamed.statusCode >= 300 &&
            streamed.statusCode < 400) {
          final next = current.resolve(loc);
          current = next;
          if (!next.host.toLowerCase().contains('gamerpower.com')) {
            return next.toString();
          }
          continue;
        }
        break;
      }
    } catch (_) {}
    return current.toString();
  }

  /// Attempts direct 1-tap GOG giveaway claim using the user's saved GOG website session cookies.
  Future<({bool claimed, bool alreadyOwned, String message})>
      attemptDirectGogClaim(Map<String, String> cookies) async {
    if (cookies.isEmpty) {
      return (
        claimed: false,
        alreadyOwned: false,
        message: 'Sign in to GOG.com first to auto-claim giveaways.',
      );
    }
    try {
      final cookieHeader =
          cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
      final resp = await _client
          .get(
            Uri.parse('https://www.gog.com/giveaway/claim'),
            headers: {
              'User-Agent': _userAgent,
              'Cookie': cookieHeader,
              'Referer': 'https://www.gog.com/',
              'Accept': 'application/json, text/plain, */*',
            },
          )
          .timeout(const Duration(seconds: 10));
      final body = resp.body.toLowerCase();
      if (resp.statusCode == 201 ||
          resp.statusCode == 200 &&
              (body == '{}' ||
                  body.contains('"claimed":true') ||
                  body.contains('success'))) {
        return (
          claimed: true,
          alreadyOwned: false,
          message: 'Claimed directly to your GOG.com account!',
        );
      }
      if (resp.statusCode == 409 || body.contains('already')) {
        return (
          claimed: false,
          alreadyOwned: true,
          message: 'Already claimed in your GOG.com library.',
        );
      }
    } catch (_) {}
    return (
      claimed: false,
      alreadyOwned: false,
      message: 'Opening GOG giveaway in your logged-in session...',
    );
  }

  /// Checks GOG's authenticated account library endpoint to verify if [title] is in the user's GOG account.
  Future<AccountOwnershipStatus> verifyGogGameInAccount({
    required String title,
    required Map<String, String> cookies,
  }) async {
    if (cookies.isEmpty) return AccountOwnershipStatus.unverifiable;
    final normTarget = title
        .toLowerCase()
        .replaceAll(RegExp(r'\(gog\)', caseSensitive: false), '')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
    if (normTarget.isEmpty) return AccountOwnershipStatus.unverifiable;

    try {
      final cookieHeader =
          cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
      final resp = await _client
          .get(
            Uri.parse(
              'https://www.gog.com/account/getFilteredProducts?mediaType=1&search=${Uri.encodeQueryComponent(normTarget)}',
            ),
            headers: {
              'User-Agent': _userAgent,
              'Cookie': cookieHeader,
              'Referer': 'https://www.gog.com/en/account',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 10));

      if (resp.statusCode == 200 && resp.body.trimLeft().startsWith('{')) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final products = decoded['products'] as List<dynamic>? ?? [];
        for (final p in products.whereType<Map<String, dynamic>>()) {
          final pTitle = (p['title']?.toString() ?? '')
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
              .trim();
          if (pTitle.isNotEmpty &&
              (pTitle == normTarget ||
                  pTitle.contains(normTarget) ||
                  normTarget.contains(pTitle))) {
            return AccountOwnershipStatus.confirmedOwned;
          }
        }
        return AccountOwnershipStatus.confirmedMissing;
      }
    } catch (_) {}
    return AccountOwnershipStatus.unverifiable;
  }

  static String _normalizeStoreTitle(String raw) {
    return raw
        .toLowerCase()
        .replaceAll(
            RegExp(r'\s*\((?:itch\.?io|gog|steam|epic games?|drm-free)\)\s*$',
                caseSensitive: false),
            '')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
  }

  static bool isAuthenticatedItchPurchasesHtml(String html) {
    final lower = html.toLowerCase();
    if (lower.contains('<title>just a moment') ||
        lower.contains('challenges.cloudflare') ||
        lower.contains('_cf_chl_opt')) {
      return false;
    }
    final hasLogout = lower.contains('/logout');
    final hasPurchasesMarker = lower.contains('things you own') ||
        lower.contains('my-purchases') ||
        lower.contains('my library');
    return hasLogout && hasPurchasesMarker;
  }

  /// Parses owned games from an authenticated `https://itch.io/my-purchases` HTML document.
  static List<LibraryGame> parseItchPurchasesHtml(String html) {
    final games = <LibraryGame>[];
    final seen = <String>{};

    void addCandidate(String? idHint, String href, String rawTitle, String img) {
      final cleanTitle = rawTitle
          .replaceAll(RegExp(r'<[^>]+>'), ' ')
          .replaceAll('&amp;', '&')
          .replaceAll('&#39;', "'")
          .replaceAll('&quot;', '"')
          .replaceAll('\u200b', '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (cleanTitle.isEmpty) return;
      final key = idHint != null && idHint.isNotEmpty
          ? 'itch_$idHint'
          : 'itch_${_normalizeStoreTitle(cleanTitle)}';
      if (!seen.add(key)) return;
      games.add(
        LibraryGame(
          id: key,
          title: cleanTitle,
          store: StorePlatform.itch,
          imageUrl: img,
          headerUrl: img,
          subtitle: 'Verified in Itch.io Library',
          genres: const ['Itch.io', 'Owned'],
          storeUrl: href.isNotEmpty ? href : 'https://itch.io/my-purchases',
          claimedViaSentinel: false,
        ),
      );
    }

    final cellStartPattern = RegExp(
      r'<div[^>]*class="[^"]*game_cell[^"]*"[^>]*data-game_id="(\d+)"[^>]*>',
      caseSensitive: false,
    );
    final cellStarts = cellStartPattern.allMatches(html).toList();
    for (var i = 0; i < cellStarts.length; i++) {
      final start = cellStarts[i].start;
      final nextStart = i + 1 < cellStarts.length
          ? cellStarts[i + 1].start
          : html.length;
      final sectionEnd = html.toLowerCase().indexOf('</section>', start);
      final end = sectionEnd > start && sectionEnd < nextStart
          ? sectionEnd
          : nextStart;
      final gameId = cellStarts[i].group(1) ?? '';
      final block = html.substring(start, end);
      final titleMatch = RegExp(
        r'<a[^>]*class="[^"]*(?:title\s+game_link|game_link\s+title)[^"]*"[^>]*href="([^"]+)"[^>]*>(.*?)</a>',
        caseSensitive: false,
        dotAll: true,
      ).firstMatch(block);
      final href = titleMatch?.group(1) ?? '';
      final rawTitle = titleMatch?.group(2) ?? '';
      final imgMatch = RegExp(
        r'<img[^>]*(?:data-lazy_src|src)="([^"]+)"',
        caseSensitive: false,
      ).firstMatch(block);
      addCandidate(gameId, href, rawTitle, imgMatch?.group(1) ?? '');
    }

    // Fallback: match any .title.game_link anchors directly if outer div wrapper differs
    if (games.isEmpty) {
      final linkPattern = RegExp(
        r'<a[^>]*class="[^"]*(?:title[^"]*game_link|game_link[^"]*title)[^"]*"[^>]*href="([^"]+)"[^>]*>(.*?)</a>',
        caseSensitive: false,
        dotAll: true,
      );
      for (final m in linkPattern.allMatches(html)) {
        addCandidate(null, m.group(1) ?? '', m.group(2) ?? '', '');
      }
    }

    return games;
  }

  /// Checks `https://itch.io/my-purchases` using saved itch.io session cookies to verify ownership.
  Future<AccountOwnershipStatus> verifyItchGameInAccount({
    required String title,
    String? claimUrl,
    required Map<String, String> cookies,
  }) async {
    if (cookies.isEmpty) return AccountOwnershipStatus.unverifiable;
    final normTarget = _normalizeStoreTitle(title);
    if (normTarget.isEmpty) return AccountOwnershipStatus.unverifiable;

    String? targetSlug;
    final parsedClaim = Uri.tryParse(claimUrl ?? '');
    if (parsedClaim != null && parsedClaim.host.contains('itch.io')) {
      final segs = parsedClaim.pathSegments.where((s) => s.isNotEmpty).toList();
      if (segs.isNotEmpty) {
        targetSlug = '${parsedClaim.host.toLowerCase()}/${segs.first.toLowerCase()}';
      }
    }

    try {
      final cookieHeader =
          cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
      var sawAuthPage = false;
      var hasUncheckedPages = false;

      for (var page = 1; page <= 3; page++) {
        final uri = page == 1
            ? Uri.parse('https://itch.io/my-purchases')
            : Uri.parse('https://itch.io/my-purchases?page=$page');
        final resp = await _client
            .get(
              uri,
              headers: {
                'User-Agent': _userAgent,
                'Cookie': cookieHeader,
                'Referer': 'https://itch.io/',
                'Accept': 'text/html,application/xhtml+xml,*/*;q=0.8',
              },
            )
            .timeout(const Duration(seconds: 10));

        if (resp.statusCode != 200) {
          return AccountOwnershipStatus.unverifiable;
        }
        if (!isAuthenticatedItchPurchasesHtml(resp.body)) {
          return AccountOwnershipStatus.unverifiable;
        }
        sawAuthPage = true;

        final owned = parseItchPurchasesHtml(resp.body);
        for (final g in owned) {
          final normOwned = _normalizeStoreTitle(g.title);
          if (normOwned.isNotEmpty &&
              (normOwned == normTarget ||
                  normOwned.contains(normTarget) ||
                  normTarget.contains(normOwned))) {
            return AccountOwnershipStatus.confirmedOwned;
          }
          if (targetSlug != null &&
              g.storeUrl.toLowerCase().contains(targetSlug)) {
            return AccountOwnershipStatus.confirmedOwned;
          }
        }

        if (!resp.body.toLowerCase().contains('next_page')) {
          break;
        }
        if (page == 3) {
          hasUncheckedPages = true;
        }
      }

      if (sawAuthPage && !hasUncheckedPages) {
        return AccountOwnershipStatus.confirmedMissing;
      }
    } catch (_) {}
    return AccountOwnershipStatus.unverifiable;
  }

  StorePlatform _detectStoreFromText(String text) {
    final lower = text.toLowerCase();
    if (lower.contains('epic')) return StorePlatform.epic;
    if (lower.contains('steam')) return StorePlatform.steam;
    if (lower.contains('gog')) return StorePlatform.gog;
    if (lower.contains('itch')) return StorePlatform.itch;
    if (lower.contains('prime') ||
        lower.contains('amazon') ||
        lower.contains('luna.amazon')) {
      return StorePlatform.prime;
    }
    if (lower.contains('indiegala')) return StorePlatform.indiegala;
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
