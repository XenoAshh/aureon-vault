import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/game_models.dart';
import '../services/app_state.dart';
import '../services/currency_formatter.dart';
import '../theme/aureon_theme.dart';
import '../widgets/glossy_ui.dart';
import 'account_webview_screen.dart';
import 'auto_claim_runner_screen.dart';
import 'game_detail_sheet.dart';

class VaultAutoClaimScreen extends StatelessWidget {
  final AppState appState;

  const VaultAutoClaimScreen({super.key, required this.appState});

  Future<void> _launchAutoClaimRunner(
    BuildContext context, {
    required List<FreeDropItem> queue,
    List<FreeDropItem> additionalQueuedDrops = const [],
  }) async {
    if (queue.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AutoClaimRunnerScreen(
          appState: appState,
          initialQueue: queue,
          additionalQueuedDrops: additionalQueuedDrops,
        ),
      ),
    );
  }

  void _openPortalWebView(
    BuildContext context,
    ClaimPortalSite site, {
    required WebViewFlowMode mode,
    required bool openGiveawaysFirst,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AccountWebViewScreen(
          mode: mode,
          appState: appState,
          portalSite: site,
          openGiveawaysFirst: openGiveawaysFirst,
        ),
      ),
    );
  }

  void _onPortalChipTap(
      BuildContext context, ClaimPortalSite site, bool linked) {
    final authMode = site.id == 'steam'
        ? WebViewFlowMode.steamLogin
        : (site.id == 'epic'
            ? WebViewFlowMode.epicLogin
            : WebViewFlowMode.portalLogin);

    if (!linked) {
      _openPortalWebView(
        context,
        site,
        mode: authMode,
        openGiveawaysFirst: false,
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 26),
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1F1C19), Color(0xFF0C0B0A)],
          ),
          border: Border(
            top: BorderSide(color: AureonColors.borderChampagne, width: 1),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AureonColors.emeraldClaim,
                    ),
                    child: const Icon(Icons.check_rounded,
                        size: 16, color: AureonColors.obsidianDeep),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${site.name} — Logged In',
                      style: const TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 18,
                        color: AureonColors.ivoryText,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(sheetCtx).pop(),
                    icon: const Icon(Icons.close_rounded,
                        color: AureonColors.warmGrey),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Session cookies are stored securely so you stay signed in across app restarts and v1.2.0+ updates.',
                style: TextStyle(fontSize: 12, color: AureonColors.warmGrey),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  GlossyFilterPill(
                    label: 'Open Freebies Page',
                    selected: true,
                    icon: Icons.open_in_new_rounded,
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      _openPortalWebView(
                        context,
                        site,
                        mode: WebViewFlowMode.portalLogin,
                        openGiveawaysFirst: true,
                      );
                    },
                  ),
                  GlossyFilterPill(
                    label: 'Re-Sync / Switch',
                    selected: false,
                    icon: Icons.sync_rounded,
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      _openPortalWebView(
                        context,
                        site,
                        mode: authMode,
                        openGiveawaysFirst: false,
                      );
                    },
                  ),
                  GlossyFilterPill(
                    label: 'Sign Out',
                    selected: false,
                    icon: Icons.logout_rounded,
                    onTap: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      Navigator.of(sheetCtx).pop();
                      await appState.markPortalLinked(site.id, false);
                      messenger.showSnackBar(
                        SnackBar(content: Text('Signed out of ${site.name}.')),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCheckIntervalSheet(BuildContext context) {
    const options = [
      (mins: 15, label: 'Every 15 minutes (Fastest)'),
      (mins: 30, label: 'Every 30 minutes'),
      (mins: 60, label: 'Every 1 hour'),
      (mins: 120, label: 'Every 2 hours'),
      (mins: 360, label: 'Every 6 hours'),
      (mins: 720, label: 'Every 12 hours'),
      (mins: 1440, label: 'Once every 24 hours'),
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 26),
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1F1C19), Color(0xFF0C0B0A)],
          ),
          border: Border(
            top: BorderSide(color: AureonColors.borderChampagne, width: 1),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Auto-Check Frequency',
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 19,
                  color: AureonColors.champagneLight,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'How often Aureon scans Steam, Epic & claim websites in the background:',
                style: TextStyle(fontSize: 12, color: AureonColors.warmGrey),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: options.map((opt) {
                  final selected =
                      appState.settings.checkIntervalMinutes == opt.mins;
                  return GlossyFilterPill(
                    label: opt.label,
                    selected: selected,
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      appState.updateSettings(
                        appState.settings
                            .copyWith(checkIntervalMinutes: opt.mins),
                      );
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeDrops = appState.freeDrops
        .where((d) => d.status != DropClaimStatus.upcoming)
        .toList();
    final upcomingDrops = appState.freeDrops
        .where((d) => d.status == DropClaimStatus.upcoming)
        .toList();
    final eligibleQueue = activeDrops
        .where((d) =>
            d.selectedForQueue &&
            d.status != DropClaimStatus.claimed &&
            d.status != DropClaimStatus.alreadyOwned)
        .toList();

    final queueValueUsd = eligibleQueue.fold<double>(
      0.0,
      (s, d) => s + d.worthUsd,
    );
    final queueValueInrFormatted = CurrencyFormatter.formatInr(
      CurrencyFormatter.usdToInr(queueValueUsd),
    );

    return RefreshIndicator(
      color: AureonColors.champagne,
      backgroundColor: AureonColors.obsidianElevated,
      onRefresh: () => appState.scanFreeDrops(runAutoClaimIfEnabled: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(22, 6, 22, 120),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Vault',
                      style: Theme.of(context).textTheme.displayLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${appState.claimedGamesCount} claimed • ${appState.activeClaimableCount} live free games',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              GlossyFilterPill(
                label: appState.scanningDrops ? 'Updating...' : 'Live Sync',
                selected: false,
                icon: Icons.radar_rounded,
                onTap: () =>
                    appState.scanFreeDrops(runAutoClaimIfEnabled: true),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Modular 3-Cell Glassy Bento Claimed & Savings Strip
          Row(
            children: [
              Expanded(
                child: BentoGlassTile(
                  borderRadius: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  child: _StatBadge(
                    value: '${appState.claimedGamesCount}',
                    label: 'Games Claimed',
                    color: AureonColors.emeraldClaim,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: BentoGlassTile(
                  highlight: true,
                  borderRadius: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  child: _StatBadge(
                    value: '${activeDrops.length}',
                    label: 'Live Free',
                    color: AureonColors.champagne,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: BentoGlassTile(
                  borderRadius: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  child: _StatBadge(
                    value: CurrencyFormatter.formatInr(appState.totalSavedInr),
                    label: 'Total Saved',
                    color: AureonColors.ivoryText,
                  ),
                ),
              ),
            ],
          ),
          if (eligibleQueue.isNotEmpty) ...[
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => _launchAutoClaimRunner(
                context,
                queue: eligibleQueue,
              ),
              child: BentoGlassTile(
                highlight: true,
                borderRadius: 20,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color:
                            AureonColors.emeraldClaim.withValues(alpha: 0.16),
                        border: Border.all(
                          color: AureonColors.emeraldClaim,
                          width: 0.9,
                        ),
                      ),
                      child: const Icon(
                        Icons.bolt_rounded,
                        size: 19,
                        color: AureonColors.emeraldClaim,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Auto-Claim All (${eligibleQueue.length} Free Games)',
                            style: const TextStyle(
                              fontFamily: 'Outfit',
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: AureonColors.ivoryText,
                            ),
                          ),
                          Text(
                            'Automatically claims every listed game one by one • Worth $queueValueInrFormatted',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AureonColors.warmGrey,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 15,
                      color: AureonColors.champagne,
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),

          // Multi-Website Claim Portals Login Strip
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Claim Website Logins',
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 16,
                  color: AureonColors.champagneLight,
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  final count = await appState.verifyAllPortalSessions();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          '$count/${ClaimPortalSite.allPortals.length} website sessions verified ✓',
                        ),
                      ),
                    );
                  }
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: appState.linkedPortalCount > 0
                        ? AureonColors.emeraldClaim.withValues(alpha: 0.14)
                        : AureonColors.obsidianElevated,
                    border: Border.all(
                      color: appState.linkedPortalCount > 0
                          ? AureonColors.emeraldClaim.withValues(alpha: 0.45)
                          : AureonColors.borderSubtle,
                    ),
                  ),
                  child: Text(
                    '${appState.linkedPortalCount}/${ClaimPortalSite.allPortals.length} saved ✓',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: appState.linkedPortalCount > 0
                          ? AureonColors.emeraldClaim
                          : AureonColors.warmGrey,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ClaimPortalSite.allPortals.map((site) {
                final linked = appState.isPortalLinked(site.id);
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () => _onPortalChipTap(context, site, linked),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        color: linked
                            ? AureonColors.emeraldClaim.withValues(alpha: 0.16)
                            : AureonColors.obsidianElevated,
                        border: Border.all(
                          color: linked
                              ? AureonColors.emeraldClaim
                              : AureonColors.borderSubtle,
                          width: linked ? 1.1 : 0.85,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (linked)
                            Container(
                              width: 17,
                              height: 17,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: AureonColors.emeraldClaim,
                              ),
                              child: const Icon(
                                Icons.check_rounded,
                                size: 12,
                                color: AureonColors.obsidianDeep,
                              ),
                            )
                          else
                            const Icon(
                              Icons.login_rounded,
                              size: 14,
                              color: AureonColors.champagne,
                            ),
                          const SizedBox(width: 7),
                          Text(
                            site.name,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight:
                                  linked ? FontWeight.w600 : FontWeight.w500,
                              color: linked
                                  ? AureonColors.emeraldClaim
                                  : AureonColors.ivoryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),

          // Background Auto-Claim Sentinel Control Panel
          GlossyGlassCard(
            borderRadius: 26,
            highlight: appState.sentinelRunning,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: appState.sentinelRunning
                            ? AureonColors.emeraldClaim
                            : AureonColors.amberWarn,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        appState.sentinelRunning
                            ? 'Auto-Claim Sentinel • Active'
                            : 'Auto-Claim Sentinel • Paused',
                        style: const TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 16,
                          color: AureonColors.champagneLight,
                        ),
                      ),
                    ),
                    Switch.adaptive(
                      value: appState.settings.sentinelEnabled,
                      activeTrackColor: AureonColors.champagne,
                      activeThumbColor: AureonColors.obsidianDeep,
                      onChanged: (val) => appState.updateSettings(
                        appState.settings.copyWith(sentinelEnabled: val),
                      ),
                    ),
                  ],
                ),
                Text(
                  appState.settings.lastBackgroundScanAt != null
                      ? 'Updated ${DateFormat('h:mm a').format(appState.settings.lastBackgroundScanAt!.toLocal())} • Checks every ${appState.settings.checkIntervalLabel}'
                      : 'Checks Steam & Epic every ${appState.settings.checkIntervalLabel} & drops ended promos.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AureonColors.warmGrey,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _StatusChip(
                      label: appState.settings.blockPacksAndDlc
                          ? 'No Packs / DLCs'
                          : 'Allow Packs',
                      ok: appState.settings.blockPacksAndDlc,
                      onTap: () => appState.updateSettings(
                        appState.settings.copyWith(
                          blockPacksAndDlc: !appState.settings.blockPacksAndDlc,
                        ),
                      ),
                    ),
                    _StatusChip(
                      label: appState.settings.blockAiAndComicSlop
                          ? 'No AI / Comic Slop'
                          : 'Allow All Genres',
                      ok: appState.settings.blockAiAndComicSlop,
                      onTap: () => appState.updateSettings(
                        appState.settings.copyWith(
                          blockAiAndComicSlop:
                              !appState.settings.blockAiAndComicSlop,
                        ),
                      ),
                    ),
                    _StatusChip(
                      label: 'Check: ${appState.settings.checkIntervalLabel}',
                      ok: true,
                      onTap: () => _showCheckIntervalSheet(context),
                    ),
                    _StatusChip(
                      label: appState.settings.stealthBackground
                          ? 'No 24/7 Bar Icon ✓'
                          : 'Pinned Bar Guard',
                      ok: appState.settings.stealthBackground,
                      onTap: () => appState.updateSettings(
                        appState.settings.copyWith(
                          stealthBackground:
                              !appState.settings.stealthBackground,
                        ),
                      ),
                    ),
                    _StatusChip(
                      label: appState.settings.notifyOnNewFreeDrops &&
                              !appState.settings.quietMode
                          ? '1 Summary Alert'
                          : 'Alerts Muted',
                      ok: !appState.settings.notifyOnNewFreeDrops ||
                          appState.settings.quietMode,
                      onTap: () => appState.updateSettings(
                        appState.settings.copyWith(
                          notifyOnNewFreeDrops:
                              !appState.settings.notifyOnNewFreeDrops,
                        ),
                      ),
                    ),
                    _StatusChip(
                      label: appState.batteryOptimizedIgnored
                          ? 'Battery Unrestricted'
                          : 'Allow Background',
                      ok: appState.batteryOptimizedIgnored,
                      onTap: appState.grantAllRecommendedPermissions,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          if (activeDrops.isEmpty && !appState.scanningDrops)
            GlossyGlassCard(
              padding: const EdgeInsets.all(22),
              child: const Text(
                'No eligible full free games live right now (starter packs, DLCs, and AI/comic games are filtered out). Pull down anytime to check Steam & Epic.',
                style: TextStyle(color: AureonColors.warmGrey),
              ),
            )
          else
            ...activeDrops.map(
              (drop) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _VaultDropItemRow(
                  drop: drop,
                  claiming: appState.isClaimingDrop(drop.id),
                  onTap: () => GameDetailSheet.open(
                    context,
                    appState: appState,
                    drop: drop,
                  ),
                  onToggleQueue: () => appState.toggleDropSelection(drop.id),
                  onIgnore: () => appState.ignoreDrop(drop.id),
                  onQuickOpenClaim: () async {
                    final extras = eligibleQueue
                        .where((e) => e.id != drop.id)
                        .toList();
                    await _launchAutoClaimRunner(
                      context,
                      queue: [drop],
                      additionalQueuedDrops: extras,
                    );
                  },
                ),
              ),
            ),

          if (upcomingDrops.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              'Upcoming Epic Mystery Drops',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 16,
                color: AureonColors.champagneLight,
              ),
            ),
            const SizedBox(height: 10),
            ...upcomingDrops.map(
              (u) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GlossyGlassCard(
                  borderRadius: 24,
                  padding: const EdgeInsets.all(12),
                  onTap: () => GameDetailSheet.open(
                    context,
                    appState: appState,
                    drop: u,
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: AureonArtwork(
                          url: u.imageUrl,
                          width: 54,
                          height: 68,
                          fallbackLabel: u.title,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              u.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Outfit',
                                fontSize: 15,
                                color: AureonColors.ivoryText,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              u.startDate != null
                                  ? 'Unlocks ${DateFormat('MMM d • h:mm a').format(u.startDate!.toLocal())}'
                                  : 'Scheduled free drop',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AureonColors.champagne,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.schedule_rounded,
                          size: 18, color: AureonColors.warmGrey),
                    ],
                  ),
                ),
              ),
            ),
          ],

          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Queue Value Free',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AureonColors.warmGrey,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '+ Auto-Sentinel',
                      style: TextStyle(
                        fontSize: 13,
                        color: AureonColors.champagne,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  queueValueInrFormatted,
                  style: const TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 38,
                    fontWeight: FontWeight.w400,
                    color: AureonColors.champagne,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          GlossySlideActionPill(
            label: 'Claim All Free Now',
            icon: Icons.check_rounded,
            busy: appState.claimingNow,
            onComplete: () async {
              if (eligibleQueue.isNotEmpty) {
                await _launchAutoClaimRunner(context, queue: eligibleQueue);
                return;
              }
              final outcome = await appState.runAutoClaimPass();
              if (context.mounted && outcome.summary.isNotEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(outcome.summary)),
                );
              }
            },
          ),

          if (appState.claimLogs.isNotEmpty) ...[
            const SizedBox(height: 26),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Recent Auto-Claim Log',
                  style: TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 16,
                    color: AureonColors.champagneLight,
                  ),
                ),
                GestureDetector(
                  onTap: appState.clearClaimLogs,
                  child: const Text(
                    'Clear',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AureonColors.warmGrey,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...appState.claimLogs.take(10).map(
                  (log) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GlossyGlassCard(
                      borderRadius: 18,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      child: Row(
                        children: [
                          Icon(
                            log.outcome == 'claimed'
                                ? Icons.check_circle_outline_rounded
                                : Icons.notifications_active_outlined,
                            size: 18,
                            color: log.outcome == 'claimed'
                                ? AureonColors.emeraldClaim
                                : AureonColors.champagne,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  log.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Outfit',
                                    fontSize: 14,
                                    color: AureonColors.ivoryText,
                                  ),
                                ),
                                Text(
                                  '${log.store.label} • ${log.message}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AureonColors.warmGrey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  final String value;
  final String label;
  final Color color;

  const _StatBadge({
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 20,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11,
            color: AureonColors.warmGrey,
          ),
        ),
      ],
    );
  }
}

class _VaultDropItemRow extends StatelessWidget {
  final FreeDropItem drop;
  final bool claiming;
  final VoidCallback onTap;
  final VoidCallback onToggleQueue;
  final VoidCallback onIgnore;
  final VoidCallback onQuickOpenClaim;

  const _VaultDropItemRow({
    required this.drop,
    required this.claiming,
    required this.onTap,
    required this.onToggleQueue,
    required this.onIgnore,
    required this.onQuickOpenClaim,
  });

  @override
  Widget build(BuildContext context) {
    final isClaimed = drop.status == DropClaimStatus.claimed ||
        drop.status == DropClaimStatus.alreadyOwned;
    final needsVerify = drop.status == DropClaimStatus.needsVerify;

    return GestureDetector(
      onTap: onTap,
      child: Row(
        children: [
          GlossyGlassCard(
            width: 82,
            height: 112,
            borderRadius: 18,
            highlight: !isClaimed,
            child: AureonArtwork(
              url: drop.imageUrl,
              fallbackUrls: [drop.wideImageUrl],
              fit: BoxFit.cover,
              fallbackLabel: drop.title,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        drop.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 16,
                          color: AureonColors.ivoryText,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: onIgnore,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      tooltip: 'Dismiss / Hide',
                      icon: const Icon(Icons.close_rounded,
                          size: 16, color: AureonColors.mutedSlate),
                    ),
                    GestureDetector(
                      onTap: onToggleQueue,
                      child: Icon(
                        drop.selectedForQueue
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 20,
                        color: drop.selectedForQueue
                            ? AureonColors.champagne
                            : AureonColors.mutedSlate,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      drop.worthInrFormatted,
                      style: const TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 18,
                        color: AureonColors.champagne,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '-> FREE • ${drop.store.shortTag}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AureonColors.emeraldClaim,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    GestureDetector(
                      onTap: (isClaimed || claiming) ? null : onQuickOpenClaim,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          color: isClaimed
                              ? AureonColors.emeraldClaim.withValues(alpha: 0.14)
                              : AureonColors.obsidianElevated,
                          border: Border.all(
                            color: isClaimed
                                ? AureonColors.emeraldClaim
                                : (needsVerify
                                    ? AureonColors.champagne
                                    : AureonColors.borderSubtle),
                            width: 0.85,
                          ),
                        ),
                        child: Text(
                          claiming
                              ? 'Claiming...'
                              : (drop.status == DropClaimStatus.claimed
                                  ? 'Claimed'
                                  : (drop.status == DropClaimStatus.alreadyOwned
                                      ? 'In Library'
                                      : 'Auto-Claim')),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: isClaimed
                                ? AureonColors.emeraldClaim
                                : AureonColors.champagneLight,
                          ),
                        ),
                      ),
                    ),
                    if (drop.endDate != null) ...[
                      const SizedBox(width: 10),
                      Flexible(
                        child: Builder(
                          builder: (_) {
                            final remaining =
                                drop.endDate!.toUtc().difference(DateTime.now().toUtc());
                            final urgent = !isClaimed &&
                                remaining.inMinutes > 0 &&
                                remaining.inHours <= 24;
                            final label = urgent
                                ? 'Ends in ${remaining.inHours.clamp(1, 24)}h ⚡'
                                : 'Ends ${DateFormat('MMM d').format(drop.endDate!.toLocal())}';
                            return Text(
                              label,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight:
                                    urgent ? FontWeight.w600 : FontWeight.w400,
                                color: urgent
                                    ? AureonColors.amberWarn
                                    : AureonColors.mutedSlate,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final bool ok;
  final VoidCallback onTap;

  const _StatusChip({
    required this.label,
    required this.ok,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: (ok ? AureonColors.emeraldClaim : AureonColors.amberWarn)
              .withValues(alpha: 0.14),
          border: Border.all(
            color: (ok ? AureonColors.emeraldClaim : AureonColors.amberWarn)
                .withValues(alpha: 0.5),
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              ok ? Icons.check_circle_rounded : Icons.touch_app_rounded,
              size: 13,
              color: ok ? AureonColors.emeraldClaim : AureonColors.amberWarn,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: ok ? AureonColors.emeraldClaim : AureonColors.amberWarn,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
