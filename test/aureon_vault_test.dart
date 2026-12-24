import 'package:aureon_vault/main.dart';
import 'package:aureon_vault/models/game_models.dart';
import 'package:aureon_vault/services/app_state.dart';
import 'package:aureon_vault/services/content_filter_service.dart';
import 'package:aureon_vault/services/currency_formatter.dart';
import 'package:aureon_vault/services/epic_service.dart';
import 'package:aureon_vault/services/steam_service.dart';
import 'package:aureon_vault/widgets/desktop_market_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SteamService extracts 17-digit SteamID64 from steamLoginSecure cookie',
      () {
    final steam = SteamService();
    expect(
      steam.extractSteamId64FromCookie(
          '76561198012345678%7C%7CeyAidHlwIjoiSldUIiB9'),
      '76561198012345678',
    );
    expect(steam.extractSteamId64FromCookie('invalid'), isNull);
  });

  test('EpicService parses order history JSON and deduplicates entries', () {
    final games = EpicService.parseEpicLibraryPayload([
      {
        'title': 'Alan Wake 2',
        'namespace': 'ns1',
        'offerId': 'off1',
      },
      {
        'title': 'Alan Wake 2',
        'namespace': 'ns1',
        'offerId': 'off1',
      },
      {
        'description': 'Control Ultimate Edition',
        'namespace': 'ns2',
        'offerId': 'off2',
      },
    ]);
    expect(games.length, 2);
    expect(games.first.store, StorePlatform.epic);
    expect(games[1].title, 'Control Ultimate Edition');
  });

  test('ContentFilterService blocks starter packs, DLCs, AI & comic/VN slop',
      () {
    expect(
      ContentFilterService.isEligibleFreeGame(
        title: 'World of Warships — Starter Pack: Ishizuchi',
      ),
      isFalse,
    );
    expect(
      ContentFilterService.isEligibleFreeGame(
        title: 'Train Sim World 7: Metrolink Holiday Train Pack',
      ),
      isFalse,
    );
    expect(
      ContentFilterService.isEligibleFreeGame(
        title: 'Avatar Legends: The Fighting Game - Tagah Character Pack',
      ),
      isFalse,
    );
    expect(
      ContentFilterService.isEligibleFreeGame(
        title: 'Demonic Mahjong',
      ),
      isFalse,
    );
    expect(
      ContentFilterService.isEligibleFreeGame(
        title: 'Wandering Heart',
        description: 'An anime visual novel with AI-generated backgrounds.',
      ),
      isFalse,
    );
    expect(
      ContentFilterService.isEligibleFreeGame(
        title: 'The Dark Meadow',
        platforms: 'Epic Games Store, Android, iOS',
      ),
      isFalse,
    );
    expect(
      ContentFilterService.isEligibleFreeGame(
        title: 'Hollow Knight',
        steamAppType: 'game',
        description: 'Forge your own path in Hallownest.',
      ),
      isTrue,
    );
  });

  test('Models round-trip JSON cleanly', () {
    const game = LibraryGame(
      id: 'steam_1086940',
      title: "Baldur's Gate 3",
      store: StorePlatform.steam,
      steamAppId: '1086940',
      imageUrl: 'https://example.com/art.jpg',
      headerUrl: 'https://example.com/hdr.jpg',
      playtimeMinutes: 420,
      storeUrl: 'https://store.steampowered.com/app/1086940/',
      claimedViaSentinel: true,
      installedOnPc: true,
      launchUri: 'steam://rungameid/1086940',
    );
    final decoded = LibraryGame.fromJson(game.toJson());
    expect(decoded.id, game.id);
    expect(decoded.playtimeFormatted, '7.0h played');
    expect(decoded.claimedViaSentinel, isTrue);
    expect(decoded.installedOnPc, isTrue);
  });

  testWidgets(
      'AureonVaultApp renders Launcher Library, Deals, Claim Portals, and Auto-Claim Vault',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'aureon_perms_handled_v1': true,
      'aureon_linked_portals_v1': ['gog'],
      'aureon_portal_cookies_v1_gog': '{"gog-al":"saved_cookie_val"}',
      'aureon_library_v1': '''[
        {
          "id": "steam_1086940",
          "title": "Baldur's Gate 3",
          "store": "steam",
          "steamAppId": "1086940",
          "imageUrl": "",
          "headerUrl": "",
          "playtimeMinutes": 180,
          "storeUrl": "https://store.steampowered.com/app/1086940/"
        },
        {
          "id": "epic_1",
          "title": "Fortune Seller",
          "store": "epic",
          "imageUrl": "",
          "headerUrl": "",
          "playtimeMinutes": 0,
          "storeUrl": "https://store.epicgames.com/en-US/free-games",
          "claimedViaSentinel": true
        }
      ]''',
      'aureon_drops_v1': '''[
        {
          "id": "epic_free_demo",
          "title": "Fortune Seller",
          "store": "epic",
          "source": "Epic Games Official Store",
          "imageUrl": "",
          "wideImageUrl": "",
          "worthText": "\$6.99",
          "worthUsd": 6.99,
          "description": "Holiday Mystery Giveaway",
          "instructions": "Claim free",
          "claimUrl": "https://store.epicgames.com/en-US/free-games",
          "status": "available",
          "selectedForQueue": true
        }
      ]''',
    });

    final state = AppState();
    await state.initialize(startBackgroundTasks: false);

    await tester.pumpWidget(AureonVaultApp(overrideState: state));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Aureon'), findsOneWidget);
    expect(find.text('Library'), findsWidgets);
    expect(find.text("Baldur's Gate 3"), findsOneWidget);
    expect(find.text('Fortune Seller'), findsOneWidget);

    // Switch to Deals tab
    await tester.tap(find.text('Deals'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(
        find.text('Deepest discounts across 35+ online stores'), findsOneWidget);

    // Switch to Auto-Claim Vault tab
    await tester.tap(find.text('Auto-Claim'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Vault'), findsOneWidget);
    expect(find.text('Claim Website Logins'), findsOneWidget);
    expect(find.text('1/7 saved ✓'), findsOneWidget);
    expect(find.text('GOG.com'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is Icon && w.icon == Icons.check_rounded && w.size == 12,
      ),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(
      find.text('Claim All Free Now'),
      250,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .last,
    );
    expect(find.text('Claim All Free Now'), findsOneWidget);

    state.dispose();
  });

  test('Vault session backup/restore preserves portal logins and cookies',
      () async {
    SharedPreferences.setMockInitialValues({'aureon_perms_handled_v1': true});
    final state = AppState();
    await state.initialize(startBackgroundTasks: false);

    await state.markPortalLinked(
      'gog',
      true,
      cookies: {'gog-al': 'gog_auth_token_123'},
    );
    await state.markPortalLinked(
      'humble',
      true,
      cookies: {'_simpleauth_sess': 'humble_sess_abc'},
    );

    expect(state.isPortalLinked('gog'), isTrue);
    expect(state.isPortalLinked('humble'), isTrue);
    expect(state.linkedPortalCount, 2);
    expect(
      AppState.looksLikeAuthenticatedCookies(
          'steam', {'steamLoginSecure': '76561198012345678||jwt'}),
      isTrue,
    );

    final backupJson = await state.exportVaultBackup();
    await state.markPortalLinked('gog', false);
    await state.markPortalLinked('humble', false);
    expect(state.linkedPortalCount, 0);

    final restored = await state.importVaultBackup(backupJson);
    expect(restored, isTrue);
    expect(state.isPortalLinked('gog'), isTrue);
    expect(state.isPortalLinked('humble'), isTrue);
    expect(state.portalCookiesFor('gog')['gog-al'], 'gog_auth_token_123');
    expect(
      state.portalCookiesFor('humble')['_simpleauth_sess'],
      'humble_sess_abc',
    );
    state.dispose();
  });

  test('INR CurrencyFormatter formats Indian commas & converts GameDeal prices',
      () {
    CurrencyFormatter.inrPerUsd = 85.0;
    expect(CurrencyFormatter.formatInr(1499), '₹1,499');
    expect(CurrencyFormatter.formatCompactInr(184250), '₹1.84L');
    expect(CurrencyFormatter.convertWorthTextToInr('\$10.00', 10.0), '₹850');

    const deal = GameDeal(
      dealId: 'd1',
      title: 'Cyberpunk 2077',
      storeName: 'Steam',
      storeId: '1',
      storePlatform: StorePlatform.steam,
      salePrice: 10.0,
      normalPrice: 40.0,
      savingsPercent: 75,
      thumbUrl: '',
      headerUrl: '',
      dealUrl: 'https://store.steampowered.com/app/1091500/',
    );
    expect(deal.salePriceFormatted, '₹850');
    expect(deal.normalPriceFormatted, '₹3,400');

    expect(
      ContentFilterService.isEligibleFreeGame(title: 'Pinlody Midnight'),
      isFalse,
    );
    expect(
      ContentFilterService.isEligibleFreeGame(
          title: 'Train Sim World 7: Holiday Express'),
      isFalse,
    );

    const cfg = SentinelSettings(
      checkIntervalMinutes: 120,
      stealthBackground: true,
    );
    final decodedCfg = SentinelSettings.fromJson(cfg.toJson());
    expect(decodedCfg.checkIntervalMinutes, 120);
    expect(decodedCfg.checkIntervalLabel, '2 hrs');
    expect(decodedCfg.stealthBackground, isTrue);
  });

  testWidgets(
      'PC-only DesktopRailSidebar and DesktopPriceHistoryPanel render INR valuation and chart',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'aureon_perms_handled_v1': true,
      'aureon_library_v1': '''[
        {
          "id": "steam_1086940",
          "title": "Baldur's Gate 3",
          "store": "steam",
          "steamAppId": "1086940",
          "imageUrl": "",
          "headerUrl": "",
          "storeUrl": "",
          "estimatedInr": 2999.0
        },
        {
          "id": "epic_aw2",
          "title": "Alan Wake 2",
          "store": "epic",
          "imageUrl": "",
          "headerUrl": "",
          "storeUrl": "",
          "estimatedInr": 2749.0
        }
      ]''',
    });

    final state = AppState();
    await state.initialize(startBackgroundTasks: false);
    final worth = state.computeLibraryWorthBreakdown();
    expect(worth.steamValueInr, 2999.0);
    expect(worth.epicValueInr, 2749.0);
    expect(worth.totalValueInr, 5748.0);

    final history = GamePriceHistory(
      title: "Baldur's Gate 3",
      currentInr: 2399,
      normalInr: 2999,
      historicalLowInr: 1799,
      historicalLowDate: DateTime(2025, 11, 27),
      cheapestStore: 'Steam',
      points: [
        PriceHistoryPoint(
            date: DateTime(2025, 1, 1), priceInr: 2999, label: 'Launch MSRP'),
        PriceHistoryPoint(
            date: DateTime(2025, 11, 27),
            priceInr: 1799,
            label: 'All-Time Low',
            isAllTimeLow: true),
        PriceHistoryPoint(
            date: DateTime(2026, 12, 24), priceInr: 2399, label: 'Live Today'),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                DesktopRailSidebar(
                  appState: state,
                  selectedTab: 0,
                  onSelectTab: (_) {},
                  onOpenAccounts: () {},
                  onQuickLookup: () {},
                ),
                SizedBox(
                  width: 520,
                  child: DesktopPriceHistoryPanel(
                    appState: state,
                    title: "Baldur's Gate 3",
                    preloadedHistory: history,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('₹5,748'), findsOneWidget);
    expect(find.text('Price History Trading Chart'), findsOneWidget);
    expect(find.text('₹1,799'), findsOneWidget);
    state.dispose();
  });
}
