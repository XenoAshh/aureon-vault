import 'dart:math' as math;
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../theme/aureon_theme.dart';

/// Deep obsidian + warm amber-gold ambient backdrop inspired by the reference UI.
class GlossyObsidianBackdrop extends StatelessWidget {
  final Widget child;
  final Alignment glowAlignment;

  const GlossyObsidianBackdrop({
    super.key,
    required this.child,
    this.glowAlignment = const Alignment(0.55, -0.55),
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF070709),
                      Color(0xFF110F0D),
                      Color(0xFF181410),
                      Color(0xFF0D0C0B),
                    ],
                    stops: [0.0, 0.38, 0.72, 1.0],
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: glowAlignment,
                    radius: 1.05,
                    colors: const [
                      Color(0x28E5C5A3),
                      Color(0x0EE5C5A3),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(-0.85, 0.9),
                      radius: 0.95,
                      colors: [
                        Color(0x16C5A079),
                        Color(0x06C5A079),
                        Colors.transparent,
                      ],
                      stops: [0.0, 0.55, 1.0],
                    ),
                  ),
                ),
              ],
            ),
          ),
        child,
      ],
    );
  }
}

/// Top navigation chrome with staggered menu strokes, glassy Vault emblem + wordmark, and vault badge.
class AureonTopBar extends StatelessWidget {
  final String brandTitle;
  final int badgeCount;
  final bool sentinelActive;
  final VoidCallback onMenuTap;
  final VoidCallback onVaultTap;
  final VoidCallback? onBackTap;

  const AureonTopBar({
    super.key,
    this.brandTitle = 'Aureon',
    required this.badgeCount,
    required this.sentinelActive,
    required this.onMenuTap,
    required this.onVaultTap,
    this.onBackTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        children: [
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              focusColor: AureonColors.champagne.withValues(alpha: 0.24),
              onTap: () {
                HapticFeedback.selectionClick();
                if (onBackTap != null) {
                  onBackTap!();
                } else {
                  onMenuTap();
                }
              },
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.centerLeft,
                child: onBackTap != null
                    ? const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 18,
                        color: AureonColors.ivoryText,
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 21,
                            height: 1.5,
                            decoration: BoxDecoration(
                              color:
                                  AureonColors.ivoryText.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(height: 4.5),
                          Container(
                            width: 14,
                            height: 1.5,
                            decoration: BoxDecoration(
                              color:
                                  AureonColors.champagne.withValues(alpha: 0.95),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(height: 4.5),
                          Container(
                            width: 18,
                            height: 1.5,
                            decoration: BoxDecoration(
                              color:
                                  AureonColors.ivoryText.withValues(alpha: 0.8),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: Image.asset(
                    'assets/images/aureon_logo.png',
                    width: 22,
                    height: 22,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    brandTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 16.5,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.5,
                      color: AureonColors.ivoryText,
                    ),
                  ),
                ),
                if (sentinelActive) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AureonColors.emeraldClaim,
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x889BD9B0),
                          blurRadius: 6,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              focusColor: AureonColors.champagne.withValues(alpha: 0.24),
              onTap: () {
                HapticFeedback.selectionClick();
                onVaultTap();
              },
              child: SizedBox(
                width: 42,
                height: 42,
                child: Stack(
                  alignment: Alignment.centerRight,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: Icon(
                        Icons.local_mall_outlined,
                        size: 21,
                        color: AureonColors.ivoryText,
                      ),
                    ),
                    if (badgeCount > 0)
                      Positioned(
                        right: 0,
                        bottom: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5.5, vertical: 1.5),
                          constraints: const BoxConstraints(minWidth: 18),
                          decoration: BoxDecoration(
                            color: AureonColors.champagne,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: const [
                              BoxShadow(
                                color: AureonColors.shadowChampagne,
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: Text(
                            badgeCount > 99 ? '99+' : '$badgeCount',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              fontFeatures: AureonColors.numericFeatures,
                              color: AureonColors.obsidianDeep,
                              height: 1.1,
                            ),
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

/// Custom specular glass border painter for glossy obsidian cards and capsules.
class _SpecularBorderPainter extends CustomPainter {
  final double radius;
  final bool highlightChampagne;
  final double strokeWidth;

  _SpecularBorderPainter({
    required this.radius,
    required this.highlightChampagne,
    this.strokeWidth = 1.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokeWidth / 2),
      Radius.circular(radius),
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: highlightChampagne
            ? const [
                Color(0x9AE5C5A3),
                Color(0x38FFFFFF),
                Color(0x18E5C5A3),
                Color(0x5AE5C5A3),
              ]
            : const [
                Color(0x47FFFFFF),
                Color(0x22E5C5A3),
                Color(0x0AFFFFFF),
                Color(0x28FFFFFF),
              ],
        stops: const [0.0, 0.35, 0.72, 1.0],
      ).createShader(rect);

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _SpecularBorderPainter oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.highlightChampagne != highlightChampagne ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// Glossy obsidian frosted container with specular top sheen, luminous hairline rim & warm tinted shadow.
class GlossyGlassCard extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final bool highlight;
  final bool useBlur;
  final VoidCallback? onTap;
  final double? width;
  final double? height;
  final Gradient? backgroundGradient;

  const GlossyGlassCard({
    super.key,
    required this.child,
    this.borderRadius = 24,
    this.padding,
    this.highlight = false,
    this.useBlur = false,
    this.onTap,
    this.width,
    this.height,
    this.backgroundGradient,
  });

  @override
  Widget build(BuildContext context) {
    final cardSurface = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: backgroundGradient ??
            LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: highlight
                  ? const [
                      Color(0xEB2A241E),
                      Color(0xF2171411),
                      Color(0xFA0E0C0A),
                    ]
                  : const [
                      Color(0xDE1E1C1A),
                      Color(0xEB141210),
                      Color(0xF70B0A09),
                    ],
              stops: const [0.0, 0.48, 1.0],
            ),
        boxShadow: [
          BoxShadow(
            color: highlight
                ? AureonColors.shadowWarmDeep
                : AureonColors.shadowWarmSoft,
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
          if (highlight)
            const BoxShadow(
              color: Color(0x1EE5C5A3),
              blurRadius: 14,
              spreadRadius: 0.5,
            ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 16,
            right: 16,
            height: 28,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(borderRadius),
                  ),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x28FFFFFF),
                      Color(0x0AFFFFFF),
                      Colors.transparent,
                    ],
                    stops: [0.0, 0.45, 1.0],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: padding ?? EdgeInsets.zero,
            child: child,
          ),
        ],
      ),
    );

    final inner = CustomPaint(
      foregroundPainter: _SpecularBorderPainter(
        radius: borderRadius,
        highlightChampagne: highlight,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: useBlur
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: cardSurface,
              )
            : cardSurface,
      ),
    );

    if (onTap == null) return inner;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(borderRadius),
        focusColor: AureonColors.champagne.withValues(alpha: 0.22),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap!();
        },
        child: inner,
      ),
    );
  }
}

/// Modular dark-obsidian Bento cell with hairline glass sheen for compact stats & actions.
class BentoGlassTile extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool highlight;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  const BentoGlassTile({
    super.key,
    required this.child,
    this.onTap,
    this.highlight = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    this.borderRadius = 22,
  });

  @override
  Widget build(BuildContext context) {
    return GlossyGlassCard(
      borderRadius: borderRadius,
      highlight: highlight,
      padding: padding,
      onTap: onTap,
      child: child,
    );
  }
}

/// Tall stadium-capsule game card directly styled after the reference "Quiet Beam / Soft Orbit" capsules.
class GlossyCapsuleGameCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String imageUrl;
  final String storeTag;
  final Color storeColor;
  final bool showCrownOrClaimed;
  final VoidCallback onTap;
  final double width;
  final double height;

  const GlossyCapsuleGameCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    required this.storeTag,
    required this.storeColor,
    this.showCrownOrClaimed = false,
    required this.onTap,
    this.width = 162,
    this.height = 258,
  });

  @override
  Widget build(BuildContext context) {
    final radius = width / 2;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        focusColor: AureonColors.champagne.withValues(alpha: 0.24),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: CustomPaint(
          foregroundPainter: _SpecularBorderPainter(
            radius: radius,
            highlightChampagne: showCrownOrClaimed,
            strokeWidth: 1.0,
          ),
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF282420),
                  Color(0xFF191714),
                  Color(0xFF100E0D),
                ],
                stops: [0.0, 0.5, 1.0],
              ),
              boxShadow: const [
                BoxShadow(
                  color: AureonColors.shadowWarmDeep,
                  blurRadius: 22,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 22, 16, 76),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(radius - 16),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AureonArtwork(url: imageUrl, fit: BoxFit.cover),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  const Color(0xFF14110E)
                                      .withValues(alpha: 0.14),
                                  Colors.transparent,
                                  const Color(0xFF141210)
                                      .withValues(alpha: 0.90),
                                ],
                                stops: const [0.0, 0.52, 1.0],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 18,
                    right: 18,
                    height: 60,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(radius),
                          ),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x26FFFFFF),
                              Color(0x0AFFFFFF),
                              Colors.transparent,
                            ],
                            stops: [0.0, 0.45, 1.0],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 14,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3.5),
                        decoration: BoxDecoration(
                          color: const Color(0xCC0D0B09),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: storeColor.withValues(alpha: 0.5),
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          storeTag,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.7,
                            color: storeColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 20,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'Outfit',
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            height: 1.18,
                            color: AureonColors.ivoryText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            fontFeatures: AureonColors.numericFeatures,
                            color: showCrownOrClaimed
                                ? AureonColors.champagne
                                : AureonColors.warmGrey,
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
      ),
    );
  }
}

/// Brushed metallic circular obsidian disc button directly inspired by Screen 2 "Buy" button.
class GlossyBrushedDiscButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final double size;
  final bool loading;

  const GlossyBrushedDiscButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 86,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(size / 2),
        focusColor: AureonColors.champagne.withValues(alpha: 0.28),
        onTap: loading
            ? null
            : () {
                HapticFeedback.mediumImpact();
                onTap();
              },
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const SweepGradient(
              center: Alignment.center,
              startAngle: 0.2,
              endAngle: math.pi * 2.2,
              colors: [
                Color(0xFF1A1816),
                Color(0xFF423D37),
                Color(0xFF171614),
                Color(0xFF36322D),
                Color(0xFF1A1816),
              ],
              stops: [0.0, 0.24, 0.52, 0.78, 1.0],
            ),
            border: Border.all(
              color: const Color(0x7AE5C5A3),
              width: 1.0,
            ),
            boxShadow: const [
              BoxShadow(
                color: AureonColors.shadowWarmDeep,
                blurRadius: 24,
                offset: Offset(0, 10),
              ),
              BoxShadow(
                color: Color(0x30E5C5A3),
                blurRadius: 18,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Container(
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                center: const Alignment(-0.35, -0.45),
                radius: 1.1,
                colors: [
                  Colors.white.withValues(alpha: 0.14),
                  Colors.transparent,
                  const Color(0xFF161009).withValues(alpha: 0.42),
                ],
                stops: const [0.0, 0.55, 1.0],
              ),
            ),
            child: loading
                ? const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: AureonColors.champagne,
                      ),
                    ),
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 20, color: AureonColors.ivoryText),
                      const SizedBox(height: 5),
                      Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AureonColors.ivoryText,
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

/// Floating frosted callout tag with circular champagne arrow indicator.
class GlossyCalloutNode extends StatelessWidget {
  final String text;
  final bool arrowOnRight;
  final VoidCallback? onTap;

  const GlossyCalloutNode({
    super.key,
    required this.text,
    this.arrowOnRight = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final arrowCircle = Container(
      width: 26,
      height: 26,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: AureonColors.champagne,
        boxShadow: [
          BoxShadow(
            color: AureonColors.shadowChampagne,
            blurRadius: 10,
          ),
        ],
      ),
      child: const Icon(
        Icons.north_east_rounded,
        size: 14,
        color: AureonColors.obsidianDeep,
      ),
    );

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        focusColor: AureonColors.champagne.withValues(alpha: 0.22),
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.only(
            left: arrowOnRight ? 15 : 6,
            right: arrowOnRight ? 6 : 15,
            top: 6,
            bottom: 6,
          ),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xEB26221E),
                Color(0xF0181512),
                Color(0xF512100E),
              ],
              stops: [0.0, 0.55, 1.0],
            ),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: const Color(0x4AFFFFFF),
              width: 0.85,
            ),
            boxShadow: const [
              BoxShadow(
                color: AureonColors.shadowWarmSoft,
                blurRadius: 12,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!arrowOnRight) ...[
                arrowCircle,
                const SizedBox(width: 10),
              ],
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    fontFeatures: AureonColors.numericFeatures,
                    color: AureonColors.ivoryText,
                  ),
                ),
              ),
              if (arrowOnRight) ...[
                const SizedBox(width: 10),
                arrowCircle,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Interactive slide-to-execute pill inspired by Screen 3 "[ ✓ ] Order >>>".
class GlossySlideActionPill extends StatefulWidget {
  final String label;
  final IconData icon;
  final bool busy;
  final Future<void> Function() onComplete;

  const GlossySlideActionPill({
    super.key,
    required this.label,
    this.icon = Icons.check_rounded,
    this.busy = false,
    required this.onComplete,
  });

  @override
  State<GlossySlideActionPill> createState() => _GlossySlideActionPillState();
}

class _GlossySlideActionPillState extends State<GlossySlideActionPill> {
  double _dragOffset = 0.0;
  bool _triggered = false;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          const thumbWidth = 64.0;
          const padding = 5.0;
          final travel = math.max(1.0, maxWidth - thumbWidth - padding * 2);
          final progress = (_dragOffset / travel).clamp(0.0, 1.0);

          return CustomPaint(
            foregroundPainter: _SpecularBorderPainter(
              radius: 34,
              highlightChampagne: progress > 0.25,
            ),
            child: Container(
              height: 62,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(34),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF161412),
                    Color(0xFF0E0C0A),
                    Color(0xFF090807),
                  ],
                  stops: [0.0, 0.55, 1.0],
                ),
                boxShadow: const [
                  BoxShadow(
                    color: AureonColors.shadowWarmDeep,
                    blurRadius: 18,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedOpacity(
                    opacity: (1.0 - progress * 1.1).clamp(0.15, 1.0),
                    duration: const Duration(milliseconds: 90),
                    curve: Curves.easeOutCubic,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 44, right: 24),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              widget.busy
                                  ? 'Scanning & Claiming...'
                                  : widget.label,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Outfit',
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: AureonColors.ivoryText,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    right: 22,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: (1.0 - progress).clamp(0.0, 1.0),
                        child: const Row(
                          children: [
                            Icon(Icons.chevron_right_rounded,
                                size: 16, color: AureonColors.mutedSlate),
                            Icon(Icons.chevron_right_rounded,
                                size: 16, color: AureonColors.warmGrey),
                            Icon(Icons.chevron_right_rounded,
                                size: 16, color: AureonColors.champagne),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: padding + _dragOffset,
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(28),
                        focusColor:
                            AureonColors.champagneLight.withValues(alpha: 0.4),
                        onTap: widget.busy
                            ? null
                            : () async {
                                HapticFeedback.mediumImpact();
                                setState(() => _dragOffset = travel);
                                await widget.onComplete();
                                if (mounted) {
                                  setState(() => _dragOffset = 0.0);
                                }
                              },
                        child: GestureDetector(
                          onHorizontalDragUpdate: widget.busy
                              ? null
                              : (details) {
                                  setState(() {
                                    _dragOffset = (_dragOffset + details.delta.dx)
                                        .clamp(0.0, travel);
                                  });
                                },
                          onHorizontalDragEnd: widget.busy
                              ? null
                              : (_) async {
                                  if (_dragOffset > travel * 0.65 &&
                                      !_triggered) {
                                    _triggered = true;
                                    HapticFeedback.heavyImpact();
                                    setState(() => _dragOffset = travel);
                                    await widget.onComplete();
                                    _triggered = false;
                                  }
                                  if (mounted) {
                                    setState(() => _dragOffset = 0.0);
                                  }
                                },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            curve: Curves.easeOutCubic,
                            width: thumbWidth,
                            height: 52,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(28),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  AureonColors.champagneLight,
                                  AureonColors.champagne,
                                  AureonColors.champagneDeep,
                                ],
                                stops: [0.0, 0.52, 1.0],
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: AureonColors.shadowChampagne,
                                  blurRadius: 16,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                            child: Center(
                              child: widget.busy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AureonColors.obsidianDeep,
                                      ),
                                    )
                                  : Icon(
                                      widget.icon,
                                      size: 22,
                                      color: AureonColors.obsidianDeep,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Sleek feature row inspired by Screen 1 bottom "Warm Glow / Soft Light".
class GlossyFeatureTile extends StatelessWidget {
  final IconData icon;
  final Color glowColor;
  final String title;
  final String description;
  final String? trailingText;
  final VoidCallback? onTap;

  const GlossyFeatureTile({
    super.key,
    required this.icon,
    required this.glowColor,
    required this.title,
    required this.description,
    this.trailingText,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        focusColor: AureonColors.champagne.withValues(alpha: 0.2),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.3, -0.3),
                    colors: [
                      glowColor.withValues(alpha: 0.28),
                      const Color(0xFF1A1816),
                      const Color(0xFF0D0C0B),
                    ],
                    stops: const [0.0, 0.6, 1.0],
                  ),
                  border: Border.all(
                    color: glowColor.withValues(alpha: 0.35),
                    width: 0.9,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: glowColor.withValues(alpha: 0.16),
                      blurRadius: 16,
                    ),
                  ],
                ),
                child: Icon(icon, color: glowColor, size: 22),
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
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Outfit',
                              fontSize: 17,
                              fontWeight: FontWeight.w500,
                              color: AureonColors.champagneLight,
                            ),
                          ),
                        ),
                        if (trailingText != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            trailingText!,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: glowColor,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: const TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 12.5,
                        color: AureonColors.warmGrey,
                        height: 1.35,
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
  }
}

/// Cached network game art with automatic cascading fallback URLs before dark luxury monogram fallback.
class AureonArtwork extends StatelessWidget {
  final String url;
  final List<String> fallbackUrls;
  final BoxFit fit;
  final double? width;
  final double? height;
  final String? fallbackLabel;

  const AureonArtwork({
    super.key,
    required this.url,
    this.fallbackUrls = const [],
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.fallbackLabel,
  });

  @override
  Widget build(BuildContext context) {
    final candidates = <String>[
      if (url.isNotEmpty) url,
      ...fallbackUrls.where((u) => u.isNotEmpty && u != url),
    ];
    if (candidates.isEmpty) {
      return _fallback();
    }
    return _CascadingNetworkArt(
      urls: candidates,
      index: 0,
      fit: fit,
      width: width,
      height: height,
      fallback: _fallback(),
      placeholder: _fallback(loading: true),
    );
  }

  Widget _fallback({bool loading = false}) {
    final initials = (fallbackLabel ?? '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return Container(
      width: width,
      height: height,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF282420),
            Color(0xFF141210),
          ],
        ),
      ),
      child: Center(
        child: (!loading && initials.isNotEmpty)
            ? Text(
                initials,
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 1.5,
                  color: AureonColors.champagne.withValues(alpha: 0.78),
                ),
              )
            : Icon(
                loading
                    ? Icons.auto_awesome_outlined
                    : Icons.sports_esports_outlined,
                color: AureonColors.champagne.withValues(alpha: 0.55),
                size: 24,
              ),
      ),
    );
  }
}

class _CascadingNetworkArt extends StatelessWidget {
  final List<String> urls;
  final int index;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Widget fallback;
  final Widget placeholder;

  const _CascadingNetworkArt({
    required this.urls,
    required this.index,
    required this.fit,
    required this.width,
    required this.height,
    required this.fallback,
    required this.placeholder,
  });

  @override
  Widget build(BuildContext context) {
    if (index >= urls.length) return fallback;
    return CachedNetworkImage(
      imageUrl: urls[index],
      width: width,
      height: height,
      fit: fit,
      httpHeaders: const {
        'User-Agent': 'AureonVault/1.9 (flutter-mobile-client)',
      },
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) {
        if (index + 1 < urls.length) {
          return _CascadingNetworkArt(
            urls: urls,
            index: index + 1,
            fit: fit,
            width: width,
            height: height,
            fallback: fallback,
            placeholder: placeholder,
          );
        }
        return fallback;
      },
    );
  }
}

/// True launcher portrait cover card inspired by Screenshot 3, tuned in glossy obsidian & amber-gold.
class LauncherCoverCard extends StatelessWidget {
  final String title;
  final String imageUrl;
  final List<String> fallbackUrls;
  final String storeTag;
  final Color storeColor;
  final bool isInstalled;
  final bool claimedViaSentinel;
  final String playtimeLabel;
  final VoidCallback onTap;
  final VoidCallback? onLaunchTap;

  const LauncherCoverCard({
    super.key,
    required this.title,
    required this.imageUrl,
    this.fallbackUrls = const [],
    required this.storeTag,
    required this.storeColor,
    this.isInstalled = false,
    this.claimedViaSentinel = false,
    this.playtimeLabel = '',
    required this.onTap,
    this.onLaunchTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        focusColor: AureonColors.champagne.withValues(alpha: 0.28),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: AureonColors.obsidianElevated,
            border: Border.all(
              color: isInstalled
                  ? AureonColors.champagne.withValues(alpha: 0.72)
                  : const Color(0x28FFFFFF),
              width: isInstalled ? 1.2 : 0.85,
            ),
            boxShadow: const [
              BoxShadow(
                color: AureonColors.shadowWarmDeep,
                blurRadius: 16,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15.2),
            child: Stack(
              fit: StackFit.expand,
              children: [
                AureonArtwork(
                  url: imageUrl,
                  fallbackUrls: fallbackUrls,
                  fit: BoxFit.cover,
                  fallbackLabel: title,
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        const Color(0xFF14110E).withValues(alpha: 0.26),
                        Colors.transparent,
                        const Color(0xF0080706),
                      ],
                      stops: const [0.0, 0.45, 1.0],
                    ),
                  ),
                ),
                Positioned(
                  top: 7,
                  left: 7,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xDD0B0A09),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: storeColor.withValues(alpha: 0.55),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          storeTag == 'STEAM'
                              ? Icons.videogame_asset_rounded
                              : Icons.bolt_rounded,
                          size: 11,
                          color: storeColor,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          storeTag,
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                            color: storeColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (claimedViaSentinel || isInstalled)
                  Positioned(
                    top: 7,
                    right: 7,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xCC0C0B0A),
                        border: Border.all(
                          color: isInstalled
                              ? AureonColors.emeraldClaim
                              : AureonColors.champagne,
                          width: 0.85,
                        ),
                      ),
                      child: Icon(
                        isInstalled
                            ? Icons.download_done_rounded
                            : Icons.auto_awesome_rounded,
                        size: 12,
                        color: isInstalled
                            ? AureonColors.emeraldClaim
                            : AureonColors.champagne,
                      ),
                    ),
                  ),
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 8,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          height: 1.15,
                          color: AureonColors.ivoryText,
                        ),
                      ),
                      if (isInstalled && onLaunchTap != null) ...[
                        const SizedBox(height: 5),
                        Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            focusColor:
                                AureonColors.champagne.withValues(alpha: 0.24),
                            onTap: onLaunchTap,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                gradient: const LinearGradient(
                                  colors: [
                                    AureonColors.champagneLight,
                                    AureonColors.champagne,
                                  ],
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.play_arrow_rounded,
                                      size: 14,
                                      color: AureonColors.obsidianDeep),
                                SizedBox(width: 2),
                                Text(
                                  'Play',
                                  maxLines: 1,
                                  softWrap: false,
                                  style: TextStyle(
                                    fontFamily: 'Outfit',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AureonColors.obsidianDeep,
                                  ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ] else if (playtimeLabel.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          playtimeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontFeatures: AureonColors.numericFeatures,
                            color: AureonColors.champagne,
                          ),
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
}

/// Luxury pill filter chip with single-line enforcement and accessible focus ring.
class GlossyFilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  const GlossyFilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        focusColor: AureonColors.champagne.withValues(alpha: 0.28),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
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
                : const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF23201D),
                      Color(0xFF171512),
                      Color(0xFF12110F),
                    ],
                    stops: [0.0, 0.5, 1.0],
                  ),
            border: Border.all(
              color: selected
                  ? AureonColors.champagneLight
                  : AureonColors.borderSubtle,
              width: 0.9,
            ),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: AureonColors.shadowChampagne,
                      blurRadius: 12,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14.5,
                  color: selected
                      ? AureonColors.obsidianDeep
                      : AureonColors.champagne,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    fontFeatures: AureonColors.numericFeatures,
                    color: selected
                        ? AureonColors.obsidianDeep
                        : AureonColors.ivoryText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Editorial quote block whose opening quotation mark hangs outside the body left margin.
class HangingQuoteText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final Color quoteColor;

  const HangingQuoteText({
    super.key,
    required this.text,
    this.style,
    this.quoteColor = AureonColors.champagne,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedStyle = style ??
        const TextStyle(
          fontSize: 12.5,
          color: AureonColors.warmGrey,
          height: 1.45,
        );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -10,
          top: -2,
          child: Text(
            '“',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 20,
              height: 1.0,
              color: quoteColor.withValues(alpha: 0.78),
            ),
          ),
        ),
        Text(
          '$text”',
          style: resolvedStyle,
        ),
      ],
    );
  }
}
