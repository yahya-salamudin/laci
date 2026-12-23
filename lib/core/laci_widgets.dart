import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'laci_theme.dart';

/// Kartu putih lembut dengan sudut besar dan bayangan sangat halus.
class LaciSurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Color color;
  final double borderRadius;
  final Color? borderColor;
  final double borderWidth;
  final VoidCallback? onTap;

  const LaciSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin = EdgeInsets.zero,
    this.color = LaciColors.surface,
    this.borderRadius = 22,
    this.borderColor,
    this.borderWidth = 0.8,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final decoration = BoxDecoration(
      color: color,
      borderRadius: radius,
      border: Border.all(
        color: borderColor ?? LaciColors.border.withValues(alpha: 0.78),
        width: borderWidth,
      ),
      boxShadow: LaciColors.cardShadow,
    );

    if (onTap == null) {
      return Container(
        margin: margin,
        decoration: decoration,
        padding: padding,
        child: child,
      );
    }

    return Container(
      margin: margin,
      decoration: decoration,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: padding,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Tombol ikon kotak membulat ala header fintech hangat.
class LaciHeaderIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? backgroundColor;
  final Color? iconColor;
  final Widget? child;
  final double size;

  const LaciHeaderIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.backgroundColor,
    this.iconColor,
    this.child,
    this.size = 42,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: backgroundColor ?? LaciColors.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onPressed,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: LaciColors.border.withValues(alpha: 0.85),
                width: 0.8,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x08181715),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: child ??
                Icon(
                  icon,
                  size: 20,
                  color: onPressed == null
                      ? LaciColors.inkTertiary
                      : (iconColor ?? LaciColors.ink),
                ),
          ),
        ),
      ),
    );
  }
}

/// Badge kapsul kecil untuk status, persentase, atau label ringan.
class LaciPillBadge extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color textColor;
  final IconData? icon;
  final EdgeInsetsGeometry padding;

  const LaciPillBadge({
    super.key,
    required this.label,
    this.backgroundColor = LaciColors.surfaceMuted,
    this.textColor = LaciColors.ink,
    this.icon,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: textColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: textColor,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Toggle segmented kapsul bergaya lembut (wadah krem + tab aktif putih).
class LaciSegmentedOption<T> {
  final T value;
  final String label;
  final IconData? icon;

  const LaciSegmentedOption({
    required this.value,
    required this.label,
    this.icon,
  });
}

class LaciPillSegment<T> extends StatelessWidget {
  final List<LaciSegmentedOption<T>> options;
  final T selected;
  final ValueChanged<T>? onSelected;
  final EdgeInsetsGeometry padding;

  const LaciPillSegment({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.padding = const EdgeInsets.all(4),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: LaciColors.surfaceMuted,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: options.map((opt) {
          final isActive = opt.value == selected;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onSelected == null ? null : () => onSelected!(opt.value),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isActive ? LaciColors.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: isActive ? LaciColors.softShadow : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (opt.icon != null) ...[
                      Icon(
                        opt.icon,
                        size: 16,
                        color: isActive
                            ? LaciColors.ink
                            : LaciColors.inkSecondary,
                      ),
                      const SizedBox(width: 5),
                    ],
                    Flexible(
                      child: Text(
                        opt.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              isActive ? FontWeight.w700 : FontWeight.w500,
                          color: isActive
                              ? LaciColors.ink
                              : LaciColors.inkSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Garis indikator bar garis-garis vertikal (terinspirasi indikator LTV di desain referensi).
class LaciTickBar extends StatelessWidget {
  final double progress;
  final int totalTicks;
  final double height;
  final Color activeColor;
  final Color inactiveColor;

  const LaciTickBar({
    super.key,
    required this.progress,
    this.totalTicks = 24,
    this.height = 10,
    this.activeColor = LaciColors.orangeDeep,
    this.inactiveColor = const Color(0xFFE6DDD0),
  });

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    final activeCount =
        clamped <= 0 ? 0 : (clamped * totalTicks).ceil().clamp(1, totalTicks);

    return LayoutBuilder(
      builder: (context, constraints) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(totalTicks, (index) {
            final isFilled = index < activeCount;
            return Container(
              width: 3,
              height: height,
              decoration: BoxDecoration(
                color: isFilled ? activeColor : inactiveColor,
                borderRadius: BorderRadius.circular(99),
              ),
            );
          }),
        );
      },
    );
  }
}

/// Gauge setengah lingkaran modern (hijau → kuning → oranye-merah).
class LaciArcGauge extends StatelessWidget {
  final double progress;
  final String centerText;
  final String? centerSubtitle;
  final double size;
  final bool hasData;
  final bool invertedColors;

  const LaciArcGauge({
    super.key,
    required this.progress,
    required this.centerText,
    this.centerSubtitle,
    this.size = 112,
    this.hasData = true,
    this.invertedColors = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.64,
      child: CustomPaint(
        painter: _ArcGaugePainter(
          progress: progress.clamp(0.0, 1.0),
          hasData: hasData,
          invertedColors: invertedColors,
        ),
        child: Align(
          alignment: const Alignment(0, 0.72),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                centerText,
                style: laciNumberStyle(
                  context,
                  fontSize: size * 0.19,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
              if (centerSubtitle != null)
                Text(
                  centerSubtitle!,
                  style: const TextStyle(
                    fontSize: 10,
                    color: LaciColors.inkSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArcGaugePainter extends CustomPainter {
  final double progress;
  final bool hasData;
  final bool invertedColors;

  _ArcGaugePainter({
    required this.progress,
    required this.hasData,
    required this.invertedColors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 8.0;
    final center = Offset(size.width / 2, size.height - strokeWidth / 2 - 2);
    final radius = (size.width / 2) - strokeWidth - 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = LaciColors.surfaceMuted
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, math.pi, math.pi, false, trackPaint);

    if (!hasData) return;

    final colors = invertedColors
        ? const [
            Color(0xFFF49D2A),
            Color(0xFF7BC75A),
            Color(0xFF47B04F),
          ]
        : const [
            Color(0xFF47B04F),
            Color(0xFFF4B93B),
            Color(0xFFED6B2D),
          ];

    final sweepPaint = Paint()
      ..shader = LinearGradient(colors: colors).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final sweepAngle = math.pi * progress.clamp(0.0, 1.0);
    if (sweepAngle > 0.01) {
      canvas.drawArc(rect, math.pi, sweepAngle, false, sweepPaint);
    }

    final angle = math.pi + sweepAngle;
    final knobCenter = Offset(
      center.dx + radius * math.cos(angle),
      center.dy + radius * math.sin(angle),
    );

    final knobColor = Color.lerp(
      colors.first,
      colors.last,
      progress.clamp(0.0, 1.0),
    )!;

    canvas.drawCircle(
      knobCenter,
      9,
      Paint()..color = LaciColors.surface,
    );
    canvas.drawCircle(
      knobCenter,
      6.5,
      Paint()
        ..color = knobColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2,
    );
  }

  @override
  bool shouldRepaint(covariant _ArcGaugePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.hasData != hasData ||
        oldDelegate.invertedColors != invertedColors;
  }
}

/// Banner gradien oranye hangat untuk sorotan fitur / ajakan mudah dimengerti.
class LaciWarmBanner extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData icon;

  const LaciWarmBanner({
    super.key,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.icon = Icons.auto_awesome_rounded,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LaciColors.warmAccentGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x28ED712E),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -24,
            bottom: -24,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.16),
              ),
              alignment: Alignment.center,
              child: Icon(
                icon,
                size: 52,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ),
          Positioned(
            right: 48,
            top: -28,
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.1),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.92),
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                      if (actionLabel != null && onAction != null) ...[
                        const SizedBox(height: 14),
                        Material(
                          color: LaciColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: onAction,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 9,
                              ),
                              child: Text(
                                actionLabel!,
                                style: const TextStyle(
                                  color: LaciColors.ink,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 56),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pegangan atas bottom sheet yang rapi beserta judul dan tombol tutup.
class LaciSheetHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onClose;
  final Widget? trailing;

  const LaciSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onClose,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 10, bottom: 12),
            decoration: BoxDecoration(
              color: LaciColors.border,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        ),
        Row(
          children: [
            if (onClose != null)
              LaciHeaderIconButton(
                icon: Icons.close_rounded,
                tooltip: 'Tutup',
                onPressed: onClose,
                size: 38,
              )
            else
              const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Column(
                  crossAxisAlignment: onClose != null
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ),
            if (trailing != null)
              trailing!
            else if (onClose != null)
              const SizedBox(width: 38),
          ],
        ),
      ],
    );
  }
}

/// Banner peringatan/error ringan dengan ikon agar mudah terbaca orang awam.
class LaciNoticeBox extends StatelessWidget {
  final String message;
  final IconData icon;
  final Color backgroundColor;
  final Color accentColor;

  const LaciNoticeBox({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.backgroundColor = LaciColors.dangerSoft,
    this.accentColor = LaciColors.dangerDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: accentColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: accentColor,
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Avatar inisial bulat kecil (untuk daftar dompet bertumpuk / anggota / profil).
class LaciMonogramDot extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color textColor;
  final double size;
  final bool hasRing;

  const LaciMonogramDot({
    super.key,
    required this.label,
    this.backgroundColor = LaciColors.ink,
    this.textColor = Colors.white,
    this.size = 28,
    this.hasRing = true,
  });

  @override
  Widget build(BuildContext context) {
    final trimmed = label.trim();
    final letter = trimmed.isEmpty ? 'L' : trimmed[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        shape: BoxShape.circle,
        border: hasRing
            ? Border.all(color: LaciColors.surface, width: 2)
            : null,
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: TextStyle(
          color: textColor,
          fontSize: size * 0.42,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
    );
  }
}

/// Deretan bulat monogram bertumpuk (menyerupai ikon koin bertumpuk pada hero card).
class LaciWalletStack extends StatelessWidget {
  final List<String> names;
  final double dotSize;

  const LaciWalletStack({
    super.key,
    required this.names,
    this.dotSize = 26,
  });

  static const _palette = [
    LaciColors.ink,
    LaciColors.orangeDeep,
    LaciColors.positive,
    LaciColors.info,
  ];

  @override
  Widget build(BuildContext context) {
    if (names.isEmpty) return const SizedBox.shrink();
    final shown = names.take(3).toList();
    final overlap = dotSize * 0.68;
    final totalWidth = dotSize + (shown.length - 1) * overlap;

    return SizedBox(
      width: totalWidth,
      height: dotSize,
      child: Stack(
        children: [
          for (int i = 0; i < shown.length; i++)
            Positioned(
              left: i * overlap,
              child: LaciMonogramDot(
                label: shown[i],
                size: dotSize,
                backgroundColor: _palette[i % _palette.length],
              ),
            ),
        ],
      ),
    );
  }
}
