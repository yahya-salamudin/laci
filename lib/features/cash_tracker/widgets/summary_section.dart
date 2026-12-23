import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../models/cash_models.dart';

class BalanceSummaryCard extends StatelessWidget {
  final String balanceTitle;
  final int displayBalance;
  final String periodLabel;
  final int totalIncome;
  final int totalExpense;

  const BalanceSummaryCard({
    super.key,
    required this.balanceTitle,
    required this.displayBalance,
    required this.periodLabel,
    required this.totalIncome,
    required this.totalExpense,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      color: colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(balanceTitle),
            const SizedBox(height: 4),
            Text(
              formatRupiah(displayBalance),
              style: Theme.of(context)
                  .textTheme
                  .headlineMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Ringkasan periode: $periodLabel',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onPrimaryContainer,
              ),
            ),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Pemasukan'),
                      Text(
                        formatRupiah(totalIncome),
                        style: TextStyle(
                          color: Colors.green.shade800,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Pengeluaran'),
                      Text(
                        formatRupiah(totalExpense),
                        style: TextStyle(
                          color: Colors.red.shade800,
                          fontWeight: FontWeight.bold,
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

class DateFilterBar extends StatelessWidget {
  final DateFilter filter;
  final ValueChanged<DateFilterPreset> onPresetSelected;
  final VoidCallback onPickCustomRange;

  const DateFilterBar({
    super.key,
    required this.filter,
    required this.onPresetSelected,
    required this.onPickCustomRange,
  });

  @override
  Widget build(BuildContext context) {
    final customLabel = (filter.preset == DateFilterPreset.custom &&
        filter.startDate != null &&
        filter.endDate != null)
        ? formatDateRangeLabel(filter.startDate!, filter.endDate!)
        : 'Pilih Tanggal';

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('Semua Waktu'),
              selected: filter.preset == DateFilterPreset.all,
              onSelected: (_) => onPresetSelected(DateFilterPreset.all),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('Hari Ini'),
              selected: filter.preset == DateFilterPreset.today,
              onSelected: (_) => onPresetSelected(DateFilterPreset.today),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('7 Hari'),
              selected: filter.preset == DateFilterPreset.last7Days,
              onSelected: (_) => onPresetSelected(DateFilterPreset.last7Days),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('Bulan Ini'),
              selected: filter.preset == DateFilterPreset.thisMonth,
              onSelected: (_) => onPresetSelected(DateFilterPreset.thisMonth),
            ),
          ),
          ChoiceChip(
            avatar: const Icon(Icons.date_range, size: 18),
            label: Text(customLabel),
            selected: filter.preset == DateFilterPreset.custom,
            onSelected: (_) => onPickCustomRange(),
          ),
        ],
      ),
    );
  }
}

class TransactionTile extends StatelessWidget {
  final TransactionItem transaction;
  final String? selectedWalletId;
  final Set<String>? activeWalletIds;
  final String Function(String walletId) walletNameResolver;
  final VoidCallback? onDelete;

  const TransactionTile({
    super.key,
    required this.transaction,
    required this.selectedWalletId,
    this.activeWalletIds,
    required this.walletNameResolver,
    this.onDelete,
  });

  String _labelForWallet(String walletId) {
    final name = walletNameResolver(walletId);
    if (activeWalletIds != null && !activeWalletIds!.contains(walletId)) {
      return '$name (Nonaktif)';
    }
    return name;
  }

  @override
  Widget build(BuildContext context) {
    final tx = transaction;
    final isIncome = tx.type == TransactionType.income;
    final isTransfer = tx.type == TransactionType.transfer;
    final isSplit = !isTransfer && tx.splits.length > 1;

    final color = isTransfer
        ? Colors.blue.shade700
        : (isIncome ? Colors.green.shade700 : Colors.red.shade700);
    final icon = isTransfer
        ? Icons.swap_horiz
        : (isIncome ? Icons.arrow_downward : Icons.arrow_upward);
    final prefix = isTransfer ? '' : (isIncome ? '+' : '-');

    final filterByActive =
        !isTransfer && selectedWalletId == null && activeWalletIds != null;
    final displayAmount = isTransfer
        ? tx.totalAmount
        : (selectedWalletId != null
        ? tx.amountForWallet(selectedWalletId!)
        : (filterByActive
        ? tx.amountForWallets(activeWalletIds!)
        : tx.totalAmount));

    final isPartialActiveSplit =
        filterByActive && isSplit && displayAmount != tx.totalAmount;

    final walletSummary = isTransfer
        ? '${_labelForWallet(tx.splits.first.walletId)} → ${_labelForWallet(tx.targetWalletId!)}'
        : (isSplit
        ? tx.splits
        .map((s) =>
    '${_labelForWallet(s.walletId)} ${formatRupiah(s.amount)}')
        .join(' + ')
        : _labelForWallet(tx.splits.first.walletId));

    final totalNote =
    (isSplit && (selectedWalletId != null || isPartialActiveSplit))
        ? ' (Total ${formatRupiah(tx.totalAmount)})'
        : '';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isTransfer
              ? Colors.blue.shade50
              : (isIncome ? Colors.green.shade50 : Colors.red.shade50),
          child: Icon(icon, color: color),
        ),
        title: Text(tx.note.isNotEmpty ? tx.note : tx.category),
        subtitle: Text(
          '$walletSummary$totalNote · ${tx.category} · ${formatDateTime(tx.createdAt)}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$prefix${formatRupiah(displayAmount)}',
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
            if (onDelete != null)
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(),
                padding: const EdgeInsets.only(left: 4),
                icon: const Icon(Icons.delete_outline, size: 20),
                onPressed: onDelete,
              ),
          ],
        ),
      ),
    );
  }
}