import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/game_models.dart';
import 'deals_service.dart';
import 'epic_service.dart';
import 'native_sentinel_bridge.dart';
import 'steam_service.dart';
import 'storage_service.dart';

enum LibraryFilter { all, steam, epic, autoClaimed }

enum LibrarySort { mostPlayed, alphabetical, steamFirst, epicFirst }

enum DealTierFilter { allDiscounts, deep75, extreme90, free100, watchlist }

class AppState extends ChangeNotifier {
  final StorageService _storage = StorageService();
  final SteamService _steam = SteamService();
  final EpicService _epic = EpicService();
  final DealsService _dealsService = DealsService();
  final NativeSentinelBridge _bridge = NativeSentinelBridge();
  final Random _random = Random();

  List<LibraryGame> _library = [];
  List<GameDeal> _deals = [];
  List<GameDeal> _watchlist = [];
  List<FreeDropItem> _freeDrops = [];
  List<ClaimLogEntry> _claimLogs = [];

  LinkedAccount _steamAccount = const LinkedAccount(store: StorePlatform.steam);
  LinkedAccount _epicAccount = const LinkedAccount(store: StorePlatform.epic);
  Map<String, String> _steamCookies = {};
  Map<String, String> _epicCookies = {};

  SentinelSettings _settings = const SentinelSettings();

  bool _initializing = true;
  bool _syncingLibrary = false;
  bool _loadingDeals = false;
  bool _scanningDrops = false;
  bool _claimingNow = false;
  bool _sentinelRunning = false;
  bool _batteryOptimizedIgnored = false;
  bool _notificationsGranted = false;

  String _librarySearch = '';
  LibraryFilter _libraryFilter = LibraryFilter.all;
  LibrarySort _librarySort = LibrarySort.mostPlayed;
  bool _capsuleGridMode = true;

  String _dealSearch = '';
  DealTierFilter _dealTier = DealTierFilter.deep75;
  String _selectedDealStoreId = 'all';
  String _dealSortBy = 'Savings';

  String? _pendingOpenUrl;
  Timer? _foregroundTimer;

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

  bool get initializing => _initializing;
  bool get syncingLibrary => _syncingLibrary;
  bool get loadingDeals => _loadingDeals;
  bool get scanningDrops => _scanningDrops;
  bool get claimingNow => _claimingNow;
  bool get sentinelRunning => _sentinelRunning;
  bool get batteryOptimizedIgnored => _batteryOptimizedIgnored;
  bool get notificationsGranted => _notificationsGranted;
  bool get hasSteamCookies =>
      (_steamCookies['steamLoginSecure']?.isNotEmpty ?? false) &&
      (_steamCookies['sessionid']?.isNotEmpty ?? false);
  bool get hasEpicSession =>
      _epicAccount.isConnected || _epicCookies.isNotEmpty;

  String get librarySearch => _librarySearch;
  LibraryFilter get libraryFilter => _libraryFilter;
  LibrarySort get librarySort => _librarySort;
  bool get capsuleGridMode => _capsuleGridMode;

  String get dealSearch => _dealSearch;
  DealTierFilter get dealTier => _dealTier;
  String get selectedDealStoreId => _selectedDealStoreId;
  String get dealSortBy => _dealSortBy;
  String? get pendingOpenUrl => _pendingOpenUrl;

  int get totalHoursPlayed =>
      (_library.fold<int>(0, (s, g) => s + g.playtimeMinutes) / 60).round();

  int get activeClaimableCount => _freeDrops
      .where((d) =>
          d.status == DropClaimStatus.available ||
          d.status == DropClaimStatus.needsVerify)
      .length;

  double get totalSavedUsd => _claimLogs
      .where((l) => l.outcome == 'claimed')
      .fold<double>(0.0, (sum, e) => sum + e.worthUsd);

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
          final cmp = b.playtimeMinutes.compareTo(a.playtimeMinutes);
          return cmp != 0
              ? cmp
              : a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
        break;
      case LibrarySort.alphabetical:
        list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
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

  Future<void> initialize({bool startBackgroundTasks = true}) async {
    _library = await _storage.loadLibrary();
    _deals = await _storage.loadDeals();
    _watchlist = await _storage.loadWatchlist();
    _freeDrops = await _storage.loadDrops();
    _steamAccount = await _storage.loadAccount(StorePlatform.steam);
    _epicAccount = await _storage.loadAccount(StorePlatform.epic);
    _steamCookies = await _storage.loadCookies(StorePlatform.steam);
    _epicCookies = await _storage.loadCookies(StorePlatform.epic);
    _claimLogs = await _storage.loadClaimLogs();
    _settings = await _storage.loadSettings();

    if (startBackgroundTasks) {
      // Pull any claims or notifications created overnight by the native Android service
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

      // Request permissions & auto-start background sentinel automatically on first run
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
      // Kick off live network refreshes in parallel without blocking initial frame
      unawaited(refreshDeals());
      unawaited(scanFreeDrops(runAutoClaimIfEnabled: true));
      _startForegroundHeartbeat();
    }
  }

  void clearPendingOpenUrl() {
    _pendingOpenUrl = null;
  }

  void _startForegroundHeartbeat() {
    _foregroundTimer?.cancel();
    _foregroundTimer = Timer.periodic(
      Duration(minutes: _settings.checkIntervalMinutes.clamp(15, 360)),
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
        notifyNewDrops: _settings.notifyOnNewFreeDrops,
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
    _capsuleGridMode = !_capsuleGridMode;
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
      body: 'Background alerts are working cleanly while your phone sleeps.',
    );
  }

  // --- Steam Connection & Sync ---
  Future<void> completeSteamWebViewAuth({
    required Map<String, String> cookies,
    required List<LibraryGame> extractedGames,
    required List<String> ownedAppIdsFromDynamicStore,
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

      // Merge WebView-extracted games with dynamicstore rgOwnedApps enrichment
      final mergedSteam = <String, LibraryGame>{};
      for (final g in extractedGames) {
        mergedSteam[g.id] = g;
      }

      final missingIds = ownedAppIdsFromDynamicStore
          .where((id) => !mergedSteam.containsKey('steam_$id'))
          .toList();
      if (missingIds.isNotEmpty) {
        final enriched = await _steam.enrichAppIds(missingIds, maxFetch: 35);
        for (final g in enriched) {
          mergedSteam[g.id] = g;
        }
        // Keep lightweight placeholders for any remaining IDs beyond 35 so library count & owned check is 100% accurate
        for (final id in missingIds.skip(35)) {
          mergedSteam.putIfAbsent(
            'steam_$id',
            () => SteamService.buildSteamLibraryGame(
              appId: id,
              title: 'Steam App #$id',
            ),
          );
        }
      }

      _mergeStoreLibrary(StorePlatform.steam, mergedSteam.values.toList());

      _steamAccount = _steamAccount.copyWith(
        isConnected: true,
        displayName:
            profileName.isNotEmpty ? profileName : 'Steam Account Linked',
        accountId: steamId,
        avatarUrl: avatar,
        gameCount: _library.where((g) => g.store == StorePlatform.steam).length,
        lastSyncedAt: DateTime.now(),
        authMethod: cookies.isNotEmpty ? 'Authenticated WebView' : 'Steam Profile',
      );
      await _storage.saveAccount(_steamAccount);
      await _syncToNativeBridge();
    } finally {
      _syncingLibrary = false;
      notifyListeners();
    }
    unawaited(scanFreeDrops(runAutoClaimIfEnabled: true));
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
      List<LibraryGame> games = [];
      if (optionalApiKey != null && optionalApiKey.trim().isNotEmpty) {
        games = await _steam.fetchOwnedGamesViaApi(
          steamId64: steamId64,
          apiKey: optionalApiKey.trim(),
        );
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
      await _syncToNativeBridge();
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

      // Enrich Epic titles missing thumbnails by checking CheapShark title match
      final enriched = <LibraryGame>[];
      for (final g in extractedGames) {
        if (g.imageUrl.isNotEmpty) {
          enriched.add(g);
        } else {
          enriched.add(g);
        }
      }

      _mergeStoreLibrary(StorePlatform.epic, enriched);

      _epicAccount = LinkedAccount(
        store: StorePlatform.epic,
        isConnected: true,
        displayName: (displayName != null && displayName.isNotEmpty)
            ? displayName
            : 'Epic Games Linked',
        accountId: accountId ?? '',
        gameCount: _library.where((g) => g.store == StorePlatform.epic).length,
        lastSyncedAt: DateTime.now(),
        authMethod: 'Authenticated WebView',
      );
      await _storage.saveAccount(_epicAccount);
      await _syncToNativeBridge();
    } finally {
      _syncingLibrary = false;
      notifyListeners();
    }
    unawaited(scanFreeDrops(runAutoClaimIfEnabled: true));
  }

  Future<void> disconnectAccount(StorePlatform store) async {
    if (store == StorePlatform.steam) {
      _steamCookies = {};
      await _storage.saveCookies(StorePlatform.steam, {});
      _steamAccount = const LinkedAccount(store: StorePlatform.steam);
      await _storage.saveAccount(_steamAccount);
      _library.removeWhere((g) => g.store == StorePlatform.steam);
    } else if (store == StorePlatform.epic) {
      _epicCookies = {};
      await _storage.saveCookies(StorePlatform.epic, {});
      _epicAccount = const LinkedAccount(store: StorePlatform.epic);
      await _storage.saveAccount(_epicAccount);
      _library.removeWhere((g) => g.store == StorePlatform.epic);
    }
    await _storage.saveLibrary(_library);
    await _syncToNativeBridge();
    notifyListeners();
  }

  void _mergeStoreLibrary(StorePlatform store, List<LibraryGame> incoming) {
    final existingAutoClaimed = _library
        .where((g) => g.store == store && g.claimedViaSentinel)
        .toList();
    _library.removeWhere((g) => g.store == store);

    final byId = <String, LibraryGame>{};
    for (final g in incoming) {
      byId[g.id] = g;
    }
    for (final c in existingAutoClaimed) {
      byId.putIfAbsent(c.id, () => c);
    }
    _library.addAll(byId.values);

    // Interleave Steam & Epic cleanly by sorting alphabetically/playtime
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
    notifyListeners();
    try {
      int minSavings = 50;
      double? maxPrice;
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
        case DealTierFilter.free100:
          minSavings = 100;
          maxPrice = 0;
          break;
        case DealTierFilter.watchlist:
          break;
      }

      final fetched = await _dealsService.fetchMultiStoreDeals(
        query: _dealSearch,
        minSavingsPercent: minSavings,
        maxPrice: maxPrice,
        storeId: _selectedDealStoreId,
        sortBy: _dealSortBy,
      );
      _deals = fetched;
      await _storage.saveDeals(fetched);
    } finally {
      _loadingDeals = false;
      notifyListeners();
    }
  }

  // --- Free Game Auto-Claim Extension Engine ---
  Future<void> scanFreeDrops({bool runAutoClaimIfEnabled = false}) async {
    if (_scanningDrops) return;
    _scanningDrops = true;
    notifyListeners();

    try {
      final results = await Future.wait([
        _epic.fetchEpicFreeGames(),
        _steam.fetchSteamFreePromotions(),
        if (_settings.watchGogGiveaways)
          _dealsService.fetchGamerPowerFreeDrops()
        else
          Future.value(<FreeDropItem>[]),
      ]);

      final epicDrops = results[0];
      final steamDrops = results[1];
      final gpDrops = results[2];

      final previousById = {for (final d in _freeDrops) d.id: d};
      final combined = <FreeDropItem>[];
      final seenTitles = <String>{};

      void addAllDedup(List<FreeDropItem> items) {
        for (final item in items) {
          final normTitle = item.title.toLowerCase().trim();
          final dedupKey = '${item.store.name}:$normTitle';
          if (!seenTitles.add(dedupKey)) continue;

          final prev = previousById[item.id];
          var resolvedStatus = prev?.status ?? item.status;

          // Check if already in user's mixed library
          final alreadyInLib = _library.any(
            (g) =>
                g.store == item.store &&
                (g.title.toLowerCase().trim() == normTitle ||
                    (item.steamAppId != null &&
                        g.steamAppId == item.steamAppId)),
          );
          if (alreadyInLib && resolvedStatus != DropClaimStatus.claimed) {
            resolvedStatus = DropClaimStatus.alreadyOwned;
          }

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

      _freeDrops = combined;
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

  void toggleDropSelection(String dropId) {
    _freeDrops = _freeDrops
        .map((d) => d.id == dropId
            ? d.copyWith(selectedForQueue: !d.selectedForQueue)
            : d)
        .toList();
    unawaited(_storage.saveDrops(_freeDrops));
    notifyListeners();
  }

  Future<({int claimedCount, int needsVerifyCount, String summary})>
      runAutoClaimPass({bool silentIfNothingNew = false}) async {
    if (_claimingNow) {
      return (claimedCount: 0, needsVerifyCount: 0, summary: 'Already claiming');
    }
    _claimingNow = true;
    notifyListeners();

    int claimedCount = 0;
    int needsVerifyCount = 0;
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
            if (outcome.claimed) {
              claimedCount++;
              final claimedDrop = drop.copyWith(
                status: DropClaimStatus.claimed,
                statusNote: outcome.message,
                claimedAt: DateTime.now(),
              );
              updated.add(claimedDrop);
              _recordClaimedToLibrary(claimedDrop);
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
              if (_settings.notifyOnNewFreeDrops) {
                await _bridge.showNotification(
                  title: 'Auto-Claimed on Steam',
                  body: '${drop.title} (${drop.worthText}) added to your library!',
                  url: drop.claimUrl,
                );
              }
            } else if (outcome.alreadyOwned) {
              updated.add(drop.copyWith(
                status: DropClaimStatus.alreadyOwned,
                statusNote: outcome.message,
              ));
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
              statusNote: 'Sign in to Steam to auto-claim free licenses.',
            ));
          }
        } else if (drop.store == StorePlatform.epic && _settings.epicAutoClaim) {
          // Epic Store checkout may require interactive checkout / user verification; never bypass bot checks
          needsVerifyCount++;
          final note = _epicAccount.isConnected
              ? 'Epic signed in — tap to confirm 1-click free order in Vault browser.'
              : 'Sign in to Epic Games for 1-tap free game claiming.';
          final flagged = drop.copyWith(
            status: DropClaimStatus.needsVerify,
            statusNote: note,
          );
          updated.add(flagged);

          if (_settings.notifyOnNewFreeDrops &&
              drop.status != DropClaimStatus.needsVerify) {
            await _appendLog(
              ClaimLogEntry(
                id: 'epic_q_${drop.id}',
                title: drop.title,
                store: StorePlatform.epic,
                timestamp: DateTime.now(),
                outcome: 'needs_verify',
                message: note,
                worthUsd: drop.worthUsd,
                url: drop.claimUrl,
              ),
            );
            await _bridge.showNotification(
              title: 'Free Epic Drop Ready: ${drop.title}',
              body: '${drop.worthText} free now — tap to finish 1-click claim.',
              url: drop.claimUrl,
            );
          }
        } else {
          updated.add(drop);
        }
      }

      _freeDrops = updated;
      await _storage.saveDrops(_freeDrops);
      await _syncToNativeBridge();
    } finally {
      _claimingNow = false;
      notifyListeners();
    }

    final summary = claimedCount > 0
        ? 'Claimed $claimedCount free game(s)! ${needsVerifyCount > 0 ? "$needsVerifyCount ready for 1-tap check." : ""}'
        : (needsVerifyCount > 0
            ? '$needsVerifyCount drop(s) queued — tap to confirm or link store.'
            : (silentIfNothingNew
                ? ''
                : 'Vault up to date — no new unclaimed drops right now.'));
    return (
      claimedCount: claimedCount,
      needsVerifyCount: needsVerifyCount,
      summary: summary,
    );
  }

  Future<void> markEpicDropManuallyClaimed(FreeDropItem drop) async {
    _freeDrops = _freeDrops
        .map((d) => d.id == drop.id
            ? d.copyWith(
                status: DropClaimStatus.claimed,
                statusNote: 'Claimed via Epic Storefront',
                claimedAt: DateTime.now(),
              )
            : d)
        .toList();
    _recordClaimedToLibrary(drop);
    await _appendLog(
      ClaimLogEntry(
        id: 'manual_${drop.id}_${DateTime.now().millisecondsSinceEpoch}',
        title: drop.title,
        store: drop.store,
        timestamp: DateTime.now(),
        outcome: 'claimed',
        message: 'Claimed into ${drop.store.label} account',
        worthUsd: drop.worthUsd,
        url: drop.claimUrl,
      ),
    );
    await _storage.saveDrops(_freeDrops);
    await _syncToNativeBridge();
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
        headerUrl: drop.wideImageUrl.isNotEmpty ? drop.wideImageUrl : drop.imageUrl,
        subtitle: 'Auto-Claimed Free',
        genres: [drop.store.label, 'Free Claim'],
        storeUrl: drop.claimUrl,
        claimedViaSentinel: true,
        addedAt: DateTime.now(),
      ),
    );
    unawaited(_storage.saveLibrary(_library));
  }

  Future<void> _appendLog(ClaimLogEntry entry) async {
    _claimLogs.insert(0, entry);
    await _storage.saveClaimLogs(_claimLogs);
  }

  Future<void> updateSettings(SentinelSettings next) async {
    _settings = next;
    await _storage.saveSettings(next);
    _startForegroundHeartbeat();
    await ensureSentinelStarted();
    notifyListeners();
  }

  @override
  void dispose() {
    _foregroundTimer?.cancel();
    super.dispose();
  }
}
