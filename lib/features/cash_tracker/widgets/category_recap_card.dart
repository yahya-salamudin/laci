import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../../../core/laci_theme.dart';
import '../../../core/laci_widgets.dart';
import '../logic/cash_calculator.dart';

class CategoryRecapCard extends StatelessWidget {
  final List<CategorySummary> summaries;
  final String? selectedCategoryKey;
  final ValueChanged<String> onCategoryTap;
  final VoidCallback onClearCategory;

  const CategoryRecapCard({
    super.key,
    required this.summaries,
    required this.selectedCategoryKey,
    required this.onCategoryTap,
    required this.onClearCategory,
  });

  static const _barPalette = [
    LaciColors.orangeDeep,
    LaciColors.ink,
    LaciColors.positive,
    LaciColors.info,
    LaciColors.orange,
  ];

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LaciSurfaceCard(
      borderRadius: 22,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Pengeluaran per Kategori',
                  style: textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (selectedCategoryKey != null)
                TextButton(
                  onPressed: onClearCategory,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    backgroundColor: LaciColors.surfaceMuted,
                  ),
                  child: const Text('Reset', style: TextStyle(fontSize: 12.5)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (summaries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Belum ada pengeluaran pada dompet dan rentang tanggal ini.',
                style: textTheme.bodySmall,
              ),
            )
          else ...[
            Text(
              'Ketuk salah satu kategori untuk menyaring riwayat transaksi.',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            for (int i = 0; i < summaries.length; i++) ...[
              _buildCategoryRow(context, summaries[i], i),
              if (i < summaries.length - 1) const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryRow(
    BuildContext context,
    CategorySummary item,
    int index,
  ) {
    final isSelected = selectedCategoryKey == item.key;
    final percentText = '${(item.percentage * 100).round()}%';
    final accentColor = _barPalette[index % _barPalette.length];

    return Material(
      color: isSelected ? LaciColors.surfaceSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onCategoryTap(item.key),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? LaciColors.ink : LaciColors.divider,
              width: isSelected ? 1.3 : 0.8,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: LaciColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        LaciPillBadge(
                          label: '${item.transactionCount}x',
                          backgroundColor: LaciColors.surfaceMuted,
                          textColor: LaciColors.inkSecondary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatRupiah(item.total),
                    style: laciNumberStyle(
                      context,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: LaciTickBar(
                      progress: item.percentage,
                      totalTicks: 22,
                      height: 9,
                      activeColor: accentColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 36,
                    child: Text(
                      percentText,
                      textAlign: TextAlign.right,
                      style: laciNumberStyle(
                        context,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: LaciColors.inkSecondary,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
