import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../models/game_models.dart';
import '../services/app_state.dart';
import '../theme/aureon_theme.dart';
import '../widgets/glossy_ui.dart';
import 'account_webview_screen.dart';
import 'game_detail_sheet.dart';

class VaultAutoClaimScreen extends StatelessWidget {
  final AppState appState;

  const VaultAutoClaimScreen({super.key, required this.appState});

  @override
  Widget build(BuildContext context) {
    final activeDrops = appState.freeDrops
        .where((d) => d.status != DropClaimStatus.upcoming)
        .toList();
    final upcomingDrops = appState.freeDrops
        .where((d) => d.status == DropClaimStatus.upcoming)
        .toList();

    final queueValue = activeDrops
        .where((d) =>
            d.selectedForQueue &&
            d.status != DropClaimStatus.claimed &&
            d.status != DropClaimStatus.alreadyOwned)
        .fold<double>(0.0, (s, d) => s + d.worthUsd);

    final wholeDollars = queueValue.floor();
    final cents = ((queueValue - wholeDollars) * 100).round().toString().padLeft(2, '0');

    return RefreshIndicator(
      color: AureonColors.champagne,
      backgroundColor: AureonColors.obsidianElevated,
      onRefresh: () => appState.scanFreeDrops(runAutoClaimIfEnabled: false),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(22, 6, 22, 120),
        children: [
          // Screen 3 ("Cart / 2 items awaiting checkout") homage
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
                      '${appState.activeClaimableCount} free drops ready • \$${appState.totalSavedUsd.toStringAsFixed(2)} claimed',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              GlossyFilterPill(
                label: appState.scanningDrops ? 'Scanning...' : 'Scan Drops',
                selected: false,
                icon: Icons.radar_rounded,
                onTap: () => appState.scanFreeDrops(runAutoClaimIfEnabled: false),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Background Auto-Claim Sentinel Control Panel
          GlossyGlassCard(
            borderRadius: 28,
            highlight: appState.sentinelRunning,
            padding: const EdgeInsets.all(18),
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
                        boxShadow: [
                          BoxShadow(
                            color: (appState.sentinelRunning
                                    ? AureonColors.emeraldClaim
                                    : AureonColors.amberWarn)
                                .withValues(alpha: 0.6),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        appState.sentinelRunning
                            ? 'Auto-Claim Sentinel • Active 24/7'
                            : 'Auto-Claim Sentinel • Paused',
                        style: const TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 16.5,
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
                const SizedBox(height: 6),
                Text(
                  appState.settings.lastBackgroundScanAt != null
                      ? 'Last scan: ${DateFormat('MMM d, h:mm a').format(appState.settings.lastBackgroundScanAt!.toLocal())} • Runs in background while phone sleeps'
                      : 'Monitors Epic Games, Steam 100% specials & giveaways in background.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AureonColors.warmGrey,
                  ),
                ),
                const SizedBox(height: 12),
                // Permissions & Battery Status Chips
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _StatusChip(
                      label: appState.notificationsGranted
                          ? 'Alerts Allowed'
                          : 'Allow Alerts',
                      ok: appState.notificationsGranted,
                      onTap: appState.grantAllRecommendedPermissions,
                    ),
                    _StatusChip(
                      label: appState.batteryOptimizedIgnored
                          ? 'Battery Unrestricted'
                          : 'Allow Background Run',
                      ok: appState.batteryOptimizedIgnored,
                      onTap: appState.grantAllRecommendedPermissions,
                    ),
                    _StatusChip(
                      label: appState.hasSteamCookies
                          ? 'Steam Auto-Claim Ready'
                          : 'Link Steam',
                      ok: appState.hasSteamCookies,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AccountWebViewScreen(
                            mode: WebViewFlowMode.steamLogin,
                            appState: appState,
                          ),
                        ),
                      ),
                    ),
                    _StatusChip(
                      label: appState.hasEpicSession
                          ? 'Epic Linked'
                          : 'Link Epic',
                      ok: appState.hasEpicSession,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AccountWebViewScreen(
                            mode: WebViewFlowMode.epicLogin,
                            appState: appState,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Text(
                      'Background Interval:',
                      style: TextStyle(
                        fontSize: 12,
                        color: AureonColors.warmGrey,
                      ),
                    ),
                    const Spacer(),
                    ...[15, 30, 60, 240].map((mins) {
                      final selected =
                          appState.settings.checkIntervalMinutes == mins;
                      return Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: GestureDetector(
                          onTap: () => appState.updateSettings(
                            appState.settings
                                .copyWith(checkIntervalMinutes: mins),
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              color: selected
                                  ? AureonColors.champagne
                                  : AureonColors.obsidianElevated,
                            ),
                            child: Text(
                              mins >= 60 ? '${mins ~/ 60}h' : '${mins}m',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: selected
                                    ? AureonColors.obsidianDeep
                                    : AureonColors.ivoryText,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Free Drops Queue (Screen 3 Cart Items with oval capsule artwork!)
          if (activeDrops.isEmpty && !appState.scanningDrops)
            GlossyGlassCard(
              padding: const EdgeInsets.all(22),
              child: const Text(
                'No active free drops found right now. Pull down to rescan Epic, Steam, and GamerPower.',
                style: TextStyle(color: AureonColors.warmGrey),
              ),
            )
          else
            ...activeDrops.map(
              (drop) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _VaultDropItemRow(
                  drop: drop,
                  onTap: () => GameDetailSheet.open(
                    context,
                    appState: appState,
                    drop: drop,
                  ),
                  onToggleQueue: () => appState.toggleDropSelection(drop.id),
                  onQuickOpenClaim: () async {
                    if (drop.store == StorePlatform.steam &&
                        appState.hasSteamCookies) {
                      final res = await appState.runAutoClaimPass();
                      if (context.mounted && res.summary.isNotEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(res.summary)),
                        );
                      }
                      return;
                    }
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AccountWebViewScreen(
                          mode: WebViewFlowMode.guidedClaim,
                          appState: appState,
                          dropToClaim: drop,
                        ),
                      ),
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
          // Screen 3 Total Summary Footer ("Free shipping + return | $240.00")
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
                RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: '\$$wholeDollars',
                        style: const TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 38,
                          fontWeight: FontWeight.w300,
                          color: AureonColors.champagne,
                        ),
                      ),
                      TextSpan(
                        text: '.$cents',
                        style: const TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 34,
                          fontWeight: FontWeight.w300,
                          color: AureonColors.mutedSlate,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Signature Screen 3 Slider CTA ("[ ✓ ]   Claim All Free   >>>")
          GlossySlideActionPill(
            label: 'Claim All Free Now',
            icon: Icons.check_rounded,
            busy: appState.claimingNow,
            onComplete: () async {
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

class _VaultDropItemRow extends StatelessWidget {
  final FreeDropItem drop;
  final VoidCallback onTap;
  final VoidCallback onToggleQueue;
  final VoidCallback onQuickOpenClaim;

  const _VaultDropItemRow({
    required this.drop,
    required this.onTap,
    required this.onToggleQueue,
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
          // Tall capsule product thumbnail like Screen 3 Cart!
          GlossyGlassCard(
            width: 82,
            height: 116,
            borderRadius: 42,
            highlight: !isClaimed,
            child: AureonArtwork(url: drop.imageUrl, fit: BoxFit.cover),
          ),
          const SizedBox(width: 16),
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
                const SizedBox(height: 5),
                Row(
                  children: [
                    Text(
                      drop.worthText,
                      style: const TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 19,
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
                      onTap: isClaimed ? null : onQuickOpenClaim,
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
                          drop.status == DropClaimStatus.claimed
                              ? 'Claimed'
                              : (drop.status == DropClaimStatus.alreadyOwned
                                  ? 'In Library'
                                  : (needsVerify
                                      ? '1-Tap Confirm'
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
                        child: Text(
                          'Ends ${DateFormat('MMM d').format(drop.endDate!.toLocal())}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AureonColors.mutedSlate,
                          ),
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
