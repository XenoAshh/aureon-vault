class ContentFilterService {
  ContentFilterService._();

  static final RegExp _packOrDlcPattern = RegExp(
    r'(?:\b(?:starter\s*pack|character\s*pack|train\s*pack|upgrade\s*pack|founder.?s?\s*pack|supporter\s*pack|costume\s*pack|skin\s*pack|weapon\s*pack|map\s*pack|bundle|dlc|add-on|addon|season\s*pass|expansion|soundtrack|ost|artbook|art\s*book|in-game|currency|coins|gems|loot\s*box|demo|playtest|beta\s*access|prologue|trailer|pack:|dlc\s*\d+)\b|train\s*sim\s*world.*:)',
    caseSensitive: false,
  );

  static final RegExp _aiDisclosurePattern = RegExp(
    r'(ai[- ]generated|artificial\s+intelligence|generative\s+ai|midjourney|stable\s+diffusion|dall-e|chatgpt|made\s+with\s+ai|ai\s+art)',
    caseSensitive: false,
  );

  static final RegExp _slopGenrePattern = RegExp(
    r'\b(visual\s*novel|dating\s*sim|hentai|waifu|mahjong|solitaire|jigsaw|coloring\s*book|comic\s*book|interactive\s*fiction|ecchi|nsfw|furry|clicker|anime\s*girl|sliding\s*puzzle|hidden\s*cats|100\s*hidden|pinlody|wondering\s*heart|novel)\b',
    caseSensitive: false,
  );

  /// Returns true when an offer is a DLC, starter pack, soundtrack, demo, or add-on rather than a standalone game.
  static bool isPackOrDlc({
    required String title,
    String? steamAppType,
    List<String> categories = const [],
    String description = '',
  }) {
    if (steamAppType != null &&
        steamAppType.isNotEmpty &&
        steamAppType.toLowerCase() != 'game') {
      return true;
    }

    for (final cat in categories) {
      final c = cat.toLowerCase();
      if (c.contains('addon') ||
          c.contains('dlc') ||
          c.contains('demo') ||
          c.contains('soundtrack') ||
          c.contains('virtual-currency')) {
        return true;
      }
    }

    if (_packOrDlcPattern.hasMatch(title)) {
      return true;
    }

    final lowerDesc = description.toLowerCase();
    if (lowerDesc.contains('requires the base game') ||
        lowerDesc.contains('this dlc') ||
        lowerDesc.contains('starter pack') ||
        lowerDesc.contains('in-game pack') ||
        lowerDesc.contains('downloadable content')) {
      return true;
    }

    return false;
  }

  /// Returns true when a title appears to be AI-generated, comic/visual-novel slop, or mobile-only spam.
  static bool isAiOrComicSlop({
    required String title,
    String description = '',
    List<String> genres = const [],
    String platforms = '',
    bool filterMobileOnly = true,
  }) {
    final combined = '$title $description ${genres.join(' ')}';
    if (_aiDisclosurePattern.hasMatch(combined)) {
      return true;
    }
    if (_slopGenrePattern.hasMatch(combined)) {
      return true;
    }
    if (filterMobileOnly && platforms.isNotEmpty) {
      final p = platforms.toLowerCase();
      final isMobile = p.contains('android') || p.contains('ios');
      final hasPc = p.contains('pc') ||
          p.contains('windows') ||
          p.contains('steam') ||
          p.contains('gog');
      if (isMobile && !hasPc) {
        return true;
      }
    }
    return false;
  }

  /// Combined suitability check for Auto-Claim & Free Drops queue.
  static bool isEligibleFreeGame({
    required String title,
    String? steamAppType,
    List<String> categories = const [],
    List<String> genres = const [],
    String description = '',
    String platforms = '',
    bool blockPacksAndDlc = true,
    bool blockAiAndComicSlop = true,
  }) {
    if (blockPacksAndDlc &&
        isPackOrDlc(
          title: title,
          steamAppType: steamAppType,
          categories: categories,
          description: description,
        )) {
      return false;
    }
    if (blockAiAndComicSlop &&
        isAiOrComicSlop(
          title: title,
          description: description,
          genres: genres,
          platforms: platforms,
        )) {
      return false;
    }
    return true;
  }
}
