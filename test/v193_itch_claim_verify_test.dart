import 'package:aureon_vault/models/game_models.dart';
import 'package:aureon_vault/services/app_state.dart';
import 'package:aureon_vault/services/auto_claim_scripts.dart';
import 'package:aureon_vault/services/deals_service.dart';
import 'package:aureon_vault/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('v1.9.3 Itch.io & IndieGala real claiming and strict verification', () {
    test('Itch.io JS uses 3-step checkout, Cloudflare/logout checks, sessionStorage, and strict ownership banner',
        () {
      final js = AutoClaimScripts.evaluateClaimStepJs(
        dropId: 'gp_itch_nightbell',
        hintStore: StorePlatform.itch,
      );

      // 3-step flow: Game buy_btn -> /purchase direct_download_btn -> /download final Claim -> .purchase_banner
      expect(js, contains('a.direct_download_btn'));
      expect(js, contains('a.claim_to_account_btn'));
      expect(js, contains('.purchase_banner, .ownership_reason'));
      expect(js, contains('hasItchLogout'));
      expect(js, contains('challenges.cloudflare'));
      expect(js, contains('window.sessionStorage'));
      expect(js, contains('download-only'));

      // Must NEVER mark in collection or bare /download as claimed without .purchase_banner/.ownership_reason
      expect(
        js,
        contains(
            'never "in your collection" or bare /download URL'),
      );
    });

    test('IndieGala JS checks ADD TO LIBRARY button, reload verification, and Cloudflare',
        () {
      final js = AutoClaimScripts.evaluateClaimStepJs(
        dropId: 'gp_ig_exit_limbo',
        hintStore: StorePlatform.indiegala,
      );

      expect(js, contains('add to library'));
      expect(js, contains('just go to your library'));
      expect(js, contains('window.location.reload()'));
      expect(js, contains('challenges.cloudflare'));
      expect(js, contains('indieGalaState'));
    });

    test(
        'DealsService parses authenticated itch.io/my-purchases HTML (including nested divs) and verifies ownership',
        () async {
      const samplePurchasesHtml = '''
<!doctype html>
<html>
  <head><title>My Library - itch.io</title></head>
  <body>
    <nav>
      <a href="/my-purchases">Things you own</a>
      <a href="/logout">Log out</a>
    </nav>
    <section class="purchased_games">
      <h2>Things you own</h2>
      <div class="game_grid_widget">
        <div class="game_cell has_cover" data-game_id="991234">
          <div class="game_thumb">
            <img data-lazy_src="https://img.itch.zone/lost_apartment.png" alt="cover" />
          </div>
          <div class="game_cell_data">
            <div class="game_title">
              <a class="title game_link" href="https://dev.itch.io/the-lost-apartment">The Lost Apartment</a>
            </div>
            <div class="game_text">Atmospheric horror short</div>
          </div>
        </div>
      </div>
    </section>
  </body>
</html>
''';

      expect(
        DealsService.isAuthenticatedItchPurchasesHtml(samplePurchasesHtml),
        isTrue,
      );
      expect(
        DealsService.isAuthenticatedItchPurchasesHtml(
          '<title>Just a moment...</title><script>_cf_chl_opt={};</script>',
        ),
        isFalse,
      );
      expect(
        DealsService.isAuthenticatedItchPurchasesHtml(
          '<html><h2>My Library</h2><a href="/login">Log in</a></html>',
        ),
        isFalse,
      );

      final parsed = DealsService.parseItchPurchasesHtml(samplePurchasesHtml);
      expect(parsed, hasLength(1));
      expect(parsed.first.title, equals('The Lost Apartment'));
      expect(parsed.first.store, equals(StorePlatform.itch));
      expect(parsed.first.claimedViaSentinel, isFalse);
      expect(
        parsed.first.imageUrl,
        equals('https://img.itch.zone/lost_apartment.png'),
      );
      expect(
        parsed.first.storeUrl,
        equals('https://dev.itch.io/the-lost-apartment'),
      );

      final dealsOk = DealsService(
        client: MockClient((req) async {
          expect(req.url.toString(), contains('itch.io/my-purchases'));
          return http.Response(samplePurchasesHtml, 200);
        }),
      );
      final cookies = {'itchio': 'session_abc123'};

      expect(
        await dealsOk.verifyItchGameInAccount(
          title: 'The Lost Apartment',
          cookies: cookies,
        ),
        equals(AccountOwnershipStatus.confirmedOwned),
      );
      expect(
        await dealsOk.verifyItchGameInAccount(
          title: 'Different Display Name',
          claimUrl: 'https://dev.itch.io/the-lost-apartment',
          cookies: cookies,
        ),
        equals(AccountOwnershipStatus.confirmedOwned),
      );
      expect(
        await dealsOk.verifyItchGameInAccount(
          title: 'Hotdog Killer',
          claimUrl: 'https://someone.itch.io/hotdog-killer',
          cookies: cookies,
        ),
        equals(AccountOwnershipStatus.confirmedMissing),
      );

      final dealsCf = DealsService(
        client: MockClient((_) async => http.Response(
              '<title>Just a moment...</title>challenges.cloudflare.com',
              200,
            )),
      );
      expect(
        await dealsCf.verifyItchGameInAccount(
          title: 'The Lost Apartment',
          cookies: cookies,
        ),
        equals(AccountOwnershipStatus.unverifiable),
      );
    });

    test(
        'AppState purges pre-v1.9.3 phantom itch claims, rejects unverified manual claims, and reconciles Things you own',
        () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      final now = DateTime.now();

      await storage.saveLibrary([
        LibraryGame(
          id: 'claimed_gp_nightbell',
          title: 'NIGHTBELL',
          store: StorePlatform.itch,
          imageUrl: '',
          headerUrl: '',
          storeUrl: 'https://truegamesstudio.itch.io/nightbell',
          claimedViaSentinel: true,
          addedAt: now,
        ),
        LibraryGame(
          id: 'epic_tomb',
          title: 'Tomb Raider',
          store: StorePlatform.epic,
          imageUrl: '',
          headerUrl: '',
          storeUrl: 'https://store.epicgames.com/en-US/p/tomb-raider',
          claimedViaSentinel: true,
          addedAt: now,
        ),
      ]);
      await storage.saveClaimLogs([
        ClaimLogEntry(
          id: 'log_itch_phantom',
          title: 'NIGHTBELL',
          store: StorePlatform.itch,
          timestamp: now,
          outcome: 'claimed',
          message: 'Claimed',
          worthUsd: 4.99,
        ),
        ClaimLogEntry(
          id: 'log_epic_real',
          title: 'Tomb Raider',
          store: StorePlatform.epic,
          timestamp: now,
          outcome: 'claimed',
          message: 'Verified in Epic Games account',
          worthUsd: 19.99,
        ),
      ]);
      await storage.saveDrops(const [
        FreeDropItem(
          id: 'gp_itch_nightbell',
          title: 'NIGHTBELL',
          store: StorePlatform.itch,
          source: 'Itch.io',
          imageUrl: '',
          wideImageUrl: '',
          worthText: r'$4.99',
          worthUsd: 4.99,
          description: 'Free indie game on itch.io',
          instructions: 'Claim on itch',
          claimUrl: 'https://truegamesstudio.itch.io/nightbell',
          status: DropClaimStatus.claimed,
          selectedForQueue: true,
        ),
        FreeDropItem(
          id: 'ig_exit_limbo',
          title: 'Exit Limbo: Opening',
          store: StorePlatform.indiegala,
          source: 'IndieGala',
          imageUrl: '',
          wideImageUrl: '',
          worthText: r'$9.99',
          worthUsd: 9.99,
          description: 'Free IndieGala drop',
          instructions: 'Add to library',
          claimUrl: 'https://freebies.indiegala.com/exit-limbo-opening',
          status: DropClaimStatus.claimed,
          selectedForQueue: true,
        ),
      ]);
      await storage.saveClaimedRemovedDropIds({'gp_itch_nightbell'});

      final state = AppState();
      await state.initialize(startBackgroundTasks: false);

      // 1. Pre-v1.9.3 phantom itch library & claim log purged; Epic preserved
      expect(
        state.allLibraryGames.where((g) => g.store == StorePlatform.itch),
        isEmpty,
      );
      expect(
        state.allLibraryGames.any((g) => g.title == 'Tomb Raider'),
        isTrue,
      );
      expect(
        state.claimLogs.where((l) => l.store == StorePlatform.itch),
        isEmpty,
      );
      expect(
        state.claimLogs.any((l) => l.title == 'Tomb Raider'),
        isTrue,
      );
      final removedIdsAfterInit = await storage.loadClaimedRemovedDropIds();
      expect(removedIdsAfterInit, isNot(contains('gp_itch_nightbell')));

      // Phantom itch drop status reset back to available
      final nightbellAfterInit =
          state.freeDrops.firstWhere((d) => d.id == 'gp_itch_nightbell');
      expect(nightbellAfterInit.status, equals(DropClaimStatus.available));

      // 2. verifyAndPruneClaimedDrops must NOT trust stale IndieGala/Itch logs without ownership confirmation
      final pruned = await state.verifyAndPruneClaimedDrops(persistAfter: false);
      expect(pruned, equals(0));
      expect(
        state.freeDrops.any((d) => d.id == 'ig_exit_limbo'),
        isTrue,
      );

      // 3. markEpicDropManuallyClaimed must reject unverifiable claims when not verified
      final unverifiedResult =
          await state.markEpicDropManuallyClaimed(nightbellAfterInit);
      expect(unverifiedResult, isFalse);
      final afterReject =
          state.freeDrops.firstWhere((d) => d.id == 'gp_itch_nightbell');
      expect(afterReject.status, equals(DropClaimStatus.needsVerify));
      expect(
        state.allLibraryGames.where((g) => g.store == StorePlatform.itch),
        isEmpty,
      );

      // When automation/DOM confirms ownership, markEpicDropManuallyClaimed succeeds
      final verifiedResult = await state.markEpicDropManuallyClaimed(
        afterReject,
        verifiedInAccount: true,
      );
      expect(verifiedResult, isTrue);
      expect(
        state.allLibraryGames.any(
          (g) => g.store == StorePlatform.itch && g.title == 'NIGHTBELL',
        ),
        isTrue,
      );

      // 4. reconcileVerifiedItchLibrary keeps genuinely owned games & removes unowned ghosts
      const realOwnedGame = LibraryGame(
        id: 'itch_991234',
        title: 'The Lost Apartment',
        store: StorePlatform.itch,
        imageUrl: 'https://img.itch.zone/lost_apartment.png',
        headerUrl: 'https://img.itch.zone/lost_apartment.png',
        subtitle: 'Verified in Itch.io Library',
        genres: ['Itch.io', 'Owned'],
        storeUrl: 'https://dev.itch.io/the-lost-apartment',
        claimedViaSentinel: false,
      );
      final syncedCount =
          await state.reconcileVerifiedItchLibrary([realOwnedGame]);
      expect(syncedCount, equals(1));
      final itchLib = state.allLibraryGames
          .where((g) => g.store == StorePlatform.itch)
          .toList();
      expect(itchLib, hasLength(1));
      expect(itchLib.first.title, equals('The Lost Apartment'));
      expect(itchLib.first.claimedViaSentinel, isFalse);

      state.dispose();
    });
  });
}
