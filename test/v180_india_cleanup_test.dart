import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aureon_vault/models/game_models.dart';
import 'package:aureon_vault/services/app_state.dart';
import 'package:aureon_vault/services/auto_claim_scripts.dart';
import 'package:aureon_vault/services/deals_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('v1.8.0 portals exclude Humble/Fanatical and support India Luna/Itch', () {
    final ids = ClaimPortalSite.allPortals.map((p) => p.id).toList();
    expect(ids.length, 6);
    expect(ids, isNot(contains('humble')));
    expect(ids, isNot(contains('fanatical')));
    expect(
      ids,
      containsAll(<String>['steam', 'epic', 'gog', 'itch', 'prime', 'indiegala']),
    );

    final itch = ClaimPortalSite.byId('itch')!;
    expect(itch.giveawaysUrl, 'https://itch.io/games/on-sale');

    final prime = ClaimPortalSite.byId('prime')!;
    expect(prime.loginUrl, 'https://luna.amazon.com/claims/home');
    expect(prime.effectiveCookieUrls, contains('https://www.amazon.in'));
  });

  test('DealsService excludes Humble Bundle (11) and Fanatical (15)', () {
    expect(DealsService.excludedStoreIds, containsAll(<String>['11', '15']));
  });

  test('DealsService HTTP fetch filters out Humble and Fanatical deals and drops',
      () async {
    final mockClient = MockClient((req) async {
      final url = req.url.toString();
      if (url.contains('cheapshark.com/api/1.0/stores')) {
        return http.Response(
          jsonEncode([
            {'storeID': '1', 'storeName': 'Steam', 'isActive': 1},
            {'storeID': '11', 'storeName': 'Humble Store', 'isActive': 1},
            {'storeID': '15', 'storeName': 'Fanatical', 'isActive': 1},
            {'storeID': '21', 'storeName': 'WinGameStore', 'isActive': 1},
          ]),
          200,
        );
      }
      if (url.contains('cheapshark.com/api/1.0/deals')) {
        return http.Response(
          jsonEncode([
            {
              'dealID': 'd_humble',
              'title': 'Humble Deal Game',
              'storeID': '11',
              'salePrice': '1.00',
              'normalPrice': '10.00',
              'savings': '90.0',
              'dealRating': '9.0',
              'thumb': 'https://example.com/h.jpg',
            },
            {
              'dealID': 'd_fanatical',
              'title': 'Fanatical Deal Game',
              'storeID': '15',
              'salePrice': '1.50',
              'normalPrice': '15.00',
              'savings': '90.0',
              'dealRating': '9.0',
              'thumb': 'https://example.com/f.jpg',
            },
            {
              'dealID': 'd_wgs',
              'title': 'WinGameStore Hit',
              'storeID': '21',
              'salePrice': '2.00',
              'normalPrice': '20.00',
              'savings': '90.0',
              'dealRating': '9.5',
              'thumb': 'https://example.com/w.jpg',
            },
          ]),
          200,
        );
      }
      if (url.contains('gamerpower.com/api/giveaways')) {
        return http.Response(
          jsonEncode([
            {
              'id': 1,
              'title': 'Humble Freebie',
              'worth': '\$14.99',
              'platforms': 'PC, Humble Bundle',
              'type': 'Game',
              'status': 'Active',
              'open_giveaway_url': 'https://www.humblebundle.com/store/test',
            },
            {
              'id': 2,
              'title': 'Fanatical Freebie',
              'worth': '\$9.99',
              'platforms': 'PC, Fanatical',
              'type': 'Game',
              'status': 'Active',
              'open_giveaway_url': 'https://www.fanatical.com/en/game/test',
            },
            {
              'id': 3,
              'title': 'Luna Adventure',
              'worth': '\$19.99',
              'platforms': 'PC, Amazon Prime',
              'type': 'Game',
              'status': 'Active',
              'open_giveaway_url': 'https://luna.amazon.com/claims/home',
            },
          ]),
          200,
        );
      }
      return http.Response('[]', 200);
    });

    final service = DealsService(client: mockClient);
    final deals = await service.fetchMultiStoreDeals();
    expect(deals.map((d) => d.title), ['WinGameStore Hit']);

    final drops = await service.fetchGamerPowerFreeDrops();
    expect(drops.map((d) => d.title), ['Luna Adventure']);
  });

  test('AppState recognizes Amazon India Prime cookies and ignores removed portals',
      () async {
    SharedPreferences.setMockInitialValues({
      'aureon_linked_portals_v1': ['gog', 'humble', 'fanatical'],
    });
    final state = AppState();
    await state.initialize(startBackgroundTasks: false);

    expect(state.isPortalLinked('gog'), isTrue);
    expect(state.isPortalLinked('humble'), isFalse);
    expect(state.isPortalLinked('fanatical'), isFalse);

    expect(
      AppState.looksLikeAuthenticatedCookies('prime', {'at-acbin': 'in_tok_1'}),
      isTrue,
    );
    expect(
      AppState.looksLikeAuthenticatedCookies('humble', {'_simpleauth_sess': 'x'}),
      isFalse,
    );
    expect(
      AppState.looksLikeAuthenticatedCookies(
          'fanatical', {'fanatical-session': 'x'}),
      isFalse,
    );

    FreeDropItem makeDrop(StorePlatform store) => FreeDropItem(
          id: 't_${store.name}',
          title: 'Test ${store.label}',
          store: store,
          source: store.label,
          imageUrl: '',
          wideImageUrl: '',
          worthText: 'Free',
          worthUsd: 0,
          description: '',
          instructions: '',
          claimUrl: 'https://example.com',
        );

    expect(AppState.resolvePortalForDrop(makeDrop(StorePlatform.humble)), isNull);
    expect(
        AppState.resolvePortalForDrop(makeDrop(StorePlatform.fanatical)), isNull);
    expect(AppState.resolvePortalForDrop(makeDrop(StorePlatform.prime))?.id,
        'prime');
    state.dispose();
  });

  test('AppState verifyAllPortalSessions and restoreIgnoredDrops work cleanly',
      () async {
    SharedPreferences.setMockInitialValues({
      'aureon_ignored_drops_v1': ['drop_1', 'drop_2'],
    });
    final state = AppState();
    await state.initialize(startBackgroundTasks: false);

    expect(state.ignoredDropCount, 2);
    await state.restoreIgnoredDrops();
    expect(state.ignoredDropCount, 0);

    await state.markPortalLinked('gog', true, cookies: {'gog-al': 'abc'});
    final count = await state.verifyAllPortalSessions();
    expect(count, 1);
    state.dispose();
  });

  test('AutoClaimScripts includes fast 404 skip and Prime/Luna claim logic', () {
    final js = AutoClaimScripts.evaluateClaimStepJs(
      dropId: 'prime_1',
      hintStore: StorePlatform.prime,
    );
    expect(js, contains('Offer unavailable, ended, or 404 in region'));
    expect(js, contains('luna.amazon.'));
    expect(js, contains('Collected on Prime Gaming / Amazon Luna'));
    expect(js, contains('primeClickedClaim'));
  });
}
