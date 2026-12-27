import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/game_models.dart';
import '../services/app_state.dart';
import '../theme/aureon_theme.dart';
import '../widgets/desktop_market_widgets.dart';
import '../widgets/glossy_ui.dart';
import 'account_webview_screen.dart';

class GameDetailSheet extends StatefulWidget {
  final AppState appState;
  final LibraryGame? libraryGame;
  final GameDeal? deal;
  final FreeDropItem? drop;

  const GameDetailSheet({
    super.key,
    required this.appState,
    this.libraryGame,
    this.deal,
    this.drop,
  });

  static Future<void> open(
    BuildContext context, {
    required AppState appState,
    LibraryGame? libraryGame,
    GameDeal? deal,
    FreeDropItem? drop,
  }) {
    return Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        transitionDuration: Duration(
            milliseconds: appState.settings.fastAnimations ? 100 : 170),
        reverseTransitionDuration: Duration(
            milliseconds: appState.settings.fastAnimations ? 85 : 135),
        pageBuilder: (_, _, _) => GameDetailSheet(
          appState: appState,
          libraryGame: libraryGame,
          deal: deal,
          drop: drop,
        ),
        transitionsBuilder: (_, anim, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
          child: child,
        ),
      ),
    );
  }

  @override
  State<GameDetailSheet> createState() => _GameDetailSheetState();
}

class _GameDetailSheetState extends State<GameDetailSheet> {
  bool _busy = false;

  String get _title =>
      widget.drop?.title ??
      widget.deal?.title ??
      widget.libraryGame?.title ??
      'Game';

  String get _imageUrl {
    final wide = widget.drop?.wideImageUrl ??
        widget.deal?.headerUrl ??
        widget.libraryGame?.headerUrl ??
        '';
    final thumb = widget.drop?.imageUrl ??
        widget.deal?.thumbUrl ??
        widget.libraryGame?.imageUrl ??
        '';
    return wide.isNotEmpty ? wide : thumb;
  }

  String get _targetUrl =>
      widget.drop?.claimUrl ??
      widget.deal?.dealUrl ??
      widget.libraryGame?.storeUrl ??
      '';

  String get _calloutOne {
    if (widget.drop != null) {
      return '${widget.drop!.store.label} • ${widget.drop!.worthInrFormatted} Free';
    }
    if (widget.deal != null) {
      return '${widget.deal!.savingsPercent}% Off • ${widget.deal!.storeName}';
    }
    return '${widget.libraryGame?.store.label ?? 'Vault'} • ${widget.libraryGame?.playtimeFormatted ?? 'Owned'}';
  }

  String get _calloutTwo {
    if (widget.drop != null) {
      return widget.drop!.status == DropClaimStatus.claimed
          ? 'Auto-Claimed'
          : (widget.drop!.status == DropClaimStatus.upcoming
              ? 'Upcoming Drop'
              : 'Free to Keep');
    }
    if (widget.deal != null) {
      final rating = widget.deal!.steamRatingPercent > 0
          ? '${widget.deal!.steamRatingPercent}% Positive'
          : (widget.deal!.metacriticScore > 0
              ? 'Meta ${widget.deal!.metacriticScore}'
              : 'Deal ${widget.deal!.dealRating.toStringAsFixed(1)}/10');
      return '${widget.deal!.salePriceFormatted} • $rating';
    }
    return widget.libraryGame?.claimedViaSentinel == true
        ? 'Claimed by Sentinel'
        : 'Unified Library';
  }

  String get _description {
    if (widget.drop != null) {
      return widget.drop!.description.isNotEmpty
          ? widget.drop!.description
          : widget.drop!.instructions;
    }
    if (widget.deal != null) {
      return 'Regularly ${widget.deal!.normalPriceFormatted}, now discounted ${widget.deal!.savingsPercent}% on ${widget.deal!.storeName}. Tap the glossy disc to open checkout.';
    }
    return 'Synced directly from your ${widget.libraryGame?.store.label ?? ''} account into Aureon Unified Vault.';
  }

  Future<void> _handlePrimaryAction() async {
    if (widget.libraryGame != null &&
        widget.libraryGame!.installedOnPc &&
        (widget.libraryGame!.launchUri?.isNotEmpty ?? false)) {
      await launchUrl(Uri.parse(widget.libraryGame!.launchUri!));
      return;
    }

    if (widget.drop != null &&
        widget.drop!.status != DropClaimStatus.claimed &&
        widget.drop!.status != DropClaimStatus.upcoming) {
      setState(() => _busy = true);
      final res = await widget.appState.claimSingleDrop(widget.drop!);
      if (!mounted) return;
      setState(() => _busy = false);

      if (res.claimed) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res.message)),
        );
        Navigator.of(context).pop();
        return;
      }
      if (res.alreadyOwned) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res.message)),
        );
        return;
      }

      final targetDrop = (res.resolvedUrl != null && res.resolvedUrl!.isNotEmpty)
          ? widget.drop!.copyWith(claimUrl: res.resolvedUrl)
          : widget.drop!;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AccountWebViewScreen(
            mode: WebViewFlowMode.guidedClaim,
            appState: widget.appState,
            dropToClaim: targetDrop,
          ),
        ),
      );
      return;
    }

    if (_targetUrl.isNotEmpty) {
      await launchUrl(Uri.parse(_targetUrl),
          mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = _title.split(' ');
    final firstLine =
        words.length > 2 ? words.take(2).join(' ') : words.first;
    final secondLine = words.length > 2
        ? words.skip(2).join(' ')
        : (words.length > 1 ? words.skip(1).join(' ') : '');

    final isInstalledPc = widget.libraryGame?.installedOnPc == true;
    final ctaLabel = widget.drop != null
        ? (widget.drop!.status == DropClaimStatus.claimed ? 'Owned' : 'Claim')
        : (widget.deal != null ? 'Get' : (isInstalledPc ? 'Play' : 'Open'));
    final ctaIcon = widget.drop != null
        ? Icons.auto_awesome_rounded
        : (widget.deal != null
            ? Icons.local_mall_outlined
            : (isInstalledPc
                ? Icons.play_arrow_rounded
                : Icons.open_in_new_rounded));

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GlossyObsidianBackdrop(
        glowAlignment: const Alignment(0.15, -0.15),
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AureonTopBar(
                    badgeCount: widget.appState.activeClaimableCount,
                    sentinelActive: widget.appState.sentinelRunning,
                    onMenuTap: () => Navigator.of(context).pop(),
                    onBackTap: () => Navigator.of(context).pop(),
                    onVaultTap: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 6, 24, 120),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            firstLine,
                            style: Theme.of(context).textTheme.displayLarge,
                          ),
                          if (secondLine.isNotEmpty)
                            Align(
                              alignment: Alignment.centerRight,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  secondLine,
                                  textAlign: TextAlign.right,
                                  style: Theme.of(context)
                                      .textTheme
                                      .displayLarge
                                      ?.copyWith(fontSize: 38),
                                ),
                              ),
                            ),
                          const SizedBox(height: 22),
                          SizedBox(
                            height: 320,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Center(
                                  child: GlossyGlassCard(
                                    width: 240,
                                    height: 300,
                                    borderRadius: 120,
                                    highlight: true,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        AureonArtwork(
                                          url: _imageUrl,
                                          fallbackUrls:
                                              widget.libraryGame?.fallbackUrls ??
                                                  const [],
                                          fit: BoxFit.cover,
                                          fallbackLabel: _title,
                                        ),
                                        DecoratedBox(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: [
                                                Colors.black
                                                    .withValues(alpha: 0.15),
                                                Colors.transparent,
                                                AureonColors.obsidianDeep
                                                    .withValues(alpha: 0.78),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Positioned(
                                  left: 0,
                                  top: 34,
                                  child: GlossyCalloutNode(
                                    text: _calloutOne,
                                    arrowOnRight: true,
                                    onTap: _handlePrimaryAction,
                                  ),
                                ),
                                Positioned(
                                  right: 0,
                                  bottom: 44,
                                  child: GlossyCalloutNode(
                                    text: _calloutTwo,
                                    arrowOnRight: false,
                                    onTap: _handlePrimaryAction,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 22),
                          GlossyGlassCard(
                            borderRadius: 24,
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        'Overview',
                                        style: TextStyle(
                                          fontFamily: 'Outfit',
                                          fontSize: 16,
                                          color: AureonColors.champagne,
                                        ),
                                      ),
                                    ),
                                    if (widget.deal != null)
                                      IconButton(
                                        onPressed: () {
                                          widget.appState
                                              .toggleWatchlist(widget.deal!);
                                          setState(() {});
                                        },
                                        icon: Icon(
                                          widget.appState.isWatchlisted(
                                                  widget.deal!.dealId)
                                              ? Icons.star_rounded
                                              : Icons.star_border_rounded,
                                          color: AureonColors.champagne,
                                          size: 20,
                                        ),
                                      ),
                                    if (_targetUrl.isNotEmpty)
                                      IconButton(
                                        onPressed: () async {
                                          await Clipboard.setData(
                                              ClipboardData(text: _targetUrl));
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                    'Store link copied to clipboard!'),
                                              ),
                                            );
                                          }
                                        },
                                        icon: const Icon(
                                          Icons.copy_rounded,
                                          color: AureonColors.warmGrey,
                                          size: 18,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _description,
                                  style: const TextStyle(
                                    fontFamily: 'PlusJakartaSans',
                                    fontSize: 13.5,
                                    height: 1.5,
                                    color: AureonColors.warmGrey,
                                  ),
                                ),
                                if (widget.deal != null) ...[
                                  const SizedBox(height: 14),
                                  Row(
                                    children: [
                                      Text(
                                        widget.deal!.normalPriceFormatted,
                                        style: const TextStyle(
                                          decoration:
                                              TextDecoration.lineThrough,
                                          color: AureonColors.mutedSlate,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        widget.deal!.salePriceFormatted,
                                        style: const TextStyle(
                                          fontFamily: 'Outfit',
                                          fontSize: 24,
                                          color: AureonColors.champagneLight,
                                        ),
                                      ),
                                      const Spacer(),
                                      GlossyFilterPill(
                                        label: '-${widget.deal!.savingsPercent}%',
                                        selected: true,
                                        onTap: _handlePrimaryAction,
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (widget.appState.isWindowsPc) ...[
                            const SizedBox(height: 16),
                            DesktopPriceHistoryPanel(
                              appState: widget.appState,
                              title: _title,
                              cheapSharkGameId: widget.deal?.cheapSharkGameId,
                              steamAppId: widget.deal?.steamAppId ??
                                  widget.libraryGame?.steamAppId ??
                                  widget.drop?.steamAppId,
                              currentInrHint:
                                  widget.deal?.effectiveSaleInr ?? 0,
                              normalInrHint: widget.deal?.effectiveNormalInr ??
                                  (widget.libraryGame?.estimatedInr ?? 0),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              // Signature bottom-right brushed-metal circular CTA disc (Screen 2 "Buy")
              Positioned(
                right: 26,
                bottom: 26,
                child: GlossyBrushedDiscButton(
                  icon: ctaIcon,
                  label: ctaLabel,
                  loading: _busy,
                  size: 92,
                  onTap: _handlePrimaryAction,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
