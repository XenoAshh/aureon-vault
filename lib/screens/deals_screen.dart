import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/game_models.dart';
import '../services/app_state.dart';
import '../services/currency_formatter.dart';
import '../theme/aureon_theme.dart';
import '../widgets/glossy_ui.dart';
import 'game_detail_sheet.dart';

class DealsScreen extends StatefulWidget {
  final AppState appState;

  const DealsScreen({super.key, required this.appState});

  @override
  State<DealsScreen> createState() => _DealsScreenState();
}

class _DealsScreenState extends State<DealsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  static const _storeChips = <({String id, String label})>[
    (id: 'all', label: 'All Stores (30+)'),
    (id: '1', label: 'Steam'),
    (id: '25', label: 'Epic'),
    (id: '7', label: 'GOG'),
    (id: '3', label: 'GMG'),
    (id: '2', label: 'GamersGate'),
    (id: '23', label: 'GameBillet'),
    (id: '21', label: 'WinGameStore'),
  ];

  @override
  void initState() {
    super.initState();
    _searchCtrl.text = widget.appState.dealSearch;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String val) {
    widget.appState.setDealSearch(val);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 520), () {
      widget.appState.refreshDeals();
    });
  }

  @override
  Widget build(BuildContext context) {
    final deals = widget.appState.deals;
    final spotlight = deals.take(8).toList();

    return RefreshIndicator(
      color: AureonColors.champagne,
      backgroundColor: AureonColors.obsidianElevated,
      onRefresh: widget.appState.refreshDeals,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Deals',
                    style: Theme.of(context).textTheme.displayLarge,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Deepest discounts in INR ₹ across 30+ online stores',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: AureonColors.champagne.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: AureonColors.borderChampagne,
                            width: 0.85,
                          ),
                        ),
                        child: Text(
                          '\$1 = ₹${CurrencyFormatter.inrPerUsd.toStringAsFixed(1)}',
                          style: const TextStyle(
                            color: AureonColors.champagne,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontFeatures: AureonColors.numericFeatures,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (deals.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: BentoGlassTile(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            borderRadius: 18,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${deals.length}',
                                  style: const TextStyle(
                                    fontFamily: 'Outfit',
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: AureonColors.numericFeatures,
                                    color: AureonColors.champagneLight,
                                  ),
                                ),
                                const Text(
                                  'Live Deals',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AureonColors.warmGrey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: BentoGlassTile(
                            highlight: true,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            borderRadius: 18,
                            onTap: () => widget.appState
                                .setDealTier(DealTierFilter.extreme90),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '-${deals.map((d) => d.savingsPercent).reduce((a, b) => a > b ? a : b)}%',
                                  style: const TextStyle(
                                    fontFamily: 'Outfit',
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: AureonColors.numericFeatures,
                                    color: AureonColors.emeraldClaim,
                                  ),
                                ),
                                const Text(
                                  'Peak Cut',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AureonColors.warmGrey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: BentoGlassTile(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            borderRadius: 18,
                            onTap: () => widget.appState
                                .setDealTier(DealTierFilter.under199),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${deals.where((d) => d.effectiveSaleInr <= 199).length}',
                                  style: const TextStyle(
                                    fontFamily: 'Outfit',
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: AureonColors.numericFeatures,
                                    color: AureonColors.champagne,
                                  ),
                                ),
                                const Text(
                                  'Under ₹199',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AureonColors.warmGrey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  GlossyGlassCard(
                    borderRadius: 24,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: _onSearchChanged,
                      onSubmitted: (_) => widget.appState.refreshDeals(),
                      style: const TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 13.5,
                        color: AureonColors.ivoryText,
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        icon: const Icon(Icons.travel_explore_rounded,
                            size: 19, color: AureonColors.champagne),
                        hintText: 'Search any game across every online store...',
                        hintStyle: const TextStyle(
                          color: AureonColors.mutedSlate,
                          fontSize: 13,
                        ),
                        suffixIcon: _searchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded,
                                    size: 16, color: AureonColors.warmGrey),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  _onSearchChanged('');
                                },
                              )
                            : IconButton(
                                icon: const Icon(Icons.refresh_rounded,
                                    size: 18, color: AureonColors.champagne),
                                onPressed: widget.appState.refreshDeals,
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        GlossyFilterPill(
                          label: '75%+ Off',
                          selected:
                              widget.appState.dealTier == DealTierFilter.deep75,
                          icon: Icons.local_fire_department_outlined,
                          onTap: () =>
                              widget.appState.setDealTier(DealTierFilter.deep75),
                        ),
                        const SizedBox(width: 8),
                        GlossyFilterPill(
                          label: '90%+ Off',
                          selected: widget.appState.dealTier ==
                              DealTierFilter.extreme90,
                          icon: Icons.bolt_rounded,
                          onTap: () => widget.appState
                              .setDealTier(DealTierFilter.extreme90),
                        ),
                        const SizedBox(width: 8),
                        GlossyFilterPill(
                          label: 'Under ₹199',
                          selected: widget.appState.dealTier ==
                              DealTierFilter.under199,
                          icon: Icons.currency_rupee_rounded,
                          onTap: () => widget.appState
                              .setDealTier(DealTierFilter.under199),
                        ),
                        const SizedBox(width: 8),
                        GlossyFilterPill(
                          label: '100% Free',
                          selected: widget.appState.dealTier ==
                              DealTierFilter.free100,
                          icon: Icons.auto_awesome_rounded,
                          onTap: () => widget.appState
                              .setDealTier(DealTierFilter.free100),
                        ),
                        const SizedBox(width: 8),
                        GlossyFilterPill(
                          label:
                              'Watchlist (${widget.appState.watchlist.length})',
                          selected: widget.appState.dealTier ==
                              DealTierFilter.watchlist,
                          icon: Icons.star_outline_rounded,
                          onTap: () => widget.appState
                              .setDealTier(DealTierFilter.watchlist),
                        ),
                        const SizedBox(width: 8),
                        GlossyFilterPill(
                          label: 'All Sales',
                          selected: widget.appState.dealTier ==
                              DealTierFilter.allDiscounts,
                          onTap: () => widget.appState
                              .setDealTier(DealTierFilter.allDiscounts),
                        ),
                        if (_searchCtrl.text.isNotEmpty ||
                            widget.appState.selectedDealStoreId != 'all') ...[
                          const SizedBox(width: 8),
                          GlossyFilterPill(
                            label: 'Clear Filters',
                            selected: false,
                            icon: Icons.filter_alt_off_rounded,
                            onTap: () {
                              _searchCtrl.clear();
                              _onSearchChanged('');
                              widget.appState.setDealStore('all');
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (widget.appState.dealTier != DealTierFilter.watchlist) ...[
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _storeChips
                            .map(
                              (s) => Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Material(
                                  type: MaterialType.transparency,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(18),
                                    focusColor: AureonColors.champagne
                                        .withValues(alpha: 0.24),
                                    onTap: () =>
                                        widget.appState.setDealStore(s.id),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 6),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(18),
                                        color: widget.appState
                                                    .selectedDealStoreId ==
                                                s.id
                                            ? AureonColors.champagne
                                                .withValues(alpha: 0.16)
                                            : AureonColors.obsidianElevated,
                                        border: Border.all(
                                          color: widget.appState
                                                      .selectedDealStoreId ==
                                                  s.id
                                              ? AureonColors.champagne
                                              : AureonColors.borderSubtle,
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Text(
                                        s.label,
                                        maxLines: 1,
                                        softWrap: false,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'PlusJakartaSans',
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                          fontFeatures:
                                              AureonColors.numericFeatures,
                                          color: widget.appState
                                                      .selectedDealStoreId ==
                                                  s.id
                                              ? AureonColors.champagne
                                              : AureonColors.warmGrey,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (widget.appState.dealsError != null && deals.isEmpty)
                    GlossyGlassCard(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        children: [
                          const Icon(Icons.wifi_off_rounded,
                              size: 32, color: AureonColors.coralAlert),
                          const SizedBox(height: 10),
                          Text(
                            widget.appState.dealsError!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: AureonColors.warmGrey, fontSize: 12.5),
                          ),
                          const SizedBox(height: 12),
                          GlossyFilterPill(
                            label: 'Retry Live Scan',
                            selected: true,
                            icon: Icons.refresh_rounded,
                            onTap: widget.appState.refreshDeals,
                          ),
                        ],
                      ),
                    )
                  else if (widget.appState.loadingDeals && deals.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: AureonColors.champagne),
                      ),
                    )
                  else if (deals.isEmpty)
                    GlossyGlassCard(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          const Icon(Icons.search_off_rounded,
                              size: 36, color: AureonColors.champagne),
                          const SizedBox(height: 10),
                          Text(
                            widget.appState.dealTier == DealTierFilter.watchlist
                                ? 'Your Watchlist is empty'
                                : 'No deals matched those filters',
                            style: const TextStyle(
                              fontFamily: 'Outfit',
                              fontSize: 18,
                              color: AureonColors.ivoryText,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            widget.appState.dealTier == DealTierFilter.watchlist
                                ? 'Tap the star icon on any game deal to pin it here.'
                                : 'Try lowering the discount tier or clearing your store filter.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: AureonColors.warmGrey, fontSize: 12.5),
                          ),
                          const SizedBox(height: 14),
                          GlossyFilterPill(
                            label: 'Show 75%+ Deals',
                            selected: true,
                            onTap: () {
                              _searchCtrl.clear();
                              widget.appState.setDealSearch('');
                              widget.appState.setDealStore('all');
                              widget.appState.setDealTier(DealTierFilter.deep75);
                            },
                          ),
                        ],
                      ),
                    )
                  else ...[
                    if (spotlight.isNotEmpty) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            widget.appState.dealTier == DealTierFilter.watchlist
                                ? 'Starred Watchlist'
                                : 'Extreme Savings Spotlight',
                            style: const TextStyle(
                              fontFamily: 'Outfit',
                              fontSize: 17,
                              color: AureonColors.champagneLight,
                            ),
                          ),
                          if (widget.appState.loadingDeals)
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 1.5,
                                  color: AureonColors.champagne),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 266,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: spotlight.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 14),
                          itemBuilder: (context, index) {
                            final d = spotlight[index];
                            return GlossyCapsuleGameCard(
                              title: d.title,
                              subtitle:
                                  '${d.salePriceFormatted}  (-${d.savingsPercent}%)',
                              imageUrl: d.thumbUrl.isNotEmpty
                                  ? d.thumbUrl
                                  : d.headerUrl,
                              storeTag: d.storeName.toUpperCase(),
                              storeColor: d.isFree
                                  ? AureonColors.emeraldClaim
                                  : AureonColors.champagne,
                              showCrownOrClaimed: d.savingsPercent >= 90,
                              onTap: () => GameDetailSheet.open(
                                context,
                                appState: widget.appState,
                                deal: d,
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 22),
                    ],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'All Live Deals (${deals.length})',
                          style: const TextStyle(
                            fontFamily: 'Outfit',
                            fontSize: 17,
                            color: AureonColors.champagneLight,
                          ),
                        ),
                        PopupMenuButton<String>(
                          color: AureonColors.obsidianElevated,
                          onSelected: widget.appState.setDealSortBy,
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'Savings', child: Text('Biggest % Off')),
                            PopupMenuItem(
                                value: 'Price', child: Text('Lowest Price')),
                            PopupMenuItem(
                                value: 'DealRating',
                                child: Text('Best Deal Rating')),
                            PopupMenuItem(
                                value: 'Metacritic',
                                child: Text('Top Metacritic')),
                          ],
                          child: Row(
                            children: [
                              Text(
                                'Sort: ${widget.appState.dealSortBy}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AureonColors.champagne,
                                ),
                              ),
                              const Icon(Icons.keyboard_arrow_down_rounded,
                                  size: 16, color: AureonColors.champagne),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ),
          if (deals.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 118),
              sliver: SliverList.builder(
                itemCount: deals.length,
                itemBuilder: (context, idx) {
                  final deal = deals[idx];
                  return _DealListRow(
                    deal: deal,
                    isWatchlisted: widget.appState.isWatchlisted(deal.dealId),
                    onToggleWatchlist: () =>
                        widget.appState.toggleWatchlist(deal),
                    onTap: () => GameDetailSheet.open(
                      context,
                      appState: widget.appState,
                      deal: deal,
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _DealListRow extends StatelessWidget {
  final GameDeal deal;
  final bool isWatchlisted;
  final VoidCallback onToggleWatchlist;
  final VoidCallback onTap;

  const _DealListRow({
    required this.deal,
    required this.isWatchlisted,
    required this.onToggleWatchlist,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlossyGlassCard(
        borderRadius: 24,
        highlight: deal.isFree || deal.savingsPercent >= 90,
        padding: const EdgeInsets.all(11),
        onTap: onTap,
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AureonArtwork(
                url: deal.headerUrl.isNotEmpty ? deal.headerUrl : deal.thumbUrl,
                width: 82,
                height: 56,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    deal.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 15.5,
                      color: AureonColors.ivoryText,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: AureonColors.champagne.withValues(alpha: 0.12),
                          ),
                          child: Text(
                            deal.storeName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AureonColors.champagne,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                      if (deal.steamRatingPercent > 0) ...[
                        const SizedBox(width: 8),
                        Text(
                          '${deal.steamRatingPercent}% ★',
                          style: const TextStyle(
                            fontSize: 11,
                            fontFeatures: AureonColors.numericFeatures,
                            color: AureonColors.warmGrey,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onToggleWatchlist,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              icon: Icon(
                isWatchlisted ? Icons.star_rounded : Icons.star_border_rounded,
                size: 20,
                color: isWatchlisted
                    ? AureonColors.champagne
                    : AureonColors.mutedSlate,
              ),
            ),
            const SizedBox(width: 4),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    color: deal.isFree
                        ? AureonColors.emeraldClaim.withValues(alpha: 0.2)
                        : AureonColors.champagne.withValues(alpha: 0.16),
                  ),
                  child: Text(
                    '-${deal.savingsPercent}%',
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      fontFeatures: AureonColors.numericFeatures,
                      color: deal.isFree
                          ? AureonColors.emeraldClaim
                          : AureonColors.champagne,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 118),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (deal.normalPrice > deal.salePrice)
                        Flexible(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: Text(
                              deal.normalPriceFormatted,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                decoration: TextDecoration.lineThrough,
                                fontFeatures: AureonColors.numericFeatures,
                                color: AureonColors.mutedSlate,
                              ),
                            ),
                          ),
                        ),
                      Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          focusColor:
                              AureonColors.champagne.withValues(alpha: 0.24),
                          onTap: () => launchUrl(Uri.parse(deal.dealUrl),
                              mode: LaunchMode.externalApplication),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 2, vertical: 1),
                            child: Text(
                              deal.salePriceFormatted,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Outfit',
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                fontFeatures: AureonColors.numericFeatures,
                                color: deal.isFree
                                    ? AureonColors.emeraldClaim
                                    : AureonColors.champagneLight,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
