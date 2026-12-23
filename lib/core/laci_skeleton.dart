import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'laci_theme.dart';
import 'laci_widgets.dart';

/// Warna dasar dan sorotan shimmer sesuai tema warm cream Laci.
abstract final class _SkeletonColors {
  static const Color base = Color(0xFFECE4D8);
  static const Color highlight = Color(0xFFF8F4EE);
  static const Color syncBase = Color(0xFFF6E7D4);
  static const Color syncHighlight = LaciColors.orangeDeep;
}

/// Kontainer shimmer ringan (1 AnimationController dipakai bersama seluruh anak).
class LaciShimmer extends StatefulWidget {
  final Widget child;
  final Duration duration;

  const LaciShimmer({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 1400),
  });

  @override
  State<LaciShimmer> createState() => _LaciShimmerState();
}

class _LaciShimmerState extends State<LaciShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _LaciShimmerScope(
      animation: _controller,
      child: widget.child,
    );
  }
}

class _LaciShimmerScope extends InheritedNotifier<Animation<double>> {
  const _LaciShimmerScope({
    required Animation<double> animation,
    required super.child,
  }) : super(notifier: animation);

  static Animation<double>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_LaciShimmerScope>()
        ?.notifier;
  }
}

class _SlidingGradientTransform extends GradientTransform {
  final double slidePercent;

  const _SlidingGradientTransform(this.slidePercent);

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(bounds.width * slidePercent, 0.0, 0.0);
  }
}

/// Kotak placeholder shimmer serbaguna tanpa saveLayer agar ringan di Android.
class LaciSkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double borderRadius;
  final Color baseColor;
  final Color highlightColor;

  const LaciSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 10,
    this.baseColor = _SkeletonColors.base,
    this.highlightColor = _SkeletonColors.highlight,
  });

  @override
  Widget build(BuildContext context) {
    final animation = _LaciShimmerScope.maybeOf(context);
    final radius = BorderRadius.circular(borderRadius);

    if (animation == null) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: baseColor,
          borderRadius: radius,
        ),
      );
    }

    final slide = (animation.value * 3.0) - 1.5;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [baseColor, highlightColor, baseColor],
          stops: const [0.15, 0.5, 0.85],
          transform: _SlidingGradientTransform(slide),
        ),
      ),
    );
  }
}

/// Lingkaran skeleton (avatar, ikon, monogram).
class LaciSkeletonCircle extends StatelessWidget {
  final double size;

  const LaciSkeletonCircle({
    super.key,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return LaciSkeletonBox(
      width: size,
      height: size,
      borderRadius: size / 2,
    );
  }
}

/// Bar tipis shimmer di atas halaman saat sinkronisasi latar belakang berlangsung.
class LaciSyncSkeletonBar extends StatelessWidget {
  final double height;

  const LaciSyncSkeletonBar({
    super.key,
    this.height = 3.5,
  });

  @override
  Widget build(BuildContext context) {
    return LaciShimmer(
      duration: const Duration(milliseconds: 1100),
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: LaciSkeletonBox(
          height: height,
          borderRadius: 0,
          baseColor: _SkeletonColors.syncBase,
          highlightColor: _SkeletonColors.syncHighlight,
        ),
      ),
    );
  }
}

/// Tiga titik shimmer lembut untuk tombol yang sedang memproses aksi.
class LaciInlineSkeletonDots extends StatefulWidget {
  final Color color;
  final double size;

  const LaciInlineSkeletonDots({
    super.key,
    this.color = Colors.white,
    this.size = 5.5,
  });

  @override
  State<LaciInlineSkeletonDots> createState() => _LaciInlineSkeletonDotsState();
}

class _LaciInlineSkeletonDotsState extends State<LaciInlineSkeletonDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (index) {
            final phase = (_controller.value * 2 * math.pi) - (index * 0.9);
            final wave = (math.sin(phase) + 1) / 2;
            final opacity = 0.35 + (wave * 0.65);
            final scale = 0.8 + (wave * 0.25);
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: widget.size * 0.28),
              child: Transform.scale(
                scale: scale,
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    color: widget.color.withValues(alpha: opacity),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

/// Skeleton satu baris kartu transaksi / log / riwayat tabungan.
class _LaciListRowSkeleton extends StatelessWidget {
  final bool showTrailingAction;

  const _LaciListRowSkeleton({this.showTrailingAction = true});

  @override
  Widget build(BuildContext context) {
    return LaciSurfaceCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderRadius: 20,
      child: Row(
        children: [
          const LaciSkeletonBox(width: 42, height: 42, borderRadius: 14),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LaciSkeletonBox(width: 126, height: 14, borderRadius: 6),
                SizedBox(height: 7),
                LaciSkeletonBox(width: 170, height: 11, borderRadius: 5),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const LaciSkeletonBox(width: 72, height: 14, borderRadius: 6),
              if (showTrailingAction) ...[
                const SizedBox(height: 8),
                const LaciSkeletonBox(width: 22, height: 12, borderRadius: 5),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Skeleton penuh halaman Ringkasan Keuangan (`CashTrackerPage`).
class LaciCashTrackerSkeleton extends StatelessWidget {
  const LaciCashTrackerSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return LaciShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
        children: [
          // Header row
          const Row(
            children: [
              LaciSkeletonBox(width: 148, height: 18, borderRadius: 7),
              Spacer(),
              LaciSkeletonBox(width: 38, height: 38, borderRadius: 14),
              SizedBox(width: 8),
              LaciSkeletonBox(width: 38, height: 38, borderRadius: 14),
            ],
          ),
          const SizedBox(height: 12),
          // Hero balance card + quick actions
          const LaciSurfaceCard(
            borderRadius: 26,
            padding: EdgeInsets.fromLTRB(20, 20, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    LaciSkeletonBox(width: 112, height: 13, borderRadius: 6),
                    Spacer(),
                    LaciSkeletonCircle(size: 25),
                    SizedBox(width: 4),
                    LaciSkeletonCircle(size: 25),
                  ],
                ),
                SizedBox(height: 12),
                LaciSkeletonBox(width: 196, height: 34, borderRadius: 10),
                SizedBox(height: 10),
                LaciSkeletonBox(width: 136, height: 12, borderRadius: 6),
                SizedBox(height: 18),
                Divider(height: 1),
                SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Column(
                      children: [
                        LaciSkeletonBox(width: 24, height: 24, borderRadius: 8),
                        SizedBox(height: 6),
                        LaciSkeletonBox(width: 42, height: 10, borderRadius: 5),
                      ],
                    ),
                    Column(
                      children: [
                        LaciSkeletonBox(width: 24, height: 24, borderRadius: 8),
                        SizedBox(height: 6),
                        LaciSkeletonBox(width: 42, height: 10, borderRadius: 5),
                      ],
                    ),
                    Column(
                      children: [
                        LaciSkeletonBox(width: 24, height: 24, borderRadius: 8),
                        SizedBox(height: 6),
                        LaciSkeletonBox(width: 42, height: 10, borderRadius: 5),
                      ],
                    ),
                    Column(
                      children: [
                        LaciSkeletonBox(width: 24, height: 24, borderRadius: 8),
                        SizedBox(height: 6),
                        LaciSkeletonBox(width: 42, height: 10, borderRadius: 5),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // 2 metric cards
          const Row(
            children: [
              Expanded(
                child: LaciSurfaceCard(
                  borderRadius: 22,
                  padding: EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LaciSkeletonBox(width: 74, height: 12, borderRadius: 6),
                      SizedBox(height: 10),
                      LaciSkeletonBox(width: 112, height: 22, borderRadius: 7),
                      SizedBox(height: 10),
                      LaciSkeletonBox(width: 82, height: 20, borderRadius: 999),
                    ],
                  ),
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: LaciSurfaceCard(
                  borderRadius: 22,
                  padding: EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LaciSkeletonBox(width: 82, height: 12, borderRadius: 6),
                      SizedBox(height: 10),
                      LaciSkeletonBox(width: 112, height: 22, borderRadius: 7),
                      SizedBox(height: 10),
                      LaciSkeletonBox(width: 88, height: 20, borderRadius: 999),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Ratio gauge card
          const LaciSurfaceCard(
            borderRadius: 22,
            padding: EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LaciSkeletonBox(width: 108, height: 12, borderRadius: 6),
                      SizedBox(height: 8),
                      LaciSkeletonBox(width: 140, height: 18, borderRadius: 7),
                      SizedBox(height: 8),
                      LaciSkeletonBox(width: 126, height: 11, borderRadius: 5),
                      SizedBox(height: 12),
                      LaciSkeletonBox(width: 66, height: 22, borderRadius: 999),
                    ],
                  ),
                ),
                SizedBox(width: 12),
                LaciSkeletonBox(width: 110, height: 68, borderRadius: 34),
              ],
            ),
          ),
          const SizedBox(height: 18),
          // Filter chips rows
          const LaciSkeletonBox(width: 84, height: 12, borderRadius: 6),
          const SizedBox(height: 8),
          const Row(
            children: [
              LaciSkeletonBox(width: 96, height: 34, borderRadius: 999),
              SizedBox(width: 8),
              LaciSkeletonBox(width: 78, height: 34, borderRadius: 999),
              SizedBox(width: 8),
              LaciSkeletonBox(width: 74, height: 34, borderRadius: 999),
            ],
          ),
          const SizedBox(height: 14),
          const LaciSkeletonBox(width: 84, height: 12, borderRadius: 6),
          const SizedBox(height: 8),
          const Row(
            children: [
              LaciSkeletonBox(width: 74, height: 34, borderRadius: 999),
              SizedBox(width: 8),
              LaciSkeletonBox(width: 122, height: 34, borderRadius: 999),
              SizedBox(width: 8),
              LaciSkeletonBox(width: 92, height: 34, borderRadius: 999),
            ],
          ),
          const SizedBox(height: 16),
          // Category recap card skeleton
          const LaciSurfaceCard(
            borderRadius: 22,
            padding: EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LaciSkeletonBox(width: 168, height: 16, borderRadius: 6),
                SizedBox(height: 8),
                LaciSkeletonBox(width: 210, height: 11, borderRadius: 5),
                SizedBox(height: 14),
                LaciSkeletonBox(height: 46, borderRadius: 14),
                SizedBox(height: 8),
                LaciSkeletonBox(height: 46, borderRadius: 14),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // Riwayat Transaksi heading + 5 skeleton rows
          const LaciSkeletonBox(width: 138, height: 17, borderRadius: 7),
          const SizedBox(height: 10),
          const _LaciListRowSkeleton(),
          const _LaciListRowSkeleton(),
          const _LaciListRowSkeleton(),
          const _LaciListRowSkeleton(),
          const _LaciListRowSkeleton(),
        ],
      ),
    );
  }
}

/// Skeleton penuh halaman Tabungan (`SavingsPage`).
class LaciSavingsSkeleton extends StatelessWidget {
  const LaciSavingsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return LaciShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
        children: [
          // Header row
          const Row(
            children: [
              LaciSkeletonBox(width: 138, height: 18, borderRadius: 7),
              Spacer(),
              LaciSkeletonBox(width: 38, height: 38, borderRadius: 14),
              SizedBox(width: 8),
              LaciSkeletonBox(width: 38, height: 38, borderRadius: 14),
            ],
          ),
          const SizedBox(height: 12),
          // Summary gauge card
          const LaciSurfaceCard(
            borderRadius: 26,
            padding: EdgeInsets.all(20),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LaciSkeletonBox(width: 124, height: 13, borderRadius: 6),
                      SizedBox(height: 10),
                      LaciSkeletonBox(width: 158, height: 28, borderRadius: 9),
                      SizedBox(height: 10),
                      LaciSkeletonBox(width: 126, height: 12, borderRadius: 6),
                      SizedBox(height: 12),
                      LaciSkeletonBox(width: 88, height: 22, borderRadius: 999),
                    ],
                  ),
                ),
                SizedBox(width: 12),
                LaciSkeletonBox(width: 100, height: 64, borderRadius: 32),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Target filter chips
          const Row(
            children: [
              LaciSkeletonBox(width: 108, height: 34, borderRadius: 999),
              SizedBox(width: 8),
              LaciSkeletonBox(width: 132, height: 34, borderRadius: 999),
            ],
          ),
          const SizedBox(height: 18),
          const LaciSkeletonBox(width: 144, height: 17, borderRadius: 7),
          const SizedBox(height: 10),
          // Goal card skeletons
          for (int i = 0; i < 2; i++) ...[
            const LaciSurfaceCard(
              borderRadius: 22,
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      LaciSkeletonBox(width: 38, height: 38, borderRadius: 12),
                      SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            LaciSkeletonBox(
                              width: 120,
                              height: 15,
                              borderRadius: 6,
                            ),
                            SizedBox(height: 6),
                            LaciSkeletonBox(
                              width: 148,
                              height: 11,
                              borderRadius: 5,
                            ),
                          ],
                        ),
                      ),
                      LaciSkeletonBox(width: 44, height: 22, borderRadius: 999),
                    ],
                  ),
                  SizedBox(height: 16),
                  LaciSkeletonBox(height: 10, borderRadius: 5),
                  SizedBox(height: 12),
                  LaciSkeletonBox(width: 210, height: 11, borderRadius: 5),
                  SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: LaciSkeletonBox(height: 42, borderRadius: 14),
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: LaciSkeletonBox(height: 42, borderRadius: 14),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 8),
          const LaciSkeletonBox(width: 148, height: 17, borderRadius: 7),
          const SizedBox(height: 10),
          const _LaciListRowSkeleton(),
          const _LaciListRowSkeleton(),
          const _LaciListRowSkeleton(),
        ],
      ),
    );
  }
}

/// Skeleton penuh halaman Riwayat Aktivitas (`ActivityLogView`).
class LaciActivitySkeleton extends StatelessWidget {
  const LaciActivitySkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return LaciShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          const Row(
            children: [
              LaciSkeletonBox(width: 138, height: 18, borderRadius: 7),
              SizedBox(width: 8),
              LaciSkeletonBox(width: 56, height: 22, borderRadius: 999),
              Spacer(),
              LaciSkeletonBox(width: 38, height: 38, borderRadius: 14),
            ],
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < 6; i++)
            const LaciSurfaceCard(
              borderRadius: 20,
              margin: EdgeInsets.only(bottom: 10),
              padding: EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LaciSkeletonBox(width: 40, height: 40, borderRadius: 13),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LaciSkeletonBox(height: 14, borderRadius: 6),
                        SizedBox(height: 8),
                        LaciSkeletonBox(
                          width: 190,
                          height: 11,
                          borderRadius: 5,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Skeleton penuh layar Asisten AI (`AiAssistantPage`).
class LaciAiChatSkeleton extends StatelessWidget {
  const LaciAiChatSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return LaciShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
        children: const [
          LaciSurfaceCard(
            borderRadius: 22,
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    LaciSkeletonCircle(size: 24),
                    SizedBox(width: 8),
                    LaciSkeletonBox(width: 78, height: 12, borderRadius: 6),
                    Spacer(),
                    LaciSkeletonBox(width: 38, height: 11, borderRadius: 5),
                  ],
                ),
                SizedBox(height: 12),
                LaciSkeletonBox(height: 13, borderRadius: 6),
                SizedBox(height: 8),
                LaciSkeletonBox(width: 220, height: 13, borderRadius: 6),
                SizedBox(height: 8),
                LaciSkeletonBox(width: 165, height: 13, borderRadius: 6),
              ],
            ),
          ),
          SizedBox(height: 14),
          Align(
            alignment: Alignment.centerRight,
            child: LaciSkeletonBox(width: 196, height: 42, borderRadius: 18),
          ),
          SizedBox(height: 14),
          LaciSurfaceCard(
            borderRadius: 22,
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    LaciSkeletonCircle(size: 24),
                    SizedBox(width: 8),
                    LaciSkeletonBox(width: 78, height: 12, borderRadius: 6),
                  ],
                ),
                SizedBox(height: 12),
                LaciSkeletonBox(height: 13, borderRadius: 6),
                SizedBox(height: 8),
                LaciSkeletonBox(height: 13, borderRadius: 6),
                SizedBox(height: 8),
                LaciSkeletonBox(width: 140, height: 13, borderRadius: 6),
              ],
            ),
          ),
          SizedBox(height: 14),
          Align(
            alignment: Alignment.centerRight,
            child: LaciSkeletonBox(width: 148, height: 42, borderRadius: 18),
          ),
        ],
      ),
    );
  }
}

/// Gelembung skeleton ketika AI sedang memproses jawaban.
class LaciAiTypingBubbleSkeleton extends StatelessWidget {
  const LaciAiTypingBubbleSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return LaciShimmer(
      child: LaciSurfaceCard(
        borderRadius: 22,
        padding: const EdgeInsets.fromLTRB(15, 13, 15, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(
                    color: LaciColors.orangeSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    size: 13,
                    color: LaciColors.orangeDark,
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Asisten AI',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: LaciColors.ink,
                  ),
                ),
                const Spacer(),
                const LaciInlineSkeletonDots(
                  color: LaciColors.orangeDeep,
                  size: 4.5,
                ),
              ],
            ),
            const SizedBox(height: 12),
            const LaciSkeletonBox(height: 12, borderRadius: 6),
            const SizedBox(height: 8),
            const LaciSkeletonBox(width: 188, height: 12, borderRadius: 6),
          ],
        ),
      ),
    );
  }
}

/// Skeleton awal `WorkspaceHomePage` sebelum profil & ruang selesai dimuat.
class LaciHomeSkeleton extends StatelessWidget {
  const LaciHomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LaciColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const LaciShimmer(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LaciSkeletonBox(
                                width: 136,
                                height: 22,
                                borderRadius: 8,
                              ),
                              SizedBox(height: 6),
                              LaciSkeletonBox(
                                width: 112,
                                height: 12,
                                borderRadius: 6,
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: 8),
                        LaciSkeletonBox(
                          width: 42,
                          height: 42,
                          borderRadius: 14,
                        ),
                        SizedBox(width: 8),
                        LaciSkeletonBox(
                          width: 42,
                          height: 42,
                          borderRadius: 14,
                        ),
                      ],
                    ),
                    SizedBox(height: 10),
                    LaciSkeletonBox(
                      width: 176,
                      height: 36,
                      borderRadius: 999,
                    ),
                  ],
                ),
              ),
            ),
            const Expanded(child: LaciCashTrackerSkeleton()),
            Container(
              height: 70,
              decoration: const BoxDecoration(
                color: LaciColors.surface,
                border: Border(
                  top: BorderSide(color: LaciColors.divider, width: 1),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: const LaciShimmer(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    LaciSkeletonBox(width: 56, height: 34, borderRadius: 999),
                    LaciSkeletonBox(width: 44, height: 28, borderRadius: 10),
                    LaciSkeletonBox(width: 44, height: 28, borderRadius: 10),
                    LaciSkeletonBox(width: 44, height: 28, borderRadius: 10),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton isi kartu verifikasi WhatsApp di sheet akun.
class LaciWhatsappCardSkeleton extends StatelessWidget {
  const LaciWhatsappCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const LaciShimmer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LaciSkeletonBox(width: 210, height: 12, borderRadius: 6),
          SizedBox(height: 10),
          LaciSkeletonBox(height: 44, borderRadius: 14),
          SizedBox(height: 10),
          LaciSkeletonBox(height: 11, borderRadius: 5),
          SizedBox(height: 12),
          LaciSkeletonBox(width: 138, height: 38, borderRadius: 12),
        ],
      ),
    );
  }
}

/// Skeleton daftar anggota ruang di sheet pengaturan ruang.
class LaciMembersSkeleton extends StatelessWidget {
  const LaciMembersSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const LaciShimmer(
      child: Column(
        children: [
          LaciSurfaceCard(
            margin: EdgeInsets.only(bottom: 8),
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            borderRadius: 18,
            child: Row(
              children: [
                LaciSkeletonCircle(size: 38),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LaciSkeletonBox(width: 124, height: 14, borderRadius: 6),
                      SizedBox(height: 6),
                      LaciSkeletonBox(width: 62, height: 18, borderRadius: 999),
                    ],
                  ),
                ),
              ],
            ),
          ),
          LaciSurfaceCard(
            margin: EdgeInsets.only(bottom: 8),
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            borderRadius: 18,
            child: Row(
              children: [
                LaciSkeletonCircle(size: 38),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LaciSkeletonBox(width: 148, height: 14, borderRadius: 6),
                      SizedBox(height: 6),
                      LaciSkeletonBox(width: 68, height: 18, borderRadius: 999),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
