import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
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

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Rekap Pengeluaran per Kategori',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (selectedCategoryKey != null)
                  TextButton(
                    onPressed: onClearCategory,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('Reset'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (summaries.isEmpty)
              Text(
                'Belum ada pengeluaran pada dompet dan rentang tanggal ini.',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              )
            else ...[
              Text(
                'Ketuk kategori untuk menyaring riwayat transaksi.',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              ...summaries.map((item) {
                final isSelected = selectedCategoryKey == item.key;
                final percentText = '${(item.percentage * 100).round()}%';

                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => onCategoryTap(item.key),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? colorScheme.primaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${item.label} (${item.transactionCount}x)',
                                style: textTheme.bodyMedium?.copyWith(
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                            Text(
                              '${formatRupiah(item.total)} · $percentText',
                              style: textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: item.percentage.clamp(0.0, 1.0),
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                          backgroundColor: colorScheme.surfaceContainerHighest,
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}