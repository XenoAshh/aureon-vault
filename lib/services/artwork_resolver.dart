import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/game_models.dart';

class ArtworkResolution {
  final String imageUrl;
  final String headerUrl;
  final List<String> fallbackUrls;

  const ArtworkResolution({
    required this.imageUrl,
    required this.headerUrl,
    required this.fallbackUrls,
  });
}

class ArtworkResolverService {
  static const _userAgent = 'AureonVault/1.0 (flutter-mobile-client)';
  final http.Client _client;
  final Map<String, ArtworkResolution> _memoryCache = {};

  ArtworkResolverService({http.Client? client})
      : _client = client ?? http.Client();

  /// Resolves real artwork URLs + fallbacks for a LibraryGame that lacks verified images.
  Future<ArtworkResolution?> resolveForGame(LibraryGame game) async {
    final cacheKey = '${game.store.name}:${game.id}:${game.title.toLowerCase()}';
    if (_memoryCache.containsKey(cacheKey)) {
      return _memoryCache[cacheKey];
    }

    ArtworkResolution? resolved;

    // 1. If Steam AppID is known, query Steam appdetails for exact hashed CDN image URLs
    if (game.steamAppId != null && game.steamAppId!.isNotEmpty) {
      resolved = await _resolveSteamAppId(game.steamAppId!);
    }

    // 2. If still missing (e.g., Epic library items from order history, or old CS:GO/unhashed titles),
    // search CheapShark (covers cdn1.epicgames.com + Steam!) and Steam Storesearch by title.
    if (resolved == null ||
        (resolved.imageUrl.isEmpty && resolved.headerUrl.isEmpty)) {
      final cleanTitle = _cleanSearchTitle(game.title);
      final cs = await _searchCheapShark(cleanTitle);
      final steam = await _searchSteamByTitle(cleanTitle);

      final candidates = <String>[
        if (steam != null && steam.imageUrl.isNotEmpty) steam.imageUrl,
        if (cs != null && cs.imageUrl.isNotEmpty) cs.imageUrl,
        if (steam != null && steam.headerUrl.isNotEmpty) steam.headerUrl,
        if (cs != null && cs.headerUrl.isNotEmpty) cs.headerUrl,
        ...?steam?.fallbackUrls,
        ...?cs?.fallbackUrls,
      ].where((u) => u.isNotEmpty).toSet().toList();

      if (candidates.isNotEmpty) {
        resolved = ArtworkResolution(
          imageUrl: candidates.first,
          headerUrl: steam?.headerUrl.isNotEmpty == true
              ? steam!.headerUrl
              : (cs?.headerUrl.isNotEmpty == true
                  ? cs!.headerUrl
                  : candidates.first),
          fallbackUrls: candidates.skip(1).toList(),
        );
      }
    }

    if (resolved != null) {
      _memoryCache[cacheKey] = resolved;
    }
    return resolved;
  }

  Future<ArtworkResolution?> _resolveSteamAppId(String appId) async {
    try {
      final resp = await _client
          .get(
            Uri.parse(
              'https://store.steampowered.com/api/appdetails?appids=$appId&filters=basic',
            ),
            headers: const {'User-Agent': _userAgent},
          )
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final entry = decoded[appId] as Map<String, dynamic>?;
        if (entry != null && entry['success'] == true) {
          final data = entry['data'] as Map<String, dynamic>? ?? {};
          final header = data['header_image']?.toString() ?? '';
          final capsule = data['capsule_image']?.toString() ?? '';
          final portrait =
              'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/library_600x900.jpg';
          final portrait2x =
              'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/library_600x900_2x.jpg';

          final fallbacks = <String>[
            if (header.isNotEmpty) header,
            portrait2x,
            if (capsule.isNotEmpty) capsule,
            'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/header.jpg',
          ];

          return ArtworkResolution(
            imageUrl: portrait,
            headerUrl: header.isNotEmpty ? header : capsule,
            fallbackUrls: fallbacks,
          );
        }
      }
    } catch (_) {}
    return null;
  }

  Future<ArtworkResolution?> _searchCheapShark(String title) async {
    if (title.isEmpty) return null;
    try {
      final uri = Uri.https('www.cheapshark.com', '/api/1.0/games', {
        'title': title,
        'limit': '3',
      });
      final resp = await _client
          .get(uri, headers: const {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>;
        for (final item in list.whereType<Map<String, dynamic>>()) {
          final thumb = item['thumb']?.toString() ?? '';
          final steamAppId = item['steamAppID']?.toString();
          if (steamAppId != null && steamAppId.isNotEmpty) {
            final steamArt = await _resolveSteamAppId(steamAppId);
            if (steamArt != null) {
              return ArtworkResolution(
                imageUrl: steamArt.imageUrl,
                headerUrl: steamArt.headerUrl,
                fallbackUrls: [
                  ...steamArt.fallbackUrls,
                  if (thumb.isNotEmpty) thumb,
                ],
              );
            }
          }
          if (thumb.isNotEmpty) {
            return ArtworkResolution(
              imageUrl: thumb,
              headerUrl: thumb,
              fallbackUrls: const [],
            );
          }
        }
      }
    } catch (_) {}
    return null;
  }

  Future<ArtworkResolution?> _searchSteamByTitle(String title) async {
    if (title.isEmpty) return null;
    try {
      final normalized = title.toLowerCase().contains('counter-strike:global')
          ? 'Counter-Strike 2'
          : title;
      final uri = Uri.https('store.steampowered.com', '/api/storesearch/', {
        'term': normalized,
        'cc': 'US',
        'l': 'english',
      });
      final resp = await _client
          .get(uri, headers: const {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final items = decoded['items'] as List<dynamic>? ?? [];
        if (items.isNotEmpty) {
          final first = items.first as Map<String, dynamic>;
          final appId = first['id']?.toString() ?? '';
          final tiny = first['tiny_image']?.toString() ?? '';
          if (appId.isNotEmpty) {
            final portrait =
                'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/library_600x900.jpg';
            final header =
                'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/header.jpg';
            return ArtworkResolution(
              imageUrl: portrait,
              headerUrl: tiny.isNotEmpty ? tiny : header,
              fallbackUrls: [
                header,
                if (tiny.isNotEmpty) tiny,
              ],
            );
          }
        }
      }
    } catch (_) {}
    return null;
  }

  String _cleanSearchTitle(String raw) {
    return raw
        .replaceAll(RegExp(r'\s*\(.*?\)\s*'), ' ')
        .replaceAll(RegExp(r'[™®©]'), '')
        .replaceAll(':', ': ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
