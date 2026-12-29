import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/game_models.dart';
import 'content_filter_service.dart';
import 'steam_service.dart';

/// Scans locally installed Steam & Epic Games on Windows PC (.exe) so every downloaded
/// and locally cached library title appears cleanly.
class PcLocalScanner {
  PcLocalScanner._();

  static bool get isWindowsDesktop =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static Future<List<LibraryGame>> scanLocalInstalledGames({
    String? steamId64,
  }) async {
    if (!isWindowsDesktop) return [];
    final games = <LibraryGame>[];
    games.addAll(await scanSteamLocalGames());
    games.addAll(await scanEpicDesktopGames());
    return games;
  }

  /// Detects Steam users currently signed into the local Windows Steam client via `loginusers.vdf`
  /// and active Windows Registry `ActiveUser`.
  static Future<List<({String steamId64, String personaName, bool mostRecent})>>
      detectLoggedInSteamUsers() async {
    if (!isWindowsDesktop) return const [];
    final steamRoot = await _findSteamRoot();
    if (steamRoot == null) return const [];

    String? activeId32;
    try {
      final reg = await Process.run(
        'reg',
        ['query', r'HKCU\Software\Valve\Steam\ActiveProcess', '/v', 'ActiveUser'],
      );
      if (reg.exitCode == 0) {
        final hexMatch = RegExp(r'0x([0-9a-fA-F]+)').firstMatch(reg.stdout.toString());
        if (hexMatch != null) {
          final parsed = int.tryParse(hexMatch.group(1)!, radix: 16);
          if (parsed != null && parsed > 0) {
            activeId32 = parsed.toString();
          }
        }
      }
    } catch (_) {}

    final vdfFile = File(
      '$steamRoot${Platform.pathSeparator}config${Platform.pathSeparator}loginusers.vdf',
    );
    if (!await vdfFile.exists()) return const [];
    try {
      final content = await vdfFile.readAsString();
      return parseSteamLoginUsersVdf(content, activeAccountId32: activeId32);
    } catch (_) {
      return const [];
    }
  }

  /// Parses Steam `config/loginusers.vdf` into sorted `(steamId64, personaName, mostRecent)` entries.
  static List<({String steamId64, String personaName, bool mostRecent})>
      parseSteamLoginUsersVdf(
    String vdfContent, {
    String? activeAccountId32,
  }) {
    if (vdfContent.trim().isEmpty) return const [];
    String? activeId64;
    final parsed32 = int.tryParse(activeAccountId32 ?? '');
    if (parsed32 != null && parsed32 > 0) {
      activeId64 = (76561197960265728 + parsed32).toString();
    }

    final results = <({String steamId64, String personaName, bool mostRecent})>[];
    final userBlockRe = RegExp(r'"(7656\d{13})"\s*\{([\s\S]*?)\}');
    for (final m in userBlockRe.allMatches(vdfContent)) {
      final id64 = m.group(1) ?? '';
      final body = m.group(2) ?? '';
      if (id64.isEmpty) continue;
      final persona =
          RegExp(r'"PersonaName"\s+"([^"]*)"').firstMatch(body)?.group(1)?.trim() ??
              RegExp(r'"AccountName"\s+"([^"]*)"').firstMatch(body)?.group(1)?.trim() ??
              'Steam User';
      final recentFlag =
          RegExp(r'"MostRecent"\s+"(\d+)"').firstMatch(body)?.group(1) == '1';
      final isActive = activeId64 != null && id64 == activeId64;
      results.add((
        steamId64: id64,
        personaName: persona.isNotEmpty ? persona : 'Steam User',
        mostRecent: isActive || recentFlag,
      ));
    }

    results.sort((a, b) {
      if (a.mostRecent != b.mostRecent) return a.mostRecent ? -1 : 1;
      return 0;
    });
    return results;
  }

  static Future<List<LibraryGame>> scanSteamLocalGames() async {
    final results = <LibraryGame>[];
    final steamRoot = await _findSteamRoot();

    final libraryDirPaths = <String>{};
    if (steamRoot != null) {
      libraryDirPaths.add('$steamRoot${Platform.pathSeparator}steamapps');
      final vdfFile = File(
        '$steamRoot${Platform.pathSeparator}steamapps${Platform.pathSeparator}libraryfolders.vdf',
      );
      if (await vdfFile.exists()) {
        try {
          final content = await vdfFile.readAsString();
          final pathMatches = RegExp(r'"path"\s+"([^"]+)"').allMatches(content);
          for (final m in pathMatches) {
            final rawPath = m.group(1)?.replaceAll(r'\\', r'\') ?? '';
            if (rawPath.isNotEmpty) {
              libraryDirPaths.add('$rawPath${Platform.pathSeparator}steamapps');
            }
          }
          // Legacy numeric VDF keys ("1" "D:\\SteamLibrary")
          final legacyMatches =
              RegExp(r'"\d+"\s+"([A-Za-z]:[^"]+)"').allMatches(content);
          for (final m in legacyMatches) {
            final rawPath = m.group(1)?.replaceAll(r'\\', r'\') ?? '';
            if (rawPath.isNotEmpty) {
              libraryDirPaths.add('$rawPath${Platform.pathSeparator}steamapps');
            }
          }
        } catch (_) {}
      }
    }

    final envPf86 = Platform.environment['PROGRAMFILES(X86)'];
    final envPf = Platform.environment['PROGRAMFILES'];
    if (envPf86 != null && envPf86.isNotEmpty) {
      libraryDirPaths.add('$envPf86\\Steam\\steamapps');
    }
    if (envPf != null && envPf.isNotEmpty) {
      libraryDirPaths.add('$envPf\\Steam\\steamapps');
    }

    // Probe all mounted Windows drives so SteamLibrary folders on secondary drives are never missed.
    for (final drive in const [
      'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', 'S', 'X', 'Z',
    ]) {
      try {
        if (!await Directory('$drive:\\').exists()) continue;
      } catch (_) {
        continue;
      }
      for (final rel in const [
        r'Program Files (x86)\Steam\steamapps',
        r'Program Files\Steam\steamapps',
        r'Steam\steamapps',
        r'SteamLibrary\steamapps',
        r'Games\Steam\steamapps',
        r'Games\SteamLibrary\steamapps',
      ]) {
        libraryDirPaths.add('$drive:\\$rel');
      }
    }

    final seenAppIds = <String>{};
    final seenNormalizedTitles = <String>{};

    for (final dirPath in libraryDirPaths) {
      final dir = Directory(dirPath);
      if (!await dir.exists()) continue;
      try {
        await for (final ent in dir.list()) {
          if (ent is! File) continue;
          final name = ent.uri.pathSegments.last;
          if (!name.startsWith('appmanifest_') || !name.endsWith('.acf')) {
            continue;
          }
          try {
            final acf = await ent.readAsString();
            final appId = RegExp(r'"appid"\s+"(\d+)"').firstMatch(acf)?.group(1);
            final title = RegExp(r'"name"\s+"([^"]+)"').firstMatch(acf)?.group(1);
            if (appId == null || title == null || title.isEmpty) continue;
            if (appId == '228980') continue;
            if (ContentFilterService.isSuspiciousOfferTitle(title)) continue;
            if (!seenAppIds.add(appId)) continue;
            seenNormalizedTitles.add(title.toLowerCase().trim());

            results.add(
              SteamService.buildSteamLibraryGame(
                appId: appId,
                title: title,
                installedOnPc: true,
                launchUri: 'steam://rungameid/$appId',
              ),
            );
          } catch (_) {}
        }
      } catch (_) {}

      // Folder fallback: scan `steamapps/common/*` if an installed PC game lacks a healthy .acf manifest.
      final commonDir = Directory('$dirPath${Platform.pathSeparator}common');
      if (await commonDir.exists()) {
        try {
          await for (final sub in commonDir.list()) {
            if (sub is! Directory) continue;
            final folderName = sub.uri.pathSegments
                .where((s) => s.isNotEmpty)
                .lastOrNull ?? '';
            if (folderName.isEmpty) continue;
            final lower = folderName.toLowerCase();
            if (lower.contains('steamworks') ||
                lower.contains('steam controller') ||
                lower.startsWith('proton') ||
                lower.contains('redistributables') ||
                lower == 'steamvr') {
              continue;
            }
            if (seenNormalizedTitles.contains(lower)) continue;

            bool hasFiles = false;
            try {
              await for (final item in sub.list()) {
                if (item is File || item is Directory) {
                  hasFiles = true;
                  break;
                }
              }
            } catch (_) {}
            if (!hasFiles) continue;

            seenNormalizedTitles.add(lower);
            results.add(
              LibraryGame(
                id: 'steam_folder_${lower.hashCode}',
                title: folderName,
                store: StorePlatform.steam,
                imageUrl: '',
                headerUrl: '',
                subtitle: 'Installed on PC (Folder)',
                genres: const ['Steam PC', 'Installed'],
                storeUrl:
                    'https://store.steampowered.com/search/?term=${Uri.encodeQueryComponent(folderName)}',
                installedOnPc: true,
                launchUri: 'steam://open/games',
              ),
            );
          }
        } catch (_) {}
      }
    }

    // Registry Uninstall fallback (`Steam App <id>`) catches Steam titles installed via non-standard paths
    for (final regPath in const [
      r'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
      r'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
      r'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
    ]) {
      try {
        final keysProc = await Process.run('reg', ['query', regPath]);
        if (keysProc.exitCode != 0) continue;
        final lines = keysProc.stdout.toString().split(RegExp(r'\r?\n'));
        for (final line in lines) {
          final m = RegExp(r'\\Steam App (\d+)$').firstMatch(line.trim());
          if (m == null) continue;
          final appId = m.group(1)!;
          if (appId == '228980' || seenAppIds.contains(appId)) continue;
          final detail =
              await Process.run('reg', ['query', line.trim(), '/v', 'DisplayName']);
          if (detail.exitCode != 0) continue;
          final nameMatch = RegExp(r'DisplayName\s+REG_SZ\s+(.+)')
              .firstMatch(detail.stdout.toString());
          final title = nameMatch?.group(1)?.trim() ?? '';
          if (title.isEmpty || ContentFilterService.isSuspiciousOfferTitle(title)) {
            continue;
          }
          if (!seenAppIds.add(appId)) continue;
          seenNormalizedTitles.add(title.toLowerCase());
          results.add(
            SteamService.buildSteamLibraryGame(
              appId: appId,
              title: title,
              installedOnPc: true,
              launchUri: 'steam://rungameid/$appId',
            ),
          );
        }
      } catch (_) {}
    }

    return results;
  }

  static Future<String?> _findSteamRoot() async {
    final envPf86 = Platform.environment['PROGRAMFILES(X86)'];
    final envPf = Platform.environment['PROGRAMFILES'];
    final candidates = <String>[
      if (envPf86 != null && envPf86.isNotEmpty) '$envPf86\\Steam',
      if (envPf != null && envPf.isNotEmpty) '$envPf\\Steam',
      r'C:\Program Files (x86)\Steam',
      r'C:\Program Files\Steam',
      r'D:\Steam',
      r'D:\Games\Steam',
      r'E:\Steam',
      r'F:\Steam',
    ];
    for (final regKey in const [
      r'HKCU\Software\Valve\Steam',
      r'HKLM\SOFTWARE\WOW6432Node\Valve\Steam',
    ]) {
      try {
        final valueName =
            regKey.startsWith('HKCU') ? 'SteamPath' : 'InstallPath';
        final reg = await Process.run('reg', ['query', regKey, '/v', valueName]);
        if (reg.exitCode == 0) {
          final match = RegExp('$valueName\\s+REG_SZ\\s+(.+)')
              .firstMatch(reg.stdout.toString());
          if (match != null) {
            final p = match.group(1)!.trim().replaceAll('/', r'\');
            candidates.insert(0, p);
          }
        }
      } catch (_) {}
    }

    for (final path in candidates) {
      try {
        if (await Directory(path).exists()) {
          return path;
        }
      } catch (_) {}
    }
    return null;
  }

  static Future<List<LibraryGame>> scanEpicDesktopGames() async {
    if (!isWindowsDesktop) return const [];
    final results = <LibraryGame>[];
    final seenAppNames = <String>{};
    final installedCatalogIds = <String>{};
    final installedAppNames = <String>{};

    final programData =
        Platform.environment['PROGRAMDATA'] ?? r'C:\ProgramData';

    // 1. Standard Epic Manifest `.item` descriptors
    final manifestsDir = Directory(
      '$programData\\Epic\\EpicGamesLauncher\\Data\\Manifests',
    );
    if (await manifestsDir.exists()) {
      try {
        await for (final ent in manifestsDir.list()) {
          if (ent is! File || !ent.path.toLowerCase().endsWith('.item')) {
            continue;
          }
          try {
            final raw = await ent.readAsString();
            final json = jsonDecode(raw) as Map<String, dynamic>;
            final title = json['DisplayName']?.toString().trim() ?? '';
            final appName = json['AppName']?.toString() ?? '';
            final ns = json['CatalogNamespace']?.toString() ?? '';
            final catId = json['CatalogItemId']?.toString() ?? '';
            if (title.isEmpty || appName.isEmpty) continue;
            if (!seenAppNames.add(appName)) continue;
            installedAppNames.add(appName);
            if (catId.isNotEmpty) installedCatalogIds.add(catId);

            final launchUri = (ns.isNotEmpty && catId.isNotEmpty)
                ? 'com.epicgames.launcher://apps/$ns%3A$catId%3A$appName?action=launch&silent=true'
                : 'com.epicgames.launcher://apps/$appName?action=launch&silent=true';

            results.add(
              LibraryGame(
                id: 'epic_${catId.isNotEmpty ? catId : appName}',
                title: title,
                store: StorePlatform.epic,
                epicNamespace: ns.isNotEmpty ? ns : null,
                epicCatalogId: catId.isNotEmpty ? catId : null,
                imageUrl: '',
                headerUrl: '',
                subtitle: 'Installed on PC',
                genres: const ['Epic Games', 'Installed'],
                storeUrl: 'https://store.epicgames.com/en-US/free-games',
                installedOnPc: true,
                launchUri: launchUri,
              ),
            );
          } catch (_) {}
        }
      } catch (_) {}
    }

    // 2. Fallback Epic `LauncherInstalled.dat`
    final installedDat = File(
      '$programData\\Epic\\UnrealEngineLauncher\\LauncherInstalled.dat',
    );
    if (await installedDat.exists()) {
      try {
        final raw = await installedDat.readAsString();
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final list = decoded['InstallationList'] as List<dynamic>? ?? [];
        for (final entry in list.whereType<Map<String, dynamic>>()) {
          final appName = entry['AppName']?.toString() ?? '';
          final installLoc = entry['InstallLocation']?.toString() ?? '';
          final ns = entry['NamespaceId']?.toString() ?? '';
          final catId = entry['ArtifactId']?.toString() ?? '';
          if (appName.isEmpty || installLoc.isEmpty) continue;
          installedAppNames.add(appName);
          if (catId.isNotEmpty) installedCatalogIds.add(catId);
          if (!seenAppNames.add(appName)) continue;

          final folderTitle = installLoc
              .split(RegExp(r'[/\\]'))
              .where((s) => s.isNotEmpty)
              .lastOrNull;
          final title = (folderTitle != null && folderTitle.isNotEmpty)
              ? folderTitle
              : appName;
          final launchUri = (ns.isNotEmpty)
              ? 'com.epicgames.launcher://apps/$ns%3A$catId%3A$appName?action=launch&silent=true'
              : 'com.epicgames.launcher://apps/$appName?action=launch&silent=true';
          results.add(
            LibraryGame(
              id: 'epic_${catId.isNotEmpty ? catId : appName}',
              title: title,
              store: StorePlatform.epic,
              epicNamespace: ns.isNotEmpty ? ns : null,
              epicCatalogId: catId.isNotEmpty ? catId : null,
              imageUrl: '',
              headerUrl: '',
              subtitle: 'Installed on PC',
              genres: const ['Epic Games', 'Installed'],
              storeUrl: 'https://store.epicgames.com/en-US/free-games',
              installedOnPc: true,
              launchUri: launchUri,
            ),
          );
        }
      } catch (_) {}
    }

    // 3. Epic Games Launcher owned catalog cache (`Catalog/catcache.bin`) — syncs ALL owned PC Epic titles
    final catCacheFile = File(
      '$programData\\Epic\\EpicGamesLauncher\\Data\\Catalog\\catcache.bin',
    );
    if (await catCacheFile.exists()) {
      try {
        final rawBase64 = await catCacheFile.readAsString();
        final cached = parseEpicCatCacheBase64(
          rawBase64,
          installedCatalogIds: installedCatalogIds,
          installedAppNames: installedAppNames,
        );
        final existingTitles = results.map((g) => g.title.toLowerCase()).toSet();
        final existingIds = results.map((g) => g.id).toSet();
        for (final g in cached) {
          if (existingIds.contains(g.id) ||
              existingTitles.contains(g.title.toLowerCase())) {
            continue;
          }
          existingIds.add(g.id);
          existingTitles.add(g.title.toLowerCase());
          results.add(g);
        }
      } catch (_) {}
    }

    return results;
  }

  /// Decodes Epic Games Launcher's Base64-encoded `catcache.bin` owned library catalog.
  static List<LibraryGame> parseEpicCatCacheBase64(
    String rawContent, {
    Set<String> installedCatalogIds = const {},
    Set<String> installedAppNames = const {},
  }) {
    final trimmed = rawContent.trim();
    if (trimmed.isEmpty) return const [];

    String jsonText = trimmed;
    if (!trimmed.startsWith('[') && !trimmed.startsWith('{')) {
      try {
        final bytes = base64Decode(trimmed.replaceAll(RegExp(r'\s+'), ''));
        jsonText = utf8.decode(bytes, allowMalformed: true);
      } catch (_) {
        return const [];
      }
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (_) {
      return const [];
    }

    final items = decoded is List<dynamic>
        ? decoded
        : (decoded is Map<String, dynamic>
            ? (decoded['elements'] as List<dynamic>? ??
                decoded['items'] as List<dynamic>? ??
                const [])
            : const <dynamic>[]);

    final games = <LibraryGame>[];
    final seenTitles = <String>{};

    for (final rawItem in items.whereType<Map<String, dynamic>>()) {
      if (rawItem['mainGameItem'] != null) continue;
      final title =
          (rawItem['title'] ?? rawItem['DisplayName'] ?? '').toString().trim();
      if (title.isEmpty || ContentFilterService.isPackOrDlc(title: title)) {
        continue;
      }
      if (ContentFilterService.isSuspiciousOfferTitle(title)) continue;

      final catList = (rawItem['categories'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map((c) => c['path']?.toString().toLowerCase() ?? '')
          .toList();
      final isEngineOrAsset = catList.any((p) =>
              p.startsWith('ue') ||
              p.startsWith('assets') ||
              p.startsWith('plugins')) &&
          !catList.any((p) => p == 'games' || p.startsWith('games/'));
      if (isEngineOrAsset) continue;

      final ns = rawItem['namespace']?.toString() ?? '';
      final catId =
          (rawItem['id'] ?? rawItem['catalogItemId'] ?? '').toString();
      var appName = rawItem['appName']?.toString() ?? '';
      var imageUrl = '';

      final releaseInfo = rawItem['releaseInfo'] as List<dynamic>? ?? [];
      for (final rel in releaseInfo.whereType<Map<String, dynamic>>()) {
        final app = rel['appId']?.toString() ?? '';
        if (app.isNotEmpty) {
          appName = app;
          break;
        }
      }

      final keyImages = rawItem['keyImages'] as List<dynamic>? ?? [];
      for (final img in keyImages.whereType<Map<String, dynamic>>()) {
        final type = img['type']?.toString() ?? '';
        final u = img['url']?.toString() ?? '';
        if (u.isEmpty) continue;
        if (type == 'DieselGameBoxTall' || type == 'OfferImageTall') {
          imageUrl = u;
          break;
        }
        if (imageUrl.isEmpty) imageUrl = u;
      }

      if (!seenTitles.add(title.toLowerCase())) continue;

      final installed = installedCatalogIds.contains(catId) ||
          (appName.isNotEmpty && installedAppNames.contains(appName));

      final launchUri = (ns.isNotEmpty && catId.isNotEmpty && appName.isNotEmpty)
          ? 'com.epicgames.launcher://apps/$ns%3A$catId%3A$appName?action=launch&silent=true'
          : (appName.isNotEmpty
              ? 'com.epicgames.launcher://apps/$appName?action=launch&silent=true'
              : null);

      games.add(
        LibraryGame(
          id: 'epic_${catId.isNotEmpty ? catId : title.toLowerCase().hashCode}',
          title: title,
          store: StorePlatform.epic,
          epicNamespace: ns.isNotEmpty ? ns : null,
          epicCatalogId: catId.isNotEmpty ? catId : null,
          imageUrl: imageUrl,
          headerUrl: imageUrl,
          subtitle: installed ? 'Installed on PC' : 'Epic Games Library',
          genres: installed
              ? const ['Epic Games', 'Installed']
              : const ['Epic Games'],
          storeUrl: 'https://store.epicgames.com/en-US/free-games',
          installedOnPc: installed,
          launchUri: launchUri,
        ),
      );
    }

    return games;
  }
}
