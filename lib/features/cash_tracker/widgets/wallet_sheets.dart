import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/formatters.dart';
import '../models/cash_models.dart';

enum _ScheduleMode { plannedAmount, targetDate }

class WalletFormResult {
  final String name;
  final int initialBalance;
  final int? targetAmount;
  final DateTime? targetDate;
  final SavingsCadence savingsCadence;
  final int? plannedAmount;
  final int? anchorDay;

  const WalletFormResult({
    required this.name,
    required this.initialBalance,
    this.targetAmount,
    this.targetDate,
    this.savingsCadence = SavingsCadence.none,
    this.plannedAmount,
    this.anchorDay,
  });
}

class WalletFormDialog extends StatefulWidget {
  final Wallet? existing;
  final List<Wallet> allWallets;
  final bool enableSavingsGoals;

  const WalletFormDialog({
    super.key,
    this.existing,
    required this.allWallets,
    this.enableSavingsGoals = false,
  });

  @override
  State<WalletFormDialog> createState() => _WalletFormDialogState();
}

class _WalletFormDialogState extends State<WalletFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _balanceController;
  late final TextEditingController _targetController;
  late final TextEditingController _plannedController;

  late SavingsCadence _cadence;
  late _ScheduleMode _scheduleMode;
  DateTime? _targetDate;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _balanceController = TextEditingController(
      text: existing != null ? existing.initialBalance.toString() : '0',
    );
    _targetController = TextEditingController(
      text: existing?.targetAmount != null
          ? existing!.targetAmount.toString()
          : '',
    );
    _plannedController = TextEditingController(
      text: existing?.plannedAmount != null
          ? existing!.plannedAmount.toString()
          : '',
    );

    final initialCadence = existing?.savingsCadence ?? SavingsCadence.none;
    _cadence = initialCadence;
    _targetDate =
    initialCadence == SavingsCadence.none ? null : existing?.targetDate;

    if (existing?.targetDate != null &&
        (existing?.plannedAmount == null || existing!.plannedAmount! <= 0)) {
      _scheduleMode = _ScheduleMode.targetDate;
    } else {
      _scheduleMode = _ScheduleMode.plannedAmount;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _balanceController.dispose();
    _targetController.dispose();
    _plannedController.dispose();
    super.dispose();
  }

  String _cadenceLabel(SavingsCadence cadence) {
    switch (cadence) {
      case SavingsCadence.none:
        return 'Bebas';
      case SavingsCadence.daily:
        return 'Harian';
      case SavingsCadence.weekly:
        return 'Mingguan';
      case SavingsCadence.monthly:
        return 'Bulanan';
    }
  }

  String _formatShortDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  void _onCadenceSelected(SavingsCadence cadence) {
    setState(() {
      _cadence = cadence;
      _errorText = null;
      if (cadence == SavingsCadence.none) {
        _targetDate = null;
        _plannedController.clear();
      }
    });
  }

  Future<void> _pickTargetDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final fallback = DateTime(now.year, now.month + 1, now.day);
    final initial = (_targetDate == null || _targetDate!.isBefore(today))
        ? fallback
        : _targetDate!;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: DateTime(now.year + 20, 12, 31),
      helpText: 'Target Tanggal Tercapai',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (picked == null) return;
    setState(() {
      _targetDate = DateTime(picked.year, picked.month, picked.day);
      _errorText = null;
    });
  }

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'Nama dompet tidak boleh kosong.');
      return;
    }

    final isDuplicate = widget.allWallets.any(
          (w) =>
      w.id != widget.existing?.id &&
          w.name.toLowerCase() == name.toLowerCase(),
    );
    if (isDuplicate) {
      setState(() => _errorText = 'Nama dompet tersebut sudah ada.');
      return;
    }

    final balance = int.tryParse(_balanceController.text.trim()) ?? 0;

    if (!widget.enableSavingsGoals) {
      final existing = widget.existing;
      Navigator.pop(
        context,
        WalletFormResult(
          name: name,
          initialBalance: balance,
          targetAmount: existing?.targetAmount,
          targetDate: existing?.targetDate,
          savingsCadence: existing?.savingsCadence ?? SavingsCadence.none,
          plannedAmount: existing?.plannedAmount,
          anchorDay: existing?.anchorDay,
        ),
      );
      return;
    }

    final rawTarget = int.tryParse(_targetController.text.trim());
    final targetAmount = (rawTarget != null && rawTarget > 0) ? rawTarget : null;

    if (_cadence == SavingsCadence.none) {
      Navigator.pop(
        context,
        WalletFormResult(
          name: name,
          initialBalance: balance,
          targetAmount: targetAmount,
          targetDate: null,
          savingsCadence: SavingsCadence.none,
          plannedAmount: null,
          anchorDay: null,
        ),
      );
      return;
    }

    int? plannedAmount;
    DateTime? targetDate;

    if (_scheduleMode == _ScheduleMode.plannedAmount) {
      final rawPlanned = int.tryParse(_plannedController.text.trim());
      plannedAmount = (rawPlanned != null && rawPlanned > 0) ? rawPlanned : null;
      targetDate = null;
    } else {
      targetDate = _targetDate;
      plannedAmount = null;
    }

    final anchorDay = _cadence == SavingsCadence.monthly
        ? (widget.existing?.anchorDay ?? DateTime.now().day.clamp(1, 28))
        : null;

    Navigator.pop(
      context,
      WalletFormResult(
        name: name,
        initialBalance: balance,
        targetAmount: targetAmount,
        targetDate: targetDate,
        savingsCadence: _cadence,
        plannedAmount: plannedAmount,
        anchorDay: anchorDay,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final isScheduled = _cadence != SavingsCadence.none;

    return AlertDialog(
      title: Text(isEdit ? 'Ubah Dompet' : 'Tambah Dompet'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nama Dompet',
                hintText: 'Contoh: DANA, BCA, Tunai',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _balanceController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Saldo Awal',
                prefixText: 'Rp ',
                border: OutlineInputBorder(),
              ),
            ),
            if (widget.enableSavingsGoals) ...[
              const SizedBox(height: 16),
              Text(
                'Target & Jadwal (Opsional)',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _targetController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Target Nominal',
                  hintText: 'Kosongkan jika bebas',
                  prefixText: 'Rp ',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: SavingsCadence.values.map((cadence) {
                  return ChoiceChip(
                    label: Text(_cadenceLabel(cadence)),
                    selected: _cadence == cadence,
                    onSelected: (_) => _onCadenceSelected(cadence),
                  );
                }).toList(),
              ),
              if (isScheduled) ...[
                const SizedBox(height: 12),
                SegmentedButton<_ScheduleMode>(
                  segments: const [
                    ButtonSegment(
                      value: _ScheduleMode.plannedAmount,
                      label: Text('Nominal Setoran'),
                    ),
                    ButtonSegment(
                      value: _ScheduleMode.targetDate,
                      label: Text('Target Tanggal'),
                    ),
                  ],
                  selected: {_scheduleMode},
                  onSelectionChanged: (selection) {
                    setState(() {
                      _scheduleMode = selection.first;
                      _errorText = null;
                      if (_scheduleMode == _ScheduleMode.plannedAmount) {
                        _targetDate = null;
                      } else {
                        _plannedController.clear();
                      }
                    });
                  },
                ),
                const SizedBox(height: 12),
                if (_scheduleMode == _ScheduleMode.plannedAmount)
                  TextField(
                    controller: _plannedController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'Nominal Setoran ${_cadenceLabel(_cadence)}',
                      hintText: 'Estimasi tanggal dihitung otomatis',
                      prefixText: 'Rp ',
                      border: const OutlineInputBorder(),
                    ),
                  )
                else ...[
                  OutlinedButton.icon(
                    onPressed: _pickTargetDate,
                    icon: const Icon(Icons.event_outlined),
                    label: Text(
                      _targetDate == null
                          ? 'Pilih Target Tanggal Tercapai'
                          : 'Target: ${_formatShortDate(_targetDate!)}',
                    ),
                  ),
                  if (_targetDate != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => setState(() => _targetDate = null),
                        child: const Text('Hapus Tanggal'),
                      ),
                    ),
                ],
              ],
            ],
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class ManageWalletsSheet extends StatefulWidget {
  final List<Wallet> wallets;
  final int Function(String walletId) getBalance;
  final bool Function(String walletId) isUsed;
  final Future<void> Function() onAdd;
  final Future<void> Function(Wallet wallet) onEdit;
  final Future<void> Function(String walletId) onDelete;
  final Future<void> Function(Wallet wallet, bool isActive) onSetActive;
  final ValueChanged<Wallet> onViewHistory;
  final bool enableSavingsGoals;

  const ManageWalletsSheet({
    super.key,
    required this.wallets,
    required this.getBalance,
    required this.isUsed,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onSetActive,
    required this.onViewHistory,
    this.enableSavingsGoals = false,
  });

  @override
  State<ManageWalletsSheet> createState() => _ManageWalletsSheetState();
}

class _ManageWalletsSheetState extends State<ManageWalletsSheet> {
  bool _showInactiveTab = false;

  String _cadenceShort(SavingsCadence cadence) {
    switch (cadence) {
      case SavingsCadence.none:
        return 'bebas';
      case SavingsCadence.daily:
        return 'hari';
      case SavingsCadence.weekly:
        return 'minggu';
      case SavingsCadence.monthly:
        return 'bulan';
    }
  }

  Widget _statusBadge(BuildContext context, Wallet wallet) {
    if (wallet.isActive) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'Nonaktif',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Colors.orange.shade900,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildWalletCard(BuildContext context, Wallet wallet) {
    final colorScheme = Theme.of(context).colorScheme;
    final balance = widget.getBalance(wallet.id);
    final used = widget.isUsed(wallet.id);
    final canDelete = wallet.isActive && widget.wallets.length > 1 && !used;

    final showTarget = widget.enableSavingsGoals && wallet.hasTarget;
    final rawPct = showTarget
        ? ((balance / wallet.targetAmount!) * 100).clamp(0.0, 999.0)
        : 0.0;
    final progressValue =
    showTarget ? (balance / wallet.targetAmount!).clamp(0.0, 1.0) : 0.0;
    final pctText = rawPct.toStringAsFixed(0);
    final scheduleNote = widget.enableSavingsGoals &&
        wallet.savingsCadence != SavingsCadence.none &&
        wallet.plannedAmount != null
        ? ' · ${formatRupiah(wallet.plannedAmount!)}/${_cadenceShort(wallet.savingsCadence)}'
        : '';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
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
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _statusBadge(context, wallet),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Saldo: ${formatRupiah(balance)} · Saldo Awal: ${formatRupiah(wallet.initialBalance)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (showTarget) ...[
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progressValue,
                  minHeight: 5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Target: ${formatRupiah(wallet.targetAmount!)} ($pctText% terisi)$scheduleNote',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (!wallet.isActive && wallet.deactivatedAt != null) ...[
              const SizedBox(height: 2),
              Text(
                'Nonaktif sejak ${formatDateTime(wallet.deactivatedAt!)}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (wallet.isActive && used) ...[
              const SizedBox(height: 4),
              Text(
                'Sudah digunakan dalam transaksi · nonaktifkan untuk mengarsipkan',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 4,
              children: [
                if (wallet.isActive) ...[
                  TextButton.icon(
                    onPressed: () async {
                      await widget.onEdit(wallet);
                      if (mounted) setState(() {});
                    },
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Ubah'),
                  ),
                  if (used)
                    OutlinedButton.icon(
                      onPressed: () async {
                        await widget.onSetActive(wallet, false);
                        if (mounted) setState(() {});
                      },
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.archive_outlined, size: 16),
                      label: const Text('Nonaktifkan'),
                    )
                  else
                    TextButton.icon(
                      onPressed: canDelete
                          ? () async {
                        await widget.onDelete(wallet.id);
                        if (mounted) setState(() {});
                      }
                          : null,
                      style: TextButton.styleFrom(
                        foregroundColor: colorScheme.error,
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Hapus'),
                    ),
                ] else ...[
                  TextButton.icon(
                    onPressed: () => widget.onViewHistory(wallet),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.history, size: 16),
                    label: const Text('Riwayat'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      await widget.onSetActive(wallet, true);
                      if (mounted) setState(() {});
                    },
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.unarchive_outlined, size: 16),
                    label: const Text('Aktifkan'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom + 16;
    final activeWallets = widget.wallets.where((w) => w.isActive).toList();
    final inactiveWallets = widget.wallets.where((w) => !w.isActive).toList();
    final visibleList = _showInactiveTab ? inactiveWallets : activeWallets;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 20, 16, bottomPadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Kelola Dompet',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: () async {
                    await widget.onAdd();
                    if (mounted) setState(() {});
                  },
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Tambah'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: false,
                  label: Text('Aktif (${activeWallets.length})'),
                ),
                ButtonSegment(
                  value: true,
                  label: Text('Nonaktif (${inactiveWallets.length})'),
                ),
              ],
              selected: {_showInactiveTab},
              onSelectionChanged: (selection) {
                setState(() => _showInactiveTab = selection.first);
              },
            ),
            const SizedBox(height: 12),
            Flexible(
              child: visibleList.isEmpty
                  ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Text(
                  _showInactiveTab
                      ? 'Tidak ada dompet nonaktif.'
                      : 'Tidak ada dompet aktif. Tambahkan dompet baru atau '
                      'aktifkan kembali dari tab Nonaktif.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurfaceVariant,
                  ),
                ),
              )
                  : ListView.builder(
                shrinkWrap: true,
                itemCount: visibleList.length,
                itemBuilder: (context, index) =>
                    _buildWalletCard(context, visibleList[index]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}