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
    games.addAll(await _scanSteamLocal());
    games.addAll(await _scanEpicLocal());
    return games;
  }

  static Future<List<LibraryGame>> _scanSteamLocal() async {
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

    // Probe common multi-drive Steam & SteamLibrary folders so nothing installed on secondary drives is missed.
    for (final drive in const ['C', 'D', 'E', 'F', 'G', 'H']) {
      for (final rel in const [
        r'Program Files (x86)\Steam\steamapps',
        r'Program Files\Steam\steamapps',
        r'Steam\steamapps',
        r'SteamLibrary\steamapps',
        r'Games\Steam\steamapps',
        r'Games\SteamLibrary\steamapps',
      ]) {
        libraryDirPaths.add('$drive:$rel');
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
            // Skip Steamworks Common Redistributables (228980)
            if (appId == '228980') continue;
            if (!seenAppIds.add(appId)) continue;
            seenNormalizedTitles.add(title.toLowerCase().trim());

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

            // Verify folder actually contains content (not an empty uninstalled stub).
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
    return results;
  }

  static Future<String?> _findSteamRoot() async {
    final candidates = <String>[
      r'C:\Program Files (x86)\Steam',
      r'C:\Program Files\Steam',
      r'D:\Steam',
      r'D:\Games\Steam',
      r'E:\Steam',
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
      if (await Directory(path).exists()) {
        return path;
      }
    }
    return null;
  }

  static Future<List<LibraryGame>> _scanEpicLocal() async {
    final results = <LibraryGame>[];
    final seen = <String>{};

    // 1. Standard Epic Manifest `.item` descriptors
    final manifestsDir = Directory(
      r'C:\ProgramData\Epic\EpicGamesLauncher\Data\Manifests',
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
    }

    // 2. Fallback Epic `LauncherInstalled.dat` (catches installed titles even when `.item` cache misses)
    final installedDat = File(
      r'C:\ProgramData\Epic\UnrealEngineLauncher\LauncherInstalled.dat',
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
          if (appName.isEmpty || installLoc.isEmpty || !seen.add(appName)) {
            continue;
          }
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

    return results;
  }
}
