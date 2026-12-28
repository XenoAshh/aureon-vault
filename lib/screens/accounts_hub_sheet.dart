import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/game_models.dart';
import '../services/app_state.dart';
import '../services/currency_formatter.dart';
import '../theme/aureon_theme.dart';
import '../widgets/glossy_ui.dart';
import 'account_webview_screen.dart';

class AccountsHubSheet extends StatefulWidget {
  final AppState appState;

  const AccountsHubSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    final fast = appState.settings.fastAnimations;
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: AureonColors.shadowWarmDeep.withValues(alpha: 0.78),
      sheetAnimationStyle: AnimationStyle(
        duration: Duration(milliseconds: fast ? 110 : 175),
        reverseDuration: Duration(milliseconds: fast ? 90 : 135),
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
      builder: (_) => AccountsHubSheet(appState: appState),
    );
  }

  @override
  State<AccountsHubSheet> createState() => _AccountsHubSheetState();
}

class _AccountsHubSheetState extends State<AccountsHubSheet> {
  final TextEditingController _steamIdCtrl = TextEditingController();
  final TextEditingController _steamKeyCtrl = TextEditingController();
  bool _linkingManual = false;
  bool _showManualSteam = false;

  @override
  void dispose() {
    _steamIdCtrl.dispose();
    _steamKeyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: widget.appState,
        builder: (context, _) {
          final steam = widget.appState.steamAccount;
          final epic = widget.appState.epicAccount;
          final settings = widget.appState.settings;

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.9,
            ),
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF1F1C19),
                  Color(0xFF0C0B0A),
                ],
              ),
              border: Border(
                top: BorderSide(color: AureonColors.borderChampagne, width: 1),
              ),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  24 + MediaQuery.of(context).viewInsets.bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          color: AureonColors.warmGrey.withValues(alpha: 0.45),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: Image.asset(
                            'assets/images/aureon_logo.png',
                            width: 38,
                            height: 38,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Accounts & Sentinel',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium
                                    ?.copyWith(fontSize: 26),
                              ),
                              const Text(
                                'Fast-link stores, permissions & sleep options',
                                style: TextStyle(
                                  color: AureonColors.warmGrey,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded,
                              color: AureonColors.warmGrey),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Steam Account Card
                    GlossyGlassCard(
                      borderRadius: 24,
                      highlight: steam.isConnected,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.videogame_asset_rounded,
                                  color: AureonColors.steamAccent),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        if (steam.isConnected) ...[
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
                                          ),
                                          const SizedBox(width: 7),
                                        ],
                                        Flexible(
                                          child: Text(
                                            steam.isConnected
                                                ? steam.displayName
                                                : 'Steam Account',
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontFamily: 'Outfit',
                                              fontSize: 17,
                                              color: AureonColors.ivoryText,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      steam.isConnected
                                          ? '${steam.gameCount} games • ${steam.authMethod}'
                                          : 'Not signed in',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AureonColors.warmGrey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (steam.isConnected)
                                IconButton(
                                  icon: const Icon(Icons.logout_rounded,
                                      size: 18, color: AureonColors.coralAlert),
                                  onPressed: () => widget.appState
                                      .disconnectAccount(StorePlatform.steam),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              GlossyFilterPill(
                                label: steam.isConnected
                                    ? 'Re-Sync Steam'
                                    : 'Sign In via Steam',
                                selected: true,
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => AccountWebViewScreen(
                                      mode: WebViewFlowMode.steamLogin,
                                      appState: widget.appState,
                                    ),
                                  ),
                                ),
                              ),
                              GlossyFilterPill(
                                label: _showManualSteam
                                    ? 'Hide Manual'
                                    : 'SteamID / API Key',
                                selected: false,
                                onTap: () => setState(
                                    () => _showManualSteam = !_showManualSteam),
                              ),
                            ],
                          ),
                          if (_showManualSteam) ...[
                            const SizedBox(height: 12),
                            TextField(
                              controller: _steamIdCtrl,
                              style: const TextStyle(
                                  color: AureonColors.ivoryText, fontSize: 13),
                              decoration: InputDecoration(
                                labelText: 'SteamID64 or Profile Vanity URL',
                                labelStyle: const TextStyle(
                                    color: AureonColors.warmGrey, fontSize: 12),
                                filled: true,
                                fillColor: AureonColors.obsidianDeep,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: const BorderSide(
                                      color: AureonColors.borderSubtle),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _steamKeyCtrl,
                              style: const TextStyle(
                                  color: AureonColors.ivoryText, fontSize: 13),
                              decoration: InputDecoration(
                                labelText:
                                    'Optional Steam Web API Key (full list)',
                                labelStyle: const TextStyle(
                                    color: AureonColors.warmGrey, fontSize: 12),
                                filled: true,
                                fillColor: AureonColors.obsidianDeep,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: const BorderSide(
                                      color: AureonColors.borderSubtle),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            GlossyFilterPill(
                              label: _linkingManual
                                  ? 'Linking...'
                                  : 'Link Steam Profile',
                              selected: true,
                              onTap: () async {
                                if (_linkingManual) return;
                                final messenger = ScaffoldMessenger.of(context);
                                setState(() => _linkingManual = true);
                                final err = await widget.appState
                                    .connectSteamManual(
                                  idOrVanityUrl: _steamIdCtrl.text,
                                  optionalApiKey: _steamKeyCtrl.text,
                                );
                                if (mounted) {
                                  setState(() => _linkingManual = false);
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(err ??
                                          'Steam profile linked successfully!'),
                                    ),
                                  );
                                }
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Epic Games Account Card
                    GlossyGlassCard(
                      borderRadius: 24,
                      highlight: epic.isConnected,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.bolt_rounded,
                                  color: AureonColors.champagne),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        if (epic.isConnected) ...[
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
                                          ),
                                          const SizedBox(width: 7),
                                        ],
                                        Flexible(
                                          child: Text(
                                            epic.isConnected
                                                ? epic.displayName
                                                : 'Epic Games Account',
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontFamily: 'Outfit',
                                              fontSize: 17,
                                              color: AureonColors.ivoryText,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      epic.isConnected
                                          ? '${epic.gameCount} games synced • ${epic.authMethod}'
                                          : 'Not signed in',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AureonColors.warmGrey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (epic.isConnected)
                                IconButton(
                                  icon: const Icon(Icons.logout_rounded,
                                      size: 18, color: AureonColors.coralAlert),
                                  onPressed: () => widget.appState
                                      .disconnectAccount(StorePlatform.epic),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          GlossyFilterPill(
                            label: epic.isConnected
                                ? 'Re-Sync Epic Library'
                                : 'Sign In via Epic Games',
                            selected: true,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => AccountWebViewScreen(
                                  mode: WebViewFlowMode.epicLogin,
                                  appState: widget.appState,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Sentinel & Experience Options
                    GlossyGlassCard(
                      borderRadius: 24,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Sentinel & Preferences',
                            style: TextStyle(
                              fontFamily: 'Outfit',
                              fontSize: 17,
                              color: AureonColors.champagneLight,
                            ),
                          ),
                          const SizedBox(height: 6),
                          _OptionSwitchRow(
                            title: 'Block Starter Packs & DLCs',
                            subtitle:
                                'Claim standalone full games only (skip add-on packs)',
                            value: settings.blockPacksAndDlc,
                            onChanged: (v) => widget.appState.updateSettings(
                              settings.copyWith(blockPacksAndDlc: v),
                            ),
                          ),
                          _OptionSwitchRow(
                            title: 'Block AI & Comic/VN Slop',
                            subtitle:
                                'Reject AI-generated, comic, visual novel & asset-flip games',
                            value: settings.blockAiAndComicSlop,
                            onChanged: (v) => widget.appState.updateSettings(
                              settings.copyWith(blockAiAndComicSlop: v),
                            ),
                          ),
                          _OptionSwitchRow(
                            title: 'Summary Notifications',
                            subtitle:
                                'Max 1 single alert for new games (keep OFF for zero alerts)',
                            value: settings.notifyOnNewFreeDrops &&
                                !settings.quietMode,
                            onChanged: (v) => widget.appState.updateSettings(
                              settings.copyWith(
                                notifyOnNewFreeDrops: v,
                                quietMode: !v,
                              ),
                            ),
                          ),
                          _OptionSwitchRow(
                            title: 'GOG & Indie Giveaways',
                            subtitle:
                                'Also scan GamerPower freebies beyond Steam & Epic',
                            value: settings.watchGogGiveaways,
                            onChanged: (v) => widget.appState.updateSettings(
                              settings.copyWith(watchGogGiveaways: v),
                            ),
                          ),
                          _OptionSwitchRow(
                            title: 'Hide 24/7 Notification Icon',
                            subtitle:
                                'Silent Android background checks (zero circling status-bar icon)',
                            value: settings.stealthBackground,
                            onChanged: (v) => widget.appState.updateSettings(
                              settings.copyWith(stealthBackground: v),
                            ),
                          ),
                          _OptionSwitchRow(
                            title: 'Ultra-Fast Instant UI',
                            subtitle: 'Shorten modal & slide durations to minimum',
                            value: settings.fastAnimations,
                            onChanged: (v) => widget.appState.updateSettings(
                              settings.copyWith(fastAnimations: v),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Auto-Check Frequency',
                            style: TextStyle(
                              fontFamily: 'Outfit',
                              fontSize: 14,
                              color: AureonColors.ivoryText,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Checks Steam, Epic & portals every ${settings.checkIntervalLabel}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AureonColors.warmGrey,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: const [
                              (mins: 15, label: '15m'),
                              (mins: 30, label: '30m'),
                              (mins: 60, label: '1h'),
                              (mins: 120, label: '2h'),
                              (mins: 360, label: '6h'),
                              (mins: 720, label: '12h'),
                              (mins: 1440, label: '24h'),
                            ].map((opt) {
                              final selected =
                                  settings.checkIntervalMinutes == opt.mins;
                              return GlossyFilterPill(
                                label: opt.label,
                                selected: selected,
                                onTap: () => widget.appState.updateSettings(
                                  settings.copyWith(
                                      checkIntervalMinutes: opt.mins),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              GlossyFilterPill(
                                label: 'Allow All Permissions',
                                selected: true,
                                icon: Icons.verified_user_outlined,
                                onTap: () async {
                                  final messenger =
                                      ScaffoldMessenger.of(context);
                                  await widget.appState
                                      .grantAllRecommendedPermissions();
                                  if (mounted) {
                                    messenger.showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Permissions updated & background Sentinel active!',
                                        ),
                                      ),
                                    );
                                  }
                                },
                              ),
                              if (widget.appState.isWindowsPc)
                                GlossyFilterPill(
                                  label: 'Sync Installed PC Games',
                                  selected: false,
                                  icon: Icons.computer_rounded,
                                  onTap: () async {
                                    final messenger =
                                        ScaffoldMessenger.of(context);
                                    final count = await widget.appState
                                        .syncPcLocalGames();
                                    if (mounted) {
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Found $count installed Steam/Epic games on PC!',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                ),
                              GlossyFilterPill(
                                label: 'Test Alert',
                                selected: false,
                                icon: Icons.notifications_active_outlined,
                                onTap: () async {
                                  await widget.appState.sendTestNotification();
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Clean Steam + Epic Vault Worth Breakdown (INR)
                    Builder(
                      builder: (context) {
                        final worth =
                            widget.appState.computeLibraryWorthBreakdown();
                        return GlossyGlassCard(
                          borderRadius: 22,
                          padding: const EdgeInsets.all(15),
                          child: Row(
                            children: [
                              const Icon(Icons.diamond_outlined,
                                  color: AureonColors.champagne, size: 22),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      worth.totalValueInr > 0
                                          ? '${CurrencyFormatter.formatInr(worth.totalValueInr)} • ${worth.rankTitle}'
                                          : 'Vault Net Worth (${worth.totalGames} Games)',
                                      style: const TextStyle(
                                        fontFamily: 'Outfit',
                                        fontSize: 15.5,
                                        color: AureonColors.ivoryText,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Steam ${CurrencyFormatter.formatCompactInr(worth.steamValueInr)} + Epic ${CurrencyFormatter.formatCompactInr(worth.epicValueInr)} • Saved ${CurrencyFormatter.formatCompactInr(worth.freeClaimedValueInr)}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AureonColors.warmGrey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () => widget.appState
                                    .enrichLibraryValuations(maxGames: 120),
                                icon: widget.appState.valuatingLibrary
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 1.6,
                                          color: AureonColors.champagne,
                                        ),
                                      )
                                    : const Icon(Icons.refresh_rounded,
                                        size: 18, color: AureonColors.champagne),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),

                    // Saved Website Sessions & Portable Backup
                    GlossyGlassCard(
                      borderRadius: 22,
                      padding: const EdgeInsets.all(15),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.key_rounded,
                                  color: AureonColors.emeraldClaim, size: 19),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Saved Logins & Update Backup',
                                  style: TextStyle(
                                    fontFamily: 'Outfit',
                                    fontSize: 16,
                                    color: AureonColors.ivoryText,
                                  ),
                                ),
                              ),
                              Text(
                                '${widget.appState.linkedPortalCount}/${ClaimPortalSite.allPortals.length} ✓',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AureonColors.emeraldClaim,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'All APK updates from v1.2.0+ keep your Steam, Epic & claim website logins automatically. Moving phones or transferring sessions? Copy or paste your backup key:',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AureonColors.warmGrey,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              GlossyFilterPill(
                                label: 'Copy Session Backup',
                                selected: true,
                                icon: Icons.copy_rounded,
                                onTap: () async {
                                  final messenger =
                                      ScaffoldMessenger.of(context);
                                  final payload = await widget.appState
                                      .exportVaultBackup();
                                  await Clipboard.setData(
                                      ClipboardData(text: payload));
                                  if (mounted) {
                                    messenger.showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Session & cookies backup copied! Keep it safe or paste after reinstall.',
                                        ),
                                      ),
                                    );
                                  }
                                },
                              ),
                              GlossyFilterPill(
                                label: 'Restore Backup',
                                selected: false,
                                icon: Icons.download_done_rounded,
                                onTap: () => _showRestoreDialog(context),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Windows PC .EXE Build Info
                    const GlossyGlassCard(
                      borderRadius: 22,
                      padding: EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Icon(Icons.desktop_windows_outlined,
                              color: AureonColors.champagne, size: 20),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'PC Desktop (.exe): Download AureonVault-Windows-x64.exe directly from GitHub Releases (portable .zip also available).',
                              style: TextStyle(
                                fontSize: 12,
                                color: AureonColors.warmGrey,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showRestoreDialog(BuildContext sheetContext) async {
    final ctrl = TextEditingController();
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (clip?.text != null &&
        clip!.text!.contains('aureon_vault_backup_v1')) {
      ctrl.text = clip.text!;
    }
    if (!sheetContext.mounted) {
      ctrl.dispose();
      return;
    }

    await showDialog<void>(
      context: sheetContext,
      builder: (ctx) => AlertDialog(
        backgroundColor: AureonColors.obsidianElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AureonColors.borderChampagne),
        ),
        title: const Text(
          'Restore Session Backup',
          style: TextStyle(
            fontFamily: 'Outfit',
            color: AureonColors.champagne,
          ),
        ),
        content: TextField(
          controller: ctrl,
          maxLines: 5,
          style: const TextStyle(color: AureonColors.ivoryText, fontSize: 12),
          decoration: InputDecoration(
            hintText: 'Paste aureon_vault_backup_v1 JSON here...',
            hintStyle: const TextStyle(color: AureonColors.mutedSlate),
            filled: true,
            fillColor: AureonColors.obsidianDeep,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AureonColors.borderSubtle),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel',
                style: TextStyle(color: AureonColors.warmGrey)),
          ),
          TextButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(sheetContext);
              final ok = await widget.appState.importVaultBackup(ctrl.text);
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (mounted) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? 'All saved sessions & portal cookies restored ✓'
                          : 'Invalid backup text — copy from older Aureon Vault first.',
                    ),
                  ),
                );
              }
            },
            child: const Text('Restore',
                style: TextStyle(color: AureonColors.emeraldClaim)),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }
}

class _OptionSwitchRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _OptionSwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 14.5,
                    color: AureonColors.ivoryText,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AureonColors.warmGrey,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            activeTrackColor: AureonColors.champagne,
            activeThumbColor: AureonColors.obsidianDeep,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
