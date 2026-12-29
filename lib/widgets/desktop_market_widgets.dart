import 'dart:async';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/game_models.dart';
import '../services/app_state.dart';
import '../services/currency_formatter.dart';
import '../theme/aureon_theme.dart';
import 'glossy_ui.dart';

/// PC (.exe)-exclusive wide navigation sidebar featuring Total Library Worth (Steam + Epic in INR)
/// and an instant All-Time-Low Price History scanner.
class DesktopRailSidebar extends StatelessWidget {
  final AppState appState;
  final int selectedTab;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onOpenAccounts;
  final VoidCallback onQuickLookup;

  const DesktopRailSidebar({
    super.key,
    required this.appState,
    required this.selectedTab,
    required this.onSelectTab,
    required this.onOpenAccounts,
    required this.onQuickLookup,
  });

  @override
  Widget build(BuildContext context) {
    final worth = appState.computeLibraryWorthBreakdown();
    final total = worth.totalValueInr > 0 ? worth.totalValueInr : 1.0;
    final steamPct = (worth.steamValueInr / total).clamp(0.0, 1.0);

    return Container(
      width: 282,
      margin: const EdgeInsets.fromLTRB(16, 12, 6, 16),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xF01C1916),
            Color(0xFA0C0B0A),
          ],
        ),
        border: Border.all(color: AureonColors.borderChampagne, width: 0.9),
        boxShadow: const [
          BoxShadow(
            color: AureonColors.shadowWarmDeep,
            blurRadius: 20,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.asset(
                            'assets/images/aureon_logo.png',
                            width: 32,
                            height: 32,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'PC Launcher',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Outfit',
                                  fontSize: 18,
                                  color: AureonColors.ivoryText,
                                ),
                              ),
                              Text(
                                'INR ₹ • UNIFIED VAULT',
                                style: TextStyle(
                                  fontSize: 11,
                                  letterSpacing: 0.75,
                                  color: AureonColors.champagne,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _SidebarNavTile(
                      label: 'Library Launcher',
                      icon: Icons.grid_view_rounded,
                      selected: selectedTab == 0,
                      trailing: '${appState.allLibraryGames.length}',
                      onTap: () => onSelectTab(0),
                    ),
                    const SizedBox(height: 6),
                    _SidebarNavTile(
                      label: 'Multi-Store Deals',
                      icon: Icons.local_offer_outlined,
                      selected: selectedTab == 1,
                      trailing: '₹ Deals',
                      onTap: () => onSelectTab(1),
                    ),
                    const SizedBox(height: 6),
                    _SidebarNavTile(
                      label: 'Auto-Claim Sentinel',
                      icon: Icons.auto_awesome_rounded,
                      selected: selectedTab == 2,
                      trailing: appState.activeClaimableCount > 0
                          ? '${appState.activeClaimableCount}'
                          : null,
                      onTap: () => onSelectTab(2),
                    ),
                    const SizedBox(height: 12),
                    GlossyGlassCard(
                      borderRadius: 18,
                      padding: const EdgeInsets.all(12),
                      onTap: onQuickLookup,
                      child: const Row(
                        children: [
                          Icon(Icons.candlestick_chart_rounded,
                              size: 18, color: AureonColors.champagne),
                          SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Price History Chart',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Outfit',
                                    fontSize: 13.5,
                                    color: AureonColors.ivoryText,
                                  ),
                                ),
                                Text(
                                  'All-time low ₹ tracker',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AureonColors.warmGrey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.search_rounded,
                              size: 16, color: AureonColors.champagne),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GlossyGlassCard(
                      borderRadius: 20,
                      highlight: true,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.diamond_rounded,
                                  size: 16, color: AureonColors.champagne),
                              const SizedBox(width: 6),
                              const Expanded(
                                child: Text(
                                  'Total Library Worth',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Outfit',
                                    fontSize: 13.5,
                                    color: AureonColors.champagneLight,
                                  ),
                                ),
                              ),
                              Material(
                                type: MaterialType.transparency,
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  focusColor: AureonColors.champagne
                                      .withValues(alpha: 0.24),
                                  onTap: () => appState.enrichLibraryValuations(
                                      maxGames: 140),
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: appState.valuatingLibrary
                                        ? const SizedBox(
                                            width: 13,
                                            height: 13,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 1.5,
                                              color: AureonColors.champagne,
                                            ),
                                          )
                                        : const Icon(Icons.refresh_rounded,
                                            size: 15,
                                            color: AureonColors.champagne),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            worth.totalValueInr > 0
                                ? CurrencyFormatter.formatInr(
                                    worth.totalValueInr)
                                : '₹0',
                            style: const TextStyle(
                              fontFamily: 'Outfit',
                              fontSize: 24,
                              fontWeight: FontWeight.w500,
                              fontFeatures: AureonColors.numericFeatures,
                              color: AureonColors.champagne,
                            ),
                          ),
                          Text(
                            '${worth.rankTitle} • ${worth.pricedCount}/${worth.totalGames} priced',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontFeatures: AureonColors.numericFeatures,
                              color: AureonColors.warmGrey,
                            ),
                          ),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: SizedBox(
                              height: 6,
                              child: Row(
                                children: [
                                  if (steamPct > 0)
                                    Expanded(
                                      flex:
                                          (steamPct * 100).round().clamp(1, 100),
                                      child: Container(
                                          color: AureonColors.steamAccent),
                                    ),
                                  if (steamPct < 1)
                                    Expanded(
                                      flex: ((1 - steamPct) * 100)
                                          .round()
                                          .clamp(1, 100),
                                      child: Container(
                                          color: AureonColors.champagne),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Steam ${CurrencyFormatter.formatCompactInr(worth.steamValueInr)}',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontFeatures: AureonColors.numericFeatures,
                                    color: AureonColors.steamAccent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Epic ${CurrencyFormatter.formatCompactInr(worth.epicValueInr)}',
                                  textAlign: TextAlign.right,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontFeatures: AureonColors.numericFeatures,
                                    color: AureonColors.champagne,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    GlossyFilterPill(
                      label: 'Accounts & Sentinel',
                      selected: false,
                      icon: Icons.tune_rounded,
                      onTap: onOpenAccounts,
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

class _SidebarNavTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final String? trailing;
  final VoidCallback onTap;

  const _SidebarNavTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        focusColor: AureonColors.champagne.withValues(alpha: 0.24),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: selected
                ? AureonColors.champagne.withValues(alpha: 0.16)
                : Colors.transparent,
            border: Border.all(
              color: selected
                  ? AureonColors.champagne.withValues(alpha: 0.55)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: selected
                    ? AureonColors.champagne
                    : AureonColors.warmGrey,
              ),
              const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected
                      ? AureonColors.champagneLight
                      : AureonColors.ivoryText,
                ),
              ),
            ),
            if (trailing != null)
              Text(
                trailing!,
                style: TextStyle(
                  fontSize: 11,
                  fontFeatures: AureonColors.numericFeatures,
                  color: selected
                      ? AureonColors.champagne
                      : AureonColors.mutedSlate,
                ),
              ),
          ],
        ),
        ),
      ),
    );
  }
}

/// PC (.exe)-exclusive Price History Trading Chart showing up/down price trajectory,
/// All-Time Historical Low price & date, and cross-store offers in INR.
class DesktopPriceHistoryPanel extends StatefulWidget {
  final AppState appState;
  final String title;
  final String? cheapSharkGameId;
  final String? steamAppId;
  final double currentInrHint;
  final double normalInrHint;
  final GamePriceHistory? preloadedHistory;

  const DesktopPriceHistoryPanel({
    super.key,
    required this.appState,
    required this.title,
    this.cheapSharkGameId,
    this.steamAppId,
    this.currentInrHint = 0,
    this.normalInrHint = 0,
    this.preloadedHistory,
  });

  @override
  State<DesktopPriceHistoryPanel> createState() =>
      _DesktopPriceHistoryPanelState();
}

class _DesktopPriceHistoryPanelState extends State<DesktopPriceHistoryPanel> {
  GamePriceHistory? _history;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.preloadedHistory != null) {
      _history = widget.preloadedHistory;
      _loading = false;
    } else {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final res = await widget.appState.fetchGamePriceHistory(
      cheapSharkGameId: widget.cheapSharkGameId,
      steamAppId: widget.steamAppId,
      title: widget.title,
      currentInr: widget.currentInrHint,
      normalInr: widget.normalInrHint,
    );
    if (mounted) {
      setState(() {
        _history = res;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return GlossyGlassCard(
        borderRadius: 24,
        padding: const EdgeInsets.all(18),
        child: const Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                  strokeWidth: 1.6, color: AureonColors.champagne),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Loading live price history chart (PC Market Data)...',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: AureonColors.warmGrey),
              ),
            ),
          ],
        ),
      );
    }

    final h = _history;
    if (h == null || h.points.isEmpty) {
      return GlossyGlassCard(
        borderRadius: 24,
        padding: const EdgeInsets.all(16),
        child: const Text(
          'Price history data unavailable for this title.',
          style: TextStyle(fontSize: 12.5, color: AureonColors.mutedSlate),
        ),
      );
    }

    final lowDateLabel = h.historicalLowDate != null
        ? DateFormat('MMM d, yyyy').format(h.historicalLowDate!.toLocal())
        : 'Recorded Low';

    return GlossyGlassCard(
      borderRadius: 24,
      highlight: true,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.candlestick_chart_rounded,
                      size: 19, color: AureonColors.champagne),
                  SizedBox(width: 8),
                  Text(
                    'Price History Trading Chart',
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 15.5,
                      color: AureonColors.champagneLight,
                    ),
                  ),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: (h.isAtOrNearHistoricalLow
                          ? AureonColors.emeraldClaim
                          : AureonColors.amberWarn)
                      .withValues(alpha: 0.16),
                  border: Border.all(
                    color: h.isAtOrNearHistoricalLow
                        ? AureonColors.emeraldClaim
                        : AureonColors.amberWarn,
                    width: 0.85,
                  ),
                ),
                child: Text(
                  h.isAtOrNearHistoricalLow
                      ? 'BUY NOW • Near Historical Low'
                      : 'WAIT • Lower Before (${CurrencyFormatter.formatInr(h.historicalLowInr)})',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFeatures: AureonColors.numericFeatures,
                    color: h.isAtOrNearHistoricalLow
                        ? AureonColors.emeraldClaim
                        : AureonColors.amberWarn,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _MarketStatCol(
                label: 'Current Best',
                value: CurrencyFormatter.formatInr(h.currentInr),
                sub: h.cheapestStore,
                color: AureonColors.champagneLight,
              ),
              const SizedBox(width: 18),
              _MarketStatCol(
                label: 'All-Time Lowest',
                value: CurrencyFormatter.formatInr(h.historicalLowInr),
                sub: lowDateLabel,
                color: AureonColors.emeraldClaim,
              ),
              const SizedBox(width: 18),
              _MarketStatCol(
                label: 'Standard MSRP',
                value: CurrencyFormatter.formatInr(h.normalInr),
                sub: 'Retail Price',
                color: AureonColors.warmGrey,
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 138,
            width: double.infinity,
            child: CustomPaint(
              painter: _PriceHistoryChartPainter(
                points: h.points,
                lowInr: h.historicalLowInr,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Flexible(
                child: Text(
                  h.points.first.label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontFeatures: AureonColors.numericFeatures,
                    color: AureonColors.mutedSlate,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: Text(
                  'Low: ${CurrencyFormatter.formatInr(h.historicalLowInr)} ($lowDateLabel)',
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontFeatures: AureonColors.numericFeatures,
                    color: AureonColors.emeraldClaim,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  h.points.last.label,
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontFeatures: AureonColors.numericFeatures,
                    color: AureonColors.mutedSlate,
                  ),
                ),
              ),
            ],
          ),
          if (h.storeOffers.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'Live Store Offers',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 13,
                color: AureonColors.warmGrey,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: h.storeOffers.map((o) {
                return GlossyFilterPill(
                  label:
                      '${o.storeName} • ${CurrencyFormatter.formatInr(o.priceInr)}',
                  selected: o.priceInr <= h.currentInr * 1.01,
                  onTap: () => launchUrl(
                    Uri.parse(o.dealUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _MarketStatCol extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final Color color;

  const _MarketStatCol({
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: AureonColors.mutedSlate,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 19,
              fontWeight: FontWeight.w500,
              fontFeatures: AureonColors.numericFeatures,
              color: color,
            ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: AureonColors.warmGrey,
            ),
          ),
        ],
      ),
    );
  }
}

class _PriceHistoryChartPainter extends CustomPainter {
  final List<PriceHistoryPoint> points;
  final double lowInr;

  _PriceHistoryChartPainter({
    required this.points,
    required this.lowInr,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    final prices = points.map((p) => p.priceInr).toList();
    final minVal = prices.reduce((a, b) => a < b ? a : b);
    final maxVal = prices.reduce((a, b) => a > b ? a : b);
    final range = (maxVal - minVal).abs() < 1 ? 100.0 : (maxVal - minVal) * 1.18;
    final baseLow = (minVal - range * 0.08).clamp(0.0, double.infinity);

    const padX = 10.0;
    const padY = 12.0;
    final usableW = size.width - padX * 2;
    final usableH = size.height - padY * 2;

    final coords = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      final t = i / (points.length - 1);
      final norm = ((points[i].priceInr - baseLow) / range).clamp(0.0, 1.0);
      final x = padX + t * usableW;
      final y = padY + (1.0 - norm) * usableH;
      coords.add(Offset(x, y));
    }

    // Horizontal subtle grid lines
    final gridPaint = Paint()
      ..color = AureonColors.borderSubtle.withValues(alpha: 0.4)
      ..strokeWidth = 0.7;
    for (var g = 0; g < 3; g++) {
      final gy = padY + (usableH * g / 2);
      canvas.drawLine(Offset(padX, gy), Offset(size.width - padX, gy), gridPaint);
    }

    // Historical low dashed green reference line
    final lowNorm = ((lowInr - baseLow) / range).clamp(0.0, 1.0);
    final lowY = padY + (1.0 - lowNorm) * usableH;
    final lowLinePaint = Paint()
      ..color = AureonColors.emeraldClaim.withValues(alpha: 0.65)
      ..strokeWidth = 1.0;
    for (double x = padX; x < size.width - padX; x += 10) {
      canvas.drawLine(
        Offset(x, lowY),
        Offset((x + 5).clamp(padX, size.width - padX), lowY),
        lowLinePaint,
      );
    }

    // Area fill under chart
    final areaPath = Path()..moveTo(coords.first.dx, size.height - padY);
    for (final c in coords) {
      areaPath.lineTo(c.dx, c.dy);
    }
    areaPath.lineTo(coords.last.dx, size.height - padY);
    areaPath.close();
    final areaPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0x44E5C5A3),
          Color(0x02E5C5A3),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(areaPath, areaPaint);

    // Line stroke
    final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
    for (var i = 1; i < coords.length; i++) {
      linePath.lineTo(coords[i].dx, coords[i].dy);
    }
    final linePaint = Paint()
      ..color = AureonColors.champagne
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, linePaint);

    // Node points + bright emerald beacon on historical low
    for (var i = 0; i < coords.length; i++) {
      final isLow = points[i].isAllTimeLow;
      if (isLow) {
        canvas.drawCircle(
          coords[i],
          7,
          Paint()..color = AureonColors.emeraldClaim.withValues(alpha: 0.25),
        );
        canvas.drawCircle(
          coords[i],
          4.2,
          Paint()..color = AureonColors.emeraldClaim,
        );
      } else {
        canvas.drawCircle(
          coords[i],
          3.0,
          Paint()..color = AureonColors.champagneLight,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PriceHistoryChartPainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.lowInr != lowInr;
}

/// PC (.exe)-exclusive wide right-hand Bento Market Rail showing a live Price History Chart spotlight
/// and the deepest All-Time Low Radar deals on desktop without cluttering mobile UI.
class DesktopMarketWatchRail extends StatefulWidget {
  final AppState appState;
  final VoidCallback onOpenCustomLookup;

  const DesktopMarketWatchRail({
    super.key,
    required this.appState,
    required this.onOpenCustomLookup,
  });

  @override
  State<DesktopMarketWatchRail> createState() => _DesktopMarketWatchRailState();
}

class _DesktopMarketWatchRailState extends State<DesktopMarketWatchRail> {
  String? _selectedTitle;
  String? _selectedAppId;
  String? _selectedCsId;
  double _currentInr = 0;
  double _normalInr = 0;

  @override
  Widget build(BuildContext context) {
    final topDeals = widget.appState.deals.take(4).toList();
    final topOwned = widget.appState.allLibraryGames.take(2).toList();

    final fallbackDeal = topDeals.isNotEmpty ? topDeals.first : null;
    final fallbackOwned = topOwned.isNotEmpty ? topOwned.first : null;

    final activeTitle = _selectedTitle ??
        fallbackDeal?.title ??
        fallbackOwned?.title ??
        "Baldur's Gate 3";
    final activeSteamId =
        _selectedTitle != null ? _selectedAppId : fallbackDeal?.steamAppId ?? fallbackOwned?.steamAppId;
    final activeCsId =
        _selectedTitle != null ? _selectedCsId : fallbackDeal?.cheapSharkGameId;
    final activeCurInr = _selectedTitle != null
        ? _currentInr
        : (fallbackDeal?.effectiveSaleInr ?? 0);
    final activeNormInr = _selectedTitle != null
        ? _normalInr
        : (fallbackDeal?.effectiveNormalInr ?? 0);

    return Container(
      width: 332,
      margin: const EdgeInsets.fromLTRB(6, 12, 16, 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xF01C1916),
            Color(0xFA0C0B0A),
          ],
        ),
        border: Border.all(color: AureonColors.borderSubtle, width: 0.9),
      ),
      child: ListView(
        children: [
          Row(
            children: [
              const Icon(Icons.candlestick_chart_rounded,
                  size: 17, color: AureonColors.champagne),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'PC Market Terminal',
                  style: TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 16,
                    color: AureonColors.champagneLight,
                  ),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  focusColor: AureonColors.champagne.withValues(alpha: 0.24),
                  onTap: widget.onOpenCustomLookup,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: AureonColors.champagne.withValues(alpha: 0.14),
                      border: Border.all(color: AureonColors.borderChampagne),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.search_rounded,
                            size: 13, color: AureonColors.champagne),
                        SizedBox(width: 4),
                        Text(
                          'Lookup',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AureonColors.champagne,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          DesktopPriceHistoryPanel(
            key: ValueKey('rail_${activeTitle}_${activeSteamId ?? ''}'),
            appState: widget.appState,
            title: activeTitle,
            steamAppId: activeSteamId,
            cheapSharkGameId: activeCsId,
            currentInrHint: activeCurInr,
            normalInrHint: activeNormInr,
          ),
          const SizedBox(height: 14),
          const Text(
            'Historical-Low Radar (Tap to Chart)',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 13.5,
              color: AureonColors.champagneLight,
            ),
          ),
          const SizedBox(height: 8),
          if (topDeals.isEmpty)
            const BentoGlassTile(
              padding: EdgeInsets.all(14),
              borderRadius: 18,
              child: Text(
                'Refresh Deals to stream deepest ₹ price cuts.',
                style: TextStyle(fontSize: 11.5, color: AureonColors.warmGrey),
              ),
            )
          else
            ...topDeals.map(
              (d) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: BentoGlassTile(
                  borderRadius: 18,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  highlight: activeTitle == d.title,
                  onTap: () {
                    setState(() {
                      _selectedTitle = d.title;
                      _selectedAppId = d.steamAppId;
                      _selectedCsId = d.cheapSharkGameId;
                      _currentInr = d.effectiveSaleInr;
                      _normalInr = d.effectiveNormalInr;
                    });
                  },
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              d.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Outfit',
                                fontSize: 13,
                                color: AureonColors.ivoryText,
                              ),
                            ),
                            Text(
                              '${d.storeName} • ${d.salePriceFormatted}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AureonColors.warmGrey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color:
                              AureonColors.emeraldClaim.withValues(alpha: 0.16),
                        ),
                        child: Text(
                          '-${d.savingsPercent}%',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AureonColors.emeraldClaim,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
