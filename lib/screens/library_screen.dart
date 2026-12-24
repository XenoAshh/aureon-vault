import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/game_models.dart';
import '../services/app_state.dart';
import '../theme/aureon_theme.dart';
import '../widgets/glossy_ui.dart';
import 'account_webview_screen.dart';
import 'accounts_hub_sheet.dart';
import 'game_detail_sheet.dart';

class LibraryScreen extends StatelessWidget {
  final AppState appState;
  final VoidCallback onOpenVault;

  const LibraryScreen({
    super.key,
    required this.appState,
    required this.onOpenVault,
  });

  @override
  Widget build(BuildContext context) {
    final games = appState.filteredLibrary;
    final steamCount = appState.allLibraryGames
        .where((g) => g.store == StorePlatform.steam)
        .length;
    final epicCount = appState.allLibraryGames
        .where((g) => g.store == StorePlatform.epic)
        .length;
    final screenWidth = MediaQuery.of(context).size.width;
    final gridCols = screenWidth >= 900
        ? (screenWidth ~/ 185).clamp(4, 7)
        : (screenWidth >= 600 ? 4 : 3);

    return RefreshIndicator(
      color: AureonColors.champagne,
      backgroundColor: AureonColors.obsidianElevated,
      onRefresh: () async {
        await appState.syncPcLocalGames();
        await appState.resolveMissingLibraryArtwork();
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Library',
                              style: Theme.of(context).textTheme.displayLarge,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              appState.allLibraryGames.isEmpty
                                  ? 'Connect Steam & Epic to unify your games'
                                  : '${appState.allLibraryGames.length} Games • $steamCount Steam • $epicCount Epic${appState.installedPcCount > 0 ? ' • ${appState.installedPcCount} Installed' : ''}',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      if (appState.isWindowsPc)
                        GestureDetector(
                          onTap: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final count = await appState.syncPcLocalGames();
                            if (context.mounted) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Synced $count installed PC games from Steam & Epic!',
                                  ),
                                ),
                              );
                            }
                          },
                          child: Container(
                            width: 40,
                            height: 40,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AureonColors.obsidianElevated,
                              border: Border.all(
                                  color: AureonColors.emeraldClaim
                                      .withValues(alpha: 0.6)),
                            ),
                            child: const Icon(
                              Icons.computer_rounded,
                              size: 18,
                              color: AureonColors.emeraldClaim,
                            ),
                          ),
                        ),
                      if (games.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            final pick = appState.pickRandomLibraryGame();
                            if (pick != null) {
                              GameDetailSheet.open(
                                context,
                                appState: appState,
                                libraryGame: pick,
                              );
                            }
                          },
                          child: Container(
                            width: 40,
                            height: 40,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AureonColors.obsidianElevated,
                              border: Border.all(
                                  color: AureonColors.borderChampagne),
                            ),
                            child: const Icon(
                              Icons.casino_outlined,
                              size: 18,
                              color: AureonColors.champagne,
                            ),
                          ),
                        ),
                      PopupMenuButton<LibrarySort>(
                        color: AureonColors.obsidianElevated,
                        onSelected: appState.setLibrarySort,
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: LibrarySort.mostPlayed,
                            child: Text('Sort: Installed & Most Played'),
                          ),
                          PopupMenuItem(
                            value: LibrarySort.alphabetical,
                            child: Text('Sort: A → Z'),
                          ),
                          PopupMenuItem(
                            value: LibrarySort.steamFirst,
                            child: Text('Sort: Steam First'),
                          ),
                          PopupMenuItem(
                            value: LibrarySort.epicFirst,
                            child: Text('Sort: Epic First'),
                          ),
                        ],
                        child: Container(
                          width: 40,
                          height: 40,
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AureonColors.obsidianElevated,
                            border: Border.all(color: AureonColors.borderSubtle),
                          ),
                          child: const Icon(
                            Icons.sort_rounded,
                            size: 18,
                            color: AureonColors.ivoryText,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: appState.toggleCapsuleGridMode,
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AureonColors.obsidianElevated,
                            border: Border.all(color: AureonColors.borderSubtle),
                          ),
                          child: Icon(
                            appState.capsuleGridMode
                                ? Icons.view_list_rounded
                                : Icons.grid_view_rounded,
                            size: 18,
                            color: AureonColors.champagne,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  GlossyGlassCard(
                    borderRadius: 28,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                    child: TextField(
                      onChanged: appState.setLibrarySearch,
                      style: const TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 13.5,
                        color: AureonColors.ivoryText,
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        icon: const Icon(Icons.search_rounded,
                            size: 18, color: AureonColors.champagne),
                        hintText: 'Search Library...',
                        hintStyle: const TextStyle(
                          color: AureonColors.mutedSlate,
                          fontSize: 13,
                        ),
                        suffixIcon: appState.librarySearch.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded,
                                    size: 16, color: AureonColors.warmGrey),
                                onPressed: () => appState.setLibrarySearch(''),
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        GlossyFilterPill(
                          label: 'All (${appState.allLibraryGames.length})',
                          selected: appState.libraryFilter == LibraryFilter.all,
                          onTap: () =>
                              appState.setLibraryFilter(LibraryFilter.all),
                        ),
                        const SizedBox(width: 8),
                        GlossyFilterPill(
                          label: 'Steam ($steamCount)',
                          selected:
                              appState.libraryFilter == LibraryFilter.steam,
                          icon: Icons.videogame_asset_outlined,
                          onTap: () =>
                              appState.setLibraryFilter(LibraryFilter.steam),
                        ),
                        const SizedBox(width: 8),
                        GlossyFilterPill(
                          label: 'Epic ($epicCount)',
                          selected: appState.libraryFilter == LibraryFilter.epic,
                          icon: Icons.bolt_rounded,
                          onTap: () =>
                              appState.setLibraryFilter(LibraryFilter.epic),
                        ),
                        if (appState.installedPcCount > 0) ...[
                          const SizedBox(width: 8),
                          GlossyFilterPill(
                            label: 'Installed (${appState.installedPcCount})',
                            selected: appState.libraryFilter ==
                                LibraryFilter.installed,
                            icon: Icons.download_done_rounded,
                            onTap: () => appState
                                .setLibraryFilter(LibraryFilter.installed),
                          ),
                        ],
                        const SizedBox(width: 8),
                        GlossyFilterPill(
                          label: 'Claimed',
                          selected: appState.libraryFilter ==
                              LibraryFilter.autoClaimed,
                          icon: Icons.auto_awesome_rounded,
                          onTap: () => appState
                              .setLibraryFilter(LibraryFilter.autoClaimed),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (appState.syncingLibrary)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Column(
                          children: [
                            CircularProgressIndicator(
                                strokeWidth: 2, color: AureonColors.champagne),
                            SizedBox(height: 12),
                            Text(
                              'Syncing games & cover art...',
                              style: TextStyle(color: AureonColors.warmGrey),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (games.isEmpty)
                    _EmptyLibraryShowcase(appState: appState),
                ],
              ),
            ),
          ),

          // True Game Launcher Portrait Box-Art Grid (Screenshot 3 style!)
          if (!appState.syncingLibrary &&
              games.isNotEmpty &&
              appState.capsuleGridMode)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: gridCols,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.67,
                ),
                itemCount: games.length,
                itemBuilder: (context, index) {
                  final game = games[index];
                  return LauncherCoverCard(
                    title: game.title,
                    imageUrl: game.imageUrl.isNotEmpty
                        ? game.imageUrl
                        : game.headerUrl,
                    fallbackUrls: game.fallbackUrls,
                    storeTag: game.store.shortTag,
                    storeColor: game.store == StorePlatform.steam
                        ? AureonColors.steamAccent
                        : AureonColors.champagne,
                    isInstalled: game.installedOnPc,
                    claimedViaSentinel: game.claimedViaSentinel,
                    playtimeLabel:
                        game.playtimeMinutes > 0 ? game.playtimeFormatted : '',
                    onTap: () => GameDetailSheet.open(
                      context,
                      appState: appState,
                      libraryGame: game,
                    ),
                    onLaunchTap: game.installedOnPc &&
                            game.launchUri != null &&
                            game.launchUri!.isNotEmpty
                        ? () => launchUrl(Uri.parse(game.launchUri!))
                        : null,
                  );
                },
              ),
            ),

          // Compact List Mode (when user toggles view icon)
          if (!appState.syncingLibrary &&
              games.isNotEmpty &&
              !appState.capsuleGridMode)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.builder(
                itemCount: games.length,
                itemBuilder: (context, index) {
                  final g = games[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GlossyGlassCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(10),
                      onTap: () => GameDetailSheet.open(
                        context,
                        appState: appState,
                        libraryGame: g,
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: AureonArtwork(
                              url: g.headerUrl.isNotEmpty
                                  ? g.headerUrl
                                  : g.imageUrl,
                              fallbackUrls: g.fallbackUrls,
                              width: 78,
                              height: 50,
                              fallbackLabel: g.title,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  g.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Outfit',
                                    fontSize: 15,
                                    color: AureonColors.ivoryText,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${g.store.label} • ${g.playtimeFormatted}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AureonColors.warmGrey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (g.installedOnPc && g.launchUri != null)
                            IconButton(
                              onPressed: () =>
                                  launchUrl(Uri.parse(g.launchUri!)),
                              icon: const Icon(Icons.play_circle_filled_rounded,
                                  color: AureonColors.champagne, size: 26),
                            )
                          else if (g.claimedViaSentinel)
                            const Padding(
                              padding: EdgeInsets.only(right: 6),
                              child: Icon(Icons.auto_awesome_rounded,
                                  size: 16, color: AureonColors.champagne),
                            ),
                          const Icon(Icons.chevron_right_rounded,
                              color: AureonColors.mutedSlate),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 118),
            sliver: SliverToBoxAdapter(
              child: Column(
                children: [
                  GlossyFeatureTile(
                    icon: Icons.videogame_asset_rounded,
                    glowColor: AureonColors.steamAccent,
                    title: appState.steamAccount.isConnected
                        ? 'Steam • ${appState.steamAccount.displayName}'
                        : 'Connect Steam Account',
                    description: appState.steamAccount.isConnected
                        ? '${appState.steamAccount.gameCount} synced games • ${appState.hasSteamCookies ? 'Auto-claim cookie ready' : 'Profile synced'}'
                        : 'Sign in with Steam or QR to import games & auto-claim free Steam games.',
                    trailingText:
                        appState.steamAccount.isConnected ? 'Synced' : 'Sign In →',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AccountWebViewScreen(
                          mode: WebViewFlowMode.steamLogin,
                          appState: appState,
                        ),
                      ),
                    ),
                  ),
                  Divider(color: Colors.white.withValues(alpha: 0.06), height: 14),
                  GlossyFeatureTile(
                    icon: Icons.bolt_rounded,
                    glowColor: AureonColors.champagne,
                    title: appState.epicAccount.isConnected
                        ? 'Epic • ${appState.epicAccount.displayName}'
                        : 'Connect Epic Games',
                    description: appState.epicAccount.isConnected
                        ? '${appState.epicAccount.gameCount} synced Epic titles'
                        : 'Sign in with Epic Games to merge your library & claim free games.',
                    trailingText:
                        appState.epicAccount.isConnected ? 'Synced' : 'Sign In →',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AccountWebViewScreen(
                          mode: WebViewFlowMode.epicLogin,
                          appState: appState,
                        ),
                      ),
                    ),
                  ),
                  Divider(color: Colors.white.withValues(alpha: 0.06), height: 14),
                  GlossyFeatureTile(
                    icon: Icons.shield_moon_outlined,
                    glowColor: AureonColors.emeraldClaim,
                    title: 'Auto-Claim Background Sentinel',
                    description: appState.sentinelRunning
                        ? 'Watching full games only (no DLC packs, no AI slop).'
                        : 'Tap to configure background auto-claim & portals.',
                    trailingText:
                        appState.sentinelRunning ? 'Active' : 'Configure →',
                    onTap: onOpenVault,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyLibraryShowcase extends StatelessWidget {
  final AppState appState;
  const _EmptyLibraryShowcase({required this.appState});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Expanded(
              child: GlossyCapsuleGameCard(
                title: 'Sign in to\nSteam',
                subtitle: 'WebView or SteamID',
                imageUrl: '',
                storeTag: 'STEAM',
                storeColor: AureonColors.steamAccent,
                height: 226,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AccountWebViewScreen(
                      mode: WebViewFlowMode.steamLogin,
                      appState: appState,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: GlossyCapsuleGameCard(
                title: 'Sign in to\nEpic Games',
                subtitle: 'Import & Claim',
                imageUrl: '',
                storeTag: 'EPIC',
                storeColor: AureonColors.champagne,
                showCrownOrClaimed: true,
                height: 226,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AccountWebViewScreen(
                      mode: WebViewFlowMode.epicLogin,
                      appState: appState,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        GlossyFilterPill(
          label: appState.isWindowsPc
              ? 'Scan Installed PC Games'
              : 'Or Link via SteamID / Account Hub',
          selected: false,
          icon: appState.isWindowsPc
              ? Icons.computer_rounded
              : Icons.manage_accounts_outlined,
          onTap: () {
            if (appState.isWindowsPc) {
              appState.syncPcLocalGames();
            } else {
              AccountsHubSheet.show(context, appState);
            }
          },
        ),
      ],
    );
  }
}
