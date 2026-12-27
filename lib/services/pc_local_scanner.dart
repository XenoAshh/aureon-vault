import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/game_models.dart';
import 'steam_service.dart';

/// Scans locally installed Steam & Epic Games on Windows PC (.exe) so every downloaded game appears cleanly.
class PcLocalScanner {
  PcLocalScanner._();

  static bool get isWindowsDesktop =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static Future<List<LibraryGame>> scanLocalInstalledGames({
    String? steamId64,
  }) async {
    if (!isWindowsDesktop) return [];
    final games = <LibraryGame>[];
    games.addAll(await _scanSteamLocal(ownerSteamId64: steamId64));
    games.addAll(await _scanEpicLocal());
    return games;
  }

  static Future<List<LibraryGame>> _scanSteamLocal({
    String? ownerSteamId64,
  }) async {
    final results = <LibraryGame>[];
    final steamRoot = await _findSteamRoot();
    if (steamRoot == null) return results;

    final libraryDirs = <Directory>[
      Directory('$steamRoot${Platform.pathSeparator}steamapps'),
    ];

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
            libraryDirs.add(
              Directory('$rawPath${Platform.pathSeparator}steamapps'),
            );
          }
        }
      } catch (_) {}
    }

    final seenAppIds = <String>{};
    for (final dir in libraryDirs) {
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
            final lastOwner =
                RegExp(r'"LastOwner"\s+"(\d+)"').firstMatch(acf)?.group(1);
            if (appId == null || title == null || title.isEmpty) continue;
            // Skip Steamworks Common Redistributables (228980)
            if (appId == '228980') continue;
            // Skip Steam Family shared local manifests owned by another user when linked SteamID64 is known
            if (ownerSteamId64 != null &&
                ownerSteamId64.isNotEmpty &&
                lastOwner != null &&
                lastOwner.isNotEmpty &&
                lastOwner != '0' &&
                lastOwner != ownerSteamId64) {
              continue;
            }
            if (!seenAppIds.add(appId)) continue;

            final g = SteamService.buildSteamLibraryGame(
              appId: appId,
              title: title,
              installedOnPc: true,
              launchUri: 'steam://rungameid/$appId',
            );
            results.add(g);
          } catch (_) {}
        }
      } catch (_) {}
    }
    return results;
  }

  static Future<String?> _findSteamRoot() async {
    final candidates = <String>[
      r'C:\Program Files (x86)\Steam',
      r'C:\Program Files\Steam',
      r'D:\Steam',
      r'D:\Games\Steam',
    ];
    try {
      final reg = await Process.run('reg', [
        'query',
        r'HKCU\Software\Valve\Steam',
        '/v',
        'SteamPath',
      ]);
      if (reg.exitCode == 0) {
        final match =
            RegExp(r'SteamPath\s+REG_SZ\s+(.+)').firstMatch(reg.stdout.toString());
        if (match != null) {
          final p = match.group(1)!.trim().replaceAll('/', r'\');
          candidates.insert(0, p);
        }
      }
    } catch (_) {}

    for (final path in candidates) {
      if (await Directory(path).exists()) {
        return path;
      }
    }
    return null;
  }

  static Future<List<LibraryGame>> _scanEpicLocal() async {
    final results = <LibraryGame>[];
    final manifestsDir = Directory(
      r'C:\ProgramData\Epic\EpicGamesLauncher\Data\Manifests',
    );
    if (!await manifestsDir.exists()) return results;

    final seen = <String>{};
    try {
      await for (final ent in manifestsDir.list()) {
        if (ent is! File || !ent.path.toLowerCase().endsWith('.item')) continue;
        try {
          final raw = await ent.readAsString();
          final json = jsonDecode(raw) as Map<String, dynamic>;
          final title = json['DisplayName']?.toString().trim() ?? '';
          final appName = json['AppName']?.toString() ?? '';
          final ns = json['CatalogNamespace']?.toString() ?? '';
          final catId = json['CatalogItemId']?.toString() ?? '';
          if (title.isEmpty || appName.isEmpty) continue;
          if (!seen.add(appName)) continue;

          final launchUri = (ns.isNotEmpty && catId.isNotEmpty)
              ? 'com.epicgames.launcher://apps/$ns%3A$catId%3A$appName?action=launch&silent=true'
              : 'com.epicgames.launcher://apps/$appName?action=launch&silent=true';

          results.add(
            LibraryGame(
              id: 'epic_${catId.isNotEmpty ? catId : appName}',
              title: title,
              store: StorePlatform.epic,
              epicNamespace: ns,
              epicCatalogId: catId,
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
    return results;
  }
}
