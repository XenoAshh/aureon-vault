import 'dart:convert';
import 'package:aureon_vault/models/game_models.dart';
import 'package:aureon_vault/screens/account_webview_screen.dart';
import 'package:aureon_vault/screens/vault_autoclaim_screen.dart';
import 'package:aureon_vault/services/app_state.dart';
import 'package:aureon_vault/services/deals_service.dart';
import 'package:aureon_vault/services/epic_service.dart';
import 'package:aureon_vault/services/steam_service.dart';
import 'package:aureon_vault/services/storage_service.dart';
import 'package:aureon_vault/theme/aureon_theme.dart';
import 'package:aureon_vault/widgets/glossy_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('v1.9.1 GOG login & account-verified claim cleanup', () {
    test(
        'GOG portal config uses web storefront client_id, registered redirect_uri, and strict auth cookies',
        () {
      final gog = ClaimPortalSite.byId('gog');
      expect(gog, isNotNull);
      expect(gog!.loginUrl, startsWith('https://login.gog.com/auth?'));
      expect(gog.loginUrl, contains('client_id=46755278331571209'));
      expect(gog.loginUrl, isNot(contains('46899977096215655')));
      expect(
        gog.loginUrl,
        contains(
          'redirect_uri=https%3A%2F%2Fwww.gog.com%2Fon_login_success%3FreturnTo%3D%2Fen',
        ),
      );
      expect(gog.effectiveCookieUrls, contains('https://www.gog.com'));
      expect(gog.effectiveCookieUrls, contains('https://login.gog.com'));
      expect(gog.effectiveCookieUrls, contains('https://auth.gog.com'));
      expect(
        gog.effectiveCookieUrls,
        contains('https://external-accounts.gog.com'),
      );

      // Social SSO JS bridge & strict cookie detection checks
      expect(
        AccountWebViewScreen.gogSocialSsoShimJs,
        contains('/login_process/'),
      );
      expect(
        AppState.looksLikeAuthenticatedCookies('gog', {
          'galaxy-login-s': 'session',
          'gog_lc': 'IN_INR_en-US',
          'gog-lc': 'IN_INR_en-US',
        }),
        isFalse,
      );
      expect(
        AppState.looksLikeAuthenticatedCookies('gog', {
          'gog-al': 'auth_token_abc',
        }),
        isTrue,
      );
    });

    test('SteamService.verifyGameInAccount distinguishes owned/missing/unverifiable',
        () async {
      final steam = SteamService(
        client: MockClient((req) async {
          if (req.url.path.contains('dynamicstore/userdata')) {
            return http.Response(
              jsonEncode({
                'rgOwnedApps': [730, 440],
              }),
              200,
            );
          }
          if (req.url.path.contains('licenses')) {
            return http.Response(
              '<html><td class="free_item">Team Fortress 2</td></html>',
              200,
            );
          }
          return http.Response('error', 500);
        }),
      );

      final cookies = {
        'steamLoginSecure': '76561198012345678%7C%7Ctoken',
        'sessionid': 'sess123',
      };

      expect(
        await steam.verifyGameInAccount(
          title: 'Counter-Strike 2',
          appId: '730',
          cookies: cookies,
        ),
        AccountOwnershipStatus.confirmedOwned,
      );

      expect(
        await steam.verifyGameInAccount(
          title: 'Unclaimed Mystery Game',
          appId: '999999',
          cookies: cookies,
        ),
        AccountOwnershipStatus.confirmedMissing,
      );

      expect(
        await steam.verifyGameInAccount(
          title: 'Counter-Strike 2',
          appId: '730',
          cookies: const {},
        ),
        AccountOwnershipStatus.unverifiable,
      );
    });

    test('EpicService.verifyGameInAccount detects order history ownership',
        () async {
      final epic = EpicService(
        client: MockClient((req) async {
          if (req.url.path.contains('ajaxGetAccountInfo')) {
            return http.Response(
              jsonEncode({
                'displayName': 'XenoPlayer',
                'accountId': 'epic-acc-1',
              }),
              200,
            );
          }
          if (req.url.path.contains('ajaxGetOrderHistory')) {
            return http.Response(
              jsonEncode({
                'orders': [
                  {
                    'orderType': 'PURCHASE',
                    'items': [
                      {
                        'description': 'Two Skateboards Driving Simulator',
                        'namespace': 'ns_skate',
                        'offerId': 'offer_skate_1',
                      },
                    ],
                  },
                ],
                'nextPageToken': '',
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        }),
      );

      const cookies = {'EPIC_BEARER_TOKEN': 'tok123'};

      expect(
        await epic.verifyGameInAccount(
          title: 'Two Skateboards Driving Simulator',
          offerId: 'offer_skate_1',
          cookies: cookies,
        ),
        AccountOwnershipStatus.confirmedOwned,
      );

      expect(
        await epic.verifyGameInAccount(
          title: 'Completely Different Unclaimed Game',
          offerId: 'offer_other',
          cookies: cookies,
        ),
        AccountOwnershipStatus.confirmedMissing,
      );

      expect(
        await epic.verifyGameInAccount(
          title: 'Two Skateboards Driving Simulator',
          cookies: const {},
        ),
        AccountOwnershipStatus.unverifiable,
      );
    });

    test('DealsService.verifyGogGameInAccount verifies GOG product ownership',
        () async {
      final deals = DealsService(
        client: MockClient((req) async {
          final search = req.url.queryParameters['search'] ?? '';
          if (search.contains('jazz jackrabbit')) {
            return http.Response(
              jsonEncode({
                'products': [
                  {'id': 1, 'title': 'Jazz Jackrabbit 2 Collection'},
                ],
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'products': []}), 200);
        }),
      );

      const cookies = {'gog-al': 'session-token'};

      expect(
        await deals.verifyGogGameInAccount(
          title: 'Jazz Jackrabbit 2 (GOG)',
          cookies: cookies,
        ),
        AccountOwnershipStatus.confirmedOwned,
      );

      expect(
        await deals.verifyGogGameInAccount(
          title: 'Missing GOG Title',
          cookies: cookies,
        ),
        AccountOwnershipStatus.confirmedMissing,
      );

      expect(
        await deals.verifyGogGameInAccount(
          title: 'Jazz Jackrabbit 2',
          cookies: const {},
        ),
        AccountOwnershipStatus.unverifiable,
      );
    });

    test(
        'AppState.verifyAndPruneClaimedDrops removes account-verified claimed drops while preserving stats & library',
        () async {
      SharedPreferences.setMockInitialValues({
        'aureon_library_v1': jsonEncode([
          {
            'id': 'steam_570',
            'title': 'Two Skateboards Driving Simulator',
            'store': 'steam',
            'imageUrl': '',
            'headerUrl': '',
            'playtimeMinutes': 12,
            'steamAppId': '570',
            'claimedViaSentinel': false,
          },
        ]),
        'aureon_drops_v1': jsonEncode([
          {
            'id': 'steam_drop_verified',
            'title': 'Two Skateboards Driving Simulator',
            'store': 'steam',
            'source': 'Steam Store',
            'imageUrl': '',
            'wideImageUrl': '',
            'worthText': r'$11.99',
            'worthUsd': 11.99,
            'description': 'Free Steam game',
            'instructions': 'Claim',
            'claimUrl': 'https://store.steampowered.com/app/570',
            'steamAppId': '570',
            'status': 'claimed',
            'selectedForQueue': false,
          },
          {
            'id': 'epic_drop_pending',
            'title': 'Still Unclaimed Indie',
            'store': 'epic',
            'source': 'Epic Games Store',
            'imageUrl': '',
            'wideImageUrl': '',
            'worthText': r'$14.99',
            'worthUsd': 14.99,
            'description': 'Live Epic giveaway',
            'instructions': 'Claim',
            'claimUrl': 'https://store.epicgames.com/en-US/free-games',
            'status': 'available',
            'selectedForQueue': true,
          },
        ]),
      });

      final state = AppState();
      await state.initialize(startBackgroundTasks: false);

      final removedCount = await state.verifyAndPruneClaimedDrops();
      expect(removedCount, 1);
      expect(
        state.freeDrops.any((d) => d.id == 'steam_drop_verified'),
        isFalse,
      );
      expect(
        state.freeDrops.any((d) => d.id == 'epic_drop_pending'),
        isTrue,
      );
      expect(state.claimedGamesCount, 1);

      final removedIds = await StorageService().loadClaimedRemovedDropIds();
      expect(removedIds, contains('steam_drop_verified'));

      // Re-seeding a previously verified & removed ID stays suppressed across restart
      await StorageService().saveDrops([
        FreeDropItem(
          id: 'steam_drop_verified',
          title: 'Two Skateboards Driving Simulator',
          store: StorePlatform.steam,
          source: 'Steam Store',
          imageUrl: '',
          wideImageUrl: '',
          worthText: r'$11.99',
          worthUsd: 11.99,
          description: '',
          instructions: '',
          claimUrl: 'https://store.steampowered.com/app/570',
          steamAppId: '570',
          status: DropClaimStatus.claimed,
        ),
      ]);
      final restartedState = AppState();
      await restartedState.initialize(startBackgroundTasks: false);
      expect(
        restartedState.freeDrops.any((d) => d.id == 'steam_drop_verified'),
        isFalse,
      );

      // Confirm manual claim verification path also removes the drop & preserves count
      final ok = await state.markEpicDropManuallyClaimed(
        state.freeDrops.first,
        verifiedInAccount: true,
      );
      expect(ok, isTrue);
      expect(state.freeDrops, isEmpty);
      expect(state.claimedGamesCount, 2);

      state.dispose();
      restartedState.dispose();
    });

    testWidgets(
        'Theme tokens, HangingQuoteText, and VaultAutoClaimScreen render cleanly per UI polish rules',
        (tester) async {
      final theme = AureonTheme.buildTheme();
      expect(theme.textTheme.displayLarge?.fontWeight, FontWeight.w400);
      expect(theme.focusColor.a, greaterThan(0));

      SharedPreferences.setMockInitialValues({
        'aureon_drops_v1': jsonEncode([
          {
            'id': 'gog_drop_1',
            'title': 'Neon Knight',
            'store': 'gog',
            'source': 'GOG.com',
            'imageUrl': '',
            'wideImageUrl': '',
            'worthText': r'$9.99',
            'worthUsd': 9.99,
            'description': 'DRM-free action platformer',
            'instructions': 'Claim on GOG',
            'claimUrl': 'https://www.gog.com/en/#giveaway',
            'endDate':
                DateTime.now().add(const Duration(hours: 6)).toIso8601String(),
            'status': 'available',
            'selectedForQueue': true,
          },
        ]),
      });

      final state = AppState();
      await state.initialize(startBackgroundTasks: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: VaultAutoClaimScreen(appState: state),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // No ASCII arrow leftovers & no duplicate checkmark in chip
      expect(find.textContaining('->'), findsNothing);
      expect(find.text('No 24/7 Bar Icon ✓'), findsNothing);
      expect(find.text('Stealth Guard'), findsOneWidget);
      expect(find.text('→ FREE · GOG'), findsOneWidget);
      expect(find.textContaining('Claim Now'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Verify empty state HangingQuoteText renders cleanly without overflow
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(24),
              child: HangingQuoteText(
                text: 'Clean hanging quote typography check.',
              ),
            ),
          ),
        ),
      );
      expect(find.text('“'), findsOneWidget);
      expect(
        find.text('Clean hanging quote typography check.”'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      state.dispose();
    });
  });
}
