import 'dart:convert';
import '../services/currency_formatter.dart';

enum StorePlatform {
  steam,
  epic,
  gog,
  itch,
  prime,
  indiegala,
  fanatical,
  gmg,
  humble,
  gamersgate,
  other,
}

extension StorePlatformExt on StorePlatform {
  String get label {
    switch (this) {
      case StorePlatform.steam:
        return 'Steam';
      case StorePlatform.epic:
        return 'Epic Games';
      case StorePlatform.gog:
        return 'GOG';
      case StorePlatform.itch:
        return 'Itch.io';
      case StorePlatform.prime:
        return 'Prime Gaming';
      case StorePlatform.indiegala:
        return 'IndieGala';
      case StorePlatform.fanatical:
        return 'Fanatical';
      case StorePlatform.gmg:
        return 'GreenManGaming';
      case StorePlatform.humble:
        return 'Humble Store';
      case StorePlatform.gamersgate:
        return 'GamersGate';
      case StorePlatform.other:
        return 'Store';
    }
  }

  String get shortTag {
    switch (this) {
      case StorePlatform.steam:
        return 'STEAM';
      case StorePlatform.epic:
        return 'EPIC';
      case StorePlatform.gog:
        return 'GOG';
      case StorePlatform.itch:
        return 'ITCH.IO';
      case StorePlatform.prime:
        return 'PRIME';
      case StorePlatform.indiegala:
        return 'INDIEGALA';
      case StorePlatform.fanatical:
        return 'FANATICAL';
      case StorePlatform.gmg:
        return 'GMG';
      case StorePlatform.humble:
        return 'HUMBLE';
      case StorePlatform.gamersgate:
        return 'GAMERSGATE';
      case StorePlatform.other:
        return 'DEAL';
    }
  }

  static StorePlatform fromString(String value) {
    final lower = value.toLowerCase();
    if (lower.contains('steam')) return StorePlatform.steam;
    if (lower.contains('epic')) return StorePlatform.epic;
    if (lower.contains('gog')) return StorePlatform.gog;
    if (lower.contains('itch')) return StorePlatform.itch;
    if (lower.contains('prime') || lower.contains('amazon')) {
      return StorePlatform.prime;
    }
    if (lower.contains('indiegala')) return StorePlatform.indiegala;
    if (lower.contains('fanatical')) return StorePlatform.fanatical;
    if (lower.contains('greenman') || lower == 'gmg') return StorePlatform.gmg;
    if (lower.contains('humble')) return StorePlatform.humble;
    if (lower.contains('gamersgate')) return StorePlatform.gamersgate;
    return StorePlatform.other;
  }
}

class LibraryGame {
  final String id;
  final String title;
  final StorePlatform store;
  final String? steamAppId;
  final String? epicNamespace;
  final String? epicCatalogId;
  final String imageUrl;
  final String headerUrl;
  final List<String> fallbackUrls;
  final int playtimeMinutes;
  final String subtitle;
  final List<String> genres;
  final String storeUrl;
  final bool claimedViaSentinel;
  final bool installedOnPc;
  final String? launchUri;
  final DateTime? addedAt;
  final double estimatedInr;

  const LibraryGame({
    required this.id,
    required this.title,
    required this.store,
    this.steamAppId,
    this.epicNamespace,
    this.epicCatalogId,
    required this.imageUrl,
    required this.headerUrl,
    this.fallbackUrls = const [],
    this.playtimeMinutes = 0,
    this.subtitle = '',
    this.genres = const [],
    required this.storeUrl,
    this.claimedViaSentinel = false,
    this.installedOnPc = false,
    this.launchUri,
    this.addedAt,
    this.estimatedInr = 0.0,
  });

  LibraryGame copyWith({
    String? imageUrl,
    String? headerUrl,
    List<String>? fallbackUrls,
    int? playtimeMinutes,
    String? subtitle,
    bool? claimedViaSentinel,
    bool? installedOnPc,
    String? launchUri,
    double? estimatedInr,
  }) {
    return LibraryGame(
      id: id,
      title: title,
      store: store,
      steamAppId: steamAppId,
      epicNamespace: epicNamespace,
      epicCatalogId: epicCatalogId,
      imageUrl: imageUrl ?? this.imageUrl,
      headerUrl: headerUrl ?? this.headerUrl,
      fallbackUrls: fallbackUrls ?? this.fallbackUrls,
      playtimeMinutes: playtimeMinutes ?? this.playtimeMinutes,
      subtitle: subtitle ?? this.subtitle,
      genres: genres,
      storeUrl: storeUrl,
      claimedViaSentinel: claimedViaSentinel ?? this.claimedViaSentinel,
      installedOnPc: installedOnPc ?? this.installedOnPc,
      launchUri: launchUri ?? this.launchUri,
      addedAt: addedAt,
      estimatedInr: estimatedInr ?? this.estimatedInr,
    );
  }

  String get playtimeFormatted {
    if (installedOnPc && playtimeMinutes <= 0) return 'Installed on PC';
    if (playtimeMinutes <= 0) return 'In Library';
    final hours = playtimeMinutes / 60.0;
    if (hours < 1) return '${playtimeMinutes}m played';
    return '${hours.toStringAsFixed(hours >= 10 ? 0 : 1)}h played';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'store': store.name,
        'steamAppId': steamAppId,
        'epicNamespace': epicNamespace,
        'epicCatalogId': epicCatalogId,
        'imageUrl': imageUrl,
        'headerUrl': headerUrl,
        'fallbackUrls': fallbackUrls,
        'playtimeMinutes': playtimeMinutes,
        'subtitle': subtitle,
        'genres': genres,
        'storeUrl': storeUrl,
        'claimedViaSentinel': claimedViaSentinel,
        'installedOnPc': installedOnPc,
        'launchUri': launchUri,
        'addedAt': addedAt?.toIso8601String(),
        'estimatedInr': estimatedInr,
      };

  factory LibraryGame.fromJson(Map<String, dynamic> json) {
    return LibraryGame(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Unknown Game',
      store: StorePlatform.values.firstWhere(
        (e) => e.name == json['store'],
        orElse: () => StorePlatform.steam,
      ),
      steamAppId: json['steamAppId']?.toString(),
      epicNamespace: json['epicNamespace']?.toString(),
      epicCatalogId: json['epicCatalogId']?.toString(),
      imageUrl: json['imageUrl']?.toString() ?? '',
      headerUrl: json['headerUrl']?.toString() ?? '',
      fallbackUrls: (json['fallbackUrls'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      playtimeMinutes: (json['playtimeMinutes'] as num?)?.toInt() ?? 0,
      subtitle: json['subtitle']?.toString() ?? '',
      genres: (json['genres'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      storeUrl: json['storeUrl']?.toString() ?? '',
      claimedViaSentinel: json['claimedViaSentinel'] == true,
      installedOnPc: json['installedOnPc'] == true,
      launchUri: json['launchUri']?.toString(),
      addedAt: json['addedAt'] != null
          ? DateTime.tryParse(json['addedAt'].toString())
          : null,
      estimatedInr: (json['estimatedInr'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class GameDeal {
  final String dealId;
  final String title;
  final String storeName;
  final String storeId;
  final StorePlatform storePlatform;
  final double salePrice;
  final double normalPrice;
  final int savingsPercent;
  final double dealRating;
  final int metacriticScore;
  final String steamRatingText;
  final int steamRatingPercent;
  final String thumbUrl;
  final String headerUrl;
  final String dealUrl;
  final String? steamAppId;
  final String currencySymbol;
  final double? salePriceInrOverride;
  final double? normalPriceInrOverride;
  final String? cheapSharkGameId;

  const GameDeal({
    required this.dealId,
    required this.title,
    required this.storeName,
    required this.storeId,
    required this.storePlatform,
    required this.salePrice,
    required this.normalPrice,
    required this.savingsPercent,
    this.dealRating = 0,
    this.metacriticScore = 0,
    this.steamRatingText = '',
    this.steamRatingPercent = 0,
    required this.thumbUrl,
    required this.headerUrl,
    required this.dealUrl,
    this.steamAppId,
    this.currencySymbol = '₹',
    this.salePriceInrOverride,
    this.normalPriceInrOverride,
    this.cheapSharkGameId,
  });

  bool get isFree =>
      (salePriceInrOverride ?? salePrice) <= 0.001 && savingsPercent >= 100;

  double get effectiveSaleInr =>
      isFree ? 0.0 : (salePriceInrOverride ?? CurrencyFormatter.usdToInr(salePrice));

  double get effectiveNormalInr =>
      normalPriceInrOverride ?? CurrencyFormatter.usdToInr(normalPrice);

  String get salePriceFormatted =>
      isFree ? 'FREE' : CurrencyFormatter.formatInr(effectiveSaleInr);

  String get normalPriceFormatted => CurrencyFormatter.formatInr(effectiveNormalInr);

  Map<String, dynamic> toJson() => {
        'dealId': dealId,
        'title': title,
        'storeName': storeName,
        'storeId': storeId,
        'storePlatform': storePlatform.name,
        'salePrice': salePrice,
        'normalPrice': normalPrice,
        'savingsPercent': savingsPercent,
        'dealRating': dealRating,
        'metacriticScore': metacriticScore,
        'steamRatingText': steamRatingText,
        'steamRatingPercent': steamRatingPercent,
        'thumbUrl': thumbUrl,
        'headerUrl': headerUrl,
        'dealUrl': dealUrl,
        'steamAppId': steamAppId,
        'currencySymbol': currencySymbol,
        'salePriceInrOverride': salePriceInrOverride,
        'normalPriceInrOverride': normalPriceInrOverride,
        'cheapSharkGameId': cheapSharkGameId,
      };

  factory GameDeal.fromJson(Map<String, dynamic> json) => GameDeal(
        dealId: json['dealId']?.toString() ?? '',
        title: json['title']?.toString() ?? 'Deal',
        storeName: json['storeName']?.toString() ?? 'Store',
        storeId: json['storeId']?.toString() ?? '',
        storePlatform: StorePlatform.values.firstWhere(
          (e) => e.name == json['storePlatform'],
          orElse: () => StorePlatform.other,
        ),
        salePrice: (json['salePrice'] as num?)?.toDouble() ?? 0.0,
        normalPrice: (json['normalPrice'] as num?)?.toDouble() ?? 0.0,
        savingsPercent: (json['savingsPercent'] as num?)?.toInt() ?? 0,
        dealRating: (json['dealRating'] as num?)?.toDouble() ?? 0.0,
        metacriticScore: (json['metacriticScore'] as num?)?.toInt() ?? 0,
        steamRatingText: json['steamRatingText']?.toString() ?? '',
        steamRatingPercent: (json['steamRatingPercent'] as num?)?.toInt() ?? 0,
        thumbUrl: json['thumbUrl']?.toString() ?? '',
        headerUrl: json['headerUrl']?.toString() ?? '',
        dealUrl: json['dealUrl']?.toString() ?? '',
        steamAppId: json['steamAppId']?.toString(),
        currencySymbol: json['currencySymbol']?.toString() ?? '₹',
        salePriceInrOverride: (json['salePriceInrOverride'] as num?)?.toDouble(),
        normalPriceInrOverride:
            (json['normalPriceInrOverride'] as num?)?.toDouble(),
        cheapSharkGameId: json['cheapSharkGameId']?.toString(),
      );
}

enum DropClaimStatus {
  available,
  upcoming,
  claiming,
  claimed,
  needsVerify,
  alreadyOwned,
}

class FreeDropItem {
  final String id;
  final String title;
  final StorePlatform store;
  final String source;
  final String imageUrl;
  final String wideImageUrl;
  final String worthText;
  final double worthUsd;
  final String description;
  final String instructions;
  final String claimUrl;
  final String? steamAppId;
  final String? steamSubId;
  final String? epicOfferId;
  final String? epicNamespace;
  final DateTime? startDate;
  final DateTime? endDate;
  final DropClaimStatus status;
  final String statusNote;
  final DateTime? claimedAt;
  final bool selectedForQueue;

  const FreeDropItem({
    required this.id,
    required this.title,
    required this.store,
    required this.source,
    required this.imageUrl,
    required this.wideImageUrl,
    required this.worthText,
    required this.worthUsd,
    required this.description,
    required this.instructions,
    required this.claimUrl,
    this.steamAppId,
    this.steamSubId,
    this.epicOfferId,
    this.epicNamespace,
    this.startDate,
    this.endDate,
    this.status = DropClaimStatus.available,
    this.statusNote = '',
    this.claimedAt,
    this.selectedForQueue = true,
  });

  double get worthInr => CurrencyFormatter.usdToInr(worthUsd);

  String get worthInrFormatted =>
      CurrencyFormatter.convertWorthTextToInr(worthText, worthUsd);

  FreeDropItem copyWith({
    DropClaimStatus? status,
    String? statusNote,
    DateTime? claimedAt,
    String? steamSubId,
    String? claimUrl,
    bool? selectedForQueue,
  }) {
    return FreeDropItem(
      id: id,
      title: title,
      store: store,
      source: source,
      imageUrl: imageUrl,
      wideImageUrl: wideImageUrl,
      worthText: worthText,
      worthUsd: worthUsd,
      description: description,
      instructions: instructions,
      claimUrl: claimUrl ?? this.claimUrl,
      steamAppId: steamAppId,
      steamSubId: steamSubId ?? this.steamSubId,
      epicOfferId: epicOfferId,
      epicNamespace: epicNamespace,
      startDate: startDate,
      endDate: endDate,
      status: status ?? this.status,
      statusNote: statusNote ?? this.statusNote,
      claimedAt: claimedAt ?? this.claimedAt,
      selectedForQueue: selectedForQueue ?? this.selectedForQueue,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'store': store.name,
        'source': source,
        'imageUrl': imageUrl,
        'wideImageUrl': wideImageUrl,
        'worthText': worthText,
        'worthUsd': worthUsd,
        'description': description,
        'instructions': instructions,
        'claimUrl': claimUrl,
        'steamAppId': steamAppId,
        'steamSubId': steamSubId,
        'epicOfferId': epicOfferId,
        'epicNamespace': epicNamespace,
        'startDate': startDate?.toIso8601String(),
        'endDate': endDate?.toIso8601String(),
        'status': status.name,
        'statusNote': statusNote,
        'claimedAt': claimedAt?.toIso8601String(),
        'selectedForQueue': selectedForQueue,
      };

  factory FreeDropItem.fromJson(Map<String, dynamic> json) => FreeDropItem(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? 'Free Drop',
        store: StorePlatform.values.firstWhere(
          (e) => e.name == json['store'],
          orElse: () => StorePlatform.epic,
        ),
        source: json['source']?.toString() ?? '',
        imageUrl: json['imageUrl']?.toString() ?? '',
        wideImageUrl: json['wideImageUrl']?.toString() ?? '',
        worthText: json['worthText']?.toString() ?? 'FREE',
        worthUsd: (json['worthUsd'] as num?)?.toDouble() ?? 0.0,
        description: json['description']?.toString() ?? '',
        instructions: json['instructions']?.toString() ?? '',
        claimUrl: json['claimUrl']?.toString() ?? '',
        steamAppId: json['steamAppId']?.toString(),
        steamSubId: json['steamSubId']?.toString(),
        epicOfferId: json['epicOfferId']?.toString(),
        epicNamespace: json['epicNamespace']?.toString(),
        startDate: json['startDate'] != null
            ? DateTime.tryParse(json['startDate'].toString())
            : null,
        endDate: json['endDate'] != null
            ? DateTime.tryParse(json['endDate'].toString())
            : null,
        status: DropClaimStatus.values.firstWhere(
          (e) => e.name == json['status'],
          orElse: () => DropClaimStatus.available,
        ),
        statusNote: json['statusNote']?.toString() ?? '',
        claimedAt: json['claimedAt'] != null
            ? DateTime.tryParse(json['claimedAt'].toString())
            : null,
        selectedForQueue: json['selectedForQueue'] != false,
      );
}

class LinkedAccount {
  final StorePlatform store;
  final bool isConnected;
  final String displayName;
  final String accountId;
  final String avatarUrl;
  final int gameCount;
  final DateTime? lastSyncedAt;
  final String authMethod;
  final String? steamApiKey;

  const LinkedAccount({
    required this.store,
    this.isConnected = false,
    this.displayName = '',
    this.accountId = '',
    this.avatarUrl = '',
    this.gameCount = 0,
    this.lastSyncedAt,
    this.authMethod = 'WebView Session',
    this.steamApiKey,
  });

  LinkedAccount copyWith({
    bool? isConnected,
    String? displayName,
    String? accountId,
    String? avatarUrl,
    int? gameCount,
    DateTime? lastSyncedAt,
    String? authMethod,
    String? steamApiKey,
  }) {
    return LinkedAccount(
      store: store,
      isConnected: isConnected ?? this.isConnected,
      displayName: displayName ?? this.displayName,
      accountId: accountId ?? this.accountId,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      gameCount: gameCount ?? this.gameCount,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      authMethod: authMethod ?? this.authMethod,
      steamApiKey: steamApiKey ?? this.steamApiKey,
    );
  }

  Map<String, dynamic> toJson() => {
        'store': store.name,
        'isConnected': isConnected,
        'displayName': displayName,
        'accountId': accountId,
        'avatarUrl': avatarUrl,
        'gameCount': gameCount,
        'lastSyncedAt': lastSyncedAt?.toIso8601String(),
        'authMethod': authMethod,
        'steamApiKey': steamApiKey,
      };

  factory LinkedAccount.fromJson(Map<String, dynamic> json) => LinkedAccount(
        store: StorePlatform.values.firstWhere(
          (e) => e.name == json['store'],
          orElse: () => StorePlatform.steam,
        ),
        isConnected: json['isConnected'] == true,
        displayName: json['displayName']?.toString() ?? '',
        accountId: json['accountId']?.toString() ?? '',
        avatarUrl: json['avatarUrl']?.toString() ?? '',
        gameCount: (json['gameCount'] as num?)?.toInt() ?? 0,
        lastSyncedAt: json['lastSyncedAt'] != null
            ? DateTime.tryParse(json['lastSyncedAt'].toString())
            : null,
        authMethod: json['authMethod']?.toString() ?? 'WebView Session',
        steamApiKey: json['steamApiKey']?.toString(),
      );
}

class ClaimLogEntry {
  final String id;
  final String title;
  final StorePlatform store;
  final DateTime timestamp;
  final String outcome; // claimed, queued, already_owned, needs_verify, error
  final String message;
  final double worthUsd;
  final String url;

  const ClaimLogEntry({
    required this.id,
    required this.title,
    required this.store,
    required this.timestamp,
    required this.outcome,
    required this.message,
    this.worthUsd = 0.0,
    this.url = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'store': store.name,
        'timestamp': timestamp.toIso8601String(),
        'outcome': outcome,
        'message': message,
        'worthUsd': worthUsd,
        'url': url,
      };

  factory ClaimLogEntry.fromJson(Map<String, dynamic> json) => ClaimLogEntry(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        store: StorePlatform.values.firstWhere(
          (e) => e.name == json['store'],
          orElse: () => StorePlatform.epic,
        ),
        timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
            DateTime.now(),
        outcome: json['outcome']?.toString() ?? 'claimed',
        message: json['message']?.toString() ?? '',
        worthUsd: (json['worthUsd'] as num?)?.toDouble() ?? 0.0,
        url: json['url']?.toString() ?? '',
      );

  static String encodeList(List<ClaimLogEntry> items) =>
      jsonEncode(items.map((e) => e.toJson()).toList());

  static List<ClaimLogEntry> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(ClaimLogEntry.fromJson)
        .toList();
  }
}

class SentinelSettings {
  final bool sentinelEnabled;
  final bool steamAutoClaim;
  final bool epicAutoClaim;
  final bool watchGogGiveaways;
  final bool blockPacksAndDlc;
  final bool blockAiAndComicSlop;
  final bool quietMode;
  final bool stealthBackground;
  final bool fastAnimations;
  final int checkIntervalMinutes;
  final bool notifyOnNewFreeDrops;
  final bool notifyOnDeepDeals;
  final int minDealDiscountPercent;
  final DateTime? lastBackgroundScanAt;

  const SentinelSettings({
    this.sentinelEnabled = true,
    this.steamAutoClaim = true,
    this.epicAutoClaim = true,
    this.watchGogGiveaways = true,
    this.blockPacksAndDlc = true,
    this.blockAiAndComicSlop = true,
    this.quietMode = false,
    this.stealthBackground = true,
    this.fastAnimations = false,
    this.checkIntervalMinutes = 30,
    this.notifyOnNewFreeDrops = false,
    this.notifyOnDeepDeals = false,
    this.minDealDiscountPercent = 80,
    this.lastBackgroundScanAt,
  });

  String get checkIntervalLabel {
    if (checkIntervalMinutes < 60) return '$checkIntervalMinutes min';
    if (checkIntervalMinutes == 60) return '1 hr';
    final hrs = checkIntervalMinutes / 60.0;
    if (hrs == hrs.roundToDouble()) return '${hrs.toInt()} hrs';
    return '$checkIntervalMinutes min';
  }

  SentinelSettings copyWith({
    bool? sentinelEnabled,
    bool? steamAutoClaim,
    bool? epicAutoClaim,
    bool? watchGogGiveaways,
    bool? blockPacksAndDlc,
    bool? blockAiAndComicSlop,
    bool? quietMode,
    bool? stealthBackground,
    bool? fastAnimations,
    int? checkIntervalMinutes,
    bool? notifyOnNewFreeDrops,
    bool? notifyOnDeepDeals,
    int? minDealDiscountPercent,
    DateTime? lastBackgroundScanAt,
  }) {
    return SentinelSettings(
      sentinelEnabled: sentinelEnabled ?? this.sentinelEnabled,
      steamAutoClaim: steamAutoClaim ?? this.steamAutoClaim,
      epicAutoClaim: epicAutoClaim ?? this.epicAutoClaim,
      watchGogGiveaways: watchGogGiveaways ?? this.watchGogGiveaways,
      blockPacksAndDlc: blockPacksAndDlc ?? this.blockPacksAndDlc,
      blockAiAndComicSlop: blockAiAndComicSlop ?? this.blockAiAndComicSlop,
      quietMode: quietMode ?? this.quietMode,
      stealthBackground: stealthBackground ?? this.stealthBackground,
      fastAnimations: fastAnimations ?? this.fastAnimations,
      checkIntervalMinutes: checkIntervalMinutes ?? this.checkIntervalMinutes,
      notifyOnNewFreeDrops: notifyOnNewFreeDrops ?? this.notifyOnNewFreeDrops,
      notifyOnDeepDeals: notifyOnDeepDeals ?? this.notifyOnDeepDeals,
      minDealDiscountPercent:
          minDealDiscountPercent ?? this.minDealDiscountPercent,
      lastBackgroundScanAt: lastBackgroundScanAt ?? this.lastBackgroundScanAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'sentinelEnabled': sentinelEnabled,
        'steamAutoClaim': steamAutoClaim,
        'epicAutoClaim': epicAutoClaim,
        'watchGogGiveaways': watchGogGiveaways,
        'blockPacksAndDlc': blockPacksAndDlc,
        'blockAiAndComicSlop': blockAiAndComicSlop,
        'quietMode': quietMode,
        'stealthBackground': stealthBackground,
        'fastAnimations': fastAnimations,
        'checkIntervalMinutes': checkIntervalMinutes,
        'notifyOnNewFreeDrops': notifyOnNewFreeDrops,
        'notifyOnDeepDeals': notifyOnDeepDeals,
        'minDealDiscountPercent': minDealDiscountPercent,
        'lastBackgroundScanAt': lastBackgroundScanAt?.toIso8601String(),
      };

  factory SentinelSettings.fromJson(Map<String, dynamic> json) =>
      SentinelSettings(
        sentinelEnabled: json['sentinelEnabled'] != false,
        steamAutoClaim: json['steamAutoClaim'] != false,
        epicAutoClaim: json['epicAutoClaim'] != false,
        watchGogGiveaways: json['watchGogGiveaways'] != false,
        blockPacksAndDlc: json['blockPacksAndDlc'] != false,
        blockAiAndComicSlop: json['blockAiAndComicSlop'] != false,
        quietMode: json['quietMode'] == true,
        stealthBackground: json['stealthBackground'] != false,
        fastAnimations: json['fastAnimations'] == true,
        checkIntervalMinutes:
            (json['checkIntervalMinutes'] as num?)?.toInt() ?? 30,
        notifyOnNewFreeDrops: json['notifyOnNewFreeDrops'] == true,
        notifyOnDeepDeals: json['notifyOnDeepDeals'] == true,
        minDealDiscountPercent:
            (json['minDealDiscountPercent'] as num?)?.toInt() ?? 80,
        lastBackgroundScanAt: json['lastBackgroundScanAt'] != null
            ? DateTime.tryParse(json['lastBackgroundScanAt'].toString())
            : null,
      );
}

class ClaimPortalSite {
  final String id;
  final String name;
  final String loginUrl;
  final String giveawaysUrl;
  final String domainCheck;
  final List<String> cookieUrls;

  const ClaimPortalSite({
    required this.id,
    required this.name,
    required this.loginUrl,
    required this.giveawaysUrl,
    required this.domainCheck,
    this.cookieUrls = const [],
  });

  List<String> get effectiveCookieUrls =>
      cookieUrls.isNotEmpty ? cookieUrls : [domainCheck];

  static ClaimPortalSite? byId(String id) {
    for (final site in allPortals) {
      if (site.id == id) return site;
    }
    return null;
  }

  static const List<ClaimPortalSite> allPortals = [
    ClaimPortalSite(
      id: 'steam',
      name: 'Steam',
      loginUrl: 'https://store.steampowered.com/login/',
      giveawaysUrl: 'https://store.steampowered.com/search/?maxprice=free&specials=1',
      domainCheck: 'https://store.steampowered.com',
      cookieUrls: [
        'https://store.steampowered.com',
        'https://steamcommunity.com',
      ],
    ),
    ClaimPortalSite(
      id: 'epic',
      name: 'Epic Games',
      loginUrl: 'https://www.epicgames.com/id/login?lang=en-US&redirectUrl=https%3A%2F%2Fstore.epicgames.com%2Fen-US%2Ffree-games',
      giveawaysUrl: 'https://store.epicgames.com/en-US/free-games',
      domainCheck: 'https://store.epicgames.com',
      cookieUrls: [
        'https://www.epicgames.com',
        'https://accounts.epicgames.com',
        'https://store.epicgames.com',
      ],
    ),
    ClaimPortalSite(
      id: 'gog',
      name: 'GOG.com',
      loginUrl: 'https://www.gog.com/en/account',
      giveawaysUrl: 'https://www.gog.com/en/#giveaway',
      domainCheck: 'https://www.gog.com',
      cookieUrls: [
        'https://www.gog.com',
        'https://login.gog.com',
      ],
    ),
    ClaimPortalSite(
      id: 'humble',
      name: 'Humble Bundle',
      loginUrl: 'https://www.humblebundle.com/login',
      giveawaysUrl: 'https://www.humblebundle.com/store',
      domainCheck: 'https://www.humblebundle.com',
      cookieUrls: [
        'https://www.humblebundle.com',
      ],
    ),
    ClaimPortalSite(
      id: 'itch',
      name: 'Itch.io',
      loginUrl: 'https://itch.io/login',
      giveawaysUrl: 'https://itch.io/games/on-sale/free',
      domainCheck: 'https://itch.io',
      cookieUrls: [
        'https://itch.io',
      ],
    ),
    ClaimPortalSite(
      id: 'fanatical',
      name: 'Fanatical',
      loginUrl: 'https://www.fanatical.com/en/login',
      giveawaysUrl: 'https://www.fanatical.com/en/free-games',
      domainCheck: 'https://www.fanatical.com',
      cookieUrls: [
        'https://www.fanatical.com',
      ],
    ),
    ClaimPortalSite(
      id: 'prime',
      name: 'Prime Gaming',
      loginUrl: 'https://gaming.amazon.com/home',
      giveawaysUrl: 'https://gaming.amazon.com/home',
      domainCheck: 'https://gaming.amazon.com',
      cookieUrls: [
        'https://gaming.amazon.com',
        'https://www.amazon.com',
      ],
    ),
    ClaimPortalSite(
      id: 'indiegala',
      name: 'IndieGala',
      loginUrl: 'https://www.indiegala.com/login',
      giveawaysUrl: 'https://freebies.indiegala.com/',
      domainCheck: 'https://freebies.indiegala.com',
      cookieUrls: [
        'https://freebies.indiegala.com',
        'https://www.indiegala.com',
      ],
    ),
  ];
}

class PriceHistoryPoint {
  final DateTime date;
  final double priceInr;
  final String label;
  final bool isAllTimeLow;

  const PriceHistoryPoint({
    required this.date,
    required this.priceInr,
    required this.label,
    this.isAllTimeLow = false,
  });
}

class StoreOfferSnapshot {
  final String storeName;
  final double priceInr;
  final double retailInr;
  final String dealUrl;

  const StoreOfferSnapshot({
    required this.storeName,
    required this.priceInr,
    required this.retailInr,
    required this.dealUrl,
  });
}

class GamePriceHistory {
  final String title;
  final double currentInr;
  final double normalInr;
  final double historicalLowInr;
  final DateTime? historicalLowDate;
  final String cheapestStore;
  final List<PriceHistoryPoint> points;
  final List<StoreOfferSnapshot> storeOffers;

  const GamePriceHistory({
    required this.title,
    required this.currentInr,
    required this.normalInr,
    required this.historicalLowInr,
    this.historicalLowDate,
    required this.cheapestStore,
    required this.points,
    this.storeOffers = const [],
  });

  bool get isAtOrNearHistoricalLow =>
      historicalLowInr > 0 && currentInr <= historicalLowInr * 1.12;
}

class LibraryValuationSummary {
  final double steamValueInr;
  final double epicValueInr;
  final double freeClaimedValueInr;
  final int steamCount;
  final int epicCount;
  final int pricedCount;
  final int totalGames;

  const LibraryValuationSummary({
    required this.steamValueInr,
    required this.epicValueInr,
    required this.freeClaimedValueInr,
    required this.steamCount,
    required this.epicCount,
    required this.pricedCount,
    required this.totalGames,
  });

  double get totalValueInr => steamValueInr + epicValueInr;

  String get rankTitle {
    if (totalValueInr >= 150000) return 'Vault Sovereign';
    if (totalValueInr >= 60000) return 'Grand Archivist';
    if (totalValueInr >= 20000) return 'Master Collector';
    if (totalGames > 0) return 'Vault Curator';
    return 'Starter Vault';
  }
}
