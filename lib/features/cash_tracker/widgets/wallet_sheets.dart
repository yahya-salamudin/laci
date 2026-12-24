import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../../../core/laci_theme.dart';
import '../../../core/laci_widgets.dart';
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
  late final FocusNode _balanceFocusNode;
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
      text: existing != null
          ? formatRupiahDigits(existing.initialBalance)
          : '0',
    );
    _balanceFocusNode = FocusNode()..addListener(_handleBalanceFocusChange);
    _targetController = TextEditingController(
      text: existing?.targetAmount != null
          ? formatRupiahDigits(existing!.targetAmount!)
          : '',
    );
    _plannedController = TextEditingController(
      text: existing?.plannedAmount != null
          ? formatRupiahDigits(existing!.plannedAmount!)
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
    _balanceFocusNode
      ..removeListener(_handleBalanceFocusChange)
      ..dispose();
    _balanceController.dispose();
    _targetController.dispose();
    _plannedController.dispose();
    super.dispose();
  }

  void _handleBalanceFocusChange() {
    if (_balanceFocusNode.hasFocus) {
      if (_balanceController.text.trim() == '0') {
        _balanceController.clear();
      }
    } else {
      if (_balanceController.text.trim().isEmpty) {
        _balanceController.text = '0';
      }
    }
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

    final balance = parseRupiahDigits(_balanceController.text) ?? 0;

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

    final rawTarget = parseRupiahDigits(_targetController.text);
    final targetAmount =
        (rawTarget != null && rawTarget > 0) ? rawTarget : null;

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
      final rawPlanned = parseRupiahDigits(_plannedController.text);
      plannedAmount =
          (rawPlanned != null && rawPlanned > 0) ? rawPlanned : null;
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
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _balanceController,
              focusNode: _balanceFocusNode,
              keyboardType: TextInputType.number,
              inputFormatters: const [RupiahInputFormatter()],
              style: laciNumberStyle(
                context,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
              decoration: const InputDecoration(
                labelText: 'Saldo Awal',
                prefixText: 'Rp ',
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
                inputFormatters: const [RupiahInputFormatter()],
                decoration: const InputDecoration(
                  labelText: 'Target Nominal',
                  hintText: 'Kosongkan jika bebas',
                  prefixText: 'Rp ',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: SavingsCadence.values.map((cadence) {
                  return ChoiceChip(
                    label: Text(_cadenceLabel(cadence)),
                    showCheckmark: false,
                    selected: _cadence == cadence,
                    onSelected: (_) => _onCadenceSelected(cadence),
                  );
                }).toList(),
              ),
              if (isScheduled) ...[
                const SizedBox(height: 12),
                LaciPillSegment<_ScheduleMode>(
                  options: const [
                    LaciSegmentedOption(
                      value: _ScheduleMode.plannedAmount,
                      label: 'Nominal Setoran',
                    ),
                    LaciSegmentedOption(
                      value: _ScheduleMode.targetDate,
                      label: 'Target Tanggal',
                    ),
                  ],
                  selected: _scheduleMode,
                  onSelected: (value) {
                    setState(() {
                      _scheduleMode = value;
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
                    inputFormatters: const [RupiahInputFormatter()],
                    decoration: InputDecoration(
                      labelText: 'Nominal Setoran ${_cadenceLabel(_cadence)}',
                      hintText: 'Estimasi tanggal dihitung otomatis',
                      prefixText: 'Rp ',
                    ),
                  )
                else ...[
                  OutlinedButton.icon(
                    onPressed: _pickTargetDate,
                    icon: const Icon(Icons.event_outlined, size: 18),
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
              const SizedBox(height: 12),
              LaciNoticeBox(
                message: _errorText!,
                icon: Icons.error_outline_rounded,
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

  Widget _buildWalletCard(BuildContext context, Wallet wallet) {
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

    return LaciSurfaceCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      borderRadius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LaciMonogramDot(
                label: wallet.name,
                size: 38,
                hasRing: false,
                backgroundColor: wallet.isActive
                    ? LaciColors.ink
                    : LaciColors.surfaceMuted,
                textColor: wallet.isActive
                    ? Colors.white
                    : LaciColors.inkSecondary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            wallet.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: LaciColors.ink,
                            ),
                          ),
                        ),
                        if (!wallet.isActive) ...[
                          const SizedBox(width: 8),
                          const LaciPillBadge(
                            label: 'Nonaktif',
                            backgroundColor: LaciColors.orangeSoft,
                            textColor: LaciColors.orangeDark,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Saldo awal: ${formatRupiah(wallet.initialBalance)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Text(
                formatRupiah(balance),
                style: laciNumberStyle(
                  context,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
          if (showTarget) ...[
            const SizedBox(height: 10),
            LaciTickBar(
              progress: progressValue,
              totalTicks: 22,
              height: 8,
              activeColor: LaciColors.positive,
            ),
            const SizedBox(height: 5),
            Text(
              'Target: ${formatRupiah(wallet.targetAmount!)} ($pctText% terisi)$scheduleNote',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (!wallet.isActive && wallet.deactivatedAt != null) ...[
            const SizedBox(height: 6),
            Text(
              'Nonaktif sejak ${formatDateTime(wallet.deactivatedAt!)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (wallet.isActive && used) ...[
            const SizedBox(height: 6),
            Text(
              'Sudah dipakai transaksi · nonaktifkan untuk mengarsipkan.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 6,
            children: [
              if (wallet.isActive) ...[
                TextButton.icon(
                  onPressed: () async {
                    await widget.onEdit(wallet);
                    if (mounted) setState(() {});
                  },
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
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
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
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
                      foregroundColor: LaciColors.danger,
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                    label: const Text('Hapus'),
                  ),
              ] else ...[
                TextButton.icon(
                  onPressed: () => widget.onViewHistory(wallet),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const Icon(Icons.history_rounded, size: 16),
                  label: const Text('Riwayat'),
                ),
                FilledButton.icon(
                  onPressed: () async {
                    await widget.onSetActive(wallet, true);
                    if (mounted) setState(() {});
                  },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.unarchive_outlined, size: 16),
                  label: const Text('Aktifkan'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom + 18;
    final activeWallets = widget.wallets.where((w) => w.isActive).toList();
    final inactiveWallets = widget.wallets.where((w) => !w.isActive).toList();
    final visibleList = _showInactiveTab ? inactiveWallets : activeWallets;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LaciSheetHeader(
              title: 'Kelola Dompet',
              subtitle: '${activeWallets.length} aktif · ${inactiveWallets.length} nonaktif',
              onClose: () => Navigator.pop(context),
              trailing: LaciHeaderIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Tambah dompet',
                backgroundColor: LaciColors.ink,
                iconColor: Colors.white,
                size: 38,
                onPressed: () async {
                  await widget.onAdd();
                  if (mounted) setState(() {});
                },
              ),
            ),
            const SizedBox(height: 14),
            LaciPillSegment<bool>(
              options: [
                LaciSegmentedOption(
                  value: false,
                  label: 'Aktif (${activeWallets.length})',
                ),
                LaciSegmentedOption(
                  value: true,
                  label: 'Nonaktif (${inactiveWallets.length})',
                ),
              ],
              selected: _showInactiveTab,
              onSelected: (value) {
                setState(() => _showInactiveTab = value);
              },
            ),
            const SizedBox(height: 12),
            Flexible(
              child: visibleList.isEmpty
                  ? LaciSurfaceCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 30,
                      ),
                      child: Text(
                        _showInactiveTab
                            ? 'Tidak ada dompet nonaktif.'
                            : 'Tidak ada dompet aktif. Tambahkan dompet baru atau '
                                'aktifkan kembali dari tab Nonaktif.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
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
