import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/game_models.dart';
import '../services/app_state.dart';
import '../services/epic_service.dart';
import '../services/native_sentinel_bridge.dart';
import '../services/steam_service.dart';
import '../theme/aureon_theme.dart';
import '../widgets/glossy_ui.dart';

enum WebViewFlowMode {
  steamLogin,
  epicLogin,
  portalLogin,
  guidedClaim,
}

class AccountWebViewScreen extends StatefulWidget {
  final WebViewFlowMode mode;
  final AppState appState;
  final FreeDropItem? dropToClaim;
  final ClaimPortalSite? portalSite;
  final bool openGiveawaysFirst;

  const AccountWebViewScreen({
    super.key,
    required this.mode,
    required this.appState,
    this.dropToClaim,
    this.portalSite,
    this.openGiveawaysFirst = true,
  });

  @override
  State<AccountWebViewScreen> createState() => _AccountWebViewScreenState();
}

class _AccountWebViewScreenState extends State<AccountWebViewScreen> {
  final NativeSentinelBridge _bridge = NativeSentinelBridge();
  WebViewController? _controller;
  double _progress = 0.0;
  String _currentUrl = '';
  String _statusLabel = 'Initializing secure portal...';
  bool _extracting = false;
  bool _completed = false;
  bool _sawAuthGate = false;

  bool get _supportsWebView =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  String get _initialUrl {
    switch (widget.mode) {
      case WebViewFlowMode.steamLogin:
        if (widget.openGiveawaysFirst && widget.appState.hasSteamCookies) {
          return 'https://steamcommunity.com/my/games/?tab=all';
        }
        return 'https://store.steampowered.com/login/';
      case WebViewFlowMode.epicLogin:
        if (widget.openGiveawaysFirst && widget.appState.hasEpicSession) {
          return 'https://www.epicgames.com/account/personal';
        }
        return 'https://www.epicgames.com/id/login?lang=en-US&redirectUrl=https%3A%2F%2Fwww.epicgames.com%2Faccount%2Fpersonal';
      case WebViewFlowMode.portalLogin:
        final site = widget.portalSite;
        if (site == null) return 'https://www.gog.com/en/account';
        if (widget.openGiveawaysFirst &&
            widget.appState.isPortalLinked(site.id)) {
          return site.giveawaysUrl;
        }
        return site.loginUrl;
      case WebViewFlowMode.guidedClaim:
        return widget.dropToClaim?.claimUrl ??
            'https://store.epicgames.com/en-US/free-games';
    }
  }

  String get _title {
    switch (widget.mode) {
      case WebViewFlowMode.steamLogin:
        return 'Steam Sign-In';
      case WebViewFlowMode.epicLogin:
        return 'Epic Games Sign-In';
      case WebViewFlowMode.portalLogin:
        return widget.portalSite?.name ?? 'Website Sign-In';
      case WebViewFlowMode.guidedClaim:
        return widget.dropToClaim?.title ?? 'Claim Drop';
    }
  }

  @override
  void initState() {
    super.initState();
    if (_supportsWebView) {
      unawaited(_restoreAndInitWebView());
    }
  }

  ClaimPortalSite? get _activePortalSite {
    if (widget.portalSite != null) return widget.portalSite;
    if (widget.mode == WebViewFlowMode.steamLogin) {
      return ClaimPortalSite.byId('steam');
    }
    if (widget.mode == WebViewFlowMode.epicLogin) {
      return ClaimPortalSite.byId('epic');
    }
    if (widget.mode == WebViewFlowMode.guidedClaim &&
        widget.dropToClaim != null) {
      final lower = widget.dropToClaim!.claimUrl.toLowerCase();
      for (final p in ClaimPortalSite.allPortals) {
        final host = Uri.tryParse(p.domainCheck)?.host ?? '';
        if (host.isNotEmpty && lower.contains(host.replaceFirst('www.', ''))) {
          return p;
        }
      }
    }
    return null;
  }

  Future<void> _restoreAndInitWebView() async {
    final site = _activePortalSite;
    if (site != null) {
      await widget.appState.restoreCookiesForPortal(site);
    }
    if (!mounted) return;
    _initWebView();
    setState(() {});
  }

  void _initWebView() {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AureonColors.obsidianDeep)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p / 100.0);
          },
          onPageStarted: (url) {
            if (_isAuthGateUrl(url)) {
              _sawAuthGate = true;
            }
            if (mounted) {
              setState(() {
                _currentUrl = url;
                _statusLabel = _friendlyStatusForUrl(url);
              });
            }
          },
          onPageFinished: (url) async {
            if (!mounted) return;
            setState(() => _currentUrl = url);
            await _handlePageFinished(url);
          },
        ),
      )
      ..loadRequest(Uri.parse(_initialUrl));
    _controller = controller;
  }

  static bool _isAuthGateUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('/login') ||
        lower.contains('/signin') ||
        lower.contains('/sign-in') ||
        lower.contains('/register') ||
        lower.contains('ap/signin') ||
        lower.contains('/id/login') ||
        lower.contains('login.gog.com');
  }

  String _friendlyStatusForUrl(String url) {
    if (widget.mode == WebViewFlowMode.steamLogin) {
      if (url.contains('/login')) return 'Sign in with Steam or QR Code';
      if (url.contains('/games')) return 'Reading your Steam Library...';
      return 'Connected — preparing library sync';
    }
    if (widget.mode == WebViewFlowMode.epicLogin) {
      if (url.contains('/id/login')) return 'Sign in to Epic Games';
      if (url.contains('/account')) return 'Authenticated — extracting library...';
      return 'Epic portal ready';
    }
    if (widget.mode == WebViewFlowMode.portalLogin) {
      final site = widget.portalSite;
      if (site != null && widget.appState.isPortalLinked(site.id)) {
        return '${site.name} signed in ✓ — session saved';
      }
      return 'Sign in or register, then tap Save Session';
    }
    return 'Tap Get / Add to Account below, then Mark Claimed';
  }

  Future<void> _handlePageFinished(String url) async {
    if (_extracting || _completed) return;
    unawaited(_bridge.flushWebViewCookies());

    if (widget.mode == WebViewFlowMode.steamLogin) {
      final steamSite = ClaimPortalSite.byId('steam')!;
      final storeCookies =
          await _bridge.getWebViewCookiesForUrls(steamSite.effectiveCookieUrls);
      final hasAuth =
          (storeCookies['steamLoginSecure']?.isNotEmpty ?? false) &&
              (storeCookies['sessionid']?.isNotEmpty ?? false);

      if (hasAuth && !url.contains('/login')) {
        if (url.contains('steamcommunity.com') && url.contains('/games')) {
          await _extractSteamLibraryAndFinish();
        } else if ((url.contains('store.steampowered.com') ||
                url.contains('steamcommunity.com')) &&
            !url.contains('/login')) {
          setState(() => _statusLabel = 'Syncing owned Steam games...');
          await _controller?.loadRequest(
            Uri.parse('https://steamcommunity.com/my/games/?tab=all'),
          );
        }
      }
    } else if (widget.mode == WebViewFlowMode.epicLogin) {
      if (url.contains('epicgames.com/account') && !url.contains('/id/login')) {
        await Future.delayed(const Duration(milliseconds: 900));
        await _extractEpicLibraryAndFinish();
      }
    } else if (widget.mode == WebViewFlowMode.portalLogin &&
        widget.portalSite != null) {
      final site = widget.portalSite!;
      final cookies =
          await _bridge.getWebViewCookiesForUrls(site.effectiveCookieUrls);
      final authenticated =
          AppState.looksLikeAuthenticatedCookies(site.id, cookies) ||
              (_sawAuthGate && !_isAuthGateUrl(url) && cookies.isNotEmpty);
      if (authenticated) {
        await widget.appState.markPortalLinked(site.id, true, cookies: cookies);
        if (mounted) {
          setState(() {
            _statusLabel = '${site.name} signed in ✓ — session kept saved';
          });
        }
      }
    }
  }

  Future<void> _extractSteamLibraryAndFinish() async {
    if (_extracting || _controller == null) return;
    setState(() {
      _extracting = true;
      _statusLabel = 'Importing Steam Library & Session...';
    });

    try {
      final storeCookies =
          await _bridge.getWebViewCookies('https://store.steampowered.com');
      final commCookies =
          await _bridge.getWebViewCookies('https://steamcommunity.com');
      final mergedCookies = {...commCookies, ...storeCookies};

      final jsResult = await _controller!.runJavaScriptReturningResult('''
        (function() {
          try {
            var games = [];
            var seen = {};
            var anchors = document.querySelectorAll('a[href*="/app/"]');
            for (var i = 0; i < anchors.length; i++) {
              var a = anchors[i];
              var m = a.href.match(/\\/app\\/(\\d+)/);
              if (!m) continue;
              var appId = m[1];
              if (seen[appId]) continue;
              var txt = (a.innerText || a.textContent || '').trim();
              if (!txt || txt.length < 2 || txt.toLowerCase().includes('store page')) continue;
              seen[appId] = true;
              games.push({ appid: appId, name: txt.split('\\n')[0].trim(), playtime: 0 });
            }
            var personaEl = document.querySelector('.actual_persona_name, .profile_small_header_name a');
            var avatarEl = document.querySelector('.profile_small_header_avatar img, .playerAvatar img');
            return JSON.stringify({
              name: personaEl ? personaEl.innerText.trim() : '',
              avatar: avatarEl ? avatarEl.src : '',
              games: games
            });
          } catch (e) {
            return JSON.stringify({ error: e.toString(), games: [] });
          }
        })();
      ''');

      final parsed = _decodeJsJson(jsResult.toString());
      final rawGames = (parsed['games'] as List<dynamic>?) ?? [];
      final extractedGames = rawGames
          .whereType<Map<String, dynamic>>()
          .map((g) => SteamService.buildSteamLibraryGame(
                appId: g['appid'].toString(),
                title: g['name'].toString(),
                playtimeMinutes: (g['playtime'] as num?)?.toInt() ?? 0,
              ))
          .toList();

      final ownedAppIds = <String>[];
      try {
        await _controller!.loadRequest(
          Uri.parse('https://store.steampowered.com/dynamicstore/userdata/'),
        );
        await Future.delayed(const Duration(milliseconds: 900));
        final dynRaw = await _controller!.runJavaScriptReturningResult(
            'document.body ? document.body.innerText : "{}"');
        final dynMap = _decodeJsJson(dynRaw.toString());
        final apps = dynMap['rgOwnedApps'] as List<dynamic>? ?? [];
        for (final id in apps) {
          ownedAppIds.add(id.toString());
        }
      } catch (_) {}

      final refreshedStoreCookies =
          await _bridge.getWebViewCookies('https://store.steampowered.com');
      final finalCookies = {...mergedCookies, ...refreshedStoreCookies};

      await widget.appState.completeSteamWebViewAuth(
        cookies: finalCookies,
        extractedGames: extractedGames,
        ownedAppIdsFromDynamicStore: ownedAppIds,
        detectedName: parsed['name']?.toString(),
        detectedAvatar: parsed['avatar']?.toString(),
      );

      _completed = true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Steam connected! Synced ${widget.appState.steamAccount.gameCount} games.',
            ),
          ),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _extracting = false;
          _statusLabel = 'Tap Sync Now once signed in ($e)';
        });
      }
    }
  }

  Future<void> _extractEpicLibraryAndFinish() async {
    if (_extracting || _controller == null) return;
    setState(() {
      _extracting = true;
      _statusLabel = 'Importing Epic Games Library...';
    });

    try {
      final epicCookies =
          await _bridge.getWebViewCookies('https://www.epicgames.com');
      final storeCookies =
          await _bridge.getWebViewCookies('https://store.epicgames.com');
      final mergedCookies = {...epicCookies, ...storeCookies};

      final syncJs = await _controller!.runJavaScriptReturningResult('''
        (function() {
          try {
            var accName = '';
            var accId = '';
            try {
              var x1 = new XMLHttpRequest();
              x1.open('GET', 'https://www.epicgames.com/account/v2/ajaxGetAccountInfo', false);
              x1.withCredentials = true;
              x1.send(null);
              if (x1.status === 200) {
                var a = JSON.parse(x1.responseText);
                accName = a.displayName || a.name || '';
                accId = a.accountId || a.id || '';
              }
            } catch (_) {}

            var items = [];
            for (var page = 0; page < 4; page++) {
              try {
                var x2 = new XMLHttpRequest();
                x2.open('GET', 'https://www.epicgames.com/account/v2/payment/ajaxGetOrderHistory?page=' + page + '&count=50&locale=en-US', false);
                x2.withCredentials = true;
                x2.send(null);
                if (x2.status !== 200) break;
                var d = JSON.parse(x2.responseText);
                var orders = d.orders || [];
                if (!orders.length) break;
                for (var i = 0; i < orders.length; i++) {
                  var oItems = orders[i].items || [];
                  for (var j = 0; j < oItems.length; j++) {
                    var it = oItems[j];
                    items.push({
                      title: it.description || '',
                      namespace: it.namespace || '',
                      offerId: it.offerId || '',
                      id: it.offerId || it.description || ''
                    });
                  }
                }
                if (orders.length < 50) break;
              } catch (_) { break; }
            }
            return JSON.stringify({ displayName: accName, accountId: accId, items: items });
          } catch (e) {
            return JSON.stringify({ error: e.toString(), items: [] });
          }
        })();
      ''');

      final parsed = _decodeJsJson(syncJs.toString());
      final rawItems = (parsed['items'] as List<dynamic>?) ?? [];
      final extractedGames = EpicService.parseEpicLibraryPayload(rawItems);

      await widget.appState.completeEpicWebViewAuth(
        cookies: mergedCookies,
        extractedGames: extractedGames,
        displayName: parsed['displayName']?.toString(),
        accountId: parsed['accountId']?.toString(),
      );

      _completed = true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Epic Games connected! Synced ${widget.appState.epicAccount.gameCount} titles.',
            ),
          ),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _extracting = false;
          _statusLabel = 'Tap Sync Now once signed in ($e)';
        });
      }
    }
  }

  Map<String, dynamic> _decodeJsJson(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('"') && cleaned.endsWith('"')) {
      try {
        cleaned = jsonDecode(cleaned) as String;
      } catch (_) {}
    }
    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return {};
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          unawaited(_bridge.flushWebViewCookies());
        }
      },
      child: Scaffold(
        body: GlossyObsidianBackdrop(
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () async {
                          final nav = Navigator.of(context);
                          await _bridge.flushWebViewCookies();
                          if (mounted) nav.pop(false);
                        },
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AureonColors.obsidianElevated,
                            border: Border.all(color: AureonColors.borderSubtle),
                          ),
                          child: const Icon(Icons.close_rounded,
                              size: 18, color: AureonColors.ivoryText),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Outfit',
                                fontSize: 18,
                                color: AureonColors.champagne,
                              ),
                            ),
                            Text(
                              _statusLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'PlusJakartaSans',
                                fontSize: 11.5,
                                color: AureonColors.warmGrey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_supportsWebView &&
                          (widget.mode == WebViewFlowMode.steamLogin ||
                              widget.mode == WebViewFlowMode.epicLogin))
                        GlossyFilterPill(
                          label: _extracting ? 'Syncing...' : 'Sync Now',
                          selected: true,
                          onTap: () {
                            if (_extracting) return;
                            if (widget.mode == WebViewFlowMode.steamLogin) {
                              _extractSteamLibraryAndFinish();
                            } else {
                              _extractEpicLibraryAndFinish();
                            }
                          },
                        ),
                      if (widget.mode == WebViewFlowMode.portalLogin &&
                          widget.portalSite != null) ...[
                        if (widget.appState.isPortalLinked(widget.portalSite!.id))
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: GestureDetector(
                              onTap: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                final nav = Navigator.of(context);
                                await widget.appState.markPortalLinked(
                                    widget.portalSite!.id, false);
                                if (mounted) {
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Signed out of ${widget.portalSite!.name}.',
                                      ),
                                    ),
                                  );
                                  nav.pop(false);
                                }
                              },
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AureonColors.obsidianElevated,
                                  border: Border.all(
                                      color: AureonColors.coralAlert
                                          .withValues(alpha: 0.45)),
                                ),
                                child: const Icon(
                                  Icons.logout_rounded,
                                  size: 15,
                                  color: AureonColors.coralAlert,
                                ),
                              ),
                            ),
                          ),
                        GlossyFilterPill(
                          label: 'Save Session',
                          selected: true,
                          icon: Icons.check_rounded,
                          onTap: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final nav = Navigator.of(context);
                            final site = widget.portalSite!;
                            final cookies =
                                await _bridge.getWebViewCookiesForUrls(
                                    site.effectiveCookieUrls);
                            await _bridge.flushWebViewCookies();
                            await widget.appState.markPortalLinked(
                              site.id,
                              true,
                              cookies: cookies,
                            );
                            if (mounted) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    '${site.name} session saved ✓',
                                  ),
                                ),
                              );
                              nav.pop(true);
                            }
                          },
                        ),
                      ],
                      if (widget.mode == WebViewFlowMode.guidedClaim &&
                          widget.dropToClaim != null)
                        GlossyFilterPill(
                          label: 'Mark Claimed',
                          selected: true,
                          onTap: () async {
                            await _bridge.flushWebViewCookies();
                            await widget.appState
                                .markEpicDropManuallyClaimed(widget.dropToClaim!);
                            if (context.mounted) {
                              Navigator.of(context).pop(true);
                            }
                          },
                        ),
                    ],
                  ),
                ),
              if (_progress > 0 && _progress < 1)
                LinearProgressIndicator(
                  value: _progress,
                  minHeight: 2,
                  backgroundColor: Colors.transparent,
                  color: AureonColors.champagne,
                ),
              Expanded(
                child: _supportsWebView && _controller != null
                    ? ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(24)),
                        child: WebViewWidget(controller: _controller!),
                      )
                    : _DesktopWebFallback(
                        url: _initialUrl,
                        mode: widget.mode,
                        onMarkDone: () async {
                          if (widget.mode == WebViewFlowMode.portalLogin &&
                              widget.portalSite != null) {
                            await widget.appState
                                .markPortalLinked(widget.portalSite!.id, true);
                          } else if (widget.mode == WebViewFlowMode.guidedClaim &&
                              widget.dropToClaim != null) {
                            await widget.appState
                                .markEpicDropManuallyClaimed(widget.dropToClaim!);
                          }
                          if (context.mounted) Navigator.of(context).pop(true);
                        },
                      ),
              ),
              if (_currentUrl.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  color: AureonColors.obsidianDeep,
                  child: Text(
                    _currentUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontSize: 10.5,
                      color: AureonColors.mutedSlate,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}

class _DesktopWebFallback extends StatelessWidget {
  final String url;
  final WebViewFlowMode mode;
  final VoidCallback onMarkDone;

  const _DesktopWebFallback({
    required this.url,
    required this.mode,
    required this.onMarkDone,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GlossyGlassCard(
          padding: const EdgeInsets.all(24),
          highlight: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.open_in_browser_rounded,
                  size: 40, color: AureonColors.champagne),
              const SizedBox(height: 16),
              const Text(
                'PC Browser Portal',
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 22,
                  color: AureonColors.champagne,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Open the website in your PC browser to sign in or claim the free game, then tap Save.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AureonColors.warmGrey, fontSize: 13),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  GlossyFilterPill(
                    label: 'Open in Browser',
                    selected: true,
                    onTap: () => launchUrl(Uri.parse(url),
                        mode: LaunchMode.externalApplication),
                  ),
                  GlossyFilterPill(
                    label: 'Done / Save',
                    selected: false,
                    onTap: onMarkDone,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
