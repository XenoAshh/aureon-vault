import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../models/game_models.dart';
import 'dart:io';
import 'package:flutter/services.dart';
import '../services/app_state.dart';
import '../services/pc_local_scanner.dart';
import '../services/auto_claim_scripts.dart';
import '../services/content_filter_service.dart';
import '../services/deals_service.dart';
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
  final String? overrideInitialUrl;

  static const String gogSocialSsoShimJs = r'''
(function(){
  try {
    window.open = function(u){
      if (u) { window.location.href = u; }
      return { closed: false, focus: function(){}, close: function(){} };
    };
    if (window.__aureonGogPatched) return;
    if (location.hostname.indexOf('login.gog.com') === -1) return;
    window.__aureonGogPatched = true;
    document.addEventListener('click', function(ev){
      var t = ev.target;
      var el = t && t.closest ? t.closest('[data-url*="external-accounts.gog.com"], [data-url*="/login_process/"], a[class*="ext-acc-"], button[class*="ext-acc-"]') : null;
      if (!el) return;
      var rawUrl = (el.getAttribute('data-url') || el.getAttribute('href') || '');
      var m = rawUrl.match(/(?:providers|login_process)\/(google|steam|discord|xbox|apple)/i);
      var provider = m ? m[1].toLowerCase() : null;
      if (!provider) return;
      ev.preventDefault();
      ev.stopPropagation();
      if (ev.stopImmediatePropagation) ev.stopImmediatePropagation();
      fetch('/login_process/' + provider, {
        method: 'POST',
        credentials: 'include',
        headers: { 'X-Requested-With': 'XMLHttpRequest' }
      }).then(function(r){ return r.json(); }).then(function(data){
        if (!data || !data.process_init_url || !data.process_id) return;
        window.location.href = data.process_init_url;
        if (window.__aureonGogPoll) clearInterval(window.__aureonGogPoll);
        var ticks = 0;
        window.__aureonGogPoll = setInterval(function(){
          if (++ticks > 120) {
            clearInterval(window.__aureonGogPoll);
            return;
          }
          fetch('/login_process/' + data.process_id, { credentials: 'include' })
            .then(function(r){ return r.json(); })
            .then(function(st){
              if (st && st.status === 'finished' && st.login_token) {
                clearInterval(window.__aureonGogPoll);
                window.location.replace('/on_login_success_external?login_token=' + encodeURIComponent(st.login_token));
              }
            }).catch(function(){});
        }, 1000);
      }).catch(function(){});
    }, true);
  } catch(_) {}
})();
''';

  const AccountWebViewScreen({
    super.key,
    required this.mode,
    required this.appState,
    this.dropToClaim,
    this.portalSite,
    this.openGiveawaysFirst = true,
    this.overrideInitialUrl,
  });

  @override
  State<AccountWebViewScreen> createState() => _AccountWebViewScreenState();
}

class _AccountWebViewScreenState extends State<AccountWebViewScreen> {
  static const String _chromeMobileUa =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  final NativeSentinelBridge _bridge = NativeSentinelBridge();
  WebViewController? _controller;
  double _progress = 0.0;
  String _currentUrl = '';
  String _statusLabel = 'Initializing secure portal...';
  bool _extracting = false;
  bool _completed = false;
  bool _sawAuthGate = false;
  bool _redirectedSteamGamesOnce = false;
  bool _redirectedEpicAccountOnce = false;
  bool _showExternalBrowserBanner = false;
  Timer? _guidedPollTimer;
  Timer? _blankWatchTimer;

  bool get _supportsWebView =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get _isGogPortal => _activePortalSite?.id == 'gog';

  @override
  void dispose() {
    _guidedPollTimer?.cancel();
    _blankWatchTimer?.cancel();
    super.dispose();
  }

  String get _initialUrl {
    final custom = widget.overrideInitialUrl;
    if (custom != null && custom.isNotEmpty) return custom;
    switch (widget.mode) {
      case WebViewFlowMode.steamLogin:
        if (widget.openGiveawaysFirst && widget.appState.hasSteamCookies) {
          return 'https://steamcommunity.com/my/games/?tab=all';
        }
        return 'https://store.steampowered.com/login/';
      case WebViewFlowMode.epicLogin:
        if (widget.openGiveawaysFirst && widget.appState.hasEpicSession) {
          return 'https://accounts.epicgames.com/account/transactions/purchases';
        }
        return 'https://www.epicgames.com/id/login?lang=en-US&redirectUrl=https%3A%2F%2Faccounts.epicgames.com%2Faccount%2Ftransactions%2Fpurchases';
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
      return AppState.resolvePortalForDrop(widget.dropToClaim!);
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

  bool _gogRecoveredMismatch = false;

  Future<void> _openInExternalBrowser([String? overrideUrl]) async {
    final gogFallback = ClaimPortalSite.byId('gog')?.loginUrl ??
        'https://login.gog.com/auth?client_id=46755278331571209&response_type=code&redirect_uri=https%3A%2F%2Fwww.gog.com%2Fon_login_success%3FreturnTo%3D%2Fen';
    final raw = (overrideUrl != null && overrideUrl.isNotEmpty)
        ? overrideUrl
        : (_currentUrl.isNotEmpty &&
                !_currentUrl.startsWith('https://external-accounts.gog.com') &&
                !_currentUrl.contains('accounts.google.com') &&
                !_currentUrl.contains('redirect_uri_mismatch') &&
                !_currentUrl.contains('46899977096215655')
            ? _currentUrl
            : (_isGogPortal ? gogFallback : _initialUrl));
    final uri = Uri.tryParse(raw);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    if (mounted) {
      setState(() {
        _showExternalBrowserBanner = true;
        _statusLabel =
            'Opened in external browser — finish login there, then tap Save Session';
      });
    }
  }

  static bool _shouldOffloadToExternalBrowser(String url) {
    final lower = url.toLowerCase();
    return lower.contains('accounts.google.com') ||
        lower.contains('appleid.apple.com') ||
        lower.contains('discord.com/oauth2') ||
        lower.contains('external-accounts.gog.com');
  }

  void _initWebView() {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(_chromeMobileUa)
      ..setBackgroundColor(
          _isGogPortal ? Colors.white : AureonColors.obsidianDeep)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p / 100.0);
          },
          onNavigationRequest: (req) {
            final lower = req.url.toLowerCase();
            if (lower.contains('external-accounts.gog.com/login/providers/') &&
                !lower.contains('redirect_uri=')) {
              final m = RegExp(
                r'providers/(google|steam|discord|xbox|apple)',
                caseSensitive: false,
              ).firstMatch(lower);
              if (m != null && _controller != null) {
                final provider = m.group(1)!.toLowerCase();
                unawaited(
                  _controller!.runJavaScript('''
                    (function(){
                      fetch('/login_process/$provider', {
                        method: 'POST',
                        credentials: 'include',
                        headers: { 'X-Requested-With': 'XMLHttpRequest' }
                      }).then(function(r){ return r.json(); }).then(function(data){
                        if (!data || !data.process_init_url || !data.process_id) return;
                        window.location.href = data.process_init_url;
                        if (window.__aureonGogPoll) clearInterval(window.__aureonGogPoll);
                        var ticks = 0;
                        window.__aureonGogPoll = setInterval(function(){
                          if (++ticks > 120) { clearInterval(window.__aureonGogPoll); return; }
                          fetch('/login_process/' + data.process_id, { credentials: 'include' })
                            .then(function(r){ return r.json(); })
                            .then(function(st){
                              if (st && st.status === 'finished' && st.login_token) {
                                clearInterval(window.__aureonGogPoll);
                                window.location.replace('/on_login_success_external?login_token=' + encodeURIComponent(st.login_token));
                              }
                            }).catch(function(){});
                        }, 1000);
                      }).catch(function(){});
                    })();
                  ''').catchError((_) {}),
                );
                return NavigationDecision.prevent;
              }
            }
            if (_shouldOffloadToExternalBrowser(req.url)) {
              unawaited(_openInExternalBrowser(req.url));
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onWebResourceError: (err) {
            if (err.isForMainFrame == true && mounted) {
              setState(() {
                _showExternalBrowserBanner = true;
                _statusLabel =
                    'Page issue (${err.description}) — tap Open Browser';
              });
            }
          },
          onPageStarted: (url) {
            if (_isAuthGateUrl(url)) {
              _sawAuthGate = true;
            }
            _blankWatchTimer?.cancel();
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
            try {
              await _controller?.runJavaScript(
                AccountWebViewScreen.gogSocialSsoShimJs,
              );
            } catch (_) {}
            if (_isGogPortal) {
              await _checkAndRecoverGogRedirectMismatch(url);
              _scheduleGogBlankCheck();
            }
            await _handlePageFinished(url);
          },
        ),
      )
      ..loadRequest(Uri.parse(_initialUrl));

    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      unawaited(
        AndroidWebViewCookieManager(
          const PlatformWebViewCookieManagerCreationParams(),
        ).setAcceptThirdPartyCookies(platform, true),
      );
    }

    _controller = controller;
  }

  Future<void> _checkAndRecoverGogRedirectMismatch(String url) async {
    if (_controller == null || _gogRecoveredMismatch) return;
    try {
      final bodyTextRaw = await _controller!.runJavaScriptReturningResult(
        '(function(){ var b=document.body; return b ? (b.innerText||"").slice(0,400) : ""; })();',
      );
      final bodyText = bodyTextRaw.toString().toLowerCase();
      if (bodyText.contains('redirect_uri_mismatch') ||
          url.toLowerCase().contains('redirect_uri_mismatch')) {
        _gogRecoveredMismatch = true;
        final validLogin = ClaimPortalSite.byId('gog')!.loginUrl;
        if (mounted) {
          setState(() {
            _statusLabel = 'Refreshing GOG login with verified storefront client...';
          });
        }
        await _controller?.loadRequest(Uri.parse(validLogin));
      }
    } catch (_) {}
  }

  void _scheduleGogBlankCheck() {
    _blankWatchTimer?.cancel();
    _blankWatchTimer = Timer(const Duration(milliseconds: 2400), () async {
      if (!mounted || _controller == null || _completed) return;
      try {
        final rawLen = await _controller!.runJavaScriptReturningResult(
          '(function(){ var b=document.body; return b ? (b.innerText||"").trim().length : 0; })();',
        );
        final len = int.tryParse(rawLen.toString().replaceAll('"', '')) ?? 0;
        if (len < 12 && mounted) {
          setState(() => _showExternalBrowserBanner = true);
        }
      } catch (_) {}
    });
  }

  static bool _isAuthGateUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('/login') ||
        lower.contains('/signin') ||
        lower.contains('/sign-in') ||
        lower.contains('/register') ||
        lower.contains('ap/signin') ||
        lower.contains('/id/login') ||
        lower.contains('login.gog.com') ||
        lower.contains('auth.gog.com') ||
        lower.contains('external-accounts.gog.com') ||
        lower.contains('on_login_success') ||
        lower.contains('redirect_uri_mismatch');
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
      if (site?.id == 'gog') {
        return 'Sign in with email or social SSO below';
      }
      return 'Sign in or register, then tap Save Session';
    }
    return 'Tap Get / Add to Account below, then Mark Claimed';
  }

  Future<String?> _readCurrentDomHtml() async {
    if (_controller == null) return null;
    try {
      final raw = await _controller!
          .runJavaScriptReturningResult('document.documentElement.outerHTML');
      var html = raw.toString();
      if (html.startsWith('"') && html.endsWith('"')) {
        html = jsonDecode(html) as String;
      }
      return html;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _hasItchLogoutInDom() async {
    if (_controller == null) return false;
    try {
      final raw = await _controller!.runJavaScriptReturningResult(
        'Boolean(document.querySelector(\'a[href*="/logout"], form[action*="/logout"]\'))',
      );
      final s = raw.toString().toLowerCase();
      return s == 'true' || s == '1';
    } catch (_) {
      return false;
    }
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
          await Future.delayed(const Duration(milliseconds: 650));
          await _extractSteamLibraryAndFinish();
        } else if (!_redirectedSteamGamesOnce &&
            (url.contains('store.steampowered.com') ||
                url.contains('steamcommunity.com'))) {
          _redirectedSteamGamesOnce = true;
          if (mounted) {
            setState(() => _statusLabel = 'Opening owned Steam Library...');
          }
          await _controller?.loadRequest(
            Uri.parse('https://steamcommunity.com/my/games/?tab=all'),
          );
        }
      }
    } else if (widget.mode == WebViewFlowMode.epicLogin) {
      final lower = url.toLowerCase();
      final isAuthUrl = lower.contains('/id/login') || lower.contains('/login');
      if ((lower.contains('accounts.epicgames.com/account') ||
              lower.contains('www.epicgames.com/account')) &&
          !isAuthUrl) {
        await Future.delayed(const Duration(milliseconds: 900));
        await _extractEpicLibraryAndFinish();
      } else if (_sawAuthGate &&
          !isAuthUrl &&
          !_redirectedEpicAccountOnce &&
          lower.contains('epicgames.com') &&
          !lower.contains('/account')) {
        _redirectedEpicAccountOnce = true;
        if (mounted) {
          setState(() => _statusLabel = 'Loading Epic purchase history...');
        }
        await _controller?.loadRequest(
          Uri.parse(
              'https://accounts.epicgames.com/account/transactions/purchases'),
        );
      }
    } else if (widget.mode == WebViewFlowMode.portalLogin &&
        widget.portalSite != null) {
      final site = widget.portalSite!;
      final lowerUrl = url.toLowerCase();
      if (lowerUrl.contains('redirect_uri_mismatch')) return;
      final cookies =
          await _bridge.getWebViewCookiesForUrls(site.effectiveCookieUrls);
      final hasStrongCookie =
          AppState.looksLikeAuthenticatedCookies(site.id, cookies);
      var authenticated = site.id == 'gog'
          ? hasStrongCookie
          : (hasStrongCookie ||
              (_sawAuthGate && !_isAuthGateUrl(url) && cookies.isNotEmpty));

      if (site.id == 'itch') {
        final domLoggedIn = await _hasItchLogoutInDom();
        authenticated = domLoggedIn && cookies.isNotEmpty;
        if (domLoggedIn && lowerUrl.contains('itch.io/my-purchases')) {
          await Future.delayed(const Duration(milliseconds: 450));
          final html = await _readCurrentDomHtml();
          if (html != null &&
              DealsService.isAuthenticatedItchPurchasesHtml(html)) {
            final owned = DealsService.parseItchPurchasesHtml(html);
            await widget.appState
                .markPortalLinked('itch', true, cookies: cookies);
            await widget.appState.reconcileVerifiedItchLibrary(owned);
            if (mounted) {
              setState(() {
                _statusLabel =
                    'Itch.io library synced ✓ (${owned.length} owned)';
              });
            }
            return;
          }
        }
      }

      if (authenticated) {
        await widget.appState.markPortalLinked(site.id, true, cookies: cookies);
        if (mounted) {
          setState(() {
            _statusLabel = '${site.name} signed in ✓ — session kept saved';
          });
        }
      }
    } else if (widget.mode == WebViewFlowMode.guidedClaim &&
        widget.dropToClaim != null) {
      final activeSite = _activePortalSite;
      if (activeSite != null) {
        final cookies = await _bridge
            .getWebViewCookiesForUrls(activeSite.effectiveCookieUrls);
        if (cookies.isNotEmpty &&
            AppState.looksLikeAuthenticatedCookies(activeSite.id, cookies)) {
          await widget.appState
              .markPortalLinked(activeSite.id, true, cookies: cookies);
        }
      }
      if (!_isAuthGateUrl(url) && _controller != null) {
        _guidedPollTimer?.cancel();
        _guidedPollTimer = Timer.periodic(
          const Duration(milliseconds: 500),
          (_) async {
            if (!mounted || _completed || _controller == null) {
              _guidedPollTimer?.cancel();
              return;
            }
            try {
              final raw = await _controller!.runJavaScriptReturningResult(
                AutoClaimScripts.evaluateClaimStepJs(
                  dropId: widget.dropToClaim!.id,
                  hintStore: widget.dropToClaim!.store,
                ),
              );
              final step = AutoClaimStepResult.fromJsResult(raw);
              if (mounted) {
                setState(() => _statusLabel = step.step);
              }
              if ((step.status == 'claimed' ||
                      step.status == 'already_owned') &&
                  mounted &&
                  !_completed) {
                _completed = true;
                _guidedPollTimer?.cancel();
                await _bridge.flushWebViewCookies();
                if (step.status == 'already_owned') {
                  await widget.appState.markDropAlreadyOwned(
                    widget.dropToClaim!,
                    note: step.step,
                  );
                } else {
                  await widget.appState
                      .markEpicDropManuallyClaimed(widget.dropToClaim!);
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(step.step)),
                  );
                  Navigator.of(context).pop(true);
                }
              }
            } catch (_) {}
          },
        );
      }
    }
  }

  Future<void> _extractSteamLibraryAndFinish() async {
    if (_extracting || _controller == null) return;
    setState(() {
      _extracting = true;
      _statusLabel = 'Importing owned Steam Library...';
    });

    try {
      final locRaw = await _controller!
          .runJavaScriptReturningResult('window.location.href || ""');
      final currentLoc = locRaw.toString().toLowerCase();

      final steamSite = ClaimPortalSite.byId('steam')!;
      final preCookies =
          await _bridge.getWebViewCookiesForUrls(steamSite.effectiveCookieUrls);
      final hasAuth =
          (preCookies['steamLoginSecure']?.isNotEmpty ?? false) &&
              (preCookies['sessionid']?.isNotEmpty ?? false);

      // Never scrape store.steampowered.com promo/sale links; route to community owned games page first.
      if (hasAuth &&
          !(currentLoc.contains('steamcommunity.com') &&
              currentLoc.contains('/games')) &&
          !_redirectedSteamGamesOnce) {
        _redirectedSteamGamesOnce = true;
        if (mounted) {
          setState(() {
            _extracting = false;
            _statusLabel = 'Opening owned Steam Library...';
          });
        }
        await _controller!.loadRequest(
          Uri.parse('https://steamcommunity.com/my/games/?tab=all'),
        );
        return;
      }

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
            function isBadTitle(t) {
              if (!t) return true;
              var s = t.trim();
              if (s.length < 2) return true;
              if (/^[+-]?\\s*\\d{1,3}%(\\s*off)?\$/i.test(s)) return true;
              if (/^[-–—•·|\\/\\s_+]+\$/.test(s)) return true;
              if (/^(?:₹|rs\\.?|inr|\\x24|€|£)\\s*[\\d,]+/i.test(s)) return true;
              if (/^(?:special\\s+offers?|winter\\s+sale|summer\\s+sale|store\\s+page|featured|view\\s+all)\$/i.test(s)) return true;
              return false;
            }
            function pushGame(item, playtime) {
              if (!item) return;
              if (item.family_shared || item.is_borrowed || item.bIsBorrowed || item.shared || item.from_family || item.lender_steamid) return;
              var id = String(item.appid || '').trim();
              var title = String(item.name || '').trim();
              if (!/^\\d+\$/.test(id) || seen[id] || isBadTitle(title)) return;
              seen[id] = true;
              games.push({ appid: id, name: title, playtime: Number(playtime || item.playtime_forever || 0) });
            }

            // 1. Authoritative React gameslist_config JSON (only present on owned /games page)
            var cfgEl = document.getElementById('gameslist_config');
            if (cfgEl) {
              var rawAttr = cfgEl.getAttribute('data-profile-gameslist');
              if (rawAttr) {
                try {
                  var cfg = JSON.parse(rawAttr);
                  var rg = cfg.rgGames || [];
                  for (var i = 0; i < rg.length; i++) {
                    pushGame(rg[i]);
                  }
                } catch (_) {}
              }
            }

            // 2. Classic script var rgGames fallback
            if (games.length === 0) {
              var scripts = document.getElementsByTagName('script');
              for (var s = 0; s < scripts.length; s++) {
                var txt = scripts[s].textContent || '';
                var m = txt.match(/var\\s+rgGames\\s*=\\s*(\\[[\\s\\S]*?\\]);/);
                if (m && m[1]) {
                  try {
                    var parsed = JSON.parse(m[1]);
                    for (var k = 0; k < parsed.length; k++) {
                      pushGame(parsed[k]);
                    }
                    if (games.length > 0) break;
                  } catch (_) {}
                }
              }
            }

            // 3. Strictly scoped DOM fallback ONLY on steamcommunity.com/.../games
            var onOwnedGamesPage =
                window.location.hostname.indexOf('steamcommunity.com') !== -1 &&
                window.location.pathname.indexOf('/games') !== -1;
            if (games.length === 0 && onOwnedGamesPage) {
              var rows = document.querySelectorAll('#games_list_rows .gameListRow, [data-featuretarget="gameslist-root"] a[href*="/app/"]');
              for (var r = 0; r < rows.length; r++) {
                var el = rows[r];
                var link = el.tagName === 'A' ? el : el.querySelector('a[href*="/app/"]');
                if (!link) continue;
                var lm = (link.href || '').match(/\\/app\\/(\\d+)/);
                if (!lm) continue;
                var nameEl = el.querySelector('.gameListRowItemName') || link;
                var titleText = (nameEl.innerText || nameEl.textContent || '').split('\\n')[0].trim();
                pushGame(lm[1], titleText, 0);
              }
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
                title: g['name'].toString().trim(),
                playtimeMinutes: (g['playtime'] as num?)?.toInt() ?? 0,
              ))
          .where((g) => !ContentFilterService.isSuspiciousOfferTitle(g.title))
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

      final licenseNames = <String>[];
      try {
        await _controller!.loadRequest(
          Uri.parse('https://store.steampowered.com/account/licenses/'),
        );
        await Future.delayed(const Duration(milliseconds: 900));
        final licHtmlRaw = await _controller!.runJavaScriptReturningResult(
            'document.body ? document.body.innerHTML : ""');
        var licHtml = licHtmlRaw.toString();
        if (licHtml.startsWith('"') && licHtml.endsWith('"')) {
          try {
            licHtml = jsonDecode(licHtml) as String;
          } catch (_) {}
        }
        licenseNames.addAll(
          SteamService.parseAccountLicenseNamesHtml(licHtml),
        );
      } catch (_) {}

      final refreshedStoreCookies =
          await _bridge.getWebViewCookies('https://store.steampowered.com');
      final finalCookies = {...mergedCookies, ...refreshedStoreCookies};

      await widget.appState.completeSteamWebViewAuth(
        cookies: finalCookies,
        extractedGames: extractedGames,
        ownedAppIdsFromDynamicStore: ownedAppIds,
        licenseNames: licenseNames,
        detectedName: parsed['name']?.toString(),
        detectedAvatar: parsed['avatar']?.toString(),
      );

      _completed = true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Steam connected! Synced ${widget.appState.steamAccount.gameCount} owned games.',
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
      _statusLabel = 'Importing owned Epic Games Library...';
    });

    try {
      final hostRaw = await _controller!
          .runJavaScriptReturningResult('window.location.hostname || ""');
      final host = hostRaw.toString().toLowerCase();
      if (!host.contains('accounts.epicgames.com') &&
          !host.contains('www.epicgames.com') &&
          !_redirectedEpicAccountOnce) {
        _redirectedEpicAccountOnce = true;
        if (mounted) {
          setState(() {
            _extracting = false;
            _statusLabel = 'Loading Epic purchase history...';
          });
        }
        await _controller!.loadRequest(
          Uri.parse(
              'https://accounts.epicgames.com/account/transactions/purchases'),
        );
        return;
      }

      final epicSite = ClaimPortalSite.byId('epic')!;
      final mergedCookies =
          await _bridge.getWebViewCookiesForUrls(epicSite.effectiveCookieUrls);

      final syncJs = await _controller!.runJavaScriptReturningResult('''
        (function() {
          try {
            var origin = window.location.origin;
            var accName = '';
            var accId = '';
            try {
              var x1 = new XMLHttpRequest();
              x1.open('GET', origin + '/account/v2/ajaxGetAccountInfo', false);
              x1.withCredentials = true;
              x1.send(null);
              if (x1.status === 200) {
                var a = JSON.parse(x1.responseText);
                accName = a.displayName || a.name || '';
                accId = a.accountId || a.id || '';
              }
            } catch (_) {}

            var items = [];
            var nextToken = '';
            for (var page = 0; page < 15; page++) {
              try {
                var url = origin + '/account/v2/payment/ajaxGetOrderHistory?sortDir=DESC&sortBy=DATE&nextPageToken=' + encodeURIComponent(nextToken) + '&locale=en-US';
                var x2 = new XMLHttpRequest();
                x2.open('GET', url, false);
                x2.withCredentials = true;
                x2.send(null);
                if (x2.status !== 200) break;
                var d = JSON.parse(x2.responseText);
                var orders = d.orders || [];
                if (!orders.length) break;
                for (var i = 0; i < orders.length; i++) {
                  if ((orders[i].orderType || '').toUpperCase() === 'REFUND') continue;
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
                if (!d.nextPageToken || d.nextPageToken === nextToken) break;
                nextToken = d.nextPageToken;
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
                      Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          focusColor:
                              AureonColors.champagne.withValues(alpha: 0.24),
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
                              border:
                                  Border.all(color: AureonColors.borderSubtle),
                            ),
                            child: const Icon(Icons.close_rounded,
                                size: 18, color: AureonColors.ivoryText),
                          ),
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
                        if (_supportsWebView)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Tooltip(
                              message: 'Open in External Browser',
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () => unawaited(_openInExternalBrowser()),
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: AureonColors.obsidianElevated,
                                    border: Border.all(
                                        color: AureonColors.borderChampagne),
                                  ),
                                  child: const Icon(
                                    Icons.open_in_new_rounded,
                                    size: 15,
                                    color: AureonColors.champagne,
                                  ),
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
                            await _bridge.flushWebViewCookies();
                            final cookies =
                                await _bridge.getWebViewCookiesForUrls(
                                    site.effectiveCookieUrls);
                            var snackText = '${site.name} session saved ✓';

                            if (site.id == 'itch') {
                              final domLoggedIn = await _hasItchLogoutInDom();
                              if (!domLoggedIn) {
                                if (mounted) {
                                  messenger.showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Please sign in to itch.io first — no active account session detected.',
                                      ),
                                    ),
                                  );
                                }
                                return;
                              }
                              if (_currentUrl
                                  .toLowerCase()
                                  .contains('itch.io/my-purchases')) {
                                final html = await _readCurrentDomHtml();
                                if (html != null &&
                                    DealsService
                                        .isAuthenticatedItchPurchasesHtml(
                                            html)) {
                                  final owned =
                                      DealsService.parseItchPurchasesHtml(html);
                                  await widget.appState
                                      .reconcileVerifiedItchLibrary(owned);
                                  snackText =
                                      'Itch.io library synced ✓ (${owned.length} owned)';
                                }
                              }
                            }

                            await widget.appState.markPortalLinked(
                              site.id,
                              true,
                              cookies: cookies,
                            );
                            if (mounted) {
                              messenger.showSnackBar(
                                SnackBar(content: Text(snackText)),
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
                            final messenger = ScaffoldMessenger.of(context);
                            final nav = Navigator.of(context);
                            await _bridge.flushWebViewCookies();
                            final site = _activePortalSite;
                            if (site != null) {
                              final cookies = await _bridge
                                  .getWebViewCookiesForUrls(
                                      site.effectiveCookieUrls);
                              final hasAuth = site.id == 'itch'
                                  ? (cookies.isNotEmpty &&
                                      await _hasItchLogoutInDom())
                                  : (cookies.isNotEmpty &&
                                      AppState.looksLikeAuthenticatedCookies(
                                          site.id, cookies));
                              if (hasAuth) {
                                await widget.appState.markPortalLinked(
                                  site.id,
                                  true,
                                  cookies: cookies,
                                );
                              }
                            }

                            var verifiedByDom = false;
                            if (_controller != null) {
                              try {
                                final raw = await _controller!
                                    .runJavaScriptReturningResult(
                                  AutoClaimScripts.evaluateClaimStepJs(
                                    dropId: widget.dropToClaim!.id,
                                    hintStore: widget.dropToClaim!.store,
                                  ),
                                );
                                final res = AutoClaimStepResult.fromJsResult(raw);
                                verifiedByDom = res.status == 'claimed' ||
                                    res.status == 'already_owned';
                              } catch (_) {}
                            }

                            final ok = await widget.appState
                                .markEpicDropManuallyClaimed(
                              widget.dropToClaim!,
                              verifiedInAccount: verifiedByDom,
                            );
                            if (!mounted) return;
                            if (ok) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Verified "${widget.dropToClaim!.title}" in library ✓',
                                  ),
                                ),
                              );
                              nav.pop(true);
                            } else {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Not confirmed in ${widget.dropToClaim!.store.label} account yet — complete Claim checkout first.',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                    ],
                  ),
                ),
              if (_supportsWebView &&
                  (_isGogPortal || _showExternalBrowserBanner))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: GlossyGlassCard(
                    borderRadius: 16,
                    highlight: _showExternalBrowserBanner,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    child: Row(
                      children: [
                        Icon(
                          Icons.public_rounded,
                          size: 16,
                          color: _showExternalBrowserBanner
                              ? AureonColors.amberWarn
                              : AureonColors.champagne,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _showExternalBrowserBanner
                                ? 'Black screen or Google OAuth? Finish GOG login in external browser, then tap Save Session.'
                                : 'Using Google login or seeing issues? Open GOG.com in Chrome/Browser.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AureonColors.ivoryText,
                              height: 1.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GlossyFilterPill(
                          label: 'Open Browser',
                          selected: true,
                          icon: Icons.open_in_new_rounded,
                          onTap: () => unawaited(_openInExternalBrowser()),
                        ),
                      ],
                    ),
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
                    : _PcBrowserPortalScreen(
                        appState: widget.appState,
                        url: _initialUrl,
                        mode: widget.mode,
                        portalSite: widget.portalSite,
                        dropToClaim: widget.dropToClaim,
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

class _PcBrowserPortalScreen extends StatefulWidget {
  final AppState appState;
  final String url;
  final WebViewFlowMode mode;
  final ClaimPortalSite? portalSite;
  final FreeDropItem? dropToClaim;

  const _PcBrowserPortalScreen({
    required this.appState,
    required this.url,
    required this.mode,
    this.portalSite,
    this.dropToClaim,
  });

  @override
  State<_PcBrowserPortalScreen> createState() => _PcBrowserPortalScreenState();
}

class _PcBrowserPortalScreenState extends State<_PcBrowserPortalScreen> {
  final TextEditingController _steamIdController = TextEditingController();
  final TextEditingController _steamApiKeyController = TextEditingController();
  final TextEditingController _epicPasteController = TextEditingController();

  bool _busy = false;
  bool _waitingOpenId = false;
  String? _statusMessage;
  bool _statusIsError = false;
  HttpServer? _openIdServer;
  List<({String steamId64, String personaName, bool mostRecent})>
      _localSteamUsers = const [];

  @override
  void initState() {
    super.initState();
    if (widget.mode == WebViewFlowMode.steamLogin) {
      if (widget.appState.steamAccount.accountId.isNotEmpty) {
        _steamIdController.text = widget.appState.steamAccount.accountId;
      }
      unawaited(_detectLocalSteamUsers());
    } else if (widget.mode == WebViewFlowMode.epicLogin) {
      unawaited(_tryAutoFillEpicClipboard());
    }
  }

  @override
  void dispose() {
    _openIdServer?.close(force: true);
    _steamIdController.dispose();
    _steamApiKeyController.dispose();
    _epicPasteController.dispose();
    super.dispose();
  }

  Future<void> _detectLocalSteamUsers() async {
    final users = await PcLocalScanner.detectLoggedInSteamUsers();
    if (!mounted) return;
    setState(() {
      _localSteamUsers = users;
      if (_steamIdController.text.trim().isEmpty && users.isNotEmpty) {
        _steamIdController.text = users.first.steamId64;
      }
    });
  }

  Future<void> _tryAutoFillEpicClipboard() async {
    try {
      final clip = await Clipboard.getData(Clipboard.kTextPlain);
      final text = clip?.text?.trim() ?? '';
      if (text.isNotEmpty &&
          (text.contains('"orders"') ||
              text.contains('"namespace"') ||
              text.contains('EPIC_BEARER_TOKEN') ||
              text.contains('EPIC_SSO')) &&
          _epicPasteController.text.trim().isEmpty &&
          mounted) {
        setState(() {
          _epicPasteController.text = text;
          _statusMessage =
              'Detected Epic order history / session data in clipboard — ready to sync.';
          _statusIsError = false;
        });
      }
    } catch (_) {}
  }

  Future<void> _launchExternal(String targetUrl) async {
    final uri = Uri.tryParse(targetUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _startSteamOpenIdBrowserFlow() async {
    await _openIdServer?.close(force: true);
    setState(() {
      _waitingOpenId = true;
      _statusIsError = false;
      _statusMessage =
          'Opening Steam OpenID in your default browser… Complete Sign In there.';
    });

    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _openIdServer = server;
      final port = server.port;
      final returnTo = 'http://127.0.0.1:$port/steam_callback';
      final authUri = Uri.https('steamcommunity.com', '/openid/login', {
        'openid.ns': 'http://specs.openid.net/auth/2.0',
        'openid.mode': 'checkid_setup',
        'openid.return_to': returnTo,
        'openid.realm': 'http://127.0.0.1:$port',
        'openid.identity':
            'http://specs.openid.net/auth/2.0/identifier_select',
        'openid.claimed_id':
            'http://specs.openid.net/auth/2.0/identifier_select',
      });
      await launchUrl(authUri, mode: LaunchMode.externalApplication);

      String? capturedSteamId;
      await for (final req in server.timeout(const Duration(minutes: 4))) {
        if (req.uri.path.contains('favicon')) {
          req.response.statusCode = HttpStatus.notFound;
          await req.response.close();
          continue;
        }
        final claimedId = req.uri.queryParameters['openid.claimed_id'] ?? '';
        capturedSteamId =
            RegExp(r'(\d{17})').firstMatch(claimedId)?.group(1);

        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.html;
        req.response.write('''
<!DOCTYPE html>
<html>
<head><meta charset="utf-8"><title>Steam Linked</title></head>
<body style="margin:0;min-height:100svh;display:flex;align-items:center;justify-content:center;background:#08080A;color:#F4EFE8;font-family:system-ui,sans-serif;">
  <div style="max-width:440px;padding:28px;border-radius:18px;border:1px solid rgba(229,197,163,0.4);background:#181512;text-align:center;">
    <h2 style="color:#E5C5A3;margin-top:0;">${capturedSteamId != null ? 'Steam Account Linked' : 'Steam Sign-In Cancelled'}</h2>
    <p style="color:#AEA69C;line-height:1.5;">${capturedSteamId != null ? 'SteamID64 $capturedSteamId was sent back to the PC Launcher. You can close this browser tab.' : 'No SteamID was returned. Close this tab and try again.'}</p>
  </div>
</body>
</html>
''');
        await req.response.close();
        if (req.uri.path.contains('steam_callback')) break;
      }

      await server.close(force: true);
      if (identical(_openIdServer, server)) _openIdServer = null;
      if (!mounted) return;
      setState(() => _waitingOpenId = false);

      if (capturedSteamId != null && capturedSteamId.isNotEmpty) {
        _steamIdController.text = capturedSteamId;
        await _handleDoneSave();
      } else {
        setState(() {
          _statusIsError = true;
          _statusMessage =
              'Steam browser sign-in did not return a SteamID64. Paste your profile URL or ID below.';
        });
      }
    } catch (e) {
      await _openIdServer?.close(force: true);
      _openIdServer = null;
      if (!mounted) return;
      setState(() {
        _waitingOpenId = false;
        _statusIsError = true;
        _statusMessage = 'Browser callback stopped: $e';
      });
    }
  }

  Future<void> _handleDoneSave() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusIsError = false;
      _statusMessage = 'Syncing account & library…';
    });

    try {
      if (widget.mode == WebViewFlowMode.steamLogin) {
        var idInput = _steamIdController.text.trim();
        if (idInput.isEmpty && _localSteamUsers.isNotEmpty) {
          idInput = _localSteamUsers.first.steamId64;
        }
        if (idInput.isEmpty && widget.appState.steamAccount.accountId.isNotEmpty) {
          idInput = widget.appState.steamAccount.accountId;
        }

        if (idInput.isEmpty) {
          final localCount = await widget.appState.syncPcLocalGames(
            linkDetectedSteamIfEmpty: true,
          );
          if (!mounted) return;
          if (localCount > 0) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Synced $localCount installed PC games.'),
              ),
            );
            Navigator.of(context).pop(true);
            return;
          }
          setState(() {
            _statusIsError = true;
            _statusMessage =
                'Click "Sign in with Steam (Browser)" or enter your SteamID64 / profile URL first.';
          });
          return;
        }

        final err = await widget.appState.connectSteamManual(
          idOrVanityUrl: idInput,
          optionalApiKey: _steamApiKeyController.text.trim(),
        );
        final steamCount =
            widget.appState.computeLibraryWorthBreakdown().steamCount;
        if (!mounted) return;
        if (err != null) {
          setState(() {
            _statusIsError = true;
            _statusMessage = err;
          });
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              steamCount > 0
                  ? 'Steam connected — synced $steamCount games!'
                  : 'Steam linked, but 0 games were visible. Make Steam Profile -> Game Details Public (or paste an API Key).',
            ),
          ),
        );
        if (steamCount > 0) {
          Navigator.of(context).pop(true);
        } else {
          setState(() {
            _statusIsError = true;
            _statusMessage =
                'Linked Steam ($idInput), but 0 games are visible yet. Open "Steam Privacy Settings" -> set Game Details to Public, or paste a Steam API key, then click Done / Save again.';
          });
        }
        return;
      }

      if (widget.mode == WebViewFlowMode.epicLogin) {
        if (_epicPasteController.text.trim().isEmpty) {
          await _tryAutoFillEpicClipboard();
        }
        final pasted = _epicPasteController.text.trim();
        await widget.appState.syncEpicPcOrJson(
          rawOrderJsonOrCookie: pasted.isNotEmpty ? pasted : null,
          autoCheckPc: true,
        );
        final epicTotal =
            widget.appState.computeLibraryWorthBreakdown().epicCount;
        if (!mounted) return;
        if (epicTotal > 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Epic Games synced — $epicTotal games in Vault!'),
            ),
          );
          Navigator.of(context).pop(true);
        } else {
          setState(() {
            _statusIsError = true;
            _statusMessage =
                'No local Epic games found and no Order History JSON pasted. Click "1. Open Epic Login", then "2. Open Orders JSON", press Ctrl+A & Ctrl+C in your browser, paste below, and click Done / Save.';
          });
        }
        return;
      }

      if (widget.mode == WebViewFlowMode.portalLogin &&
          widget.portalSite != null) {
        await widget.appState.markPortalLinked(widget.portalSite!.id, true);
      } else if (widget.mode == WebViewFlowMode.guidedClaim &&
          widget.dropToClaim != null) {
        await widget.appState.markEpicDropManuallyClaimed(widget.dropToClaim!);
      }
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSteam = widget.mode == WebViewFlowMode.steamLogin;
    final isEpic = widget.mode == WebViewFlowMode.epicLogin;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AureonColors.obsidianElevated,
                  AureonColors.obsidianBase,
                ],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AureonColors.borderChampagne),
              boxShadow: const [
                BoxShadow(
                  color: AureonColors.shadowWarmDeep,
                  blurRadius: 28,
                  offset: Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AureonColors.champagne.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AureonColors.borderChampagne),
                      ),
                      child: Icon(
                        isSteam
                            ? Icons.sports_esports_rounded
                            : (isEpic
                                ? Icons.store_mall_directory_rounded
                                : Icons.public_rounded),
                        color: AureonColors.champagne,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isSteam
                                ? 'Steam PC Sign-In & Sync'
                                : (isEpic
                                    ? 'Epic Games PC Sign-In & Sync'
                                    : 'PC Browser Portal'),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: AureonColors.ivoryText,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isSteam
                                ? 'One-click browser OpenID sign-in + local Steam drive scan'
                                : (isEpic
                                    ? 'Sync installed Epic PC cache + browser Order History JSON'
                                    : 'Complete action in your system browser, then click Done / Save'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AureonColors.warmGrey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (isSteam) ...[
                  if (_localSteamUsers.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AureonColors.obsidianMid,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AureonColors.borderChampagne),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.verified_user_rounded,
                            size: 18,
                            color: AureonColors.emeraldClaim,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Detected Steam PC client: ${_localSteamUsers.first.personaName} (${_localSteamUsers.first.steamId64})',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AureonColors.ivoryText,
                                fontFeatures: AureonColors.numericFeatures,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      ElevatedButton.icon(
                        onPressed:
                            _busy ? null : _startSteamOpenIdBrowserFlow,
                        icon: _waitingOpenId
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.login_rounded, size: 18),
                        label: Text(
                          _waitingOpenId
                              ? 'Waiting for Browser…'
                              : 'Sign in with Steam (Browser)',
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _launchExternal(
                          'https://steamcommunity.com/my/edit/settings',
                        ),
                        icon: const Icon(Icons.lock_open_rounded, size: 17),
                        label: const Text('Steam Privacy Settings'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _steamIdController,
                    style: const TextStyle(
                      color: AureonColors.ivoryText,
                      fontFeatures: AureonColors.numericFeatures,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'SteamID64 or Profile URL',
                      hintText:
                          '7656119... or https://steamcommunity.com/id/yourname',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _steamApiKeyController,
                    obscureText: true,
                    style: const TextStyle(color: AureonColors.ivoryText),
                    decoration: const InputDecoration(
                      labelText: 'Steam Web API Key (optional, if profile private)',
                      hintText: 'Optional 32-char key from steamcommunity.com/dev/apikey',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ] else if (isEpic) ...[
                  const Text(
                    '1. Log in to Epic in Chrome/Edge.\n2. Open Orders JSON, press Ctrl+A then Ctrl+C.\n3. Paste below (or leave blank to scan installed PC Epic games only) and click Done / Save.',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AureonColors.warmGrey,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () => _launchExternal(
                          ClaimPortalSite.byId('epic')!.loginUrl,
                        ),
                        icon: const Icon(Icons.open_in_browser_rounded, size: 18),
                        label: const Text('1. Open Epic Login'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _launchExternal(
                          'https://www.epicgames.com/account/v2/payment/ajaxGetOrderHistory?sortDir=DESC&sortBy=DATE&locale=en-US',
                        ),
                        icon: const Icon(Icons.receipt_long_rounded, size: 17),
                        label: const Text('2. Open Orders JSON'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final clip =
                              await Clipboard.getData(Clipboard.kTextPlain);
                          if (clip?.text != null && mounted) {
                            setState(() {
                              _epicPasteController.text = clip!.text!.trim();
                              _statusIsError = false;
                              _statusMessage =
                                  'Pasted clipboard data. Click Done / Save to import.';
                            });
                          }
                        },
                        icon: const Icon(Icons.content_paste_rounded, size: 17),
                        label: const Text('Paste Clipboard'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _epicPasteController,
                    maxLines: 4,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AureonColors.ivoryText,
                    ),
                    decoration: const InputDecoration(
                      labelText:
                          'Epic Order History JSON / Session Cookie (optional for full owned list)',
                      hintText: '{"orders": [...]} or EPIC_BEARER_TOKEN=...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ] else ...[
                  Text(
                    widget.url,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AureonColors.mutedSlate,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => _launchExternal(widget.url),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text('Open in Browser'),
                    ),
                  ),
                ],
                if (_statusMessage != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (_statusIsError
                              ? AureonColors.coralAlert
                              : AureonColors.emeraldClaim)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: (_statusIsError
                                ? AureonColors.coralAlert
                                : AureonColors.emeraldClaim)
                            .withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      _statusMessage!,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: _statusIsError
                            ? AureonColors.coralAlert
                            : AureonColors.emeraldClaim,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton.icon(
                      onPressed: _busy ? null : _handleDoneSave,
                      icon: _busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_circle_outline_rounded,
                              size: 18),
                      label: Text(_busy ? 'Syncing…' : 'Done / Save'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
