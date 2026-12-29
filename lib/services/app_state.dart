import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/game_models.dart';
import 'artwork_resolver.dart';
import 'content_filter_service.dart';
import 'currency_formatter.dart';
import 'deals_service.dart';
import 'epic_service.dart';
import 'native_sentinel_bridge.dart';
import 'pc_local_scanner.dart';
import 'steam_service.dart';
import 'storage_service.dart';

enum LibraryFilter { all, steam, epic, installed, autoClaimed }

enum LibrarySort { mostPlayed, alphabetical, steamFirst, epicFirst }

enum DealTierFilter { allDiscounts, deep75, extreme90, under199, free100, watchlist }

class SingleDropClaimOutcome {
  final bool claimed;
  final bool alreadyOwned;
  final bool openWebView;
  final String? resolvedUrl;
  final String message;

  const SingleDropClaimOutcome({
    this.claimed = false,
    this.alreadyOwned = false,
    this.openWebView = false,
    this.resolvedUrl,
    required this.message,
  });
}

class AppState extends ChangeNotifier {
  AppState({
    SteamService? steamService,
    EpicService? epicService,
  })  : _steam = steamService ?? SteamService(),
        _epic = epicService ?? EpicService();

  final StorageService _storage = StorageService();
  final SteamService _steam;
  final EpicService _epic;
  final DealsService _dealsService = DealsService();
  final ArtworkResolverService _artworkResolver = ArtworkResolverService();
  final NativeSentinelBridge _bridge = NativeSentinelBridge();
  final Random _random = Random();

  List<LibraryGame> _library = [];
  List<GameDeal> _deals = [];
  List<GameDeal> _watchlist = [];
  List<FreeDropItem> _freeDrops = [];
  List<ClaimLogEntry> _claimLogs = [];

  Set<String> _linkedPortals = {};
  final Map<String, Map<String, String>> _portalCookies = {};
  Set<String> _ignoredDropIds = {};
  Set<String> _claimedRemovedDropIds = {};
  final Set<String> _claimingDropIds = {};
  final Set<String> _notifiedDropIds = {};

  LinkedAccount _steamAccount = const LinkedAccount(store: StorePlatform.steam);
  LinkedAccount _epicAccount = const LinkedAccount(store: StorePlatform.epic);
  Map<String, String> _steamCookies = {};
  Map<String, String> _epicCookies = {};

  SentinelSettings _settings = const SentinelSettings();

  bool _initializing = true;
  bool _syncingLibrary = false;
  bool _resolvingArtwork = false;
  bool _valuatingLibrary = false;
  bool _loadingDeals = false;
  bool _scanningDrops = false;
  bool _claimingNow = false;
  bool _sentinelRunning = false;
  bool _batteryOptimizedIgnored = false;
  bool _notificationsGranted = false;
  String? _dealsError;

  String _librarySearch = '';
  LibraryFilter _libraryFilter = LibraryFilter.all;
  LibrarySort _librarySort = LibrarySort.mostPlayed;
  bool _launcherGridMode = true;

  String _dealSearch = '';
  DealTierFilter _dealTier = DealTierFilter.deep75;
  String _selectedDealStoreId = 'all';
  String _dealSortBy = 'Savings';

  String? _pendingOpenUrl;
  Timer? _foregroundTimer;
  bool _networkEnabled = true;

  // Getters
  List<LibraryGame> get allLibraryGames => _library;
  List<GameDeal> get deals =>
      _dealTier == DealTierFilter.watchlist ? _watchlist : _deals;
  List<GameDeal> get watchlist => _watchlist;
  List<FreeDropItem> get freeDrops => _freeDrops;
  List<ClaimLogEntry> get claimLogs => _claimLogs;
  LinkedAccount get steamAccount => _steamAccount;
  LinkedAccount get epicAccount => _epicAccount;
  SentinelSettings get settings => _settings;
  Set<String> get linkedPortals => _linkedPortals;
  Map<String, String> portalCookiesFor(String portalId) =>
      _portalCookies[portalId] ?? const {};

  bool get initializing => _initializing;
  bool get syncingLibrary => _syncingLibrary;
  bool get resolvingArtwork => _resolvingArtwork;
  bool get valuatingLibrary => _valuatingLibrary;
  bool get loadingDeals => _loadingDeals;
  bool get scanningDrops => _scanningDrops;
  bool get claimingNow => _claimingNow;
  bool isClaimingDrop(String id) => _claimingDropIds.contains(id);
  bool get sentinelRunning => _sentinelRunning;
  bool get batteryOptimizedIgnored => _batteryOptimizedIgnored;
  bool get notificationsGranted => _notificationsGranted;
  String? get dealsError => _dealsError;
  double get inrPerUsd => CurrencyFormatter.inrPerUsd;
  bool get hasSteamCookies =>
      (_steamCookies['steamLoginSecure']?.isNotEmpty ?? false) &&
      (_steamCookies['sessionid']?.isNotEmpty ?? false);
  bool get hasEpicSession =>
      _epicAccount.isConnected ||
      _epicCookies.isNotEmpty ||
      _linkedPortals.contains('epic') ||
      (_portalCookies['epic']?.isNotEmpty ?? false);
  bool isPortalLinked(String portalId) {
    if (portalId == 'steam') {
      return _steamAccount.isConnected ||
          hasSteamCookies ||
          _linkedPortals.contains('steam') ||
          (_portalCookies['steam']?['steamLoginSecure']?.isNotEmpty ?? false);
    }
    if (portalId == 'epic') return hasEpicSession;
    return _linkedPortals.contains(portalId) ||
        (_portalCookies[portalId]?.isNotEmpty ?? false);
  }

  int get linkedPortalCount =>
      ClaimPortalSite.allPortals.where((s) => isPortalLinked(s.id)).length;

  String get librarySearch => _librarySearch;
  LibraryFilter get libraryFilter => _libraryFilter;
  LibrarySort get librarySort => _librarySort;
  bool get capsuleGridMode => _launcherGridMode;
  bool get isWindowsPc => PcLocalScanner.isWindowsDesktop;

  String get dealSearch => _dealSearch;
  DealTierFilter get dealTier => _dealTier;
  String get selectedDealStoreId => _selectedDealStoreId;
  String get dealSortBy => _dealSortBy;
  String? get pendingOpenUrl => _pendingOpenUrl;

  int get totalHoursPlayed =>
      (_library.fold<int>(0, (s, g) => s + g.playtimeMinutes) / 60).round();

  int get installedPcCount => _library.where((g) => g.installedOnPc).length;

  int get claimedGamesCount {
    final ids = <String>{};
    for (final l in _claimLogs) {
      if (l.outcome == 'claimed') ids.add(l.title.toLowerCase().trim());
    }
    for (final g in _library) {
      if (g.claimedViaSentinel) ids.add(g.title.toLowerCase().trim());
    }
    for (final d in _freeDrops) {
      if (d.status == DropClaimStatus.claimed) {
        ids.add(d.title.toLowerCase().trim());
      }
    }
    return ids.length;
  }

  int get activeClaimableCount => _freeDrops
      .where((d) =>
          d.status == DropClaimStatus.available ||
          d.status == DropClaimStatus.needsVerify)
      .length;

  double get totalSavedUsd => _claimLogs
      .where((l) => l.outcome == 'claimed')
      .fold<double>(0.0, (sum, e) => sum + e.worthUsd);

  double get totalSavedInr => CurrencyFormatter.usdToInr(totalSavedUsd);

  LibraryValuationSummary computeLibraryWorthBreakdown() {
    double steamInr = 0.0;
    double epicInr = 0.0;
    int steamCnt = 0;
    int epicCnt = 0;
    int pricedCnt = 0;

    for (final g in _library) {
      if (g.store == StorePlatform.steam) {
        steamCnt++;
        if (g.estimatedInr > 0) {
          steamInr += g.estimatedInr;
          pricedCnt++;
        }
      } else if (g.store == StorePlatform.epic) {
        epicCnt++;
        if (g.estimatedInr > 0) {
          epicInr += g.estimatedInr;
          pricedCnt++;
        }
      } else if (g.estimatedInr > 0) {
        pricedCnt++;
      }
    }

    return LibraryValuationSummary(
      steamValueInr: steamInr,
      epicValueInr: epicInr,
      freeClaimedValueInr: totalSavedInr,
      steamCount: steamCnt,
      epicCount: epicCnt,
      pricedCount: pricedCnt,
      totalGames: _library.length,
    );
  }

  bool isWatchlisted(String dealId) =>
      _watchlist.any((d) => d.dealId == dealId);

  List<LibraryGame> get filteredLibrary {
    final list = _library.where((game) {
      if (_libraryFilter == LibraryFilter.steam &&
          game.store != StorePlatform.steam) {
        return false;
      }
      if (_libraryFilter == LibraryFilter.epic &&
          game.store != StorePlatform.epic) {
        return false;
      }
      if (_libraryFilter == LibraryFilter.installed && !game.installedOnPc) {
        return false;
      }
      if (_libraryFilter == LibraryFilter.autoClaimed &&
          !game.claimedViaSentinel) {
        return false;
      }
      if (_librarySearch.trim().isNotEmpty) {
        return game.title
            .toLowerCase()
            .contains(_librarySearch.trim().toLowerCase());
      }
      return true;
    }).toList();

    switch (_librarySort) {
      case LibrarySort.mostPlayed:
        list.sort((a, b) {
          if (a.installedOnPc != b.installedOnPc) {
            return a.installedOnPc ? -1 : 1;
          }
          final cmp = b.playtimeMinutes.compareTo(a.playtimeMinutes);
          return cmp != 0
              ? cmp
              : a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
        break;
      case LibrarySort.alphabetical:
        list.sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        break;
      case LibrarySort.steamFirst:
        list.sort((a, b) {
          if (a.store != b.store) {
            return a.store == StorePlatform.steam ? -1 : 1;
          }
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
        break;
      case LibrarySort.epicFirst:
        list.sort((a, b) {
          if (a.store != b.store) {
            return a.store == StorePlatform.epic ? -1 : 1;
          }
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
        break;
    }
    return list;
  }

  LibraryGame? pickRandomLibraryGame() {
    final pool = filteredLibrary;
    if (pool.isEmpty) return null;
    return pool[_random.nextInt(pool.length)];
  }

  int get ignoredDropCount => _ignoredDropIds.length;

  final List<GameDeal> _migratedDeals = [];

  Future<void> initialize({bool startBackgroundTasks = true}) async {
    _networkEnabled = startBackgroundTasks;
    CurrencyFormatter.inrPerUsd = await _storage.loadInrRate();
    _settings = await _storage.loadSettings();
    _library = await _storage.loadLibrary();
    final rawDeals = await _storage.loadDeals();
    _deals = rawDeals
        .where((d) =>
            d.storePlatform != StorePlatform.humble &&
            d.storePlatform != StorePlatform.fanatical &&
            !DealsService.excludedStoreIds.contains(d.storeId) &&
            ContentFilterService.isEligibleFreeGame(
              title: d.title,
              blockPacksAndDlc: _settings.blockPacksAndDlc,
              blockAiAndComicSlop: _settings.blockAiAndComicSlop,
            ))
        .toList();
    if (_deals.length != rawDeals.length) {
      unawaited(_storage.saveDeals(_deals));
    }
    _watchlist = await _storage.loadWatchlist();
    final rawDrops = await _storage.loadDrops();
    _freeDrops = rawDrops
        .where((d) =>
            d.store != StorePlatform.humble &&
            d.store != StorePlatform.fanatical &&
            ContentFilterService.isEligibleFreeGame(
              title: d.title,
              description: d.description,
              blockPacksAndDlc: _settings.blockPacksAndDlc,
              blockAiAndComicSlop: _settings.blockAiAndComicSlop,
            ))
        .toList();
    if (_freeDrops.length != rawDrops.length) {
      unawaited(_storage.saveDrops(_freeDrops));
    }
    _steamAccount = await _storage.loadAccount(StorePlatform.steam);
    _epicAccount = await _storage.loadAccount(StorePlatform.epic);
    _steamCookies = await _storage.loadCookies(StorePlatform.steam);
    _epicCookies = await _storage.loadCookies(StorePlatform.epic);
    _claimLogs = await _storage.loadClaimLogs();
    _linkedPortals = await _storage.loadLinkedPortals();
    final removedHumble = _linkedPortals.remove('humble');
    final removedFanatical = _linkedPortals.remove('fanatical');
    if (removedHumble || removedFanatical) {
      unawaited(_storage.saveLinkedPortals(_linkedPortals));
    }
    unawaited(_storage.savePortalCookies('humble', const {}));
    unawaited(_storage.savePortalCookies('fanatical', const {}));
    _portalCookies.clear();
    for (final site in ClaimPortalSite.allPortals) {
      final saved = await _storage.loadPortalCookies(site.id);
      if (saved.isNotEmpty) {
        _portalCookies[site.id] = saved;
      }
    }
    _ignoredDropIds = await _storage.loadIgnoredDropIds();
    _claimedRemovedDropIds = await _storage.loadClaimedRemovedDropIds();

    if (!await _storage.hasItchCleanV193()) {
      final beforeLibLen = _library.length;
      final removedItchTitles = <String>{};
      _library.removeWhere((g) {
        if (g.store == StorePlatform.itch && g.claimedViaSentinel) {
          removedItchTitles.add(g.title.toLowerCase().trim());
          return true;
        }
        return false;
      });
      final beforeLogsLen = _claimLogs.length;
      _claimLogs.removeWhere((l) {
        if (l.store == StorePlatform.itch) {
          removedItchTitles.add(l.title.toLowerCase().trim());
          return true;
        }
        return false;
      });
      var changedDrops = false;
      _freeDrops = _freeDrops.map((d) {
        if (d.store == StorePlatform.itch &&
            (d.status == DropClaimStatus.claimed ||
                d.status == DropClaimStatus.alreadyOwned)) {
          changedDrops = true;
          return d.copyWith(
            status: DropClaimStatus.available,
            statusNote: 'Ready to claim & verify in itch.io library',
          );
        }
        return d;
      }).toList();
      final beforeRemovedLen = _claimedRemovedDropIds.length;
      if (removedItchTitles.isNotEmpty) {
        _claimedRemovedDropIds.removeWhere(
          (id) =>
              id.startsWith('gp_') ||
              removedItchTitles.any((t) => id.toLowerCase().contains(t)),
        );
      }
      if (_library.length != beforeLibLen) {
        await _storage.saveLibrary(_library);
      }
      if (_claimLogs.length != beforeLogsLen) {
        await _storage.saveClaimLogs(_claimLogs);
      }
      if (changedDrops) {
        await _storage.saveDrops(_freeDrops);
      }
      if (_claimedRemovedDropIds.length != beforeRemovedLen) {
        await _storage.saveClaimedRemovedDropIds(_claimedRemovedDropIds);
      }
      await _storage.setItchCleanV193(true);
    }

    if (_claimedRemovedDropIds.isNotEmpty) {
      final before = _freeDrops.length;
      _freeDrops.removeWhere((d) => _claimedRemovedDropIds.contains(d.id));
      if (_freeDrops.length != before) {
        unawaited(_storage.saveDrops(_freeDrops));
      }
    }

    // Purge any poisoned store discount/offer cards (-90%, -25%, -, etc.) from Library
    // and capture their Steam App IDs so active discounts transfer cleanly into Deals.
    final quarantinedOfferAppIds = await sanitizeLibraryAndExtractOfferIds();
    var forcedSteamV15Reset = false;

    if (startBackgroundTasks) {
      if (!await _storage.hasSteamCleanV15()) {
        final beforeCount = _library.length;
        _library.removeWhere((g) =>
            g.store == StorePlatform.steam &&
            !g.installedOnPc &&
            !g.claimedViaSentinel);
        if (_library.length != beforeCount) {
          forcedSteamV15Reset = true;
          final steamRemaining =
              _library.where((g) => g.store == StorePlatform.steam).length;
          _steamAccount = _steamAccount.copyWith(gameCount: steamRemaining);
          await _storage.saveAccount(_steamAccount);
          await _storage.saveLibrary(_library);
        }
        await _storage.setSteamCleanV15(true);
      }
    }

    if (startBackgroundTasks) {
      await _reconcilePortalCookies();
      final nativeLogs = await _bridge.pullNativeClaimLogs();
      if (nativeLogs.isNotEmpty) {
        final existingIds = _claimLogs.map((e) => e.id).toSet();
        for (final log in nativeLogs) {
          if (!existingIds.contains(log.id)) {
            _claimLogs.insert(0, log);
          }
        }
        await _storage.saveClaimLogs(_claimLogs);
      }

      _pendingOpenUrl = await _bridge.getPendingOpenUrl();
      await refreshPermissionStatuses();

      final permsHandled = await _storage.hasHandledPermissions();
      if (!permsHandled) {
        await _storage.setHandledPermissions(true);
        await grantAllRecommendedPermissions();
      } else if (_settings.sentinelEnabled) {
        await ensureSentinelStarted();
      }
    }

    _initializing = false;
    notifyListeners();

    if (startBackgroundTasks) {
      unawaited(
        _migrateAndResyncStartup(
          quarantinedOfferAppIds,
          hadQuarantinedOffers:
              quarantinedOfferAppIds.isNotEmpty || forcedSteamV15Reset,
        ),
      );
      unawaited(syncPcLocalGames());
      unawaited(resolveMissingLibraryArtwork());
      unawaited(_refreshFxAndValuations());
      unawaited(refreshDeals());
      unawaited(verifyAndPruneClaimedDrops());
      unawaited(scanFreeDrops(runAutoClaimIfEnabled: true));
      _startForegroundHeartbeat();
    }
  }

  /// Removes store discount/offer cards (`-90%`, `-25%`, `-`, etc.) from Library and returns unique Steam App IDs to migrate to Deals.
  Future<List<String>> sanitizeLibraryAndExtractOfferIds() async {
    final clean = <LibraryGame>[];
    final quarantinedAppIds = <String>{};
    var removedAny = false;

    for (final g in _library) {
      if (ContentFilterService.isSuspiciousOfferTitle(g.title)) {
        removedAny = true;
        final appId = g.steamAppId?.trim();
        if (appId != null && appId.isNotEmpty) {
          quarantinedAppIds.add(appId);
        }
        continue;
      }
      clean.add(g);
    }

    if (!removedAny) return const [];

    _library = clean;
    final steamCount = _library.where((g) => g.store == StorePlatform.steam).length;
    final epicCount = _library.where((g) => g.store == StorePlatform.epic).length;
    if (_steamAccount.gameCount != steamCount) {
      _steamAccount = _steamAccount.copyWith(gameCount: steamCount);
      await _storage.saveAccount(_steamAccount);
    }
    if (_epicAccount.gameCount != epicCount) {
      _epicAccount = _epicAccount.copyWith(gameCount: epicCount);
      await _storage.saveAccount(_epicAccount);
    }
    await _storage.saveLibrary(_library);
    return quarantinedAppIds.toList();
  }

  Future<void> _migrateAndResyncStartup(
    List<String> quarantinedAppIds, {
    required bool hadQuarantinedOffers,
  }) async {
    if (quarantinedAppIds.isNotEmpty) {
      await migrateSteamOfferAppIdsToDeals(quarantinedAppIds);
    }
    final steamCount = _library.where((g) => g.store == StorePlatform.steam).length;
    final epicCount = _library.where((g) => g.store == StorePlatform.epic).length;
    final shouldResyncSteam =
        (_steamAccount.isConnected || hasSteamCookies) &&
            (hadQuarantinedOffers || steamCount == 0);
    final shouldResyncEpic =
        (_epicAccount.isConnected || hasEpicSession) && epicCount == 0;
    if (shouldResyncSteam || shouldResyncEpic) {
      await resyncConnectedLibraries();
    }
  }

  /// Resolves quarantined Steam offer App IDs into genuine INR discount deals inside Deals tab.
  Future<int> migrateSteamOfferAppIdsToDeals(List<String> appIds) async {
    if (!_networkEnabled || appIds.isEmpty) return 0;
    final converted = await _dealsService.convertSteamAppIdsToDeals(appIds);
    if (converted.isEmpty) return 0;

    final seenKeys = <String>{};
    for (final d in converted) {
      if (d.steamAppId != null && d.steamAppId!.isNotEmpty) {
        seenKeys.add('steam:${d.steamAppId}');
      }
      seenKeys.add(d.title.toLowerCase().trim());
    }

    _migratedDeals.clear();
    _migratedDeals.addAll(converted);

    final merged = <GameDeal>[...converted];
    for (final existing in _deals) {
      final sid = existing.steamAppId ?? '';
      if (sid.isNotEmpty && seenKeys.contains('steam:$sid')) continue;
      if (seenKeys.contains(existing.title.toLowerCase().trim())) continue;
      merged.add(existing);
    }
    _deals = merged;
    await _storage.saveDeals(_deals);
    notifyListeners();
    return converted.length;
  }

  /// Re-syncs authentic owned games from connected Steam & Epic sessions using saved cookies/IDs.
  Future<({int steamSynced, int epicSynced, bool usedNetwork})>
      resyncConnectedLibraries() async {
    if (!_networkEnabled || _syncingLibrary) {
      return (steamSynced: 0, epicSynced: 0, usedNetwork: false);
    }
    _syncingLibrary = true;
    notifyListeners();

    var steamSynced = 0;
    var epicSynced = 0;
    try {
      if (_steamCookies.isNotEmpty || _steamAccount.isConnected) {
        final steamGames = await _steam.fetchOwnedGamesFromCookies(
          _steamCookies,
          fallbackSteamId64: _steamAccount.accountId,
          fallbackApiKey: _steamAccount.steamApiKey,
        );
        if (steamGames.isNotEmpty) {
          _mergeStoreLibrary(StorePlatform.steam, steamGames);
          steamSynced =
              _library.where((g) => g.store == StorePlatform.steam).length;
          _steamAccount = _steamAccount.copyWith(
            isConnected: true,
            gameCount: steamSynced,
            lastSyncedAt: DateTime.now(),
          );
          await _storage.saveAccount(_steamAccount);
        }
      }

      if (_epicCookies.isNotEmpty || _epicAccount.isConnected) {
        final epicRes = await _epic.fetchOwnedGamesFromCookies(_epicCookies);
        final cleanedEpic = epicRes.games
            .where((g) =>
                !ContentFilterService.isPackOrDlc(title: g.title) &&
                !ContentFilterService.isSuspiciousOfferTitle(g.title))
            .toList();
        if (cleanedEpic.isNotEmpty) {
          _mergeStoreLibrary(StorePlatform.epic, cleanedEpic);
          epicSynced =
              _library.where((g) => g.store == StorePlatform.epic).length;
          _epicAccount = _epicAccount.copyWith(
            isConnected: true,
            displayName: (epicRes.displayName?.isNotEmpty ?? false)
                ? epicRes.displayName
                : _epicAccount.displayName,
            accountId: (epicRes.accountId?.isNotEmpty ?? false)
                ? epicRes.accountId
                : _epicAccount.accountId,
            gameCount: epicSynced,
            lastSyncedAt: DateTime.now(),
          );
          await _storage.saveAccount(_epicAccount);
        }
      }

      await _syncToNativeBridge();
    } finally {
      _syncingLibrary = false;
      notifyListeners();
    }

    if (steamSynced > 0 || epicSynced > 0) {
      unawaited(resolveMissingLibraryArtwork());
      unawaited(enrichLibraryValuations(maxGames: 80));
    }
    return (steamSynced: steamSynced, epicSynced: epicSynced, usedNetwork: true);
  }

  Future<void> _refreshFxAndValuations() async {
    if (!_networkEnabled) return;
    final liveRate = await _dealsService.fetchUsdToInrRate();
    if (liveRate != null && (liveRate - CurrencyFormatter.inrPerUsd).abs() > 0.05) {
      CurrencyFormatter.inrPerUsd = liveRate;
      await _storage.saveInrRate(liveRate);
      notifyListeners();
    }
    await enrichLibraryValuations();
  }

  Future<void> enrichLibraryValuations({int maxGames = 75}) async {
    if (!_networkEnabled || _valuatingLibrary || _library.isEmpty) return;
    final needPricing = _library.where((g) => g.estimatedInr <= 0).toList();
    if (needPricing.isEmpty) return;

    _valuatingLibrary = true;
    notifyListeners();
    try {
      final steamAppIds = needPricing
          .where((g) => g.store == StorePlatform.steam && g.steamAppId != null)
          .map((g) => g.steamAppId!)
          .toSet()
          .toList();

      final steamPrices = steamAppIds.isNotEmpty
          ? await _dealsService.fetchSteamPricesInr(steamAppIds,
              maxFetch: maxGames)
          : <String, double>{};

      final epicLookup = <String, double>{};
      final unpricedEpic = needPricing
          .where((g) => g.store == StorePlatform.epic)
          .take(15)
          .toList();
      for (final ep in unpricedEpic) {
        final inr = await _dealsService.lookupGameRetailInr(ep.title);
        if (inr != null && inr > 0) {
          epicLookup[ep.id] = inr;
        }
      }

      bool changed = false;
      final updated = <LibraryGame>[];
      for (final g in _library) {
        if (g.estimatedInr <= 0) {
          if (g.store == StorePlatform.steam &&
              g.steamAppId != null &&
              steamPrices.containsKey(g.steamAppId)) {
            updated.add(g.copyWith(estimatedInr: steamPrices[g.steamAppId]));
            changed = true;
            continue;
          }
          if (epicLookup.containsKey(g.id)) {
            updated.add(g.copyWith(estimatedInr: epicLookup[g.id]));
            changed = true;
            continue;
          }
        }
        updated.add(g);
      }
      if (changed) {
        _library = updated;
        await _storage.saveLibrary(_library);
      }
    } finally {
      _valuatingLibrary = false;
      notifyListeners();
    }
  }

  Future<GamePriceHistory?> fetchGamePriceHistory({
    String? cheapSharkGameId,
    String? steamAppId,
    required String title,
    double currentInr = 0,
    double normalInr = 0,
  }) {
    if (!_networkEnabled) return Future.value(null);
    return _dealsService.fetchGamePriceHistory(
      cheapSharkGameId: cheapSharkGameId,
      steamAppId: steamAppId,
      title: title,
      currentInrHint: currentInr,
      normalInrHint: normalInr,
    );
  }

  void clearPendingOpenUrl() {
    _pendingOpenUrl = null;
  }

  void _startForegroundHeartbeat() {
    _foregroundTimer?.cancel();
    final mins = _settings.checkIntervalMinutes.clamp(15, 1440);
    _foregroundTimer = Timer.periodic(
      Duration(minutes: mins),
      (_) async {
        if (_settings.sentinelEnabled) {
          await scanFreeDrops(runAutoClaimIfEnabled: true);
        }
      },
    );
  }

  Future<void> refreshPermissionStatuses() async {
    if (_bridge.isAndroid) {
      _notificationsGranted = await Permission.notification.isGranted;
      _batteryOptimizedIgnored =
          await _bridge.isIgnoringBatteryOptimizations();
      _sentinelRunning = await _bridge.isSentinelRunning();
    } else {
      _notificationsGranted = true;
      _batteryOptimizedIgnored = true;
      _sentinelRunning = _settings.sentinelEnabled;
    }
    notifyListeners();
  }

  Future<void> grantAllRecommendedPermissions() async {
    if (_bridge.isAndroid) {
      if (!await Permission.notification.isGranted) {
        await Permission.notification.request();
      }
      final batteryOk = await _bridge.isIgnoringBatteryOptimizations();
      if (!batteryOk) {
        await _bridge.requestIgnoreBatteryOptimizations();
      }
    }
    await ensureSentinelStarted();
    await refreshPermissionStatuses();
  }

  Future<void> ensureSentinelStarted() async {
    await _syncToNativeBridge();
    if (_settings.sentinelEnabled) {
      final started = await _bridge.startSentinel(
        intervalMinutes: _settings.checkIntervalMinutes,
        steamAutoClaim: _settings.steamAutoClaim,
        epicAutoClaim: _settings.epicAutoClaim,
        notifyNewDrops:
            _settings.notifyOnNewFreeDrops && !_settings.quietMode,
        stealthBackground: _settings.stealthBackground,
      );
      _sentinelRunning = started || !_bridge.isAndroid;
    } else {
      await _bridge.stopSentinel();
      _sentinelRunning = false;
    }
    notifyListeners();
  }

  Future<void> _syncToNativeBridge() async {
    final ownedSteamIds = _library
        .where((g) => g.store == StorePlatform.steam && g.steamAppId != null)
        .map((g) => g.steamAppId!)
        .toList();
    final claimedIds = _freeDrops
        .where((d) => d.status == DropClaimStatus.claimed)
        .map((d) => d.id)
        .toList();
    await _bridge.syncStateToNative(
      steamCookies: _steamCookies,
      ownedSteamAppIds: ownedSteamIds,
      claimedDropIds: claimedIds,
      epicSignedIn: _epicAccount.isConnected,
      settings: _settings,
    );
  }

  // --- Library Filtering & Display ---
  void setLibrarySearch(String value) {
    _librarySearch = value;
    notifyListeners();
  }

  void setLibraryFilter(LibraryFilter filter) {
    _libraryFilter = filter;
    notifyListeners();
  }

  void setLibrarySort(LibrarySort sort) {
    _librarySort = sort;
    notifyListeners();
  }

  void toggleCapsuleGridMode() {
    _launcherGridMode = !_launcherGridMode;
    notifyListeners();
  }

  Future<void> toggleWatchlist(GameDeal deal) async {
    final idx = _watchlist.indexWhere((d) => d.dealId == deal.dealId);
    if (idx >= 0) {
      _watchlist.removeAt(idx);
    } else {
      _watchlist.insert(0, deal);
    }
    await _storage.saveWatchlist(_watchlist);
    notifyListeners();
  }

  Future<void> clearClaimLogs() async {
    _claimLogs.clear();
    await _storage.saveClaimLogs(_claimLogs);
    notifyListeners();
  }

  Future<void> sendTestNotification() async {
    await _bridge.showNotification(
      title: 'Aureon Sentinel Test',
      body: 'Summary alerts active — zero spam.',
    );
  }

  Future<void> markPortalLinked(
    String portalId,
    bool linked, {
    Map<String, String>? cookies,
  }) async {
    if (linked) {
      _linkedPortals.add(portalId);
      if (cookies != null && cookies.isNotEmpty) {
        _portalCookies[portalId] = cookies;
        await _storage.savePortalCookies(portalId, cookies);
        if (portalId == 'steam' &&
            (cookies['steamLoginSecure']?.isNotEmpty ?? false)) {
          _steamCookies = cookies;
          await _storage.saveCookies(StorePlatform.steam, cookies);
          if (!_steamAccount.isConnected) {
            final steamId =
                _steam.extractSteamId64FromCookie(cookies['steamLoginSecure']) ??
                    '';
            _steamAccount = _steamAccount.copyWith(
              isConnected: true,
              displayName: 'Steam Account Linked',
              accountId: steamId,
              authMethod: 'Authenticated WebView',
            );
            await _storage.saveAccount(_steamAccount);
          }
          await _syncToNativeBridge();
        } else if (portalId == 'epic') {
          _epicCookies = cookies;
          await _storage.saveCookies(StorePlatform.epic, cookies);
          if (!_epicAccount.isConnected) {
            _epicAccount = _epicAccount.copyWith(
              isConnected: true,
              displayName: 'Epic Games Linked',
              authMethod: 'Authenticated WebView',
            );
            await _storage.saveAccount(_epicAccount);
          }
          await _syncToNativeBridge();
        }
      }
      await _bridge.flushWebViewCookies();
    } else {
      _linkedPortals.remove(portalId);
      _portalCookies.remove(portalId);
      await _storage.savePortalCookies(portalId, {});
      final site = ClaimPortalSite.byId(portalId);
      if (site != null) {
        await _bridge.clearWebViewCookiesForUrls(site.effectiveCookieUrls);
      }
      if (portalId == 'steam') {
        _steamCookies = {};
        await _storage.saveCookies(StorePlatform.steam, {});
        _steamAccount = const LinkedAccount(store: StorePlatform.steam);
        await _storage.saveAccount(_steamAccount);
      } else if (portalId == 'epic') {
        _epicCookies = {};
        await _storage.saveCookies(StorePlatform.epic, {});
        _epicAccount = const LinkedAccount(store: StorePlatform.epic);
        await _storage.saveAccount(_epicAccount);
      }
    }
    await _storage.saveLinkedPortals(_linkedPortals);
    notifyListeners();
  }

  static bool looksLikeAuthenticatedCookies(
    String portalId,
    Map<String, String> cookies,
  ) {
    if (cookies.isEmpty) return false;
    switch (portalId) {
      case 'steam':
        return cookies['steamLoginSecure']?.isNotEmpty ?? false;
      case 'epic':
        return cookies.containsKey('EPIC_BEARER_TOKEN') ||
            cookies.containsKey('EPIC_SSO') ||
            cookies.containsKey('EPIC_SSO_RM') ||
            cookies.containsKey('EPIC_SESSION_AP') ||
            cookies.keys.any((k) =>
                k.toUpperCase().startsWith('EPIC_') &&
                k.toUpperCase().contains('SESSION'));
      case 'gog':
        return (cookies['gog-al']?.isNotEmpty ?? false) ||
            (cookies['gog_us']?.isNotEmpty ?? false) ||
            (cookies['STARSHIP']?.isNotEmpty ?? false) ||
            cookies.entries.any((e) =>
                e.key.startsWith('gog-') &&
                e.key != 'gog-lc' &&
                e.value.isNotEmpty);
      case 'itch':
        return cookies.containsKey('itchio') ||
            cookies.containsKey('itchio_token');
      case 'prime':
        return cookies.containsKey('at-main') ||
            cookies.containsKey('x-main') ||
            cookies.containsKey('ubid-main') ||
            cookies.containsKey('at-acbin') ||
            cookies.containsKey('x-acbin') ||
            cookies.containsKey('ubid-acbin') ||
            cookies.containsKey('sess-at-acbin') ||
            cookies.containsKey('session-id-time');
      case 'indiegala':
        return cookies.containsKey('sessionid') ||
            cookies.containsKey('auth_token') ||
            cookies.keys.any((k) => k.toLowerCase().contains('gala'));
      case 'humble':
      case 'fanatical':
        return false;
      default:
        return cookies.isNotEmpty;
    }
  }

  static ClaimPortalSite? resolvePortalForDrop(FreeDropItem drop) {
    final lowerUrl = drop.claimUrl.toLowerCase();
    final lowerSource = '${drop.source} ${drop.title}'.toLowerCase();
    for (final p in ClaimPortalSite.allPortals) {
      final host = Uri.tryParse(p.domainCheck)?.host ?? '';
      if (host.isNotEmpty &&
          lowerUrl.contains(host.replaceFirst('www.', ''))) {
        return p;
      }
    }
    if (lowerSource.contains('itch')) return ClaimPortalSite.byId('itch');
    if (lowerSource.contains('indiegala')) {
      return ClaimPortalSite.byId('indiegala');
    }
    if (lowerSource.contains('prime') || lowerSource.contains('amazon')) {
      return ClaimPortalSite.byId('prime');
    }
    switch (drop.store) {
      case StorePlatform.gog:
        return ClaimPortalSite.byId('gog');
      case StorePlatform.epic:
        return ClaimPortalSite.byId('epic');
      case StorePlatform.steam:
        return ClaimPortalSite.byId('steam');
      case StorePlatform.itch:
        return ClaimPortalSite.byId('itch');
      case StorePlatform.prime:
        return ClaimPortalSite.byId('prime');
      case StorePlatform.indiegala:
        return ClaimPortalSite.byId('indiegala');
      case StorePlatform.humble:
      case StorePlatform.fanatical:
        return null;
      case StorePlatform.gmg:
      case StorePlatform.gamersgate:
      case StorePlatform.other:
        return null;
    }
  }

  Future<void> restoreCookiesForPortal(ClaimPortalSite site) async {
    Map<String, String> cookies = _portalCookies[site.id] ?? {};
    if (site.id == 'steam' && cookies.isEmpty) cookies = _steamCookies;
    if (site.id == 'epic' && cookies.isEmpty) cookies = _epicCookies;
    if (cookies.isEmpty) return;

    final live = await _bridge.getWebViewCookiesForUrls(site.effectiveCookieUrls);
    if (!looksLikeAuthenticatedCookies(site.id, live) && live.isEmpty) {
      await _bridge.setWebViewCookiesForUrls(site.effectiveCookieUrls, cookies);
    }
  }

  Future<void> _reconcilePortalCookies() async {
    if (!_bridge.isAndroid) return;
    bool portalsChanged = false;

    for (final site in ClaimPortalSite.allPortals) {
      final live =
          await _bridge.getWebViewCookiesForUrls(site.effectiveCookieUrls);
      final saved = _portalCookies[site.id] ??
          (site.id == 'steam'
              ? _steamCookies
              : (site.id == 'epic' ? _epicCookies : {}));

      if (looksLikeAuthenticatedCookies(site.id, live)) {
        _portalCookies[site.id] = live;
        await _storage.savePortalCookies(site.id, live);
        if (!_linkedPortals.contains(site.id)) {
          _linkedPortals.add(site.id);
          portalsChanged = true;
        }
        if (site.id == 'steam') {
          _steamCookies = live;
          await _storage.saveCookies(StorePlatform.steam, live);
        } else if (site.id == 'epic') {
          _epicCookies = live;
          await _storage.saveCookies(StorePlatform.epic, live);
        }
      } else if (_linkedPortals.contains(site.id) &&
          live.isNotEmpty &&
          saved.isEmpty) {
        _portalCookies[site.id] = live;
        await _storage.savePortalCookies(site.id, live);
      } else if (saved.isNotEmpty && live.isEmpty) {
        await _bridge.setWebViewCookiesForUrls(site.effectiveCookieUrls, saved);
        if (!_linkedPortals.contains(site.id) &&
            looksLikeAuthenticatedCookies(site.id, saved)) {
          _linkedPortals.add(site.id);
          portalsChanged = true;
        }
      }
    }

    if (portalsChanged) {
      await _storage.saveLinkedPortals(_linkedPortals);
    }
    await _bridge.flushWebViewCookies();
  }

  /// Re-checks all saved portal sessions against the embedded WebView cookie jar
  /// and removes deprecated stores if any remained cached.
  Future<int> verifyAllPortalSessions() async {
    _linkedPortals.remove('humble');
    _linkedPortals.remove('fanatical');
    await _reconcilePortalCookies();
    await _syncToNativeBridge();
    notifyListeners();
    return linkedPortalCount;
  }

  /// Unhides any previously ignored free game drops and refreshes live feeds.
  Future<void> restoreIgnoredDrops() async {
    if (_ignoredDropIds.isEmpty) return;
    _ignoredDropIds.clear();
    await _storage.saveIgnoredDropIds(_ignoredDropIds);
    notifyListeners();
    if (_networkEnabled) {
      unawaited(scanFreeDrops(runAutoClaimIfEnabled: false));
    }
  }

  Future<String> exportVaultBackup() => _storage.exportVaultBackupJson();

  Future<bool> importVaultBackup(String rawJson) async {
    final ok = await _storage.importVaultBackupJson(rawJson);
    if (!ok) return false;
    _steamAccount = await _storage.loadAccount(StorePlatform.steam);
    _epicAccount = await _storage.loadAccount(StorePlatform.epic);
    _steamCookies = await _storage.loadCookies(StorePlatform.steam);
    _epicCookies = await _storage.loadCookies(StorePlatform.epic);
    _linkedPortals = await _storage.loadLinkedPortals();
    _portalCookies.clear();
    for (final site in ClaimPortalSite.allPortals) {
      final saved = await _storage.loadPortalCookies(site.id);
      if (saved.isNotEmpty) {
        _portalCookies[site.id] = saved;
        await _bridge.setWebViewCookiesForUrls(site.effectiveCookieUrls, saved);
      }
    }
    if (_steamCookies.isNotEmpty) {
      await _bridge.setWebViewCookiesForUrls(
        ClaimPortalSite.byId('steam')!.effectiveCookieUrls,
        _steamCookies,
      );
    }
    if (_epicCookies.isNotEmpty) {
      await _bridge.setWebViewCookiesForUrls(
        ClaimPortalSite.byId('epic')!.effectiveCookieUrls,
        _epicCookies,
      );
    }
    _settings = await _storage.loadSettings();
    _watchlist = await _storage.loadWatchlist();
    _ignoredDropIds = await _storage.loadIgnoredDropIds();
    _claimedRemovedDropIds = await _storage.loadClaimedRemovedDropIds();
    final lib = await _storage.loadLibrary();
    if (lib.isNotEmpty) _library = lib;
    await _syncToNativeBridge();
    notifyListeners();
    return true;
  }

  /// Windows PC (.exe): scans locally downloaded Steam & Epic Games folders (excluding Steam Family shared titles) and merges them in.
  Future<int> syncPcLocalGames({bool linkDetectedSteamIfEmpty = false}) async {
    if (!PcLocalScanner.isWindowsDesktop) return 0;
    String ownerId = _steam.extractSteamId64FromCookie(
          _steamCookies['steamLoginSecure'],
        ) ??
        _steamAccount.accountId;

    if (ownerId.isEmpty && linkDetectedSteamIfEmpty) {
      final detected = await PcLocalScanner.detectLoggedInSteamUsers();
      if (detected.isNotEmpty && detected.first.steamId64.isNotEmpty) {
        ownerId = detected.first.steamId64;
      }
    }

    final localGames = await PcLocalScanner.scanLocalInstalledGames(
      steamId64: ownerId.isNotEmpty ? ownerId : null,
    );
    if (localGames.isEmpty) return 0;

    final byId = {for (final g in _library) g.id: g};
    for (final loc in localGames) {
      final existing = byId[loc.id];
      if (existing != null) {
        byId[loc.id] = existing.copyWith(
          installedOnPc: true,
          launchUri: loc.launchUri,
          subtitle: 'Installed on PC',
        );
      } else {
        byId[loc.id] = loc;
      }
    }
    _library = byId.values.toList();

    final steamTotal =
        _library.where((g) => g.store == StorePlatform.steam).length;
    final epicTotal =
        _library.where((g) => g.store == StorePlatform.epic).length;

    if (_steamAccount.isConnected) {
      _steamAccount = _steamAccount.copyWith(
        gameCount: steamTotal,
        lastSyncedAt: DateTime.now(),
      );
      await _storage.saveAccount(_steamAccount);
    } else if (linkDetectedSteamIfEmpty && steamTotal > 0) {
      _steamAccount = LinkedAccount(
        store: StorePlatform.steam,
        isConnected: true,
        displayName: ownerId.isNotEmpty ? 'Steam PC ($ownerId)' : 'Steam PC',
        accountId: ownerId,
        gameCount: steamTotal,
        lastSyncedAt: DateTime.now(),
        authMethod: 'PC Local Scan',
      );
      await _storage.saveAccount(_steamAccount);
    }

    if (_epicAccount.isConnected) {
      _epicAccount = _epicAccount.copyWith(
        gameCount: epicTotal,
        lastSyncedAt: DateTime.now(),
      );
      await _storage.saveAccount(_epicAccount);
    } else if (linkDetectedSteamIfEmpty && epicTotal > 0) {
      _epicAccount = LinkedAccount(
        store: StorePlatform.epic,
        isConnected: true,
        displayName: 'Epic PC Client',
        gameCount: epicTotal,
        lastSyncedAt: DateTime.now(),
        authMethod: 'PC Local Cache',
      );
      await _storage.saveAccount(_epicAccount);
    }

    await _storage.saveLibrary(_library);
    notifyListeners();
    unawaited(resolveMissingLibraryArtwork());
    return localGames.length;
  }

  /// Enriches missing or unhashed artwork for ALL Epic & Steam library games so no cover is blank.
  Future<void> resolveMissingLibraryArtwork() async {
    if (!_networkEnabled || _resolvingArtwork || _library.isEmpty) return;
    final targets = _library
        .where((g) => g.imageUrl.isEmpty || g.fallbackUrls.isEmpty)
        .take(50)
        .toList();
    if (targets.isEmpty) return;

    _resolvingArtwork = true;
    try {
      bool changed = false;
      final byId = {for (final g in _library) g.id: g};

      const batch = 4;
      for (var i = 0; i < targets.length; i += batch) {
        final chunk = targets.sublist(
          i,
          (i + batch > targets.length) ? targets.length : i + batch,
        );
        final resolutions = await Future.wait(
          chunk.map((g) => _artworkResolver.resolveForGame(g)),
        );
        for (var j = 0; j < chunk.length; j++) {
          final res = resolutions[j];
          if (res != null &&
              (res.imageUrl.isNotEmpty || res.headerUrl.isNotEmpty)) {
            final g = chunk[j];
            byId[g.id] = g.copyWith(
              imageUrl: res.imageUrl.isNotEmpty ? res.imageUrl : g.imageUrl,
              headerUrl: res.headerUrl.isNotEmpty ? res.headerUrl : g.headerUrl,
              fallbackUrls: res.fallbackUrls,
            );
            changed = true;
          }
        }
        if (changed) {
          _library = byId.values.toList();
          notifyListeners();
        }
      }

      if (changed) {
        await _storage.saveLibrary(_library);
      }
    } finally {
      _resolvingArtwork = false;
    }
  }

  // --- Steam Connection & Sync ---
  Future<void> completeSteamWebViewAuth({
    required Map<String, String> cookies,
    required List<LibraryGame> extractedGames,
    required List<String> ownedAppIdsFromDynamicStore,
    List<String> licenseNames = const [],
    String? detectedName,
    String? detectedAvatar,
  }) async {
    _syncingLibrary = true;
    notifyListeners();

    try {
      _steamCookies = cookies;
      await _storage.saveCookies(StorePlatform.steam, cookies);

      final steamId =
          _steam.extractSteamId64FromCookie(cookies['steamLoginSecure']) ??
              _steamAccount.accountId;

      var profileName = detectedName ?? '';
      var avatar = detectedAvatar ?? '';
      if (steamId.isNotEmpty && (profileName.isEmpty || avatar.isEmpty)) {
        final summary =
            await _steam.fetchProfileSummary(steamId, cookies: cookies);
        if (profileName.isEmpty) profileName = summary.name;
        if (avatar.isEmpty) avatar = summary.avatarUrl;
      }

      var ownedSet = ownedAppIdsFromDynamicStore
          .where((id) => RegExp(r'^\d+$').hasMatch(id.trim()))
          .map((id) => id.trim())
          .toSet();
      if (ownedSet.isEmpty && cookies.isNotEmpty) {
        ownedSet = await _steam.fetchOwnedAppIds(cookies);
      }

      final normalizedLicenses = licenseNames
          .map(SteamService.normalizeLicenseTitle)
          .where((e) => e.length >= 2)
          .toSet();
      if (normalizedLicenses.isEmpty && cookies.isNotEmpty) {
        normalizedLicenses
            .addAll(await _steam.fetchAccountLicenseNormalizedNames(cookies));
      }

      bool isOwnedAccountGame(LibraryGame g) {
        final appId = g.steamAppId?.trim() ?? '';
        if (appId.isEmpty ||
            ContentFilterService.isSuspiciousOfferTitle(g.title)) {
          return false;
        }
        if (ownedSet.isEmpty && normalizedLicenses.isEmpty) return true;
        if (ownedSet.contains(appId)) return true;
        return SteamService.titleMatchesLicenseSet(
            g.title, normalizedLicenses);
      }

      final mergedSteam = <String, LibraryGame>{};
      for (final g in extractedGames) {
        if (!isOwnedAccountGame(g)) continue;
        mergedSteam[g.id] = g;
      }

      if (mergedSteam.length < 3 && (cookies.isNotEmpty || steamId.isNotEmpty)) {
        final directGames = await _steam.fetchOwnedGamesFromCookies(
          cookies,
          fallbackSteamId64: steamId,
          fallbackApiKey: _steamAccount.steamApiKey,
        );
        for (final g in directGames) {
          if (!isOwnedAccountGame(g)) continue;
          mergedSteam.putIfAbsent(g.id, () => g);
        }
      }

      final missingIds = ownedSet
          .where((id) => !mergedSteam.containsKey('steam_$id'))
          .toList();
      if (missingIds.isNotEmpty) {
        final enriched = await _steam.enrichAppIds(
          missingIds,
          maxFetch: 110,
          onlyRealGames: true,
        );
        for (final g in enriched) {
          if (!ContentFilterService.isSuspiciousOfferTitle(g.title)) {
            mergedSteam[g.id] = g;
          }
        }
      }

      if (mergedSteam.isNotEmpty) {
        _mergeStoreLibrary(StorePlatform.steam, mergedSteam.values.toList());
      } else {
        await sanitizeLibraryAndExtractOfferIds();
      }

      _steamAccount = _steamAccount.copyWith(
        isConnected: true,
        displayName:
            profileName.isNotEmpty ? profileName : 'Steam Account Linked',
        accountId: steamId,
        avatarUrl: avatar,
        gameCount: _library.where((g) => g.store == StorePlatform.steam).length,
        lastSyncedAt: DateTime.now(),
        authMethod:
            cookies.isNotEmpty ? 'Authenticated WebView' : 'Steam Profile',
      );
      await _storage.saveAccount(_steamAccount);
      _linkedPortals.add('steam');
      if (cookies.isNotEmpty) {
        _portalCookies['steam'] = cookies;
        await _storage.savePortalCookies('steam', cookies);
      }
      await _storage.saveLinkedPortals(_linkedPortals);
      if (_networkEnabled) {
        await _bridge.flushWebViewCookies();
        await _syncToNativeBridge();
      }
    } finally {
      _syncingLibrary = false;
      notifyListeners();
    }
    if (_networkEnabled) {
      unawaited(resolveMissingLibraryArtwork());
      unawaited(scanFreeDrops(runAutoClaimIfEnabled: true));
    }
  }

  Future<String?> connectSteamManual({
    required String idOrVanityUrl,
    String? optionalApiKey,
  }) async {
    _syncingLibrary = true;
    notifyListeners();
    try {
      final steamId64 = await _steam.resolveSteamId64(idOrVanityUrl);
      if (steamId64 == null) {
        return 'Could not resolve SteamID64 or vanity URL.';
      }
      final summary = await _steam.fetchProfileSummary(steamId64);
      final trimmedKey = optionalApiKey?.trim();
      final fetchedGames = await _steam.fetchOwnedGamesFromCookies(
        _steamCookies,
        fallbackSteamId64: steamId64,
        fallbackApiKey:
            (trimmedKey != null && trimmedKey.isNotEmpty) ? trimmedKey : null,
      );
      final games = List<LibraryGame>.from(fetchedGames);
      if (PcLocalScanner.isWindowsDesktop) {
        final localGames = await PcLocalScanner.scanLocalInstalledGames(
          steamId64: steamId64,
        );
        final byId = <String, LibraryGame>{for (final g in games) g.id: g};
        for (final loc in localGames) {
          if (loc.store == StorePlatform.steam) {
            final existing = byId[loc.id];
            byId[loc.id] = existing != null
                ? existing.copyWith(
                    installedOnPc: true,
                    launchUri: loc.launchUri,
                    subtitle: 'Installed on PC',
                  )
                : loc;
          }
        }
        games
          ..clear()
          ..addAll(byId.values);
        final localEpic =
            localGames.where((g) => g.store == StorePlatform.epic).toList();
        if (localEpic.isNotEmpty) {
          _mergeStoreLibrary(StorePlatform.epic, localEpic);
          if (_epicAccount.isConnected) {
            _epicAccount = _epicAccount.copyWith(
              gameCount:
                  _library.where((g) => g.store == StorePlatform.epic).length,
              lastSyncedAt: DateTime.now(),
            );
            await _storage.saveAccount(_epicAccount);
          }
        }
      }
      if (games.isNotEmpty) {
        _mergeStoreLibrary(StorePlatform.steam, games);
      }
      _steamAccount = LinkedAccount(
        store: StorePlatform.steam,
        isConnected: true,
        displayName: summary.name,
        accountId: steamId64,
        avatarUrl: summary.avatarUrl,
        gameCount: _library.where((g) => g.store == StorePlatform.steam).length,
        lastSyncedAt: DateTime.now(),
        authMethod: optionalApiKey != null && optionalApiKey.trim().isNotEmpty
            ? 'Steam Web API'
            : 'Public Profile',
        steamApiKey: optionalApiKey?.trim(),
      );
      await _storage.saveAccount(_steamAccount);
      _linkedPortals.add('steam');
      await _storage.saveLinkedPortals(_linkedPortals);
      await _syncToNativeBridge();
      unawaited(resolveMissingLibraryArtwork());
      return null;
    } catch (e) {
      return e.toString();
    } finally {
      _syncingLibrary = false;
      notifyListeners();
    }
  }

  // --- Epic Games Connection & Sync ---
  Future<void> completeEpicWebViewAuth({
    required Map<String, String> cookies,
    required List<LibraryGame> extractedGames,
    String? displayName,
    String? accountId,
  }) async {
    _syncingLibrary = true;
    notifyListeners();
    try {
      _epicCookies = cookies;
      await _storage.saveCookies(StorePlatform.epic, cookies);

      // Filter out AI / comic slop, DLC packs, and discount badges when cleaning Epic order history
      var filteredEpic = extractedGames
          .where((g) =>
              !ContentFilterService.isPackOrDlc(title: g.title) &&
              !ContentFilterService.isSuspiciousOfferTitle(g.title))
          .toList();

      String? fallbackName;
      String? fallbackAccountId;
      if (filteredEpic.isEmpty && cookies.isNotEmpty) {
        final directEpic = await _epic.fetchOwnedGamesFromCookies(cookies);
        fallbackName = directEpic.displayName;
        fallbackAccountId = directEpic.accountId;
        filteredEpic = directEpic.games
            .where((g) =>
                !ContentFilterService.isPackOrDlc(title: g.title) &&
                !ContentFilterService.isSuspiciousOfferTitle(g.title))
            .toList();
      }

      if (filteredEpic.isNotEmpty) {
        _mergeStoreLibrary(StorePlatform.epic, filteredEpic);
      } else {
        await sanitizeLibraryAndExtractOfferIds();
      }

      final resolvedName = (displayName != null && displayName.isNotEmpty)
          ? displayName
          : (fallbackName != null && fallbackName.isNotEmpty)
              ? fallbackName
              : 'Epic Games Linked';
      final resolvedId = (accountId != null && accountId.isNotEmpty)
          ? accountId
          : (fallbackAccountId ?? '');

      _epicAccount = LinkedAccount(
        store: StorePlatform.epic,
        isConnected: true,
        displayName: resolvedName,
        accountId: resolvedId,
        gameCount: _library.where((g) => g.store == StorePlatform.epic).length,
        lastSyncedAt: DateTime.now(),
        authMethod: 'Authenticated WebView',
      );
      await _storage.saveAccount(_epicAccount);
      _linkedPortals.add('epic');
      if (cookies.isNotEmpty) {
        _portalCookies['epic'] = cookies;
        await _storage.savePortalCookies('epic', cookies);
      }
      await _storage.saveLinkedPortals(_linkedPortals);
      await _bridge.flushWebViewCookies();
      await _syncToNativeBridge();
    } finally {
      _syncingLibrary = false;
      notifyListeners();
    }
    unawaited(resolveMissingLibraryArtwork());
    unawaited(scanFreeDrops(runAutoClaimIfEnabled: true));
  }

  Future<void> disconnectAccount(StorePlatform store) async {
    if (store == StorePlatform.steam) {
      _steamCookies = {};
      _portalCookies.remove('steam');
      await _storage.saveCookies(StorePlatform.steam, {});
      await _storage.savePortalCookies('steam', {});
      await _bridge.clearWebViewCookiesForUrls(
        ClaimPortalSite.byId('steam')!.effectiveCookieUrls,
      );
      _steamAccount = const LinkedAccount(store: StorePlatform.steam);
      await _storage.saveAccount(_steamAccount);
      _linkedPortals.remove('steam');
      _library.removeWhere(
          (g) => g.store == StorePlatform.steam && !g.installedOnPc);
    } else if (store == StorePlatform.epic) {
      _epicCookies = {};
      _portalCookies.remove('epic');
      await _storage.saveCookies(StorePlatform.epic, {});
      await _storage.savePortalCookies('epic', {});
      await _bridge.clearWebViewCookiesForUrls(
        ClaimPortalSite.byId('epic')!.effectiveCookieUrls,
      );
      _epicAccount = const LinkedAccount(store: StorePlatform.epic);
      await _storage.saveAccount(_epicAccount);
      _linkedPortals.remove('epic');
      _library.removeWhere(
          (g) => g.store == StorePlatform.epic && !g.installedOnPc);
    }
    await _storage.saveLinkedPortals(_linkedPortals);
    await _storage.saveLibrary(_library);
    await _syncToNativeBridge();
    notifyListeners();
  }

  /// Syncs Epic Games on PC (and mobile JSON/cookie fallback) via Epic Order History JSON, cookies/bearer token, and local Epic PC manifests/catcache.
  Future<int> syncEpicPcOrJson({
    String? rawOrderJsonOrCookie,
    bool autoCheckPc = true,
  }) async {
    _syncingLibrary = true;
    notifyListeners();
    try {
      final parsedGames = <LibraryGame>[];
      final raw = rawOrderJsonOrCookie?.trim() ?? '';

      if (raw.isNotEmpty) {
        if (raw.startsWith('{') || raw.startsWith('[')) {
          try {
            final decoded = jsonDecode(raw);
            final candidateEntries = <dynamic>[];
            void collectEntries(dynamic node) {
              if (node is List) {
                for (final item in node) {
                  collectEntries(item);
                }
              } else if (node is Map<String, dynamic>) {
                if (node['orders'] is List) {
                  for (final order in (node['orders'] as List)) {
                    if (order is Map<String, dynamic> &&
                        order['items'] is List) {
                      candidateEntries.addAll(order['items'] as List);
                    } else {
                      candidateEntries.add(order);
                    }
                  }
                } else if (node['elements'] is List) {
                  candidateEntries.addAll(node['elements'] as List);
                } else if (node['records'] is List) {
                  candidateEntries.addAll(node['records'] as List);
                } else if (node['data'] != null) {
                  collectEntries(node['data']);
                } else {
                  candidateEntries.add(node);
                }
              }
            }

            collectEntries(decoded);
            if (candidateEntries.isNotEmpty) {
              parsedGames.addAll(
                EpicService.parseEpicLibraryPayload(candidateEntries),
              );
              for (final entry in candidateEntries) {
                if (entry is Map<String, dynamic>) {
                  final title = (entry['description'] ??
                          entry['title'] ??
                          entry['offerName'] ??
                          entry['productName'] ??
                          '')
                      .toString()
                      .trim();
                  if (title.isEmpty ||
                      ContentFilterService.isSuspiciousOfferTitle(title)) {
                    continue;
                  }
                  final ns = (entry['namespace'] ?? '').toString().trim();
                  final offerId = (entry['offerId'] ??
                          entry['catalogItemId'] ??
                          entry['id'] ??
                          '')
                      .toString()
                      .trim();
                  final suffix = offerId.isNotEmpty
                      ? offerId
                      : (ns.isNotEmpty
                          ? ns
                          : title.toLowerCase().replaceAll(RegExp(r'\s+'), '_'));
                  final id = 'epic_$suffix';
                  final alreadyIn = parsedGames.any(
                    (g) =>
                        g.id == id ||
                        g.title.toLowerCase() == title.toLowerCase(),
                  );
                  if (!alreadyIn) {
                    parsedGames.add(
                      LibraryGame(
                        id: id,
                        title: title,
                        store: StorePlatform.epic,
                        epicNamespace: ns.isNotEmpty ? ns : null,
                        epicCatalogId: offerId.isNotEmpty ? offerId : null,
                        imageUrl: '',
                        headerUrl: '',
                        subtitle: 'Epic Order History',
                        storeUrl: 'https://store.epicgames.com/',
                      ),
                    );
                  }
                }
              }
            }
          } catch (_) {}
        } else {
          final cookieMap = <String, String>{};
          final cleaned = raw.replaceFirst(
            RegExp(r'^cookie\s*:\s*', caseSensitive: false),
            '',
          );
          if (cleaned.contains('=')) {
            for (final part in cleaned.split(';')) {
              final idx = part.indexOf('=');
              if (idx > 0) {
                final k = part.substring(0, idx).trim();
                final v = part.substring(idx + 1).trim();
                if (k.isNotEmpty && v.isNotEmpty) {
                  cookieMap[k] = v;
                }
              }
            }
          } else if (cleaned.length > 20) {
            cookieMap['EPIC_BEARER_TOKEN'] = cleaned;
          }
          if (cookieMap.isNotEmpty) {
            _epicCookies = {..._epicCookies, ...cookieMap};
            await _storage.saveCookies(StorePlatform.epic, _epicCookies);
            await _storage.savePortalCookies('epic', _epicCookies);
            final fetched = await _epic.fetchOwnedGamesFromCookies(_epicCookies);
            parsedGames.addAll(fetched.games);
            if ((fetched.displayName?.isNotEmpty ?? false) ||
                (fetched.accountId?.isNotEmpty ?? false)) {
              _epicAccount = _epicAccount.copyWith(
                displayName: (fetched.displayName?.isNotEmpty ?? false)
                    ? fetched.displayName
                    : _epicAccount.displayName,
                accountId: (fetched.accountId?.isNotEmpty ?? false)
                    ? fetched.accountId
                    : _epicAccount.accountId,
              );
            }
          }
        }
      }

      if (autoCheckPc && PcLocalScanner.isWindowsDesktop) {
        final localEpic = await PcLocalScanner.scanEpicDesktopGames();
        final byId = {for (final g in parsedGames) g.id: g};
        for (final loc in localEpic) {
          final existing = byId[loc.id];
          if (existing != null) {
            byId[loc.id] = existing.copyWith(
              installedOnPc: existing.installedOnPc || loc.installedOnPc,
              launchUri: loc.launchUri ?? existing.launchUri,
              subtitle:
                  loc.installedOnPc ? 'Installed on PC' : existing.subtitle,
            );
          } else {
            byId[loc.id] = loc;
          }
        }
        parsedGames
          ..clear()
          ..addAll(byId.values);
      }

      if (parsedGames.isNotEmpty) {
        _mergeStoreLibrary(StorePlatform.epic, parsedGames);
      }

      final epicCount =
          _library.where((g) => g.store == StorePlatform.epic).length;
      if (parsedGames.isNotEmpty || _epicCookies.isNotEmpty || epicCount > 0) {
        _epicAccount = LinkedAccount(
          store: StorePlatform.epic,
          isConnected: true,
          displayName: _epicAccount.displayName.isNotEmpty
              ? _epicAccount.displayName
              : 'Epic Games PC',
          accountId: _epicAccount.accountId,
          avatarUrl: _epicAccount.avatarUrl,
          gameCount: epicCount,
          lastSyncedAt: DateTime.now(),
          authMethod: raw.startsWith('{') || raw.startsWith('[')
              ? 'Epic Order History JSON'
              : (_epicCookies.isNotEmpty ? 'Session Cookies' : 'PC Local Cache'),
        );
        await _storage.saveAccount(_epicAccount);
        _linkedPortals.add('epic');
        await _storage.saveLinkedPortals(_linkedPortals);
        await _storage.saveLibrary(_library);
        await _syncToNativeBridge();
        if (parsedGames.isNotEmpty) {
          unawaited(resolveMissingLibraryArtwork());
        }
      }
      return parsedGames.length;
    } finally {
      _syncingLibrary = false;
      notifyListeners();
    }
  }

  void _mergeStoreLibrary(StorePlatform store, List<LibraryGame> incoming) {
    final existingLocalOrClaimed = _library
        .where((g) =>
            g.store == store &&
            (g.claimedViaSentinel || g.installedOnPc) &&
            !ContentFilterService.isSuspiciousOfferTitle(g.title))
        .toList();
    _library.removeWhere((g) => g.store == store);

    final byId = <String, LibraryGame>{};
    for (final g in incoming) {
      if (ContentFilterService.isSuspiciousOfferTitle(g.title)) continue;
      byId[g.id] = g;
    }
    for (final c in existingLocalOrClaimed) {
      final existing = byId[c.id];
      if (existing != null) {
        byId[c.id] = existing.copyWith(
          claimedViaSentinel: existing.claimedViaSentinel || c.claimedViaSentinel,
          installedOnPc: existing.installedOnPc || c.installedOnPc,
          launchUri: c.launchUri ?? existing.launchUri,
          imageUrl: existing.imageUrl.isNotEmpty ? existing.imageUrl : c.imageUrl,
          headerUrl:
              existing.headerUrl.isNotEmpty ? existing.headerUrl : c.headerUrl,
        );
      } else {
        byId[c.id] = c;
      }
    }
    _library.addAll(byId.values);

    _library.sort((a, b) {
      final ptCmp = b.playtimeMinutes.compareTo(a.playtimeMinutes);
      if (ptCmp != 0) return ptCmp;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    unawaited(_storage.saveLibrary(_library));
  }

  // --- Deals Search Across Every Website Store Online ---
  void setDealSearch(String query) {
    _dealSearch = query;
    notifyListeners();
  }

  void setDealTier(DealTierFilter tier) {
    _dealTier = tier;
    notifyListeners();
    unawaited(refreshDeals());
  }

  void setDealStore(String storeId) {
    _selectedDealStoreId = storeId;
    notifyListeners();
    unawaited(refreshDeals());
  }

  void setDealSortBy(String sortBy) {
    _dealSortBy = sortBy;
    notifyListeners();
    unawaited(refreshDeals());
  }

  Future<void> refreshDeals() async {
    if (_dealTier == DealTierFilter.watchlist) {
      notifyListeners();
      return;
    }
    _loadingDeals = true;
    _dealsError = null;
    notifyListeners();
    try {
      int minSavings = 50;
      double? maxPriceUsd;
      switch (_dealTier) {
        case DealTierFilter.allDiscounts:
          minSavings = 25;
          break;
        case DealTierFilter.deep75:
          minSavings = 75;
          break;
        case DealTierFilter.extreme90:
          minSavings = 90;
          break;
        case DealTierFilter.under199:
          minSavings = 20;
          maxPriceUsd = 199.0 / CurrencyFormatter.inrPerUsd;
          break;
        case DealTierFilter.free100:
          minSavings = 100;
          maxPriceUsd = 0;
          break;
        case DealTierFilter.watchlist:
          break;
      }

      var fetched = await _dealsService.fetchMultiStoreDeals(
        query: _dealSearch,
        minSavingsPercent: minSavings,
        maxPriceUsd: maxPriceUsd,
        storeId: _selectedDealStoreId,
        sortBy: _dealSortBy,
        blockPacksAndDlc: _settings.blockPacksAndDlc,
        blockAiAndComicSlop: _settings.blockAiAndComicSlop,
      );
      if (_migratedDeals.isNotEmpty &&
          (_selectedDealStoreId == 'all' || _selectedDealStoreId == '1')) {
        final seenKeys = <String>{
          for (final d in fetched) ...[
            if (d.steamAppId != null && d.steamAppId!.isNotEmpty)
              'steam:${d.steamAppId}',
            d.title.toLowerCase().trim(),
          ],
        };
        final q = _dealSearch.trim().toLowerCase();
        final extras = <GameDeal>[];
        for (final m in _migratedDeals) {
          final sid = m.steamAppId ?? '';
          if (sid.isNotEmpty && seenKeys.contains('steam:$sid')) continue;
          if (seenKeys.contains(m.title.toLowerCase().trim())) continue;
          if (q.isNotEmpty && !m.title.toLowerCase().contains(q)) continue;
          if (q.isEmpty && m.savingsPercent < minSavings) continue;
          extras.add(m);
        }
        if (extras.isNotEmpty) {
          fetched = [...extras, ...fetched];
        }
      }
      if (_dealTier == DealTierFilter.under199) {
        fetched = fetched.where((d) => d.effectiveSaleInr <= 199.0).toList();
      }
      _deals = fetched;
      await _storage.saveDeals(fetched);
    } catch (e) {
      _dealsError = 'Could not load live store deals ($e). Pull down to retry.';
    } finally {
      _loadingDeals = false;
      notifyListeners();
    }
  }

  // --- Free Game Auto-Claim Extension Engine ---
  Future<void> scanFreeDrops({bool runAutoClaimIfEnabled = false}) async {
    if (!_networkEnabled || _scanningDrops) return;
    _scanningDrops = true;
    notifyListeners();

    try {
      final results = await Future.wait([
        _epic.fetchEpicFreeGames(
          blockPacksAndDlc: _settings.blockPacksAndDlc,
          blockAiAndComicSlop: _settings.blockAiAndComicSlop,
        ),
        _steam.fetchSteamFreePromotions(
          blockPacksAndDlc: _settings.blockPacksAndDlc,
          blockAiAndComicSlop: _settings.blockAiAndComicSlop,
        ),
        if (_settings.watchGogGiveaways)
          _dealsService.fetchGamerPowerFreeDrops(
            blockPacksAndDlc: _settings.blockPacksAndDlc,
            blockAiAndComicSlop: _settings.blockAiAndComicSlop,
          )
        else
          Future.value(<FreeDropItem>[]),
      ]);

      final epicDrops = results[0];
      final steamDrops = results[1];
      final gpDrops = results[2];

      final now = DateTime.now().toUtc();
      final previousById = {for (final d in _freeDrops) d.id: d};
      final combined = <FreeDropItem>[];
      final seenTitles = <String>{};

      void addAllDedup(List<FreeDropItem> items) {
        for (final item in items) {
          if (_ignoredDropIds.contains(item.id) ||
              _claimedRemovedDropIds.contains(item.id)) {
            continue;
          }
          // Immediately skip expired drops that are no longer free
          if (item.endDate != null && now.isAfter(item.endDate!.toUtc())) {
            continue;
          }

          final normTitle = item.title.toLowerCase().trim();
          final dedupKey = '${item.store.name}:$normTitle';
          if (!seenTitles.add(dedupKey)) continue;

          final inVerifiedLib = _library.any(
            (g) =>
                !g.claimedViaSentinel &&
                g.store == item.store &&
                (g.title.toLowerCase().trim() == normTitle ||
                    (item.steamAppId != null &&
                        g.steamAppId == item.steamAppId)),
          );
          if (inVerifiedLib) {
            _claimedRemovedDropIds.add(item.id);
            unawaited(_storage.saveClaimedRemovedDropIds(_claimedRemovedDropIds));
            continue;
          }

          final prev = previousById[item.id];
          final resolvedStatus = prev?.status ?? item.status;

          combined.add(
            item.copyWith(
              status: resolvedStatus,
              statusNote: prev?.statusNote ?? item.statusNote,
              claimedAt: prev?.claimedAt,
              selectedForQueue: prev?.selectedForQueue ?? true,
            ),
          );
        }
      }

      addAllDedup(epicDrops);
      addAllDedup(steamDrops);
      addAllDedup(gpDrops);

      // Notice: any previously cached drop NOT returned by live feeds (i.e. no longer free!) is dropped immediately!
      _freeDrops = combined;
      await verifyAndPruneClaimedDrops(persistAfter: false, notify: false);
      _settings = _settings.copyWith(lastBackgroundScanAt: DateTime.now());
      await _storage.saveDrops(_freeDrops);
      await _storage.saveSettings(_settings);
      await _syncToNativeBridge();

      if (runAutoClaimIfEnabled && _settings.sentinelEnabled) {
        await runAutoClaimPass(silentIfNothingNew: true);
      }
    } finally {
      _scanningDrops = false;
      notifyListeners();
    }
  }

  /// Checks whether [drop] actually exists in the user's connected store account.
  Future<AccountOwnershipStatus> checkDropInUserAccount(
      FreeDropItem drop) async {
    final normTitle = drop.title.toLowerCase().trim();
    final inSyncedLibrary = _library.any(
      (g) =>
          !g.claimedViaSentinel &&
          g.store == drop.store &&
          (g.title.toLowerCase().trim() == normTitle ||
              (drop.steamAppId != null && g.steamAppId == drop.steamAppId) ||
              (drop.epicOfferId != null &&
                  g.epicCatalogId == drop.epicOfferId)),
    );
    if (inSyncedLibrary) return AccountOwnershipStatus.confirmedOwned;

    if (!_networkEnabled) return AccountOwnershipStatus.unverifiable;

    if (drop.store == StorePlatform.steam && hasSteamCookies) {
      return _steam.verifyGameInAccount(
        title: drop.title,
        appId: drop.steamAppId,
        cookies: _steamCookies,
      );
    }

    if (drop.store == StorePlatform.epic && hasEpicSession) {
      final epicMerged = <String, String>{
        ...(_portalCookies['epic'] ?? const {}),
        ..._epicCookies,
      };
      if (epicMerged.isNotEmpty) {
        return _epic.verifyGameInAccount(
          title: drop.title,
          offerId: drop.epicOfferId,
          cookies: epicMerged,
        );
      }
    }

    if (drop.store == StorePlatform.gog &&
        (_portalCookies['gog']?.isNotEmpty ?? false)) {
      return _dealsService.verifyGogGameInAccount(
        title: drop.title,
        cookies: _portalCookies['gog']!,
      );
    }

    if (drop.store == StorePlatform.itch &&
        (_portalCookies['itch']?.isNotEmpty ?? false)) {
      return _dealsService.verifyItchGameInAccount(
        title: drop.title,
        claimUrl: drop.claimUrl,
        cookies: _portalCookies['itch']!,
      );
    }

    return AccountOwnershipStatus.unverifiable;
  }

  /// For every drop marked claimed/alreadyOwned in the Vault list, verifies whether the game
  /// is in the user's store account. If confirmed owned, removes it from the Vault drops list
  /// while keeping its Library record and Saved ₹ stats intact.
  Future<int> verifyAndPruneClaimedDrops({
    bool persistAfter = true,
    bool notify = true,
  }) async {
    final candidates = _freeDrops
        .where((d) =>
            d.status == DropClaimStatus.claimed ||
            d.status == DropClaimStatus.alreadyOwned)
        .toList();
    if (candidates.isEmpty) return 0;

    var removedCount = 0;
    var changed = false;

    for (final drop in candidates) {
      final check = await checkDropInUserAccount(drop);
      final normTitle = drop.title.toLowerCase().trim();
      final hasClaimLog = _claimLogs.any(
        (l) => l.outcome == 'claimed' && l.title.toLowerCase().trim() == normTitle,
      );
      if (check == AccountOwnershipStatus.confirmedOwned) {
        _recordClaimedToLibrary(drop);
        if (drop.status == DropClaimStatus.claimed && !hasClaimLog) {
          await _appendLog(
            ClaimLogEntry(
              id: '${drop.id}_verified_${DateTime.now().millisecondsSinceEpoch}',
              title: drop.title,
              store: drop.store,
              timestamp: DateTime.now(),
              outcome: 'claimed',
              message: 'Verified in ${drop.store.label} account ✓',
              worthUsd: drop.worthUsd,
              url: drop.claimUrl,
            ),
          );
        }
        _freeDrops.removeWhere((d) => d.id == drop.id);
        _claimedRemovedDropIds.add(drop.id);
        removedCount++;
        changed = true;
      } else if (check == AccountOwnershipStatus.confirmedMissing) {
        _replaceDrop(
          drop.copyWith(
            status: DropClaimStatus.needsVerify,
            statusNote:
                'Not found in ${drop.store.label} account yet — tap Auto-Claim',
          ),
        );
        changed = true;
      } else if (drop.store != StorePlatform.steam &&
          drop.store != StorePlatform.epic &&
          drop.store != StorePlatform.gog &&
          drop.store != StorePlatform.itch &&
          drop.store != StorePlatform.indiegala &&
          hasClaimLog) {
        _recordClaimedToLibrary(drop);
        _freeDrops.removeWhere((d) => d.id == drop.id);
        _claimedRemovedDropIds.add(drop.id);
        removedCount++;
        changed = true;
      }
    }

    if (changed) {
      await _storage.saveClaimedRemovedDropIds(_claimedRemovedDropIds);
      if (persistAfter) {
        await _storage.saveDrops(_freeDrops);
        await _syncToNativeBridge();
      }
      if (notify) {
        notifyListeners();
      }
    }
    return removedCount;
  }

  Future<void> _finalizeVerifiedClaimAndRemove(
    FreeDropItem drop, {
    required String message,
    bool appendClaimLog = true,
  }) async {
    _recordClaimedToLibrary(drop);
    if (appendClaimLog) {
      await _appendLog(
        ClaimLogEntry(
          id: '${drop.id}_${DateTime.now().millisecondsSinceEpoch}',
          title: drop.title,
          store: drop.store,
          timestamp: DateTime.now(),
          outcome: 'claimed',
          message: message,
          worthUsd: drop.worthUsd,
          url: drop.claimUrl,
        ),
      );
    }
    _freeDrops.removeWhere((d) => d.id == drop.id);
    _claimedRemovedDropIds.add(drop.id);
    await _storage.saveClaimedRemovedDropIds(_claimedRemovedDropIds);
    await _storage.saveDrops(_freeDrops);
    await _syncToNativeBridge();
  }

  Future<void> ignoreDrop(String dropId) async {
    _ignoredDropIds.add(dropId);
    _freeDrops.removeWhere((d) => d.id == dropId);
    await _storage.saveIgnoredDropIds(_ignoredDropIds);
    await _storage.saveDrops(_freeDrops);
    notifyListeners();
  }

  void toggleDropSelection(String dropId) {
    _freeDrops = _freeDrops
        .map((d) => d.id == dropId
            ? d.copyWith(selectedForQueue: !d.selectedForQueue)
            : d)
        .toList();
    unawaited(_storage.saveDrops(_freeDrops));
    notifyListeners();
  }

  /// Immediate single-drop claim (never blocked by batch `_claimingNow`).
  Future<SingleDropClaimOutcome> claimSingleDrop(FreeDropItem drop) async {
    if (_claimingDropIds.contains(drop.id)) {
      return const SingleDropClaimOutcome(
        message: 'Claiming this title...',
      );
    }
    _claimingDropIds.add(drop.id);
    notifyListeners();

    try {
      if (drop.store == StorePlatform.steam &&
          hasSteamCookies &&
          drop.steamAppId != null) {
        final outcome = await _steam.claimFreeLicense(
          appId: drop.steamAppId!,
          subId: drop.steamSubId,
          cookies: _steamCookies,
        );
        if (outcome.claimed || outcome.alreadyOwned) {
          final check = await checkDropInUserAccount(drop);
          if (check != AccountOwnershipStatus.confirmedMissing) {
            await _finalizeVerifiedClaimAndRemove(
              drop,
              message: outcome.message,
              appendClaimLog: outcome.claimed,
            );
            return SingleDropClaimOutcome(
              claimed: outcome.claimed,
              alreadyOwned: outcome.alreadyOwned,
              message:
                  '${outcome.message} Verified in Steam account — removed from drops list.',
            );
          }
          _replaceDrop(drop.copyWith(
            status: DropClaimStatus.needsVerify,
            statusNote:
                'Steam did not confirm license yet — open store page to verify.',
          ));
          await _storage.saveDrops(_freeDrops);
        }
      }

      if (drop.store == StorePlatform.gog && isPortalLinked('gog')) {
        final gogCookies = _portalCookies['gog'] ?? const {};
        if (gogCookies.isNotEmpty) {
          final gogOutcome =
              await _dealsService.attemptDirectGogClaim(gogCookies);
          if (gogOutcome.claimed || gogOutcome.alreadyOwned) {
            final check = await checkDropInUserAccount(drop);
            if (check != AccountOwnershipStatus.confirmedMissing) {
              await _finalizeVerifiedClaimAndRemove(
                drop,
                message: gogOutcome.message,
                appendClaimLog: gogOutcome.claimed,
              );
              return SingleDropClaimOutcome(
                claimed: gogOutcome.claimed,
                alreadyOwned: gogOutcome.alreadyOwned,
                message:
                    '${gogOutcome.message} Verified in GOG account — removed from drops list.',
              );
            }
          }
        }
      }

      // Resolve GamerPower redirect URLs directly to GOG/Itch/Epic/Prime/IndieGala so saved website login goes straight in!
      final directUrl = _networkEnabled
          ? await _dealsService.resolveDirectClaimUrl(drop.claimUrl)
          : drop.claimUrl;
      return SingleDropClaimOutcome(
        openWebView: true,
        resolvedUrl: directUrl,
        message: 'Opening ${drop.store.label} claim page...',
      );
    } finally {
      _claimingDropIds.remove(drop.id);
      notifyListeners();
    }
  }

  void _replaceDrop(FreeDropItem updated) {
    _freeDrops =
        _freeDrops.map((d) => d.id == updated.id ? updated : d).toList();
  }

  Future<({int claimedCount, int needsVerifyCount, String summary})>
      runAutoClaimPass({bool silentIfNothingNew = false}) async {
    if (_claimingNow) {
      return (
        claimedCount: 0,
        needsVerifyCount: 0,
        summary: '',
      );
    }
    _claimingNow = true;
    notifyListeners();

    int claimedCount = 0;
    int needsVerifyCount = 0;
    final newlyClaimedTitles = <String>[];
    final newlyReadyEpicTitles = <String>[];
    final updated = <FreeDropItem>[];

    try {
      for (final drop in _freeDrops) {
        if (!drop.selectedForQueue ||
            drop.status == DropClaimStatus.claimed ||
            drop.status == DropClaimStatus.alreadyOwned ||
            drop.status == DropClaimStatus.upcoming) {
          updated.add(drop);
          continue;
        }

        if (drop.store == StorePlatform.steam &&
            _settings.steamAutoClaim &&
            drop.steamAppId != null) {
          if (hasSteamCookies) {
            final outcome = await _steam.claimFreeLicense(
              appId: drop.steamAppId!,
              subId: drop.steamSubId,
              cookies: _steamCookies,
            );
            if (outcome.claimed || outcome.alreadyOwned) {
              final check = await checkDropInUserAccount(drop);
              if (check != AccountOwnershipStatus.confirmedMissing) {
                if (outcome.claimed) {
                  claimedCount++;
                  newlyClaimedTitles.add(drop.title);
                  await _appendLog(
                    ClaimLogEntry(
                      id: '${drop.id}_${DateTime.now().millisecondsSinceEpoch}',
                      title: drop.title,
                      store: StorePlatform.steam,
                      timestamp: DateTime.now(),
                      outcome: 'claimed',
                      message: outcome.message,
                      worthUsd: drop.worthUsd,
                      url: drop.claimUrl,
                    ),
                  );
                }
                _recordClaimedToLibrary(drop);
                _claimedRemovedDropIds.add(drop.id);
              } else {
                needsVerifyCount++;
                updated.add(drop.copyWith(
                  status: DropClaimStatus.needsVerify,
                  statusNote:
                      'Steam license unconfirmed — tap Auto-Claim to finish.',
                ));
              }
            } else {
              needsVerifyCount++;
              updated.add(drop.copyWith(
                status: DropClaimStatus.needsVerify,
                statusNote: outcome.message,
              ));
            }
          } else {
            needsVerifyCount++;
            updated.add(drop.copyWith(
              status: DropClaimStatus.needsVerify,
              statusNote: 'Sign in to Steam to auto-claim free games.',
            ));
          }
        } else if (drop.store == StorePlatform.gog &&
            _settings.watchGogGiveaways &&
            isPortalLinked('gog')) {
          final gogCookies = _portalCookies['gog'] ?? const {};
          final gogRes = await _dealsService.attemptDirectGogClaim(gogCookies);
          if (gogRes.claimed || gogRes.alreadyOwned) {
            final check = await checkDropInUserAccount(drop);
            if (check != AccountOwnershipStatus.confirmedMissing) {
              if (gogRes.claimed) {
                claimedCount++;
                newlyClaimedTitles.add(drop.title);
                await _appendLog(
                  ClaimLogEntry(
                    id: '${drop.id}_${DateTime.now().millisecondsSinceEpoch}',
                    title: drop.title,
                    store: StorePlatform.gog,
                    timestamp: DateTime.now(),
                    outcome: 'claimed',
                    message: gogRes.message,
                    worthUsd: drop.worthUsd,
                    url: drop.claimUrl,
                  ),
                );
              }
              _recordClaimedToLibrary(drop);
              _claimedRemovedDropIds.add(drop.id);
            } else {
              needsVerifyCount++;
              updated.add(drop.copyWith(
                status: DropClaimStatus.needsVerify,
                statusNote: 'Not confirmed in GOG account yet — tap Claim.',
              ));
            }
          } else {
            needsVerifyCount++;
            updated.add(drop.copyWith(
              status: DropClaimStatus.needsVerify,
              statusNote: 'GOG signed in ✓ — tap Claim to finish giveaway.',
            ));
          }
        } else if (drop.store == StorePlatform.epic && _settings.epicAutoClaim) {
          needsVerifyCount++;
          final note = hasEpicSession
              ? 'Epic signed in — tap to confirm free order.'
              : 'Sign in to Epic Games to claim.';
          updated.add(drop.copyWith(
            status: DropClaimStatus.needsVerify,
            statusNote: note,
          ));
          if (!_notifiedDropIds.contains(drop.id)) {
            _notifiedDropIds.add(drop.id);
            newlyReadyEpicTitles.add(drop.title);
          }
        } else {
          updated.add(drop);
        }
      }

      _freeDrops = updated;
      await _storage.saveClaimedRemovedDropIds(_claimedRemovedDropIds);
      await verifyAndPruneClaimedDrops(persistAfter: false, notify: false);
      await _storage.saveDrops(_freeDrops);
      await _syncToNativeBridge();

      // At most ONE single coalesced summary notification — never spam!
      if (_settings.notifyOnNewFreeDrops &&
          !_settings.quietMode &&
          (newlyClaimedTitles.isNotEmpty || newlyReadyEpicTitles.isNotEmpty)) {
        final parts = <String>[];
        if (newlyClaimedTitles.isNotEmpty) {
          parts.add('Auto-claimed: ${newlyClaimedTitles.join(', ')}');
        }
        if (newlyReadyEpicTitles.isNotEmpty) {
          parts.add('Free on Epic: ${newlyReadyEpicTitles.join(', ')}');
        }
        await _bridge.showNotification(
          title: 'Aureon Vault • Free Games Update',
          body: parts.join(' · '),
        );
      }
    } finally {
      _claimingNow = false;
      notifyListeners();
    }

    final summary = claimedCount > 0
        ? 'Auto-claimed $claimedCount game(s)! ${needsVerifyCount > 0 ? "$needsVerifyCount ready to confirm." : ""}'
        : (needsVerifyCount > 0
            ? '$needsVerifyCount drop(s) ready — tap Claim / Confirm.'
            : (silentIfNothingNew
                ? ''
                : 'Vault up to date — no new unclaimed games right now.'));
    return (
      claimedCount: claimedCount,
      needsVerifyCount: needsVerifyCount,
      summary: summary,
    );
  }

  /// Verifies claimed drop in user's account and removes it from `_freeDrops` when confirmed.
  Future<bool> markEpicDropManuallyClaimed(
    FreeDropItem drop, {
    bool verifiedInAccount = false,
  }) async {
    final accountCheck = await checkDropInUserAccount(drop);
    if (accountCheck == AccountOwnershipStatus.confirmedMissing &&
        !verifiedInAccount) {
      _replaceDrop(
        drop.copyWith(
          status: DropClaimStatus.needsVerify,
          statusNote:
              'Not found in ${drop.store.label} account yet — tap Auto-Claim to finish',
        ),
      );
      await _storage.saveDrops(_freeDrops);
      notifyListeners();
      return false;
    }

    final confirmed =
        accountCheck == AccountOwnershipStatus.confirmedOwned ||
            (verifiedInAccount &&
                accountCheck != AccountOwnershipStatus.confirmedMissing);
    if (confirmed) {
      await _finalizeVerifiedClaimAndRemove(
        drop,
        message: 'Verified in ${drop.store.label} account ✓',
      );
      notifyListeners();
      return true;
    }

    _replaceDrop(
      drop.copyWith(
        status: DropClaimStatus.needsVerify,
        statusNote:
            'Could not verify in ${drop.store.label} library yet — complete Claim button & check My Library',
      ),
    );
    await _storage.saveDrops(_freeDrops);
    notifyListeners();
    return false;
  }

  Future<void> markDropAlreadyOwned(
    FreeDropItem drop, {
    String note = 'Already owned in your store library',
    bool verifiedInAccount = true,
  }) async {
    final accountCheck = await checkDropInUserAccount(drop);
    if (accountCheck == AccountOwnershipStatus.confirmedOwned ||
        (verifiedInAccount &&
            accountCheck != AccountOwnershipStatus.confirmedMissing)) {
      await _finalizeVerifiedClaimAndRemove(
        drop,
        message: note,
        appendClaimLog: false,
      );
    } else {
      _replaceDrop(
        drop.copyWith(
          status: DropClaimStatus.needsVerify,
          statusNote: note,
        ),
      );
      await _storage.saveDrops(_freeDrops);
    }
    notifyListeners();
  }

  /// Reconciles verified owned games from `https://itch.io/my-purchases`
  /// ("My Library -> Things you own"), preserving genuine itch purchases and
  /// purging unverified ghost itch claims from Library, logs, and claimed IDs.
  Future<int> reconcileVerifiedItchLibrary(List<LibraryGame> ownedGames) async {
    final ownedTitles =
        ownedGames.map((g) => g.title.toLowerCase().trim()).toSet();
    final ownedIds = ownedGames.map((g) => g.id).toSet();
    final removedGhostTitles = <String>{};

    _library.removeWhere((g) {
      if (g.store != StorePlatform.itch) return false;
      final norm = g.title.toLowerCase().trim();
      final matchesOwned =
          ownedIds.contains(g.id) || ownedTitles.contains(norm);
      if (!matchesOwned) {
        removedGhostTitles.add(norm);
        return true;
      }
      return false;
    });

    for (final owned in ownedGames) {
      final norm = owned.title.toLowerCase().trim();
      final idx = _library.indexWhere(
        (g) =>
            g.store == StorePlatform.itch &&
            (g.id == owned.id || g.title.toLowerCase().trim() == norm),
      );
      if (idx >= 0) {
        final existing = _library[idx];
        _library[idx] = existing.copyWith(
          imageUrl:
              existing.imageUrl.isNotEmpty ? existing.imageUrl : owned.imageUrl,
          headerUrl: existing.headerUrl.isNotEmpty
              ? existing.headerUrl
              : owned.headerUrl,
          subtitle: 'Verified in Itch.io Library',
          claimedViaSentinel: false,
        );
      } else {
        _library.insert(0, owned);
      }
    }

    if (removedGhostTitles.isNotEmpty) {
      _claimLogs.removeWhere(
        (l) =>
            l.store == StorePlatform.itch &&
            removedGhostTitles.contains(l.title.toLowerCase().trim()),
      );
      _claimedRemovedDropIds.removeWhere(
        (id) =>
            id.startsWith('gp_') ||
            removedGhostTitles.any((t) => id.toLowerCase().contains(t)),
      );
      await _storage.saveClaimLogs(_claimLogs);
      await _storage.saveClaimedRemovedDropIds(_claimedRemovedDropIds);
    }

    if (ownedTitles.isNotEmpty) {
      final beforeDrops = _freeDrops.length;
      for (final owned in ownedGames) {
        final norm = owned.title.toLowerCase().trim();
        _freeDrops.removeWhere((d) {
          if (d.store != StorePlatform.itch) return false;
          final dNorm = d.title.toLowerCase().trim();
          return dNorm == norm || dNorm.contains(norm) || norm.contains(dNorm);
        });
      }
      if (_freeDrops.length != beforeDrops) {
        await _storage.saveDrops(_freeDrops);
      }
    }

    await _storage.saveLibrary(_library);
    await _syncToNativeBridge();
    notifyListeners();
    return ownedGames.length;
  }

  Future<void> updateDropNote(
    FreeDropItem drop, {
    required DropClaimStatus status,
    required String note,
  }) async {
    _freeDrops = _freeDrops
        .map((d) => d.id == drop.id
            ? d.copyWith(status: status, statusNote: note)
            : d)
        .toList();
    await _storage.saveDrops(_freeDrops);
    notifyListeners();
  }

  void _recordClaimedToLibrary(FreeDropItem drop) {
    final already = _library.any((g) =>
        g.title.toLowerCase() == drop.title.toLowerCase() &&
        g.store == drop.store);
    if (already) return;

    _library.insert(
      0,
      LibraryGame(
        id: drop.steamAppId != null
            ? 'steam_${drop.steamAppId}'
            : 'claimed_${drop.id}',
        title: drop.title,
        store: drop.store,
        steamAppId: drop.steamAppId,
        epicNamespace: drop.epicNamespace,
        epicCatalogId: drop.epicOfferId,
        imageUrl: drop.imageUrl,
        headerUrl:
            drop.wideImageUrl.isNotEmpty ? drop.wideImageUrl : drop.imageUrl,
        subtitle: 'Auto-Claimed Free',
        genres: [drop.store.label, 'Free Claim'],
        storeUrl: drop.claimUrl,
        claimedViaSentinel: true,
        addedAt: DateTime.now(),
        estimatedInr: drop.worthInr,
      ),
    );
    unawaited(_storage.saveLibrary(_library));
    unawaited(resolveMissingLibraryArtwork());
  }

  Future<void> _appendLog(ClaimLogEntry entry) async {
    _claimLogs.insert(0, entry);
    await _storage.saveClaimLogs(_claimLogs);
  }

  Future<void> updateSettings(SentinelSettings next) async {
    final filterChanged = next.blockPacksAndDlc != _settings.blockPacksAndDlc ||
        next.blockAiAndComicSlop != _settings.blockAiAndComicSlop;
    _settings = next;
    await _storage.saveSettings(next);
    _startForegroundHeartbeat();
    await ensureSentinelStarted();
    notifyListeners();
    if (filterChanged) {
      _deals = _deals
          .where((d) => ContentFilterService.isEligibleFreeGame(
                title: d.title,
                blockPacksAndDlc: next.blockPacksAndDlc,
                blockAiAndComicSlop: next.blockAiAndComicSlop,
              ))
          .toList();
      _freeDrops = _freeDrops
          .where((d) => ContentFilterService.isEligibleFreeGame(
                title: d.title,
                description: d.description,
                blockPacksAndDlc: next.blockPacksAndDlc,
                blockAiAndComicSlop: next.blockAiAndComicSlop,
              ))
          .toList();
      notifyListeners();
      unawaited(refreshDeals());
      unawaited(scanFreeDrops(runAutoClaimIfEnabled: false));
    }
  }

  @override
  void dispose() {
    _foregroundTimer?.cancel();
    super.dispose();
  }
}
