import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../data/cash_repository.dart';
import '../logic/cash_calculator.dart';
import '../models/cash_models.dart';
import '../widgets/add_transaction_sheet.dart';
import '../widgets/category_recap_card.dart';
import '../widgets/summary_section.dart';
import '../widgets/wallet_sheets.dart';

class CashTrackerPage extends StatefulWidget {
  final String workspaceId;
  final bool canEdit;
  final VoidCallback? onActivityChanged;

  const CashTrackerPage({
    super.key,
    required this.workspaceId,
    required this.canEdit,
    this.onActivityChanged,
  });

  @override
  State<CashTrackerPage> createState() => _CashTrackerPageState();
}

class _CashTrackerPageState extends State<CashTrackerPage> {
  late final CashRepository _repository;
  final List<Wallet> _wallets = [];
  final List<TransactionItem> _transactions = [];

  String? _selectedWalletId;
  DateFilter _dateFilter = const DateFilter.all();
  String? _selectedCategoryKey;

  bool _showInactiveSection = false;

  bool _isLoading = true;
  bool _isSyncing = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _repository = CashRepository(workspaceId: widget.workspaceId);
    _loadData(fromInit: true);
  }

  List<Wallet> get _activeWallets => _wallets.where((w) => w.isActive).toList();

  List<Wallet> get _inactiveWallets =>
      _wallets.where((w) => !w.isActive).toList();

  Wallet? get _selectedWallet {
    if (_selectedWalletId == null) return null;
    for (final w in _wallets) {
      if (w.id == _selectedWalletId) return w;
    }
    return null;
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _loadData({bool fromInit = false}) async {
    if (!fromInit) {
      setState(() {
        _isSyncing = true;
        _loadError = null;
      });
    }

    try {
      final walletsFuture = _repository.fetchWallets();
      final transactionsFuture = _repository.fetchTransactions();
      final wallets = await walletsFuture;
      final transactions = await transactionsFuture;
      if (!mounted) return;

      setState(() {
        _wallets
          ..clear()
          ..addAll(wallets);
        _transactions
          ..clear()
          ..addAll(transactions);
        if (_selectedWalletId != null &&
            !_wallets.any((w) => w.id == _selectedWalletId)) {
          _selectedWalletId = null;
          _selectedCategoryKey = null;
        }
        if (_wallets.every((w) => w.isActive)) {
          _showInactiveSection = false;
        }
        _isLoading = false;
        _isSyncing = false;
      });
    } catch (error) {
      if (!mounted) return;
      final message = CashRepository.friendlyError(error);
      if (_isLoading) {
        setState(() {
          _loadError = message;
          _isLoading = false;
          _isSyncing = false;
        });
      } else {
        setState(() => _isSyncing = false);
        _showSnack('Gagal menyinkronkan data: $message');
      }
    }
  }

  void _retryLoad() {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    _loadData(fromInit: true);
  }

  int _walletBalance(String walletId) {
    return CashCalculator.walletBalance(walletId, _wallets, _transactions);
  }

  String _walletName(String id) {
    return CashCalculator.walletName(id, _wallets);
  }

  String get _periodLabel {
    switch (_dateFilter.preset) {
      case DateFilterPreset.all:
        return 'Semua waktu';
      case DateFilterPreset.today:
        return 'Hari ini';
      case DateFilterPreset.last7Days:
        return '7 hari terakhir';
      case DateFilterPreset.thisMonth:
        return 'Bulan ini';
      case DateFilterPreset.custom:
        if (_dateFilter.startDate == null || _dateFilter.endDate == null) {
          return 'Semua waktu';
        }
        return formatDateRangeLabel(
          _dateFilter.startDate!,
          _dateFilter.endDate!,
        );
    }
  }

  Future<void> _pickCustomDateRange() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initialRange = (_dateFilter.preset == DateFilterPreset.custom &&
        _dateFilter.startDate != null &&
        _dateFilter.endDate != null)
        ? DateTimeRange(
      start: _dateFilter.startDate!,
      end: _dateFilter.endDate!,
    )
        : DateTimeRange(
      start: today.subtract(const Duration(days: 6)),
      end: today,
    );

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: initialRange,
      helpText: 'Pilih Rentang Tanggal',
      cancelText: 'Batal',
      confirmText: 'Terapkan',
    );
    if (picked == null) return;

    setState(() {
      _dateFilter = DateFilter.custom(picked.start, picked.end);
      _selectedCategoryKey = null;
    });
  }

  Future<void> _openAddWalletDialog() async {
    final result = await showDialog<WalletFormResult>(
      context: context,
      builder: (_) => WalletFormDialog(
        allWallets: _wallets,
        enableSavingsGoals: false,
      ),
    );
    if (result == null) return;

    setState(() => _isSyncing = true);
    try {
      final created = await _repository.addWallet(
        name: result.name,
        initialBalance: result.initialBalance,
        targetAmount: result.targetAmount,
        targetDate: result.targetDate,
        savingsCadence: result.savingsCadence,
        plannedAmount: result.plannedAmount,
        anchorDay: result.anchorDay,
      );
      if (!mounted) return;
      setState(() {
        _wallets.add(created);
        _isSyncing = false;
      });
      widget.onActivityChanged?.call();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSyncing = false);
      _showSnack('Gagal menambah dompet: ${CashRepository.friendlyError(error)}');
    }
  }

  Future<void> _openEditWalletDialog(Wallet wallet) async {
    final result = await showDialog<WalletFormResult>(
      context: context,
      builder: (_) => WalletFormDialog(
        existing: wallet,
        allWallets: _wallets,
        enableSavingsGoals: false,
      ),
    );
    if (result == null) return;

    setState(() => _isSyncing = true);
    try {
      final updated = await _repository.updateWallet(
        id: wallet.id,
        name: result.name,
        initialBalance: result.initialBalance,
        targetAmount: result.targetAmount,
        targetDate: result.targetDate,
        savingsCadence: result.savingsCadence,
        plannedAmount: result.plannedAmount,
        anchorDay: result.anchorDay,
      );
      if (!mounted) return;
      setState(() {
        final index = _wallets.indexWhere((w) => w.id == wallet.id);
        if (index != -1) {
          _wallets[index] = updated;
        }
        _isSyncing = false;
      });
      widget.onActivityChanged?.call();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSyncing = false);
      _showSnack('Gagal mengubah dompet: ${CashRepository.friendlyError(error)}');
    }
  }

  Future<void> _setWalletActive(Wallet wallet, bool isActive) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isActive ? 'Aktifkan Dompet' : 'Nonaktifkan Dompet'),
        content: Text(
          isActive
              ? 'Aktifkan kembali dompet "${wallet.name}"? Dompet dan saldonya '
              'akan muncul lagi di halaman utama.'
              : 'Nonaktifkan dompet "${wallet.name}"? Saldo dan riwayat '
              'khusus dompet ini tidak akan tampil di halaman utama, namun '
              'tetap dapat dibuka melalui menu Nonaktif.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isActive ? 'Aktifkan' : 'Nonaktifkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isSyncing = true);
    try {
      await _repository.setWalletActive(id: wallet.id, isActive: isActive);
      if (!mounted) return;
      await _loadData();
      if (!mounted) return;
      if (!isActive && _selectedWalletId == wallet.id) {
        setState(() {
          _selectedWalletId = null;
          _selectedCategoryKey = null;
        });
      }
      widget.onActivityChanged?.call();
      _showSnack(
        isActive
            ? 'Dompet "${wallet.name}" aktif kembali.'
            : 'Dompet "${wallet.name}" dipindahkan ke Dompet Nonaktif.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSyncing = false);
      _showSnack(
        'Gagal mengubah status dompet: ${CashRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _deleteWallet(String walletId) async {
    final walletName = _walletName(walletId);
    if (CashCalculator.isWalletUsed(walletId, _transactions)) {
      _showSnack(
        'Dompet "$walletName" memiliki riwayat transaksi sehingga tidak dapat '
            'dihapus. Silakan nonaktifkan dompet ini.',
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Dompet'),
        content: Text(
          'Hapus dompet "$walletName"? Data masih dapat dipulihkan dari tab '
              'Aktivitas selama log terkait belum dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isSyncing = true);
    try {
      await _repository.deleteWallet(walletId, walletName: walletName);
      if (!mounted) return;
      setState(() {
        _wallets.removeWhere((w) => w.id == walletId);
        if (_selectedWalletId == walletId) {
          _selectedWalletId = null;
          _selectedCategoryKey = null;
        }
        _isSyncing = false;
      });
      widget.onActivityChanged?.call();
      _showSnack('Dompet dihapus. Data dapat dipulihkan melalui tab Aktivitas.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSyncing = false);
      _showSnack('Gagal menghapus dompet: ${CashRepository.friendlyError(error)}');
    }
  }

  Future<void> _saveTransaction(TransactionItem tx) async {
    setState(() => _isSyncing = true);
    try {
      final created = await _repository.addTransaction(tx);
      if (!mounted) return;
      await _loadData();
      if (!mounted) return;
      if (!_transactions.any((t) => t.id == created.id)) {
        setState(() => _transactions.insert(0, created));
      }
      widget.onActivityChanged?.call();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSyncing = false);
      _showSnack(
        'Gagal menyimpan transaksi: ${CashRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _deleteTransaction(TransactionItem tx) async {
    final desc = tx.note.isNotEmpty ? tx.note : tx.category;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Transaksi'),
        content: Text(
          'Hapus transaksi "$desc" (${formatRupiah(tx.totalAmount)})? '
              'Data masih dapat dipulihkan dari tab Aktivitas selama log terkait belum dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final summary =
        'Menghapus transaksi $desc ${formatRupiah(tx.totalAmount)}';
    setState(() => _isSyncing = true);
    try {
      await _repository.deleteTransaction(tx.id, summary: summary);
      if (!mounted) return;
      await _loadData();
      if (!mounted) return;
      widget.onActivityChanged?.call();
      _showSnack('Transaksi dihapus. Data dapat dipulihkan melalui tab Aktivitas.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSyncing = false);
      _showSnack(
        'Gagal menghapus transaksi: ${CashRepository.friendlyError(error)}',
      );
    }
  }

  void _openManageWalletsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetCtx) => ManageWalletsSheet(
        wallets: _wallets,
        getBalance: _walletBalance,
        isUsed: (id) => CashCalculator.isWalletUsed(id, _transactions),
        enableSavingsGoals: false,
        onAdd: _openAddWalletDialog,
        onEdit: _openEditWalletDialog,
        onDelete: _deleteWallet,
        onSetActive: _setWalletActive,
        onViewHistory: (wallet) {
          Navigator.pop(sheetCtx);
          setState(() {
            _selectedWalletId = wallet.id;
            _selectedCategoryKey = null;
            _showInactiveSection = false;
          });
        },
      ),
    );
  }

  void _openAddTransactionSheet() {
    final active = _activeWallets;
    if (active.isEmpty) {
      _showSnack(
        'Semua dompet sedang nonaktif. Aktifkan atau tambah dompet baru dahulu.',
      );
      return;
    }
    final selected = _selectedWallet;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AddTransactionSheet(
        wallets: active,
        initialWalletId: selected != null && selected.isActive ? selected.id : null,
        getBalance: _walletBalance,
        onSave: _saveTransaction,
      ),
    );
  }

  Widget _buildInactiveBanner(Wallet wallet) {
    final colorScheme = Theme.of(context).colorScheme;
    final accent = Colors.orange.shade900;
    final bg = Colors.orange.withValues(alpha: 0.14);

    return Card(
      color: bg,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.pause_circle_outline,
                  color: accent,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Riwayat dompet nonaktif · ${wallet.name}',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Kembali ke semua dompet',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() {
                    _selectedWalletId = null;
                    _selectedCategoryKey = null;
                  }),
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Status: Nonaktif (riwayat bersifat arsip)'
                  '${wallet.deactivatedAt != null ? '\nNonaktif sejak ${formatDateTime(wallet.deactivatedAt!)}' : ''}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
            if (widget.canEdit) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  onPressed: () => _setWalletActive(wallet, true),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.unarchive_outlined, size: 16),
                  label: const Text('Aktifkan Kembali'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInactiveSection(List<Wallet> inactiveWallets) {
    final colorScheme = Theme.of(context).colorScheme;
    final badgeColor = Colors.orange.shade900;
    final badgeBg = Colors.orange.withValues(alpha: 0.16);

    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Dompet Nonaktif (${inactiveWallets.length})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _showInactiveSection = false),
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...inactiveWallets.map((wallet) {
              final balance = _walletBalance(wallet.id);

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: colorScheme.outlineVariant,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            wallet.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Nonaktif',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                              color: badgeColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Saldo tersimpan: ${formatRupiah(balance)}'
                          '${wallet.deactivatedAt != null ? '\nNonaktif sejak ${formatDateTime(wallet.deactivatedAt!)}' : ''}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        TextButton.icon(
                          onPressed: () => setState(() {
                            _selectedWalletId = wallet.id;
                            _selectedCategoryKey = null;
                            _showInactiveSection = false;
                          }),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.history, size: 16),
                          label: const Text('Lihat Riwayat'),
                        ),
                        if (widget.canEdit)
                          FilledButton.tonalIcon(
                            onPressed: () => _setWalletActive(wallet, true),
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(
                              Icons.unarchive_outlined,
                              size: 16,
                            ),
                            label: const Text('Aktifkan'),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedWallet;
    final showFab = widget.canEdit &&
        !_isLoading &&
        _loadError == null &&
        _activeWallets.isNotEmpty &&
        (selected == null || selected.isActive);

    return Scaffold(
      body: _buildBody(context),
      floatingActionButton: showFab
          ? FloatingActionButton.extended(
        onPressed: _openAddTransactionSheet,
        icon: const Icon(Icons.add),
        label: const Text('Catat'),
      )
          : null,
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off,
                size: 48,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                'Gagal memuat data',
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _retryLoad,
                icon: const Icon(Icons.refresh),
                label: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    final now = DateTime.now();
    final activeWallets = _activeWallets;
    final inactiveWallets = _inactiveWallets;
    final activeWalletIds = activeWallets.map((w) => w.id).toSet();
    final selectedWallet = _selectedWallet;
    final viewingInactive = selectedWallet != null && !selectedWallet.isActive;

    final periodTransactions = CashCalculator.filterTransactions(
      transactions: _transactions,
      walletId: _selectedWalletId,
      activeWalletIds: _selectedWalletId == null ? activeWalletIds : null,
      dateFilter: _dateFilter,
      now: now,
    );
    final visibleTransactions = CashCalculator.filterTransactions(
      transactions: _transactions,
      walletId: _selectedWalletId,
      activeWalletIds: _selectedWalletId == null ? activeWalletIds : null,
      dateFilter: _dateFilter,
      categoryKey: _selectedCategoryKey,
      now: now,
    );
    final categorySummaries = CashCalculator.summarizeExpensesByCategory(
      transactions: periodTransactions,
      walletId: _selectedWalletId,
      activeWalletIds: _selectedWalletId == null ? activeWalletIds : null,
    );
    final displayBalance = _selectedWalletId == null
        ? CashCalculator.totalBalance(_wallets, _transactions)
        : _walletBalance(_selectedWalletId!);
    final totalIncome = CashCalculator.sumByType(
      transactions: periodTransactions,
      type: TransactionType.income,
      walletId: _selectedWalletId,
      activeWalletIds: _selectedWalletId == null ? activeWalletIds : null,
    );
    final totalExpense = CashCalculator.sumByType(
      transactions: periodTransactions,
      type: TransactionType.expense,
      walletId: _selectedWalletId,
      activeWalletIds: _selectedWalletId == null ? activeWalletIds : null,
    );

    final activeCategoryLabel = categorySummaries
        .where((s) => s.key == _selectedCategoryKey)
        .map((s) => s.label)
        .firstOrNull;

    return Column(
      children: [
        if (_isSyncing) const LinearProgressIndicator(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadData,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Text(
                      'Catatan Keuangan',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (!widget.canEdit) ...[
                      const SizedBox(width: 8),
                      const Chip(
                        label: Text('Hanya lihat'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                    const Spacer(),
                    IconButton(
                      tooltip: 'Segarkan Data',
                      icon: const Icon(Icons.refresh),
                      onPressed: _isSyncing ? null : _loadData,
                    ),
                    if (widget.canEdit)
                      IconButton(
                        tooltip: 'Kelola Dompet',
                        icon: const Icon(Icons.account_balance_wallet_outlined),
                        onPressed: _openManageWalletsSheet,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (viewingInactive) _buildInactiveBanner(selectedWallet),
                BalanceSummaryCard(
                  balanceTitle: _selectedWalletId == null
                      ? 'Total Saldo Saat Ini'
                      : (viewingInactive
                      ? 'Saldo ${selectedWallet.name} (Nonaktif)'
                      : 'Saldo ${_walletName(_selectedWalletId!)} Saat Ini'),
                  displayBalance: displayBalance,
                  periodLabel: _periodLabel,
                  totalIncome: totalIncome,
                  totalExpense: totalExpense,
                ),
                if (_wallets.isEmpty) ...[
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          const Text(
                            'Belum ada dompet di ruang ini.',
                            textAlign: TextAlign.center,
                          ),
                          if (widget.canEdit) ...[
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: _openAddWalletDialog,
                              icon: const Icon(Icons.add),
                              label: const Text('Tambah Dompet Pertama'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ] else ...[
                  if (activeWallets.isEmpty && !viewingInactive) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            const Text(
                              'Semua dompet saat ini sedang nonaktif.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => setState(
                                        () => _showInactiveSection = true,
                                  ),
                                  icon: const Icon(
                                    Icons.archive_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Lihat Dompet Nonaktif'),
                                ),
                                if (widget.canEdit)
                                  FilledButton.icon(
                                    onPressed: _openAddWalletDialog,
                                    icon: const Icon(Icons.add, size: 18),
                                    label: const Text('Tambah Dompet'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  DateFilterBar(
                    filter: _dateFilter,
                    onPresetSelected: (preset) {
                      setState(() {
                        _dateFilter = DateFilter.preset(preset);
                        _selectedCategoryKey = null;
                      });
                    },
                    onPickCustomRange: _pickCustomDateRange,
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: const Text('Semua'),
                            selected: _selectedWalletId == null,
                            onSelected: (_) => setState(() {
                              _selectedWalletId = null;
                              _selectedCategoryKey = null;
                            }),
                          ),
                        ),
                        ...activeWallets.map((w) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(
                                '${w.name} (${formatRupiah(_walletBalance(w.id))})',
                              ),
                              selected: _selectedWalletId == w.id,
                              onSelected: (_) => setState(() {
                                _selectedWalletId = w.id;
                                _selectedCategoryKey = null;
                              }),
                            ),
                          );
                        }),
                        if (viewingInactive)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              avatar: const Icon(
                                Icons.archive_outlined,
                                size: 16,
                              ),
                              label: Text(selectedWallet.name),
                              selected: true,
                              onSelected: (_) => setState(() {
                                _selectedWalletId = null;
                                _selectedCategoryKey = null;
                              }),
                            ),
                          ),
                        if (inactiveWallets.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              avatar: const Icon(
                                Icons.archive_outlined,
                                size: 16,
                              ),
                              label: Text('Nonaktif (${inactiveWallets.length})'),
                              selected: _showInactiveSection,
                              onSelected: (selected) => setState(
                                    () => _showInactiveSection = selected,
                              ),
                            ),
                          ),
                        if (widget.canEdit)
                          ActionChip(
                            avatar: const Icon(Icons.add, size: 18),
                            label: const Text('Dompet'),
                            onPressed: _openAddWalletDialog,
                          ),
                      ],
                    ),
                  ),
                  if (_showInactiveSection && inactiveWallets.isNotEmpty)
                    _buildInactiveSection(inactiveWallets),
                  const SizedBox(height: 16),
                  CategoryRecapCard(
                    summaries: categorySummaries,
                    selectedCategoryKey: _selectedCategoryKey,
                    onCategoryTap: (key) {
                      setState(() {
                        _selectedCategoryKey =
                        _selectedCategoryKey == key ? null : key;
                      });
                    },
                    onClearCategory: () {
                      setState(() => _selectedCategoryKey = null);
                    },
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(
                        'Riwayat Transaksi',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (_selectedCategoryKey != null)
                        InputChip(
                          label: Text(
                            'Kategori: ${activeCategoryLabel ?? _selectedCategoryKey}',
                          ),
                          onDeleted: () {
                            setState(() => _selectedCategoryKey = null);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (visibleTransactions.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Text(
                          'Belum ada transaksi yang sesuai filter.',
                        ),
                      ),
                    )
                  else
                    ...visibleTransactions.map(
                          (tx) => TransactionTile(
                        transaction: tx,
                        selectedWalletId: _selectedWalletId,
                        activeWalletIds:
                        _selectedWalletId == null ? activeWalletIds : null,
                        walletNameResolver: _walletName,
                        onDelete: (widget.canEdit && !viewingInactive)
                            ? () => _deleteTransaction(tx)
                            : null,
                      ),
                    ),
                ],
                const SizedBox(height: 72),
              ],
            ),
          ),
        ),
      ],
    );
  }
}