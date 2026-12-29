import 'dart:convert';

import 'package:aureon_vault/main.dart';
import 'package:aureon_vault/models/game_models.dart';
import 'package:aureon_vault/services/app_state.dart';
import 'package:aureon_vault/services/pc_local_scanner.dart';
import 'package:aureon_vault/services/steam_service.dart';
import 'package:aureon_vault/widgets/desktop_market_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('v1.9.2 Windows PC branding removal & PC sync pipeline', () {
    test('PcLocalScanner.parseSteamLoginUsersVdf prioritizes active account',
        () {
      const sampleVdf = '''
"users"
{
	"76561198012345678"
	{
		"AccountName"		"alpha_user"
		"PersonaName"		"Alpha"
		"MostRecent"		"0"
	}
	"76561198099999999"
	{
		"AccountName"		"beta_user"
		"PersonaName"		"Ashh"
		"MostRecent"		"1"
	}
}
''';
      final parsedDefault = PcLocalScanner.parseSteamLoginUsersVdf(sampleVdf);
      expect(parsedDefault.length, 2);
      expect(parsedDefault.first.steamId64, '76561198099999999');
      expect(parsedDefault.first.personaName, 'Ashh');
      expect(parsedDefault.first.mostRecent, isTrue);

      // Registry ActiveUser uses 32-bit account ID: 76561198012345678 - 76561197960265728 = 52079950
      final parsedActive = PcLocalScanner.parseSteamLoginUsersVdf(
        sampleVdf,
        activeAccountId32: '52079950',
      );
      expect(parsedActive.first.steamId64, '76561198012345678');
      expect(parsedActive.first.personaName, 'Alpha');
    });

    test('PcLocalScanner.parseEpicCatCacheBase64 decodes owned Epic titles',
        () {
      final rawCatalog = [
        {
          'id': 'cat_control',
          'namespace': 'ns_control',
          'title': 'Control',
          'categories': [
            {'path': 'games'}
          ],
          'releaseInfo': [
            {'appId': 'ControlApp'}
          ],
        },
        {
          'id': 'cat_dlc',
          'namespace': 'ns_control',
          'title': 'Control Season Pass DLC',
          'mainGameItem': {'id': 'cat_control'},
          'categories': [
            {'path': 'addons'}
          ],
        },
        {
          'id': 'cat_ue',
          'namespace': 'ue',
          'title': 'Unreal Engine Starter Content',
          'categories': [
            {'path': 'assets'}
          ],
        },
      ];
      final b64 = base64Encode(utf8.encode(jsonEncode(rawCatalog)));

      final games = PcLocalScanner.parseEpicCatCacheBase64(
        b64,
        installedCatalogIds: {'cat_control'},
      );
      expect(games.length, 1);
      expect(games.first.title, 'Control');
      expect(games.first.store, StorePlatform.epic);
      expect(games.first.installedOnPc, isTrue);
      expect(
        games.first.launchUri,
        'com.epicgames.launcher://apps/ns_control%3Acat_control%3AControlApp?action=launch&silent=true',
      );
    });

    test(
        'AppState.connectSteamManual syncs public Steam games without an API key',
        () async {
      SharedPreferences.setMockInitialValues({'aureon_perms_handled_v1': true});

      final mockSteam = SteamService(
        client: MockClient((req) async {
          final url = req.url.toString();
          if (url.contains('/profiles/76561198012345678/?xml=1')) {
            return http.Response(
              '<profile><steamID64>76561198012345678</steamID64><steamID><![CDATA[AshhPC]]></steamID><avatarFull><![CDATA[https://example.com/av.jpg]]></avatarFull></profile>',
              200,
            );
          }
          if (url.contains('/profiles/76561198012345678/games/?tab=all&xml=1')) {
            return http.Response(
              '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<gamesList>
  <steamID64>76561198012345678</steamID64>
  <games>
    <game>
      <appID>730</appID>
      <name><![CDATA[Counter-Strike 2]]></name>
      <hoursOnRecord>42.5</hoursOnRecord>
    </game>
    <game>
      <appID>570</appID>
      <name><![CDATA[Dota 2]]></name>
      <hoursOnRecord>10.0</hoursOnRecord>
    </game>
  </games>
</gamesList>''',
              200,
            );
          }
          return http.Response('', 404);
        }),
      );

      final state = AppState(steamService: mockSteam);
      await state.initialize(startBackgroundTasks: false);

      final err = await state.connectSteamManual(
        idOrVanityUrl: '76561198012345678',
      );
      expect(err, isNull);
      expect(state.steamAccount.isConnected, isTrue);
      expect(state.steamAccount.displayName, 'AshhPC');
      expect(state.steamAccount.gameCount, 2);
      expect(
        state.allLibraryGames.map((g) => g.title),
        containsAll(['Counter-Strike 2', 'Dota 2']),
      );

      state.dispose();
    });

    test('AppState.syncEpicPcOrJson imports Epic Order History JSON cleanly',
        () async {
      SharedPreferences.setMockInitialValues({'aureon_perms_handled_v1': true});

      final state = AppState();
      await state.initialize(startBackgroundTasks: false);

      final orderHistoryJson = jsonEncode({
        'orders': [
          {
            'orderId': 'ORD-1001',
            'items': [
              {
                'description': 'Alan Wake 2',
                'namespace': 'ns_aw2',
                'offerId': 'off_aw2',
              },
              {
                'description': 'Ghostrunner',
                'namespace': 'ns_gr',
                'offerId': 'off_gr',
              },
            ],
          },
        ],
      });

      final count = await state.syncEpicPcOrJson(
        rawOrderJsonOrCookie: orderHistoryJson,
        autoCheckPc: false,
      );
      expect(count, 2);
      expect(state.epicAccount.isConnected, isTrue);
      expect(state.epicAccount.gameCount, 2);
      expect(
        state.allLibraryGames.map((g) => g.title),
        containsAll(['Alan Wake 2', 'Ghostrunner']),
      );

      state.dispose();
    });

    testWidgets(
        'Windows PC shell removes top Aureon Vault branding and shows PC Launcher header',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      SharedPreferences.setMockInitialValues({'aureon_perms_handled_v1': true});
      final state = AppState();
      await state.initialize(startBackgroundTasks: false);

      await tester.pumpWidget(AureonVaultApp(overrideState: state));
      await tester.pump(const Duration(milliseconds: 250));

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.title, '');
      expect(find.text('Aureon Vault'), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              height: 760,
              child: DesktopRailSidebar(
                appState: state,
                selectedTab: 0,
                onSelectTab: (_) {},
                onOpenAccounts: () {},
                onQuickLookup: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('PC Launcher'), findsOneWidget);
      expect(find.text('INR ₹ • UNIFIED VAULT'), findsOneWidget);
      expect(find.text('Aureon Vault'), findsNothing);

      state.dispose();
    });
  });
}
