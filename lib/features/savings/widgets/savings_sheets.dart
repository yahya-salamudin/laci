import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../../../core/laci_theme.dart';
import '../../../core/laci_widgets.dart';
import '../logic/savings_calculator.dart';
import '../models/savings_models.dart';

enum _GoalPlanMode { byAmount, byDate }

class SavingsGoalFormDialog extends StatefulWidget {
  final SavingsGoal? existing;
  final List<SavingsGoal> existingGoals;
  final bool isPersonal;

  const SavingsGoalFormDialog({
    super.key,
    this.existing,
    required this.existingGoals,
    required this.isPersonal,
  });

  @override
  State<SavingsGoalFormDialog> createState() => _SavingsGoalFormDialogState();
}

class _SavingsGoalFormDialogState extends State<SavingsGoalFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _targetController;
  late final TextEditingController _initialController;
  late final FocusNode _initialFocusNode;
  late final TextEditingController _plannedController;
  late final TextEditingController _noteController;

  late SavingsCadence _cadence;
  late _GoalPlanMode _planMode;
  DateTime? _targetDate;
  int? _anchorDay;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _targetController = TextEditingController(
      text: existing != null ? formatRupiahDigits(existing.targetAmount) : '',
    );
    _initialController = TextEditingController(
      text: existing != null
          ? formatRupiahDigits(existing.initialAmount)
          : '0',
    );
    _initialFocusNode = FocusNode()..addListener(_handleInitialFocusChange);
    _plannedController = TextEditingController(
      text: existing?.plannedAmount != null
          ? formatRupiahDigits(existing!.plannedAmount!)
          : '',
    );
    _noteController = TextEditingController(text: existing?.note ?? '');

    _cadence = existing?.cadence ?? SavingsCadence.none;
    _targetDate = existing?.targetDate;
    _anchorDay = (existing?.cadence == SavingsCadence.monthly &&
            existing?.anchorDay != null)
        ? existing!.anchorDay!.clamp(1, 28)
        : existing?.anchorDay;

    if (existing != null &&
        existing.plannedAmount == null &&
        existing.targetDate != null) {
      _planMode = _GoalPlanMode.byDate;
    } else {
      _planMode = _GoalPlanMode.byAmount;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _targetController.dispose();
    _initialFocusNode
      ..removeListener(_handleInitialFocusChange)
      ..dispose();
    _initialController.dispose();
    _plannedController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _handleInitialFocusChange() {
    if (_initialFocusNode.hasFocus) {
      if (_initialController.text.trim() == '0') {
        _initialController.clear();
      }
    } else {
      if (_initialController.text.trim().isEmpty) {
        _initialController.text = '0';
      }
    }
  }

  Future<void> _pickTargetDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = _targetDate ?? today.add(const Duration(days: 30));

    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(today) ? today : initial,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year + 15, 12, 31),
      helpText: 'Pilih Tanggal Target',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _targetDate = DateTime(picked.year, picked.month, picked.day);
      _errorText = null;
    });
  }

  void _onSelectCadence(SavingsCadence cadence) {
    final now = DateTime.now();
    setState(() {
      _cadence = cadence;
      if (cadence == SavingsCadence.weekly) {
        if (_anchorDay == null || _anchorDay! < 1 || _anchorDay! > 7) {
          _anchorDay = now.weekday;
        }
      } else if (cadence == SavingsCadence.monthly) {
        if (_anchorDay == null || _anchorDay! < 1 || _anchorDay! > 28) {
          _anchorDay = now.day.clamp(1, 28);
        }
      }
      _errorText = null;
    });
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'Nama target tidak boleh kosong.');
      return;
    }

    final normalized = name.toLowerCase();
    final duplicate = widget.existingGoals.any(
      (g) =>
          g.id != widget.existing?.id &&
          g.name.trim().toLowerCase() == normalized,
    );
    if (duplicate) {
      setState(() => _errorText = 'Nama target sudah dipakai di ruang ini.');
      return;
    }

    final targetAmount = parseRupiahDigits(_targetController.text);
    if (targetAmount == null || targetAmount <= 0) {
      setState(() => _errorText = 'Target nominal harus lebih dari 0.');
      return;
    }

    final initialText = _initialController.text.trim();
    final initialAmount =
        initialText.isEmpty ? 0 : parseRupiahDigits(initialText);
    if (initialAmount == null || initialAmount < 0) {
      setState(() => _errorText = 'Saldo awal tidak valid.');
      return;
    }

    DateTime? targetDate;
    int? plannedAmount;
    int? anchorDay;

    if (_cadence != SavingsCadence.none) {
      if (_planMode == _GoalPlanMode.byAmount) {
        plannedAmount = parseRupiahDigits(_plannedController.text);
        if (plannedAmount == null || plannedAmount <= 0) {
          setState(
            () => _errorText =
                'Setoran per ${_cadence.unit} harus lebih dari 0.',
          );
          return;
        }
        targetDate = null;
      } else {
        if (_targetDate == null) {
          setState(() => _errorText = 'Pilih tanggal target terlebih dahulu.');
          return;
        }
        targetDate = _targetDate;
        plannedAmount = null;
      }

      if (_cadence == SavingsCadence.weekly) {
        anchorDay = (_anchorDay ?? 1).clamp(1, 7);
      } else if (_cadence == SavingsCadence.monthly) {
        anchorDay = (_anchorDay ?? 1).clamp(1, 28);
      }
    }

    Navigator.pop(
      context,
      SavingsGoalFormResult(
        name: name,
        targetAmount: targetAmount,
        initialAmount: initialAmount,
        targetDate: targetDate,
        cadence: _cadence,
        plannedAmount: plannedAmount,
        anchorDay: anchorDay,
        note: _noteController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      title: Text(isEdit ? 'Ubah Target Tabungan' : 'Buat Target Tabungan'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Nama Target',
                  hintText: widget.isPersonal
                      ? 'Contoh: Dana Darurat'
                      : 'Contoh: Liburan Bersama',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _targetController,
                keyboardType: TextInputType.number,
                inputFormatters: const [RupiahInputFormatter()],
                style: laciNumberStyle(
                  context,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
                decoration: const InputDecoration(
                  labelText: 'Target Nominal',
                  prefixText: 'Rp ',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _initialController,
                focusNode: _initialFocusNode,
                keyboardType: TextInputType.number,
                inputFormatters: const [RupiahInputFormatter()],
                decoration: const InputDecoration(
                  labelText: 'Saldo Awal (Opsional)',
                  prefixText: 'Rp ',
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Pola Setor',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: SavingsCadence.values.map((cadence) {
                  return ChoiceChip(
                    label: Text(cadence.label),
                    showCheckmark: false,
                    selected: _cadence == cadence,
                    onSelected: (_) => _onSelectCadence(cadence),
                  );
                }).toList(),
              ),
              if (_cadence == SavingsCadence.weekly) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  value: (_anchorDay != null &&
                          _anchorDay! >= 1 &&
                          _anchorDay! <= 7)
                      ? _anchorDay
                      : 1,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Hari Setor',
                  ),
                  items: List.generate(7, (index) {
                    final day = index + 1;
                    return DropdownMenuItem<int>(
                      value: day,
                      child: Text(SavingsCalculator.weekdayName(day)),
                    );
                  }),
                  onChanged: (value) => setState(() => _anchorDay = value),
                ),
              ],
              if (_cadence == SavingsCadence.monthly) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  value: (_anchorDay ?? 1).clamp(1, 28),
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Tanggal Setor',
                  ),
                  items: List.generate(28, (index) {
                    final day = index + 1;
                    return DropdownMenuItem<int>(
                      value: day,
                      child: Text('Tanggal $day'),
                    );
                  }),
                  onChanged: (value) => setState(() => _anchorDay = value),
                ),
              ],
              if (_cadence != SavingsCadence.none) ...[
                const SizedBox(height: 14),
                Text(
                  'Hitung Berdasarkan',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                LaciPillSegment<_GoalPlanMode>(
                  options: [
                    LaciSegmentedOption(
                      value: _GoalPlanMode.byAmount,
                      label: 'Nominal / ${_cadence.unit}',
                    ),
                    const LaciSegmentedOption(
                      value: _GoalPlanMode.byDate,
                      label: 'Tanggal Target',
                    ),
                  ],
                  selected: _planMode,
                  onSelected: (value) => setState(() {
                    _planMode = value;
                    _errorText = null;
                  }),
                ),
                const SizedBox(height: 12),
                if (_planMode == _GoalPlanMode.byAmount)
                  TextField(
                    controller: _plannedController,
                    keyboardType: TextInputType.number,
                    inputFormatters: const [RupiahInputFormatter()],
                    decoration: InputDecoration(
                      labelText: 'Nominal per ${_cadence.unit}',
                      prefixText: 'Rp ',
                      helperText: 'Estimasi tanggal selesai dihitung otomatis.',
                      helperMaxLines: 2,
                    ),
                  )
                else ...[
                  OutlinedButton.icon(
                    onPressed: _pickTargetDate,
                    icon: const Icon(Icons.event_outlined, size: 18),
                    label: Text(
                      _targetDate != null
                          ? 'Target: ${SavingsCalculator.formatShortDate(_targetDate!)}'
                          : 'Pilih Tanggal Target',
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Saran setoran per ${_cadence.unit} dihitung otomatis.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _noteController,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Catatan (Opsional)',
                ),
              ),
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
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(isEdit ? 'Simpan' : 'Buat'),
        ),
      ],
    );
  }
}

class AddSavingsEntrySheet extends StatefulWidget {
  final List<SavingsGoal> goals;
  final String? initialGoalId;
  final SavingsEntryType initialType;
  final int Function(String goalId) getBalance;
  final ValueChanged<SavingsEntryFormResult> onSave;

  const AddSavingsEntrySheet({
    super.key,
    required this.goals,
    this.initialGoalId,
    this.initialType = SavingsEntryType.deposit,
    required this.getBalance,
    required this.onSave,
  });

  @override
  State<AddSavingsEntrySheet> createState() => _AddSavingsEntrySheetState();
}

class _AddSavingsEntrySheetState extends State<AddSavingsEntrySheet> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  late final List<SavingsGoal> _activeGoals;
  String? _selectedGoalId;
  late SavingsEntryType _type;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    _activeGoals = widget.goals.where((g) => g.isActive).toList();
    if (_activeGoals.isNotEmpty) {
      if (widget.initialGoalId != null &&
          _activeGoals.any((g) => g.id == widget.initialGoalId)) {
        _selectedGoalId = widget.initialGoalId!;
      } else {
        _selectedGoalId = _activeGoals.first.id;
      }
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  SavingsGoal? get _selectedGoal {
    if (_activeGoals.isEmpty || _selectedGoalId == null) return null;
    return _activeGoals.firstWhere(
      (g) => g.id == _selectedGoalId,
      orElse: () => _activeGoals.first,
    );
  }

  void _submit() {
    final goalId = _selectedGoalId;
    if (goalId == null) {
      setState(() => _errorText = 'Tidak ada target tabungan aktif.');
      return;
    }

    final amount = parseRupiahDigits(_amountController.text);
    if (amount == null || amount <= 0) {
      setState(() => _errorText = 'Nominal harus lebih dari 0.');
      return;
    }

    final currentBalance = widget.getBalance(goalId);
    if (_type == SavingsEntryType.withdraw && amount > currentBalance) {
      setState(
        () => _errorText = 'Nominal penarikan melebihi saldo target saat ini.',
      );
      return;
    }

    Navigator.pop(context);
    widget.onSave(
      SavingsEntryFormResult(
        goalId: goalId,
        type: _type,
        amount: amount,
        note: _noteController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom +
        MediaQuery.of(context).padding.bottom +
        18;
    final goal = _selectedGoal;

    if (goal == null) {
      return Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LaciSheetHeader(
              title: 'Tidak ada target aktif',
              onClose: () => Navigator.pop(context),
            ),
            const SizedBox(height: 12),
            LaciSurfaceCard(
              borderRadius: 20,
              padding: const EdgeInsets.all(18),
              child: Text(
                'Semua target tabungan sedang nonaktif atau belum dibuat. '
                'Aktifkan kembali target (yang belum tercapai) atau buat target baru.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: LaciColors.inkSecondary,
                    ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Tutup'),
              ),
            ),
          ],
        ),
      );
    }

    final balance = widget.getBalance(goal.id);
    final progress =
        goal.targetAmount > 0 ? (balance / goal.targetAmount).clamp(0.0, 1.0) : 0.0;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaciSheetHeader(
            title: _type == SavingsEntryType.deposit
                ? 'Catat Setoran'
                : 'Catat Penarikan',
            onClose: () => Navigator.pop(context),
          ),
          const SizedBox(height: 16),
          LaciPillSegment<SavingsEntryType>(
            options: const [
              LaciSegmentedOption(
                value: SavingsEntryType.deposit,
                label: 'Setor',
                icon: Icons.arrow_downward_rounded,
              ),
              LaciSegmentedOption(
                value: SavingsEntryType.withdraw,
                label: 'Tarik',
                icon: Icons.arrow_upward_rounded,
              ),
            ],
            selected: _type,
            onSelected: (value) {
              setState(() {
                _type = value;
                _errorText = null;
              });
            },
          ),
          const SizedBox(height: 14),
          LaciSurfaceCard(
            borderRadius: 22,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  value: _selectedGoalId,
                  decoration: const InputDecoration(
                    labelText: 'Pilih Target Tabungan',
                  ),
                  items: _activeGoals.map((g) {
                    return DropdownMenuItem<String>(
                      value: g.id,
                      child: Text(
                        '${g.name} (${formatRupiah(widget.getBalance(g.id))})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _selectedGoalId = value;
                      _errorText = null;
                    });
                  },
                ),
                const SizedBox(height: 12),
                LaciTickBar(
                  progress: progress,
                  totalTicks: 26,
                  height: 8,
                  activeColor: progress >= 1.0
                      ? LaciColors.positive
                      : LaciColors.orangeDeep,
                ),
                const SizedBox(height: 6),
                Text(
                  'Terkumpul ${formatRupiah(balance)} dari ${formatRupiah(goal.targetAmount)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          LaciSurfaceCard(
            borderRadius: 22,
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _type == SavingsEntryType.deposit
                      ? 'Nominal Setoran'
                      : 'Nominal Penarikan',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: LaciColors.inkSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    const Text(
                      'Rp',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: LaciColors.inkSecondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _amountController,
                        keyboardType: TextInputType.number,
                        inputFormatters: const [RupiahInputFormatter()],
                        autofocus: true,
                        onChanged: (_) => setState(() => _errorText = null),
                        style: laciNumberStyle(
                          context,
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.9,
                        ),
                        decoration: const InputDecoration(
                          hintText: '0',
                          hintStyle: TextStyle(color: LaciColors.inkTertiary),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_type == SavingsEntryType.deposit &&
                    goal.plannedAmount != null &&
                    goal.plannedAmount! > 0) ...[
                  const SizedBox(height: 10),
                  ActionChip(
                    avatar: const Icon(
                      Icons.bolt_rounded,
                      size: 16,
                      color: LaciColors.orangeDark,
                    ),
                    backgroundColor: LaciColors.orangeSoft,
                    side: BorderSide.none,
                    label: Text(
                      'Pakai rencana (${formatRupiah(goal.plannedAmount!)})',
                      style: const TextStyle(
                        color: LaciColors.orangeDark,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                    onPressed: () {
                      setState(() {
                        final formatted =
                            formatRupiahDigits(goal.plannedAmount!);
                        _amountController.value = TextEditingValue(
                          text: formatted,
                          selection: TextSelection.collapsed(
                            offset: formatted.length,
                          ),
                        );
                        _errorText = null;
                      });
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          LaciSurfaceCard(
            borderRadius: 20,
            padding: const EdgeInsets.all(14),
            child: TextField(
              controller: _noteController,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Catatan (Opsional)',
                hintText: _type == SavingsEntryType.deposit
                    ? 'Contoh: Setoran minggu ke-1'
                    : 'Contoh: Pembayaran uang muka',
              ),
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 12),
            LaciNoticeBox(
              message: _errorText!,
              icon: Icons.error_outline_rounded,
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 54,
            child: FilledButton.icon(
              onPressed: _submit,
              icon: const Icon(Icons.check_rounded, size: 19),
              label: Text(
                _type == SavingsEntryType.deposit
                    ? 'Simpan Setoran'
                    : 'Simpan Penarikan',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ManageSavingsGoalsSheet extends StatefulWidget {
  final List<SavingsGoal> goals;
  final int Function(String goalId) getBalance;
  final int Function(String goalId) getEntryCount;
  final Future<void> Function() onAdd;
  final Future<void> Function(SavingsGoal goal) onEdit;
  final Future<void> Function(SavingsGoal goal) onDelete;
  final Future<void> Function(SavingsGoal goal, bool isActive) onSetActive;
  final ValueChanged<SavingsGoal> onViewHistory;

  const ManageSavingsGoalsSheet({
    super.key,
    required this.goals,
    required this.getBalance,
    required this.getEntryCount,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onSetActive,
    required this.onViewHistory,
  });

  @override
  State<ManageSavingsGoalsSheet> createState() =>
      _ManageSavingsGoalsSheetState();
}

class _ManageSavingsGoalsSheetState extends State<ManageSavingsGoalsSheet> {
  bool _showInactiveTab = false;
  SavingsInactiveReason? _inactiveFilter;

  Widget _statusBadge(
    BuildContext context,
    SavingsGoal goal,
    int balance,
    DateTime now,
  ) {
    if (!goal.isActive) {
      final reason = goal.effectiveInactiveReason(balance);
      final isCompleted = reason == SavingsInactiveReason.completed;
      return LaciPillBadge(
        label: reason.label,
        backgroundColor:
            isCompleted ? LaciColors.positiveSoft : LaciColors.orangeSoft,
        textColor:
            isCompleted ? LaciColors.positiveDark : LaciColors.orangeDark,
      );
    }

    if (goal.isPendingAutoDeactivate) {
      final days = goal.daysUntilAutoDeactivate(now: now) ?? 0;
      final label = days <= 0
          ? '100% · segera arsip'
          : '100% · arsip $days hr lagi';
      return LaciPillBadge(
        label: label,
        backgroundColor: LaciColors.positive,
        textColor: Colors.white,
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildGoalCard(BuildContext context, SavingsGoal goal, DateTime now) {
    final balance = widget.getBalance(goal.id);
    final count = widget.getEntryCount(goal.id);
    final hasHistory = count > 0;
    final canReactivate = goal.canReactivate(balance);
    final fillPct = SavingsCalculator.fillPercent(goal, balance);
    final progressValue = goal.targetAmount > 0
        ? (balance / goal.targetAmount).clamp(0.0, 1.0)
        : 0.0;

    return LaciSurfaceCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      borderRadius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  goal.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _statusBadge(context, goal, balance, now),
            ],
          ),
          const SizedBox(height: 10),
          LaciTickBar(
            progress: progressValue,
            totalTicks: 24,
            height: 8,
            activeColor: progressValue >= 1.0
                ? LaciColors.positive
                : LaciColors.orangeDeep,
          ),
          const SizedBox(height: 6),
          Text(
            '${formatRupiah(balance)} / ${formatRupiah(goal.targetAmount)} '
            '(${fillPct.toStringAsFixed(0)}% terisi) · $count riwayat',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (!goal.isActive && goal.deactivatedAt != null) ...[
            const SizedBox(height: 3),
            Text(
              'Nonaktif sejak ${formatDateTime(goal.deactivatedAt!)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (goal.isActive && hasHistory) ...[
            const SizedBox(height: 3),
            Text(
              'Sudah ada riwayat · nonaktifkan untuk mengarsipkan.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (!goal.isActive && !canReactivate) ...[
            const SizedBox(height: 4),
            const Text(
              'Target sudah tercapai 100% sehingga tidak dapat diaktifkan kembali.',
              style: TextStyle(
                fontSize: 12,
                color: LaciColors.positiveDark,
                fontWeight: FontWeight.w600,
              ),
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
              if (goal.isActive) ...[
                TextButton.icon(
                  onPressed: () async {
                    await widget.onEdit(goal);
                    if (mounted) setState(() {});
                  },
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Ubah'),
                ),
                if (hasHistory)
                  OutlinedButton.icon(
                    onPressed: () async {
                      await widget.onSetActive(goal, false);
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
                    onPressed: () async {
                      await widget.onDelete(goal);
                      if (mounted) setState(() {});
                    },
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
                  onPressed: () => widget.onViewHistory(goal),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const Icon(Icons.history_rounded, size: 16),
                  label: const Text('Riwayat'),
                ),
                if (canReactivate)
                  FilledButton.icon(
                    onPressed: () async {
                      await widget.onSetActive(goal, true);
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
    final now = DateTime.now();
    final bottomPadding = MediaQuery.of(context).padding.bottom + 18;
    final activeGoals = widget.goals.where((g) => g.isActive).toList();
    final inactiveGoals = widget.goals.where((g) => !g.isActive).toList();
    final manualCount = inactiveGoals
        .where(
          (g) =>
              g.effectiveInactiveReason(widget.getBalance(g.id)) ==
              SavingsInactiveReason.manual,
        )
        .length;
    final completedCount = inactiveGoals
        .where(
          (g) =>
              g.effectiveInactiveReason(widget.getBalance(g.id)) ==
              SavingsInactiveReason.completed,
        )
        .length;
    final filteredInactive = _inactiveFilter == null
        ? inactiveGoals
        : inactiveGoals
            .where(
              (g) =>
                  g.effectiveInactiveReason(widget.getBalance(g.id)) ==
                  _inactiveFilter,
            )
            .toList();
    final visibleList = _showInactiveTab ? filteredInactive : activeGoals;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LaciSheetHeader(
              title: 'Kelola Target',
              subtitle:
                  '${activeGoals.length} aktif · ${inactiveGoals.length} nonaktif',
              onClose: () => Navigator.pop(context),
              trailing: LaciHeaderIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Tambah target',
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
                  label: 'Aktif (${activeGoals.length})',
                ),
                LaciSegmentedOption(
                  value: true,
                  label: 'Nonaktif (${inactiveGoals.length})',
                ),
              ],
              selected: _showInactiveTab,
              onSelected: (value) {
                setState(() => _showInactiveTab = value);
              },
            ),
            if (_showInactiveTab && inactiveGoals.isNotEmpty) ...[
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text('Semua (${inactiveGoals.length})'),
                        showCheckmark: false,
                        selected: _inactiveFilter == null,
                        onSelected: (_) =>
                            setState(() => _inactiveFilter = null),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text('Manual ($manualCount)'),
                        showCheckmark: false,
                        selected:
                            _inactiveFilter == SavingsInactiveReason.manual,
                        onSelected: (_) => setState(
                          () => _inactiveFilter = SavingsInactiveReason.manual,
                        ),
                      ),
                    ),
                    ChoiceChip(
                      label: Text('Tercapai 100% ($completedCount)'),
                      showCheckmark: false,
                      selected:
                          _inactiveFilter == SavingsInactiveReason.completed,
                      onSelected: (_) => setState(
                        () =>
                            _inactiveFilter = SavingsInactiveReason.completed,
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
                            ? 'Tidak ada target tabungan nonaktif yang sesuai filter.'
                            : 'Tidak ada target tabungan aktif. Buat target baru '
                                'atau aktifkan kembali target manual dari tab Nonaktif.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: visibleList.length,
                      itemBuilder: (context, index) =>
                          _buildGoalCard(context, visibleList[index], now),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
