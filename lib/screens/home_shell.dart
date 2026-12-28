import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../services/app_state.dart';
import '../theme/aureon_theme.dart';
import '../widgets/desktop_market_widgets.dart';
import '../widgets/glossy_ui.dart';
import 'accounts_hub_sheet.dart';
import 'deals_screen.dart';
import 'library_screen.dart';
import 'vault_autoclaim_screen.dart';

class HomeShell extends StatefulWidget {
  final AppState appState;

  const HomeShell({super.key, required this.appState});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !widget.appState.initializing) {
      widget.appState.scanFreeDrops(runAutoClaimIfEnabled: true);
    }
  }

  Future<void> _openPcPriceLookupDialog() async {
    final ctrl = TextEditingController();
    String searchedTitle = '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AureonColors.obsidianElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
            side: const BorderSide(color: AureonColors.borderChampagne),
          ),
          title: const Row(
            children: [
              Icon(Icons.candlestick_chart_rounded,
                  color: AureonColors.champagne),
              SizedBox(width: 10),
              Text(
                'PC Market & Historical Low Lookup',
                style: TextStyle(
                  fontFamily: 'Outfit',
                  color: AureonColors.champagneLight,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 560,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: ctrl,
                  onSubmitted: (v) =>
                      setDialogState(() => searchedTitle = v.trim()),
                  style: const TextStyle(color: AureonColors.ivoryText),
                  decoration: InputDecoration(
                    hintText: 'Enter any PC game title (e.g. Cyberpunk 2077)...',
                    hintStyle: const TextStyle(color: AureonColors.mutedSlate),
                    filled: true,
                    fillColor: AureonColors.obsidianDeep,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide:
                          const BorderSide(color: AureonColors.borderSubtle),
                    ),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.search_rounded,
                          color: AureonColors.champagne),
                      onPressed: () =>
                          setDialogState(() => searchedTitle = ctrl.text.trim()),
                    ),
                  ),
                ),
                if (searchedTitle.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  DesktopPriceHistoryPanel(
                    key: ValueKey(searchedTitle),
                    appState: widget.appState,
                    title: searchedTitle,
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close',
                  style: TextStyle(color: AureonColors.warmGrey)),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        if (widget.appState.initializing) {
          return Scaffold(
            body: GlossyObsidianBackdrop(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.asset(
                        'assets/images/aureon_logo.png',
                        width: 68,
                        height: 68,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Aureon',
                      style: TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 38,
                        fontWeight: FontWeight.w400,
                        color: AureonColors.champagne,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: AureonColors.champagne,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final pages = [
          LibraryScreen(
            appState: widget.appState,
            onOpenVault: () => _selectTab(2),
          ),
          DealsScreen(appState: widget.appState),
          VaultAutoClaimScreen(appState: widget.appState),
        ];

        final useDesktopSidebar = widget.appState.isWindowsPc &&
            MediaQuery.of(context).size.width >= 840;
        final showMarketWatchRail = useDesktopSidebar &&
            MediaQuery.of(context).size.width >= 1180;

        if (useDesktopSidebar) {
          return Scaffold(
            body: GlossyObsidianBackdrop(
              glowAlignment: _tabIndex == 0
                  ? const Alignment(0.55, -0.55)
                  : (_tabIndex == 1
                      ? const Alignment(-0.55, -0.4)
                      : const Alignment(0.15, -0.65)),
              child: SafeArea(
                child: Row(
                  children: [
                    DesktopRailSidebar(
                      appState: widget.appState,
                      selectedTab: _tabIndex,
                      onSelectTab: _selectTab,
                      onOpenAccounts: () =>
                          AccountsHubSheet.show(context, widget.appState),
                      onQuickLookup: _openPcPriceLookupDialog,
                    ),
                    Expanded(
                      child: RepaintBoundary(
                        child: IndexedStack(
                          index: _tabIndex,
                          children: pages,
                        ),
                      ),
                    ),
                    if (showMarketWatchRail)
                      DesktopMarketWatchRail(
                        appState: widget.appState,
                        onOpenCustomLookup: _openPcPriceLookupDialog,
                      ),
                  ],
                ),
              ),
            ),
          );
        }

        return Scaffold(
          body: GlossyObsidianBackdrop(
            glowAlignment: _tabIndex == 0
                ? const Alignment(0.55, -0.55)
                : (_tabIndex == 1
                    ? const Alignment(-0.55, -0.4)
                    : const Alignment(0.15, -0.65)),
            child: SafeArea(
              bottom: false,
              child: Stack(
                children: [
                  Column(
                    children: [
                      AureonTopBar(
                        badgeCount: widget.appState.activeClaimableCount,
                        sentinelActive: widget.appState.sentinelRunning,
                        onMenuTap: () =>
                            AccountsHubSheet.show(context, widget.appState),
                        onVaultTap: () => _selectTab(2),
                      ),
                      Expanded(
                        child: RepaintBoundary(
                          child: IndexedStack(
                            index: _tabIndex,
                            children: pages,
                          ),
                        ),
                      ),
                    ],
                  ),
                  // Soft unified bottom gradient fade so scrolling items fade smoothly behind floating dock
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 92,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              AureonColors.obsidianDeep.withValues(alpha: 0.72),
                              AureonColors.obsidianDeep,
                            ],
                            stops: const [0.0, 0.55, 1.0],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // GPU-fast glossy pill bottom navigation dock
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 20,
                    child: SafeArea(
                      top: false,
                      child: RepaintBoundary(
                        child: Container(
                          height: 64,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(36),
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color(0xF226221D),
                                Color(0xFA161310),
                                Color(0xFC0E0C0A),
                              ],
                              stops: [0.0, 0.52, 1.0],
                            ),
                            border: Border.all(
                              color: AureonColors.borderChampagne,
                              width: 0.9,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: AureonColors.shadowWarmDeep,
                                blurRadius: 22,
                                offset: Offset(0, 10),
                              ),
                              BoxShadow(
                                color: Color(0x20E5C5A3),
                                blurRadius: 12,
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              _NavItem(
                                label: 'Library',
                                icon: Icons.grid_view_rounded,
                                selected: _tabIndex == 0,
                                onTap: () => _selectTab(0),
                              ),
                              _NavItem(
                                label: 'Deals',
                                icon: Icons.local_offer_outlined,
                                selected: _tabIndex == 1,
                                onTap: () => _selectTab(1),
                              ),
                              _NavItem(
                                label: 'Auto-Claim',
                                icon: Icons.auto_awesome_rounded,
                                badge: widget.appState.activeClaimableCount,
                                selected: _tabIndex == 2,
                                onTap: () => _selectTab(2),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _selectTab(int idx) {
    HapticFeedback.selectionClick();
    setState(() => _tabIndex = idx);
    if (idx == 2) {
      unawaited(widget.appState.verifyAndPruneClaimedDrops());
      widget.appState.scanFreeDrops(runAutoClaimIfEnabled: true);
    }
  }
}

class _NavItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  const _NavItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          focusColor: AureonColors.champagne.withValues(alpha: 0.28),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: selected
                  ? const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AureonColors.champagneLight,
                        AureonColors.champagne,
                        AureonColors.champagneDeep,
                      ],
                      stops: [0.0, 0.55, 1.0],
                    )
                  : null,
              boxShadow: selected
                  ? const [
                      BoxShadow(
                        color: AureonColors.shadowChampagne,
                        blurRadius: 10,
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 17.5,
                  color: selected
                      ? AureonColors.obsidianDeep
                      : AureonColors.warmGrey,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? AureonColors.obsidianDeep
                          : AureonColors.ivoryText,
                    ),
                  ),
                ),
                if (badge > 0 && !selected) ...[
                  const SizedBox(width: 5),
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AureonColors.champagne,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
