import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../../../core/laci_theme.dart';
import '../../../core/laci_widgets.dart';
import '../models/cash_models.dart';

class BalanceSummaryCard extends StatelessWidget {
  final String balanceTitle;
  final int displayBalance;
  final String periodLabel;
  final int totalIncome;
  final int totalExpense;
  final List<String> walletNames;
  final bool showQuickActions;
  final VoidCallback? onAddExpense;
  final VoidCallback? onAddIncome;
  final VoidCallback? onAddTransfer;
  final VoidCallback? onManageWallets;

  const BalanceSummaryCard({
    super.key,
    required this.balanceTitle,
    required this.displayBalance,
    required this.periodLabel,
    required this.totalIncome,
    required this.totalExpense,
    this.walletNames = const [],
    this.showQuickActions = false,
    this.onAddExpense,
    this.onAddIncome,
    this.onAddTransfer,
    this.onManageWallets,
  });

  @override
  Widget build(BuildContext context) {
    final netCashflow = totalIncome - totalExpense;
    final hasAnyFlow = totalIncome > 0 || totalExpense > 0;
    final double ratio;
    final String gaugeText;
    final String statusTitle;
    final String badgeLabel;
    final Color badgeBg;
    final Color badgeFg;
    final String helperNote;

    if (!hasAnyFlow) {
      ratio = 0;
      gaugeText = '—';
      statusTitle = 'Belum ada arus kas';
      badgeLabel = 'Tenang';
      badgeBg = LaciColors.surfaceMuted;
      badgeFg = LaciColors.inkSecondary;
      helperNote = 'Catat pemasukan atau pengeluaran untuk melihat rasio.';
    } else if (totalIncome == 0 && totalExpense > 0) {
      ratio = 1.0;
      gaugeText = '100%';
      statusTitle = 'Belum ada pemasukan';
      badgeLabel = 'Perhatikan';
      badgeBg = LaciColors.orangeSoft;
      badgeFg = LaciColors.orangeDark;
      helperNote = 'Periode ini hanya mencatat pengeluaran.';
    } else {
      final rawRatio = totalExpense / totalIncome;
      ratio = rawRatio.clamp(0.0, 1.0);
      final pct = (rawRatio * 100).round();
      gaugeText = pct > 999 ? '999%' : '$pct%';

      if (rawRatio <= 0.6) {
        statusTitle = 'Arus kas sehat';
        badgeLabel = 'Aman';
        badgeBg = LaciColors.positive;
        badgeFg = Colors.white;
      } else if (rawRatio <= 0.85) {
        statusTitle = 'Mulai berhati-hati';
        badgeLabel = 'Cukup';
        badgeBg = LaciColors.orangeSoft;
        badgeFg = LaciColors.orangeDark;
      } else if (rawRatio <= 1.0) {
        statusTitle = 'Hampir habis';
        badgeLabel = 'Waspada';
        badgeBg = LaciColors.orangeDeep;
        badgeFg = Colors.white;
      } else {
        statusTitle = 'Melebihi pemasukan';
        badgeLabel = 'Minus';
        badgeBg = LaciColors.danger;
        badgeFg = Colors.white;
      }
      helperNote = netCashflow >= 0
          ? 'Sisa ${formatRupiah(netCashflow)} periode ini'
          : 'Defisit ${formatRupiah(netCashflow.abs())} periode ini';
    }

    return Column(
      children: [
        // Hero Card: saldo utama + ikon dompet bertumpuk + 4 aksi cepat ala layar referensi
        LaciSurfaceCard(
          borderRadius: 26,
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            showQuickActions ? 10 : 20,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      balanceTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: LaciColors.inkSecondary,
                      ),
                    ),
                  ),
                  if (walletNames.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    LaciWalletStack(names: walletNames, dotSize: 25),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formatRupiah(displayBalance),
                  style: laciNumberStyle(
                    context,
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.1,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 12.5,
                    color: LaciColors.inkTertiary,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      'Periode: $periodLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: LaciColors.inkSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              if (showQuickActions) ...[
                const SizedBox(height: 16),
                const Divider(height: 1),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _QuickActionCell(
                      icon: Icons.arrow_upward_rounded,
                      label: 'Keluar',
                      onTap: onAddExpense,
                    ),
                    const _ActionDivider(),
                    _QuickActionCell(
                      icon: Icons.arrow_downward_rounded,
                      label: 'Masuk',
                      onTap: onAddIncome,
                    ),
                    const _ActionDivider(),
                    _QuickActionCell(
                      icon: Icons.swap_horiz_rounded,
                      label: 'Pindah',
                      onTap: onAddTransfer,
                    ),
                    const _ActionDivider(),
                    _QuickActionCell(
                      icon: Icons.add_rounded,
                      label: 'Dompet',
                      onTap: onManageWallets,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 2 Kartu metrik berdampingan: Pemasukan & Pengeluaran
        Row(
          children: [
            Expanded(
              child: LaciSurfaceCard(
                borderRadius: 22,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pemasukan',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: LaciColors.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatRupiah(totalIncome),
                        style: laciNumberStyle(
                          context,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const LaciPillBadge(
                      icon: Icons.arrow_downward_rounded,
                      label: 'Uang masuk',
                      backgroundColor: LaciColors.positive,
                      textColor: Colors.white,
                      padding: EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: LaciSurfaceCard(
                borderRadius: 22,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pengeluaran',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: LaciColors.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatRupiah(totalExpense),
                        style: laciNumberStyle(
                          context,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const LaciPillBadge(
                      icon: Icons.arrow_upward_rounded,
                      label: 'Uang keluar',
                      backgroundColor: LaciColors.dangerSoft,
                      textColor: LaciColors.dangerDark,
                      padding: EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Kartu indikator rasio pengeluaran dengan Arc Gauge ala kartu LTV referensi
        LaciSurfaceCard(
          borderRadius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Rasio Pengeluaran',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: LaciColors.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      statusTitle,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: LaciColors.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      helperNote,
                      style: const TextStyle(
                        fontSize: 12,
                        color: LaciColors.inkSecondary,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 10),
                    LaciPillBadge(
                      label: badgeLabel,
                      backgroundColor: badgeBg,
                      textColor: badgeFg,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              LaciArcGauge(
                progress: ratio,
                centerText: gaugeText,
                size: 114,
                hasData: hasAnyFlow,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickActionCell extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _QuickActionCell({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 22, color: LaciColors.ink),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: LaciColors.inkSecondary,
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

class _ActionDivider extends StatelessWidget {
  const _ActionDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 28,
      color: LaciColors.divider,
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
    final customSelected = filter.preset == DateFilterPreset.custom;
    final customLabel = (customSelected &&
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
              showCheckmark: false,
              selected: filter.preset == DateFilterPreset.all,
              onSelected: (_) => onPresetSelected(DateFilterPreset.all),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('Hari Ini'),
              showCheckmark: false,
              selected: filter.preset == DateFilterPreset.today,
              onSelected: (_) => onPresetSelected(DateFilterPreset.today),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('7 Hari'),
              showCheckmark: false,
              selected: filter.preset == DateFilterPreset.last7Days,
              onSelected: (_) => onPresetSelected(DateFilterPreset.last7Days),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('Bulan Ini'),
              showCheckmark: false,
              selected: filter.preset == DateFilterPreset.thisMonth,
              onSelected: (_) => onPresetSelected(DateFilterPreset.thisMonth),
            ),
          ),
          ChoiceChip(
            avatar: Icon(
              Icons.date_range_rounded,
              size: 16,
              color: customSelected ? Colors.white : LaciColors.ink,
            ),
            showCheckmark: false,
            label: Text(customLabel),
            selected: customSelected,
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

    final fgColor = isTransfer
        ? LaciColors.info
        : (isIncome ? LaciColors.positiveDark : LaciColors.dangerDark);
    final bgColor = isTransfer
        ? LaciColors.infoSoft
        : (isIncome ? LaciColors.positiveSoft : LaciColors.dangerSoft);
    final amountColor = isTransfer
        ? LaciColors.info
        : (isIncome ? LaciColors.positiveDark : LaciColors.ink);
    final icon = isTransfer
        ? Icons.swap_horiz_rounded
        : (isIncome ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded);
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

    return LaciSurfaceCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderRadius: 20,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: fgColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx.note.isNotEmpty ? tx.note : tx.category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    color: LaciColors.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$walletSummary$totalNote · ${tx.category} · ${formatDateTime(tx.createdAt)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: LaciColors.inkSecondary,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$prefix${formatRupiah(displayAmount)}',
                style: laciNumberStyle(
                  context,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: amountColor,
                  letterSpacing: -0.2,
                ),
              ),
              if (onDelete != null) ...[
                const SizedBox(height: 2),
                Tooltip(
                  message: 'Hapus transaksi',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: onDelete,
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.delete_outline_rounded,
                        size: 17,
                        color: LaciColors.inkTertiary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
