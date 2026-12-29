import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../models/game_models.dart';
import '../services/app_state.dart';
import '../services/auto_claim_scripts.dart';
import '../services/native_sentinel_bridge.dart';
import '../theme/aureon_theme.dart';
import '../widgets/glossy_ui.dart';
import 'account_webview_screen.dart';

enum _QueueItemStatus {
  queued,
  running,
  claimed,
  alreadyOwned,
  skipped,
}

class _RunnerQueueEntry {
  final FreeDropItem drop;
  _QueueItemStatus status = _QueueItemStatus.queued;
  String statusLine = 'Waiting in queue...';

  _RunnerQueueEntry({required this.drop});
}

/// Automated sequential multi-store Auto-Claim Runner.
/// Claims every listed game one by one automatically using direct store APIs
/// plus an invisible-by-default Chromium WebView runner that only surfaces if
/// a portal requires sign-in or CAPTCHA/human verification.
class AutoClaimRunnerScreen extends StatefulWidget {
  final AppState appState;
  final List<FreeDropItem> initialQueue;
  final List<FreeDropItem> additionalQueuedDrops;

  const AutoClaimRunnerScreen({
    super.key,
    required this.appState,
    required this.initialQueue,
    this.additionalQueuedDrops = const [],
  });

  @override
  State<AutoClaimRunnerScreen> createState() => _AutoClaimRunnerScreenState();
}

class _AutoClaimRunnerScreenState extends State<AutoClaimRunnerScreen> {
  static const String _chromeMobileUa =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  final NativeSentinelBridge _bridge = NativeSentinelBridge();
  late final List<_RunnerQueueEntry> _entries;
  final Set<String> _queuedIds = {};

  WebViewController? _controller;
  Timer? _pollTimer;
  Completer<void>? _activeCompleter;
  Completer<void>? _desktopActionCompleter;

  int _currentIndex = 0;
  int _seqToken = 0;
  bool _finishedAll = false;
  bool _loopRunning = false;
  bool _stopped = false;
  bool _readyToPollItem = false;
  bool _evaluatingTick = false;
  bool _waitingForUser = false;
  bool _showLiveBrowser = false;
  double _pageProgress = 0.0;
  String _currentUrl = '';
  String _bannerMessage = 'Initializing Auto-Claim Vault engine...';
  DateTime? _itemStartedAt;
  DateTime? _entryStartedAt;
  DateTime? _lastUserWaitResetAt;
  String? _desktopResolveUrl;

  bool get _supportsWebView =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    _entries = widget.initialQueue.map((d) {
      _queuedIds.add(d.id);
      return _RunnerQueueEntry(drop: d);
    }).toList();

    if (_supportsWebView) {
      _initWebView();
    }
    unawaited(_runQueueLoop());
  }

  void _initWebView() {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(_chromeMobileUa)
      ..setBackgroundColor(AureonColors.obsidianDeep)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _pageProgress = p / 100.0);
          },
          onNavigationRequest: (req) {
            final lower = req.url.toLowerCase();
            if (lower.contains('accounts.google.com') ||
                lower.contains('appleid.apple.com') ||
                lower.contains('external-accounts.gog.com')) {
              unawaited(
                launchUrl(Uri.parse(req.url),
                    mode: LaunchMode.externalApplication),
              );
              if (mounted) {
                setState(() {
                  _waitingForUser = true;
                  _bannerMessage =
                      'Opened external browser login — finish there, then tap Mark Done';
                });
              }
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageStarted: (url) {
            if (!mounted) return;
            final lower = url.toLowerCase();
            setState(() {
              _currentUrl = url;
              if (lower != 'about:blank') {
                _readyToPollItem = false;
              }
            });
          },
          onPageFinished: (url) {
            if (!mounted) return;
            final lower = url.toLowerCase();
            if (lower.contains('login.gog.com')) {
              unawaited(
                _controller
                    ?.runJavaScript(AccountWebViewScreen.gogSocialSsoShimJs)
                    .catchError((_) {}),
              );
            }
            setState(() {
              _currentUrl = url;
              if (lower != 'about:blank') {
                _readyToPollItem = true;
              }
            });
          },
        ),
      );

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

  Future<void> _runQueueLoop() async {
    if (_loopRunning) return;
    _loopRunning = true;
    try {
      for (var i = 0; i < _entries.length; i++) {
        if (!mounted || _stopped) break;
        if (_entries[i].status != _QueueItemStatus.queued) continue;
        setState(() {
          _currentIndex = i;
          _entries[i].status = _QueueItemStatus.running;
          _entries[i].statusLine = 'Preparing direct store claim...';
          _bannerMessage =
              'Claiming ${i + 1} of ${_entries.length}: ${_entries[i].drop.title}';
          _waitingForUser = false;
          _desktopResolveUrl = null;
        });

        await _claimEntry(_entries[i]);
        if (!mounted || _stopped) break;
      }

      if (mounted) {
        setState(() {
          _finishedAll = true;
          _waitingForUser = false;
          final claimedCount = _entries
              .where((e) => e.status == _QueueItemStatus.claimed)
              .length;
          final ownedCount = _entries
              .where((e) => e.status == _QueueItemStatus.alreadyOwned)
              .length;
          _bannerMessage = claimedCount > 0
              ? 'Finished — Verified $claimedCount game(s) in account & removed from list!'
              : (ownedCount > 0
                  ? 'Vault verified — $ownedCount already-owned game(s) cleared from list.'
                  : 'Queue completed.');
        });
      }
    } finally {
      _loopRunning = false;
    }
  }

  void _appendAdditionalQueued() {
    final extras = widget.additionalQueuedDrops
        .where((d) =>
            !_queuedIds.contains(d.id) &&
            d.selectedForQueue &&
            d.status != DropClaimStatus.claimed &&
            d.status != DropClaimStatus.alreadyOwned &&
            d.status != DropClaimStatus.upcoming)
        .toList();
    if (extras.isEmpty) return;
    setState(() {
      for (final d in extras) {
        _queuedIds.add(d.id);
        _entries.add(_RunnerQueueEntry(drop: d));
      }
      _finishedAll = false;
    });
  }

  Future<void> _claimEntry(_RunnerQueueEntry entry) async {
    final drop = entry.drop;
    final token = ++_seqToken;

    // 1. Try instant HTTP claim / redirect resolution first
    if (mounted) {
      setState(() {
        entry.statusLine = 'Checking instant claim API...';
      });
    }
    final fastOutcome = await widget.appState.claimSingleDrop(drop);
    if (!mounted || _stopped || token != _seqToken) return;

    if (fastOutcome.claimed) {
      setState(() {
        entry.status = _QueueItemStatus.claimed;
        entry.statusLine = fastOutcome.message;
      });
      await Future.delayed(const Duration(milliseconds: 280));
      return;
    }

    if (fastOutcome.alreadyOwned) {
      setState(() {
        entry.status = _QueueItemStatus.alreadyOwned;
        entry.statusLine = fastOutcome.message;
      });
      await Future.delayed(const Duration(milliseconds: 220));
      return;
    }

    final resolvedUrl = (fastOutcome.resolvedUrl != null &&
            fastOutcome.resolvedUrl!.isNotEmpty)
        ? fastOutcome.resolvedUrl!
        : drop.claimUrl;

    // 2. Desktop / non-WebView platforms (Windows PC .exe)
    if (!_supportsWebView || _controller == null) {
      _desktopActionCompleter = Completer<void>();
      setState(() {
        _desktopResolveUrl = resolvedUrl;
        entry.statusLine =
            'Open store link in browser to confirm checkout for ${drop.store.label}';
      });
      await _desktopActionCompleter!.future;
      return;
    }

    // 3. Automated Android Chromium WebView claim
    final portal = AppState.resolvePortalForDrop(drop);
    if (portal != null) {
      setState(() => entry.statusLine = 'Restoring ${portal.name} session...');
      await widget.appState.restoreCookiesForPortal(portal);
    }
    if (!mounted || _stopped || token != _seqToken) return;

    _readyToPollItem = false;
    _evaluatingTick = false;
    _waitingForUser = false;
    final now = DateTime.now();
    _itemStartedAt = now;
    _entryStartedAt = now;
    _lastUserWaitResetAt = null;
    _activeCompleter = Completer<void>();

    setState(() {
      entry.statusLine = 'Opening ${drop.store.label} claim page...';
    });

    // Clear previous game DOM cleanly so old "Thanks for your order" cannot leak
    try {
      await _controller!.runJavaScript('window.__aureonAuto = {};');
      await _controller!.loadRequest(Uri.parse('about:blank'));
      await Future.delayed(const Duration(milliseconds: 140));
    } catch (_) {}

    if (!mounted || _stopped || token != _seqToken) return;

    await _controller!.loadRequest(Uri.parse(resolvedUrl));

    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 450),
      (_) => unawaited(_pollWebViewTick(entry, portal, token)),
    );

    await _activeCompleter!.future;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> _pollWebViewTick(
    _RunnerQueueEntry entry,
    ClaimPortalSite? portal,
    int token,
  ) async {
    if (!mounted ||
        _stopped ||
        token != _seqToken ||
        _evaluatingTick ||
        _activeCompleter == null ||
        _activeCompleter!.isCompleted ||
        _controller == null) {
      return;
    }

    final started = _itemStartedAt ?? DateTime.now();
    final totalStarted = _entryStartedAt ?? started;
    final elapsedMs = DateTime.now().difference(started).inMilliseconds;
    final totalElapsedMs =
        DateTime.now().difference(totalStarted).inMilliseconds;

    // Hard timeout when stuck without human login/CAPTCHA prompt
    if (!_waitingForUser && (elapsedMs > 38000 || totalElapsedMs > 75000)) {
      await _finishActiveWebViewEntry(
        entry,
        portal,
        status: _QueueItemStatus.skipped,
        message: 'Timed out waiting for store confirmation',
      );
      return;
    }

    // Even when waiting for user login/CAPTCHA, cap at 5 minutes
    if (_waitingForUser &&
        _lastUserWaitResetAt != null &&
        DateTime.now().difference(_lastUserWaitResetAt!).inMinutes >= 5) {
      await _finishActiveWebViewEntry(
        entry,
        portal,
        status: _QueueItemStatus.skipped,
        message: 'Timed out waiting for sign-in / verification',
      );
      return;
    }

    if (!_readyToPollItem) return;
    _evaluatingTick = true;

    try {
      final raw = await _controller!.runJavaScriptReturningResult(
        AutoClaimScripts.evaluateClaimStepJs(
          dropId: entry.drop.id,
          hintStore: entry.drop.store,
        ),
      );
      if (!mounted || _stopped || token != _seqToken) return;

      final res = AutoClaimStepResult.fromJsResult(raw);

      if (res.didAction && !_waitingForUser) {
        _itemStartedAt = DateTime.now();
      }

      if (mounted) {
        setState(() {
          entry.statusLine = res.step;
        });
      }

      if (res.status == 'claimed') {
        await _finishActiveWebViewEntry(
          entry,
          portal,
          status: _QueueItemStatus.claimed,
          message: res.step,
          verifiedByAutomation: true,
        );
        return;
      }

      if (res.status == 'already_owned') {
        await _finishActiveWebViewEntry(
          entry,
          portal,
          status: _QueueItemStatus.alreadyOwned,
          message: res.step,
          verifiedByAutomation: true,
        );
        return;
      }

      if (res.status == 'skipped') {
        await _finishActiveWebViewEntry(
          entry,
          portal,
          status: _QueueItemStatus.skipped,
          message: res.step,
        );
        return;
      }

      if (res.needsInteractiveUser) {
        if (!_waitingForUser && mounted) {
          setState(() {
            _waitingForUser = true;
            _lastUserWaitResetAt = DateTime.now();
            _bannerMessage = res.step;
          });
        }
      } else {
        if (_waitingForUser && mounted) {
          setState(() {
            _waitingForUser = false;
            final now = DateTime.now();
            _itemStartedAt = now;
            _entryStartedAt = now;
            _bannerMessage =
                'Claiming ${_currentIndex + 1} of ${_entries.length}: ${entry.drop.title}';
          });
        }
      }
    } catch (_) {
    } finally {
      _evaluatingTick = false;
    }
  }

  Future<void> _finishActiveWebViewEntry(
    _RunnerQueueEntry entry,
    ClaimPortalSite? portal, {
    required _QueueItemStatus status,
    required String message,
    bool verifiedByAutomation = false,
  }) async {
    await _bridge.flushWebViewCookies();
    if (portal != null) {
      final cookies =
          await _bridge.getWebViewCookiesForUrls(portal.effectiveCookieUrls);
      if (cookies.isNotEmpty &&
          AppState.looksLikeAuthenticatedCookies(portal.id, cookies)) {
        await widget.appState.markPortalLinked(
          portal.id,
          true,
          cookies: cookies,
        );
      }
    }

    var resolvedStatus = status;
    var resolvedMessage = message;

    if (status == _QueueItemStatus.claimed) {
      final verified = await widget.appState.markEpicDropManuallyClaimed(
        entry.drop,
        verifiedInAccount: verifiedByAutomation,
      );
      if (!verified) {
        resolvedStatus = _QueueItemStatus.skipped;
        resolvedMessage =
            'Not confirmed in ${entry.drop.store.label} account yet — kept in list';
      } else {
        resolvedMessage =
            'Verified in ${entry.drop.store.label} account ✓ — moved to Library';
      }
    } else if (status == _QueueItemStatus.alreadyOwned) {
      await widget.appState.markDropAlreadyOwned(
        entry.drop,
        note: message,
        verifiedInAccount: verifiedByAutomation,
      );
      resolvedMessage =
          'Confirmed in ${entry.drop.store.label} account ✓ — removed from drops';
    } else if (status == _QueueItemStatus.skipped) {
      await widget.appState.updateDropNote(
        entry.drop,
        status: DropClaimStatus.needsVerify,
        note: message,
      );
    }

    if (mounted) {
      setState(() {
        entry.status = resolvedStatus;
        entry.statusLine = resolvedMessage;
        _waitingForUser = false;
      });
    }

    if (_activeCompleter != null && !_activeCompleter!.isCompleted) {
      _activeCompleter!.complete();
    }
  }

  void _skipCurrentItem() {
    if (_finishedAll) return;
    if (!_supportsWebView &&
        _desktopActionCompleter != null &&
        !_desktopActionCompleter!.isCompleted) {
      setState(() {
        _entries[_currentIndex].status = _QueueItemStatus.skipped;
        _entries[_currentIndex].statusLine = 'Skipped';
      });
      _desktopActionCompleter!.complete();
      return;
    }
    if (_activeCompleter != null && !_activeCompleter!.isCompleted) {
      final entry = _entries[_currentIndex];
      final portal = AppState.resolvePortalForDrop(entry.drop);
      unawaited(
        _finishActiveWebViewEntry(
          entry,
          portal,
          status: _QueueItemStatus.skipped,
          message: 'Skipped by user',
        ),
      );
    }
  }

  Future<void> _markCurrentManuallyClaimed() async {
    if (_finishedAll) return;
    final entry = _entries[_currentIndex];
    if (!_supportsWebView &&
        _desktopActionCompleter != null &&
        !_desktopActionCompleter!.isCompleted) {
      final ok = await widget.appState.markEpicDropManuallyClaimed(entry.drop);
      if (mounted) {
        if (ok) {
          setState(() {
            entry.status = _QueueItemStatus.claimed;
            entry.statusLine = 'Verified in ${entry.drop.store.label} ✓';
          });
          _desktopActionCompleter!.complete();
        } else {
          setState(() {
            entry.statusLine =
                'Not confirmed in ${entry.drop.store.label} library yet — complete checkout or Skip';
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Could not verify "${entry.drop.title}" in your ${entry.drop.store.label} account yet.',
              ),
            ),
          );
        }
      }
      return;
    }

    var verifiedByDom = false;
    if (_controller != null) {
      try {
        final raw = await _controller!.runJavaScriptReturningResult(
          AutoClaimScripts.evaluateClaimStepJs(
            dropId: entry.drop.id,
            hintStore: entry.drop.store,
          ),
        );
        final res = AutoClaimStepResult.fromJsResult(raw);
        verifiedByDom =
            res.status == 'claimed' || res.status == 'already_owned';
      } catch (_) {}
    }

    final portal = AppState.resolvePortalForDrop(entry.drop);
    await _finishActiveWebViewEntry(
      entry,
      portal,
      status: _QueueItemStatus.claimed,
      message: verifiedByDom
          ? 'Verified in ${entry.drop.store.label} ✓'
          : 'Checking ${entry.drop.store.label} ownership...',
      verifiedByAutomation: verifiedByDom,
    );
  }

  @override
  void dispose() {
    _stopped = true;
    _pollTimer?.cancel();
    if (_activeCompleter != null && !_activeCompleter!.isCompleted) {
      _activeCompleter!.complete();
    }
    if (_desktopActionCompleter != null &&
        !_desktopActionCompleter!.isCompleted) {
      _desktopActionCompleter!.complete();
    }
    unawaited(_bridge.flushWebViewCookies());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentEntry = _entries.isNotEmpty
        ? _entries[_currentIndex.clamp(0, _entries.length - 1)]
        : null;
    final browserVisible = _showLiveBrowser || _waitingForUser;

    final claimedCount =
        _entries.where((e) => e.status == _QueueItemStatus.claimed).length;
    final ownedCount =
        _entries.where((e) => e.status == _QueueItemStatus.alreadyOwned).length;
    final doneCount = _entries
        .where((e) =>
            e.status == _QueueItemStatus.claimed ||
            e.status == _QueueItemStatus.alreadyOwned ||
            e.status == _QueueItemStatus.skipped)
        .length;

    final remainingExtrasCount = widget.additionalQueuedDrops
        .where((d) =>
            !_queuedIds.contains(d.id) &&
            d.selectedForQueue &&
            d.status != DropClaimStatus.claimed &&
            d.status != DropClaimStatus.alreadyOwned &&
            d.status != DropClaimStatus.upcoming)
        .length;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _stopped = true;
          _pollTimer?.cancel();
          unawaited(_bridge.flushWebViewCookies());
        }
      },
      child: Scaffold(
        body: GlossyObsidianBackdrop(
          child: SafeArea(
            child: Column(
              children: [
                // Header bar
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
                          onTap: () =>
                              Navigator.of(context).pop(claimedCount > 0),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AureonColors.obsidianElevated,
                              border:
                                  Border.all(color: AureonColors.borderSubtle),
                            ),
                            child: Icon(
                              _finishedAll
                                  ? Icons.check_rounded
                                  : Icons.close_rounded,
                              size: 18,
                              color: _finishedAll
                                  ? AureonColors.emeraldClaim
                                  : AureonColors.ivoryText,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _finishedAll
                                  ? 'Auto-Claim Complete'
                                  : 'Auto-Claiming ($doneCount/${_entries.length})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Outfit',
                                fontSize: 18,
                                color: AureonColors.champagne,
                              ),
                            ),
                            Text(
                              _bannerMessage,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'PlusJakartaSans',
                                fontSize: 11.5,
                                color: _waitingForUser
                                    ? AureonColors.amberWarn
                                    : AureonColors.warmGrey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_supportsWebView && !_finishedAll)
                        GlossyFilterPill(
                          label: browserVisible ? 'Hide View' : 'Watch Live',
                          selected: browserVisible,
                          icon: browserVisible
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          onTap: () => setState(
                              () => _showLiveBrowser = !_showLiveBrowser),
                        ),
                      if (_finishedAll && remainingExtrasCount > 0)
                        GlossyFilterPill(
                          label: 'Claim +$remainingExtrasCount More',
                          selected: true,
                          onTap: () {
                            _appendAdditionalQueued();
                            unawaited(_resumeAppended());
                          },
                        ),
                    ],
                  ),
                ),

                if (_pageProgress > 0 && _pageProgress < 1 && !_finishedAll)
                  LinearProgressIndicator(
                    value: _pageProgress,
                    minHeight: 2,
                    backgroundColor: Colors.transparent,
                    color: AureonColors.champagne,
                  ),

                if (_waitingForUser && !_finishedAll)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: AureonColors.amberWarn.withValues(alpha: 0.14),
                      border: Border.all(
                        color: AureonColors.amberWarn.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.touch_app_rounded,
                            size: 18, color: AureonColors.amberWarn),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            currentEntry?.statusLine ??
                                'Sign in or verify below — Aureon resumes automatically.',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AureonColors.ivoryText,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GlossyFilterPill(
                          label: 'Mark Done',
                          selected: false,
                          onTap: _markCurrentManuallyClaimed,
                        ),
                      ],
                    ),
                  ),

                // Main Workspace:
                // Full-size Chromium WebView sits underneath an opaque Dark Glass
                // Progress layer so Android Chromium hydrates React & iframes
                // cleanly while presenting a clean automated queue experience.
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_supportsWebView && _controller != null)
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(24)),
                          child: WebViewWidget(controller: _controller!),
                        ),
                      if (!browserVisible || _finishedAll || !_supportsWebView)
                        Container(
                          color: AureonColors.obsidianDeep,
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                            children: [
                              if (currentEntry != null && !_finishedAll) ...[
                                GlossyGlassCard(
                                  highlight: true,
                                  borderRadius: 24,
                                  padding: const EdgeInsets.all(16),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius:
                                            BorderRadius.circular(14),
                                        child: AureonArtwork(
                                          url: currentEntry.drop.imageUrl,
                                          fallbackUrls: [
                                            currentEntry.drop.wideImageUrl
                                          ],
                                          width: 64,
                                          height: 84,
                                          fallbackLabel:
                                              currentEntry.drop.title,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              currentEntry.drop.store.shortTag,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: 1.0,
                                                color:
                                                    AureonColors.emeraldClaim,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              currentEntry.drop.title,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontFamily: 'Outfit',
                                                fontSize: 18,
                                                color: AureonColors.ivoryText,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Row(
                                              children: [
                                                const SizedBox(
                                                  width: 13,
                                                  height: 13,
                                                  child:
                                                      CircularProgressIndicator(
                                                    strokeWidth: 1.8,
                                                    color:
                                                        AureonColors.champagne,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    currentEntry.statusLine,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      color: AureonColors
                                                          .champagneLight,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (!_supportsWebView &&
                                    _desktopResolveUrl != null) ...[
                                  const SizedBox(height: 12),
                                  GlossyGlassCard(
                                    borderRadius: 20,
                                    padding: const EdgeInsets.all(14),
                                    child: Wrap(
                                      spacing: 10,
                                      runSpacing: 10,
                                      alignment: WrapAlignment.center,
                                      children: [
                                        GlossyFilterPill(
                                          label: 'Open Store Checkout',
                                          selected: true,
                                          icon: Icons.open_in_new_rounded,
                                          onTap: () => launchUrl(
                                            Uri.parse(_desktopResolveUrl!),
                                            mode:
                                                LaunchMode.externalApplication,
                                          ),
                                        ),
                                        GlossyFilterPill(
                                          label: 'Mark Claimed ✓',
                                          selected: false,
                                          onTap: _markCurrentManuallyClaimed,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 16),
                              ] else if (_finishedAll) ...[
                                GlossyGlassCard(
                                  highlight: true,
                                  borderRadius: 24,
                                  padding: const EdgeInsets.all(20),
                                  child: Column(
                                    children: [
                                      const Icon(
                                        Icons.verified_rounded,
                                        size: 38,
                                        color: AureonColors.emeraldClaim,
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        '$claimedCount Claimed • $ownedCount In Library',
                                        style: const TextStyle(
                                          fontFamily: 'Outfit',
                                          fontSize: 22,
                                          color: AureonColors.ivoryText,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      const Text(
                                        'Claimed games were added straight into your store accounts and Aureon Vault library.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: AureonColors.warmGrey,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Wrap(
                                        spacing: 10,
                                        runSpacing: 10,
                                        alignment: WrapAlignment.center,
                                        children: [
                                          GlossyFilterPill(
                                            label: 'Back to Vault',
                                            selected: true,
                                            onTap: () => Navigator.of(context)
                                                .pop(claimedCount > 0),
                                          ),
                                          if (remainingExtrasCount > 0)
                                            GlossyFilterPill(
                                              label:
                                                  'Claim All Remaining ($remainingExtrasCount)',
                                              selected: false,
                                              onTap: () {
                                                _appendAdditionalQueued();
                                                unawaited(_resumeAppended());
                                              },
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],
                              const Text(
                                'Auto-Claim Queue',
                                style: TextStyle(
                                  fontFamily: 'Outfit',
                                  fontSize: 15,
                                  color: AureonColors.champagneLight,
                                ),
                              ),
                              const SizedBox(height: 10),
                              ..._entries.asMap().entries.map((mapEntry) {
                                final item = mapEntry.value;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: GlossyGlassCard(
                                    borderRadius: 18,
                                    highlight:
                                        item.status == _QueueItemStatus.running,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 11),
                                    child: Row(
                                      children: [
                                        _buildStatusIcon(item.status),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${item.drop.title} • ${item.drop.store.shortTag}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontFamily: 'Outfit',
                                                  fontSize: 14,
                                                  color: AureonColors.ivoryText,
                                                ),
                                              ),
                                              Text(
                                                item.statusLine,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: item.status ==
                                                          _QueueItemStatus
                                                              .claimed
                                                      ? AureonColors
                                                          .emeraldClaim
                                                      : AureonColors.warmGrey,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

                // Footer controls
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  decoration: BoxDecoration(
                    color: AureonColors.obsidianDeep,
                    border: const Border(
                      top: BorderSide(color: AureonColors.borderSubtle),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _currentUrl.isNotEmpty
                              ? _currentUrl
                              : 'Queue: $doneCount / ${_entries.length} processed',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AureonColors.mutedSlate,
                          ),
                        ),
                      ),
                      if (!_finishedAll) ...[
                        const SizedBox(width: 10),
                        GlossyFilterPill(
                          label: 'Skip',
                          selected: false,
                          onTap: _skipCurrentItem,
                        ),
                        const SizedBox(width: 8),
                        GlossyFilterPill(
                          label: 'Done / Stop',
                          selected: true,
                          onTap: () =>
                              Navigator.of(context).pop(claimedCount > 0),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _resumeAppended() async {
    await _runQueueLoop();
  }

  Widget _buildStatusIcon(_QueueItemStatus status) {
    switch (status) {
      case _QueueItemStatus.claimed:
        return const Icon(Icons.check_circle_rounded,
            size: 19, color: AureonColors.emeraldClaim);
      case _QueueItemStatus.alreadyOwned:
        return const Icon(Icons.inventory_2_outlined,
            size: 19, color: AureonColors.emeraldClaim);
      case _QueueItemStatus.running:
        return const SizedBox(
          width: 17,
          height: 17,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AureonColors.champagne,
          ),
        );
      case _QueueItemStatus.skipped:
        return const Icon(Icons.info_outline_rounded,
            size: 19, color: AureonColors.amberWarn);
      case _QueueItemStatus.queued:
        return const Icon(Icons.schedule_rounded,
            size: 19, color: AureonColors.mutedSlate);
    }
  }
}
