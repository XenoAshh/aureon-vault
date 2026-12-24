import 'package:aureon_vault/main.dart';
import 'package:aureon_vault/models/game_models.dart';
import 'package:aureon_vault/services/app_state.dart';
import 'package:aureon_vault/services/epic_service.dart';
import 'package:aureon_vault/services/steam_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SteamService extracts 17-digit SteamID64 from steamLoginSecure cookie', () {
    final steam = SteamService();
    expect(
      steam.extractSteamId64FromCookie('76561198012345678%7C%7CeyAidHlwIjoiSldUIiB9'),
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
    );
    final decoded = LibraryGame.fromJson(game.toJson());
    expect(decoded.id, game.id);
    expect(decoded.playtimeFormatted, '7.0h played');
    expect(decoded.claimedViaSentinel, isTrue);
  });

  testWidgets('AureonVaultApp renders Library, Deals, and Auto-Claim Vault tabs',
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
    expect(find.text('Deepest discounts across 35+ online stores'), findsOneWidget);

    // Switch to Auto-Claim Vault tab
    await tester.tap(find.text('Auto-Claim'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Vault'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Claim All Free Now'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Claim All Free Now'), findsOneWidget);

    // Verify new options: sort, roulette, watchlist
    state.setLibrarySort(LibrarySort.epicFirst);
    expect(state.filteredLibrary.first.store, StorePlatform.epic);
    expect(state.pickRandomLibraryGame(), isNotNull);

    const sampleDeal = GameDeal(
      dealId: 'd1',
      title: 'Test Deal',
      storeName: 'Steam',
      storeId: '1',
      storePlatform: StorePlatform.steam,
      salePrice: 2.99,
      normalPrice: 29.99,
      savingsPercent: 90,
      thumbUrl: '',
      headerUrl: '',
      dealUrl: 'https://store.steampowered.com',
    );
    await state.toggleWatchlist(sampleDeal);
    expect(state.isWatchlisted('d1'), isTrue);

    state.dispose();
  });
}
