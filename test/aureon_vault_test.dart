import 'package:aureon_vault/main.dart';
import 'package:aureon_vault/models/game_models.dart';
import 'package:aureon_vault/services/app_state.dart';
import 'package:aureon_vault/services/auto_claim_scripts.dart';
import 'package:aureon_vault/services/content_filter_service.dart';
import 'package:aureon_vault/services/currency_formatter.dart';
import 'package:aureon_vault/services/deals_service.dart';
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
    expect(find.text('Deepest discounts in INR ₹ across 35+ online stores'),
        findsOneWidget);

    // Switch to Auto-Claim Vault tab
    await tester.tap(find.text('Auto-Claim'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Vault'), findsOneWidget);
    expect(find.text('Auto-Claim All (1 Free Games)'), findsOneWidget);
    expect(find.text('Claim Website Logins'), findsOneWidget);
    expect(find.text('1/8 saved ✓'), findsOneWidget);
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

  test(
      'ContentFilterService quarantines store discount/offer titles and preserves real games',
      () {
    expect(ContentFilterService.isSuspiciousOfferTitle('-90%'), isTrue);
    expect(ContentFilterService.isSuspiciousOfferTitle('-25%'), isTrue);
    expect(ContentFilterService.isSuspiciousOfferTitle('-20%'), isTrue);
    expect(ContentFilterService.isSuspiciousOfferTitle('-'), isTrue);
    expect(ContentFilterService.isSuspiciousOfferTitle('₹1,299'), isTrue);
    expect(ContentFilterService.isSuspiciousOfferTitle('Special Offers'), isTrue);
    expect(
        ContentFilterService.isSuspiciousOfferTitle('Counter-Strike 2'), isFalse);
    expect(ContentFilterService.isSuspiciousOfferTitle('Slime Rancher'), isFalse);
    expect(ContentFilterService.isSuspiciousOfferTitle('100% Orange Juice'),
        isFalse);
  });

  test('SteamService parses gameslist_config HTML and XML owned game feeds', () {
    const sampleHtml = '''
      <html><body>
        <div id="gameslist_config" data-profile-gameslist="{&quot;rgGames&quot;:[{&quot;appid&quot;:730,&quot;name&quot;:&quot;Counter-Strike 2&quot;,&quot;playtime_forever&quot;:1240},{&quot;appid&quot;:620,&quot;name&quot;:&quot;Portal 2&quot;,&quot;playtime_forever&quot;:320},{&quot;appid&quot;:413150,&quot;name&quot;:&quot;-40%&quot;,&quot;playtime_forever&quot;:0}]}"></div>
      </body></html>
    ''';
    final htmlGames = SteamService.parseSteamGamesListConfigHtml(sampleHtml);
    expect(htmlGames.length, 2);
    expect(htmlGames[0].title, 'Counter-Strike 2');
    expect(htmlGames[0].playtimeMinutes, 1240);
    expect(htmlGames[1].title, 'Portal 2');

    const sampleXml = '''
      <gamesList>
        <games>
          <game>
            <appID>413150</appID>
            <name><![CDATA[Stardew Valley]]></name>
            <hoursOnRecord>18.5</hoursOnRecord>
          </game>
          <game>
            <appID>999999</appID>
            <name>-90%</name>
          </game>
        </games>
      </gamesList>
    ''';
    final xmlGames = SteamService.parseSteamXmlGames(sampleXml);
    expect(xmlGames.length, 1);
    expect(xmlGames.first.title, 'Stardew Valley');
    expect(xmlGames.first.playtimeMinutes, 1110);
  });

  test('DealsService converts quarantined Steam appdetails into INR GameDeal', () {
    final deal = DealsService.parseSteamAppDetailsDeal('433340', {
      '433340': {
        'success': true,
        'data': {
          'name': 'Slime Rancher',
          'header_image':
              'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/433340/header.jpg',
          'price_overview': {
            'currency': 'INR',
            'initial': 88000,
            'final': 8800,
            'discount_percent': 90,
          },
        },
      },
    });
    expect(deal, isNotNull);
    expect(deal!.title, 'Slime Rancher');
    expect(deal.savingsPercent, 90);
    expect(deal.salePriceFormatted, '₹88');
    expect(deal.normalPriceFormatted, '₹880');
  });

  test(
      'AppState purges poisoned -90%/-25% discount cards from Library on startup and retains owned Steam & Epic titles',
      () async {
    SharedPreferences.setMockInitialValues({
      'aureon_library_v1': '''[
        {"id":"steam_433340","title":"-90%","store":"steam","steamAppId":"433340","imageUrl":"","headerUrl":"","storeUrl":""},
        {"id":"steam_1229490","title":"-25%","store":"steam","steamAppId":"1229490","imageUrl":"","headerUrl":"","storeUrl":""},
        {"id":"steam_730","title":"Counter-Strike 2","store":"steam","steamAppId":"730","imageUrl":"","headerUrl":"","storeUrl":""},
        {"id":"epic_aw2","title":"Alan Wake 2","store":"epic","imageUrl":"","headerUrl":"","storeUrl":""}
      ]''',
    });

    final state = AppState();
    await state.initialize(startBackgroundTasks: false);

    expect(state.allLibraryGames.length, 2);
    expect(state.allLibraryGames.map((g) => g.title),
        containsAll(['Counter-Strike 2', 'Alan Wake 2']));
    expect(
      state.allLibraryGames.any((g) => g.title.contains('%')),
      isFalse,
    );
    state.dispose();
  });

  test(
      'SteamService and AppState exclude Steam Family Shared entries and Store category tags',
      () async {
    expect(ContentFilterService.isSuspiciousOfferTitle('Metroidvania'), isTrue);

    const familyHtml = '''
      <div id="gameslist_config" data-profile-gameslist="{&quot;rgGames&quot;:[{&quot;appid&quot;:730,&quot;name&quot;:&quot;Counter-Strike 2&quot;,&quot;playtime_forever&quot;:45},{&quot;appid&quot;:1245620,&quot;name&quot;:&quot;ELDEN RING&quot;,&quot;family_shared&quot;:true,&quot;playtime_forever&quot;:120},{&quot;appid&quot;:1091500,&quot;name&quot;:&quot;Cyberpunk 2077&quot;,&quot;lender_steamid&quot;:&quot;76561198000000001&quot;,&quot;playtime_forever&quot;:15}]}"></div>
    ''';
    final parsed = SteamService.parseSteamGamesListConfigHtml(familyHtml);
    expect(parsed.length, 1);
    expect(parsed.first.title, 'Counter-Strike 2');

    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await state.initialize(startBackgroundTasks: false);

    // Cross-filtering via dynamicstore rgOwnedApps excludes family-shared game even if flag omitted
    await state.completeSteamWebViewAuth(
      cookies: const {},
      extractedGames: [
        SteamService.buildSteamLibraryGame(
            appId: '730', title: 'Counter-Strike 2'),
        SteamService.buildSteamLibraryGame(
            appId: '1245620', title: 'Borrowed Family Game'),
      ],
      ownedAppIdsFromDynamicStore: const ['730'],
    );
    expect(state.allLibraryGames.map((g) => g.title).toList(),
        equals(['Counter-Strike 2']));
    state.dispose();
  });

  testWidgets('PC DesktopMarketWatchRail renders Historical-Low Radar cleanly',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'aureon_deals_v1': '''[
        {"dealId":"d1","title":"Hollow Knight","storeName":"Steam","storeId":"1","storePlatform":"steam","salePrice":3.0,"normalPrice":15.0,"savingsPercent":80,"thumbUrl":"","headerUrl":"","dealUrl":"","steamAppId":"367520","currencySymbol":"₹","salePriceInrOverride":265.0,"normalPriceInrOverride":1325.0}
      ]''',
    });

    final state = AppState();
    await state.initialize(startBackgroundTasks: false);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DesktopMarketWatchRail(
            appState: state,
            onOpenCustomLookup: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('PC Market Terminal'), findsOneWidget);
    expect(find.text('Historical-Low Radar (Tap to Chart)'), findsOneWidget);
    expect(find.text('-80%'), findsOneWidget);
    state.dispose();
  });

  test(
      'SteamService preserves free account games like Aimlabs via /account/licenses/ while blocking unowned family games',
      () async {
    const licensesHtml = '''
      <table class="account_table">
        <tr>
          <td class="license_date_col">Dec 20, 2025</td>
          <td><div class="free_license_remove_link"><a href="#">Remove</a></div>Aimlabs Free on Demand</td>
        </tr>
        <tr>
          <td class="license_date_col">Jan 10, 2025</td>
          <td>Counter-Strike 2 Complimentary</td>
        </tr>
      </table>
    ''';

    final licenses = SteamService.parseAccountLicenseNamesHtml(licensesHtml);
    expect(licenses, containsAll(['aimlabs', 'counter strike 2']));

    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await state.initialize(startBackgroundTasks: false);

    await state.completeSteamWebViewAuth(
      cookies: const {},
      extractedGames: [
        SteamService.buildSteamLibraryGame(appId: '714010', title: 'Aimlabs'),
        SteamService.buildSteamLibraryGame(
            appId: '730', title: 'Counter-Strike 2'),
        SteamService.buildSteamLibraryGame(
            appId: '1245620', title: 'Borrowed Family Elden Ring'),
      ],
      ownedAppIdsFromDynamicStore: const ['730'],
      licenseNames: licenses.toList(),
    );

    expect(
      state.allLibraryGames.map((g) => g.title).toSet(),
      equals({'Aimlabs', 'Counter-Strike 2'}),
    );
    state.dispose();
  });

  test(
      'AutoClaimScripts generates multi-store automation and resolves Itch/IndieGala/Prime portals',
      () {
    expect(StorePlatformExt.fromString('Hotdog Killer (Itch.io)'),
        StorePlatform.itch);
    expect(StorePlatformExt.fromString('Prime Gaming Offer'),
        StorePlatform.prime);
    expect(StorePlatformExt.fromString('IndieGala Freebie'),
        StorePlatform.indiegala);

    const itchDrop = FreeDropItem(
      id: 'gp_itch_1',
      title: 'Hotdog Killer (Itch.io)',
      store: StorePlatform.itch,
      source: 'GamerPower • PC, Itch.io',
      imageUrl: '',
      wideImageUrl: '',
      worthText: '₹325',
      worthUsd: 3.99,
      description: 'Indie freebie',
      instructions: 'Claim',
      claimUrl: 'https://www.gamerpower.com/open/hotdog-killer',
    );
    expect(AppState.resolvePortalForDrop(itchDrop)?.id, 'itch');

    final js = AutoClaimScripts.evaluateClaimStepJs(
      dropId: 'epic_free_demo',
      hintStore: StorePlatform.epic,
    );
    expect(js, contains('add to library'));
    expect(js, contains('collectSameOriginDocs'));
    expect(js, contains('/freelicense/'));
    expect(js, contains('gog.com/giveaway/claim'));
    expect(js, contains('claim_to_account_btn'));
    expect(js, contains('freebies.indiegala.com/developers/ajax/add-to-library'));

    final parsedStep = AutoClaimStepResult.fromJsResult(
      '"{\\"status\\":\\"claimed\\",\\"step\\":\\"Claimed straight into Epic Games Library ✓\\",\\"storeDetected\\":\\"epic\\",\\"didAction\\":true}"',
    );
    expect(parsedStep.isTerminal, isTrue);
    expect(parsedStep.status, 'claimed');
    expect(parsedStep.didAction, isTrue);
  });
}
