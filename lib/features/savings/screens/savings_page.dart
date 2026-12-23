import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../data/savings_repository.dart';
import '../logic/savings_calculator.dart';
import '../models/savings_models.dart';
import '../widgets/savings_sheets.dart';

class SavingsPage extends StatefulWidget {
  final String workspaceId;
  final bool isPersonal;
  final bool canEdit;
  final VoidCallback? onActivityChanged;

  const SavingsPage({
    super.key,
    required this.workspaceId,
    required this.isPersonal,
    required this.canEdit,
    this.onActivityChanged,
  });

  @override
  State<SavingsPage> createState() => _SavingsPageState();
}

class _SavingsPageState extends State<SavingsPage> {
  late final SavingsRepository _repository;
  final List<SavingsGoal> _goals = [];
  final List<SavingsEntry> _entries = [];

  String? _selectedGoalId;
  bool _isLoading = true;
  bool _isSyncing = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _repository = SavingsRepository(workspaceId: widget.workspaceId);
    _loadData(fromInit: true);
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
      final autoDeactivated = await _repository.syncAutoDeactivateTargets();
      final goalsFuture = _repository.fetchGoals();
      final entriesFuture = _repository.fetchEntries();
      final goals = await goalsFuture;
      final entries = await entriesFuture;
      if (!mounted) return;

      setState(() {
        _goals
          ..clear()
          ..addAll(goals);
        _entries
          ..clear()
          ..addAll(entries);
        if (_selectedGoalId != null &&
            !_goals.any((g) => g.id == _selectedGoalId)) {
          _selectedGoalId = null;
        }
        _isLoading = false;
        _isSyncing = false;
      });

      if (autoDeactivated > 0) {
        widget.onActivityChanged?.call();
        _showSnack(
          '$autoDeactivated target tabungan otomatis dinonaktifkan karena '
              'sudah tercapai 100% selama 1 minggu.',
        );
      }
    } catch (error) {
      if (!mounted) return;
      final message = SavingsRepository.friendlyError(error);
      if (_isLoading) {
        setState(() {
          _loadError = message;
          _isLoading = false;
          _isSyncing = false;
        });
      } else {
        setState(() => _isSyncing = false);
        _showSnack('Gagal menyinkronkan tabungan: $message');
      }
    }
  }

  Future<void> _refreshGoalInState(String goalId) async {
    try {
      final fresh = await _repository.fetchGoalById(goalId);
      if (!mounted || fresh == null) return;
      setState(() {
        final idx = _goals.indexWhere((g) => g.id == goalId);
        if (idx != -1) _goals[idx] = fresh;
      });
    } catch (_) {
      // Tidak menggagalkan aksi utama jika refresh metadata minor gagal.
    }
  }

  void _retryLoad() {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    _loadData(fromInit: true);
  }

  int _goalBalance(String goalId) {
    final goal = _goals.where((g) => g.id == goalId).firstOrNull;
    if (goal == null) return 0;
    return SavingsCalculator.goalBalance(goal, _entries);
  }

  String _goalName(String goalId) {
    return _goals
        .where((g) => g.id == goalId)
        .map((g) => g.name)
        .firstOrNull ??
        'Target';
  }

  Future<void> _openAddGoalDialog() async {
    final result = await showDialog<SavingsGoalFormResult>(
      context: context,
      builder: (_) => SavingsGoalFormDialog(
        existingGoals: _goals,
        isPersonal: widget.isPersonal,
      ),
    );
    if (result == null) return;

    setState(() => _isSyncing = true);
    try {
      final created = await _repository.addGoal(result);
      if (!mounted) return;
      setState(() {
        _goals.add(created);
        _isSyncing = false;
      });
      widget.onActivityChanged?.call();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSyncing = false);
      _showSnack(
        'Gagal membuat target: ${SavingsRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _openEditGoalDialog(SavingsGoal goal) async {
    if (!goal.isActive) {
      _showSnack('Target nonaktif tidak dapat diubah.');
      return;
    }

    final result = await showDialog<SavingsGoalFormResult>(
      context: context,
      builder: (_) => SavingsGoalFormDialog(
        existing: goal,
        existingGoals: _goals,
        isPersonal: widget.isPersonal,
      ),
    );
    if (result == null) return;

    setState(() => _isSyncing = true);
    try {
      final updated = await _repository.updateGoal(goal.id, result);
      if (!mounted) return;
      setState(() {
        final idx = _goals.indexWhere((g) => g.id == goal.id);
        if (idx != -1) _goals[idx] = updated;
        _isSyncing = false;
      });
      widget.onActivityChanged?.call();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSyncing = false);
      _showSnack(
        'Gagal mengubah target: ${SavingsRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _confirmAndDeleteGoal(SavingsGoal goal) async {
    if (SavingsCalculator.isGoalUsed(goal.id, _entries)) {
      _showSnack(
        'Target "${goal.name}" sudah memiliki riwayat sehingga tidak dapat '
            'dihapus. Silakan nonaktifkan target ini.',
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Target Tabungan'),
        content: Text(
          'Hapus "${goal.name}"? Target ini belum memiliki riwayat setor atau '
              'tarik. Data masih dapat dipulihkan dari tab Aktivitas selama log terkait '
              'belum dihapus.',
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
      await _repository.deleteGoal(goal.id, goalName: goal.name);
      if (!mounted) return;
      setState(() {
        _goals.removeWhere((g) => g.id == goal.id);
        _entries.removeWhere((e) => e.goalId == goal.id);
        if (_selectedGoalId == goal.id) _selectedGoalId = null;
        _isSyncing = false;
      });
      widget.onActivityChanged?.call();
      _showSnack('Target dihapus. Data dapat dipulihkan melalui tab Aktivitas.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSyncing = false);
      _showSnack(
        'Gagal menghapus target: ${SavingsRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _confirmAndSetGoalActive(
      SavingsGoal goal,
      bool isActive,
      ) async {
    final balance = _goalBalance(goal.id);
    final isReached = goal.isReachedTarget(balance);

    if (!isActive) {
      if (!SavingsCalculator.isGoalUsed(goal.id, _entries)) {
        _showSnack(
          'Target "${goal.name}" belum memiliki riwayat setor/tarik. '
              'Gunakan fitur Hapus.',
        );
        return;
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            isReached ? 'Arsipkan Target Tercapai' : 'Nonaktifkan Target Tabungan',
          ),
          content: Text(
            isReached
                ? 'Target "${goal.name}" sudah mencapai 100%. Jika dinonaktifkan, '
                'target akan masuk ke arsip "Tercapai 100%" dan tidak dapat '
                'diaktifkan kembali. Lanjutkan?'
                : 'Nonaktifkan "${goal.name}"? Target tidak dapat menerima setor '
                'atau tarik baru, namun seluruh riwayat tetap tersimpan di tab '
                'Nonaktif. Anda dapat mengaktifkannya kembali selama belum '
                'mencapai 100%.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(isReached ? 'Arsipkan' : 'Nonaktifkan'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    } else {
      if (!goal.canReactivate(balance)) {
        _showSnack(
          'Target "${goal.name}" sudah tercapai 100% sehingga tidak dapat '
              'diaktifkan kembali.',
        );
        return;
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Aktifkan Kembali Target'),
          content: Text(
            'Aktifkan kembali "${goal.name}" agar dapat menerima catatan '
                'setor dan tarik lagi?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Aktifkan'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() => _isSyncing = true);
    try {
      await _repository.setGoalActive(goal.id, isActive: isActive);
      final refreshedGoals = await _repository.fetchGoals();
      if (!mounted) return;
      setState(() {
        _goals
          ..clear()
          ..addAll(refreshedGoals);
        if (!isActive && _selectedGoalId == goal.id) {
          _selectedGoalId = null;
        }
        _isSyncing = false;
      });
      widget.onActivityChanged?.call();
      _showSnack(
        isActive
            ? 'Target "${goal.name}" diaktifkan kembali.'
            : (isReached
            ? 'Target "${goal.name}" diarsipkan sebagai Tercapai 100%.'
            : 'Target "${goal.name}" dinonaktifkan. Riwayat tersimpan di tab Nonaktif.'),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSyncing = false);
      _showSnack(
        'Gagal mengubah status target: ${SavingsRepository.friendlyError(error)}',
      );
    }
  }

  void _openManageGoalsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => ManageSavingsGoalsSheet(
        goals: _goals,
        getBalance: _goalBalance,
        getEntryCount: (id) =>
            SavingsCalculator.entryCountForGoal(id, _entries),
        onAdd: _openAddGoalDialog,
        onEdit: _openEditGoalDialog,
        onDelete: _confirmAndDeleteGoal,
        onSetActive: _confirmAndSetGoalActive,
        onViewHistory: (goal) {
          Navigator.pop(sheetContext);
          setState(() => _selectedGoalId = goal.id);
        },
      ),
    );
  }

  void _openAddEntrySheet({
    String? goalId,
    SavingsEntryType type = SavingsEntryType.deposit,
  }) {
    final activeGoals = _goals.where((g) => g.isActive).toList();
    if (activeGoals.isEmpty) {
      _showSnack('Tidak ada target tabungan aktif.');
      return;
    }

    String? initialGoalId = goalId ?? _selectedGoalId;
    if (initialGoalId != null &&
        !activeGoals.any((g) => g.id == initialGoalId)) {
      initialGoalId = null;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AddSavingsEntrySheet(
        goals: _goals,
        initialGoalId: initialGoalId,
        initialType: type,
        getBalance: _goalBalance,
        onSave: _saveEntry,
      ),
    );
  }

  Future<void> _saveEntry(SavingsEntryFormResult input) async {
    final goalName = _goalName(input.goalId);
    final verb = input.type == SavingsEntryType.deposit
        ? 'Menyetor ke'
        : 'Menarik dari';
    final summary = '$verb $goalName sebesar ${formatRupiah(input.amount)}';

    setState(() => _isSyncing = true);
    try {
      final created = await _repository.addEntry(input, summary: summary);
      if (!mounted) return;
      setState(() {
        _entries.insert(0, created);
      });
      await _refreshGoalInState(input.goalId);
      if (!mounted) return;
      setState(() => _isSyncing = false);
      widget.onActivityChanged?.call();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSyncing = false);
      _showSnack(
        'Gagal menyimpan catatan tabungan: ${SavingsRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _confirmAndDeleteEntry(SavingsEntry entry) async {
    final goal = _goals.where((g) => g.id == entry.goalId).firstOrNull;
    if (goal != null && !goal.isActive) {
      _showSnack(
        'Target "${goal.name}" sedang nonaktif. Riwayat bersifat arsip.',
      );
      return;
    }

    final goalName = goal?.name ?? 'Target';
    final label = entry.isDeposit ? 'setoran' : 'penarikan';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Catatan'),
        content: Text(
          'Hapus $label ${formatRupiah(entry.amount)} pada "$goalName"? '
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
        'Menghapus $label ${formatRupiah(entry.amount)} di $goalName';
    setState(() => _isSyncing = true);
    try {
      await _repository.deleteEntry(entry.id, summary: summary);
      if (!mounted) return;
      setState(() {
        _entries.removeWhere((e) => e.id == entry.id);
      });
      await _refreshGoalInState(entry.goalId);
      if (!mounted) return;
      setState(() => _isSyncing = false);
      widget.onActivityChanged?.call();
      _showSnack('Catatan dihapus. Data dapat dipulihkan melalui tab Aktivitas.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSyncing = false);
      _showSnack(
        'Gagal menghapus catatan: ${SavingsRepository.friendlyError(error)}',
      );
    }
  }

  String _scheduleText(
      SavingsGoal goal,
      SavingsGoalEvaluation eval,
      int balance,
      DateTime now,
      ) {
    if (!goal.isActive) {
      return goal.isEffectivelyCompletedInactive(balance)
          ? 'Target tercapai 100% dan telah diarsipkan.'
          : 'Target dinonaktifkan sementara.';
    }
    if (eval.isCompleted) {
      final days = goal.daysUntilAutoDeactivate(now: now);
      if (days != null && days > 0) {
        return 'Target tercapai! Otomatis nonaktif dalam $days hari.';
      }
      if (days != null && days <= 0) {
        return 'Target tercapai! Akan segera dinonaktifkan otomatis.';
      }
      return 'Target tercapai!';
    }

    final parts = <String>[];
    if (eval.plannedAmount != null && eval.cadence != SavingsCadence.none) {
      parts.add(
        'Setor ${formatRupiah(eval.plannedAmount!)}/${eval.cadence.unit}',
      );
    } else if (eval.suggestedPerPeriod != null &&
        eval.cadence != SavingsCadence.none) {
      parts.add(
        'Butuh ~${formatRupiah(eval.suggestedPerPeriod!)}/${eval.cadence.unit}',
      );
    } else {
      parts.add('Mode bebas · Sisa ${formatRupiah(eval.remaining)}');
    }

    if (eval.estimatedCompletionDate != null) {
      final prefix = eval.plannedAmount != null ? 'Estimasi' : 'Target';
      parts.add(
        '$prefix ${SavingsCalculator.formatShortDate(eval.estimatedCompletionDate!)}',
      );
    }
    return parts.join(' · ');
  }

  Widget _buildGoalStatusBadge(
      BuildContext context,
      SavingsGoal goal,
      SavingsGoalEvaluation eval,
      int balance,
      DateTime now,
      ) {
    final colorScheme = Theme.of(context).colorScheme;
    if (!goal.isActive) {
      final reason = goal.effectiveInactiveReason(balance);
      final isCompleted = reason == SavingsInactiveReason.completed;
      final fg = isCompleted ? Colors.teal.shade800 : Colors.orange.shade900;
      final bg = isCompleted
          ? Colors.teal.withValues(alpha: 0.14)
          : Colors.orange.withValues(alpha: 0.16);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          reason.label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: fg,
          ),
        ),
      );
    }

    if (goal.isPendingAutoDeactivate) {
      final days = goal.daysUntilAutoDeactivate(now: now) ?? 0;
      final label = days <= 0
          ? '100% · segera nonaktif'
          : '100% · nonaktif dalam $days hari';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: colorScheme.onPrimaryContainer,
          ),
        ),
      );
    }

    final pct = (eval.progress * 100).toStringAsFixed(0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: eval.isCompleted
            ? colorScheme.primaryContainer
            : colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$pct%',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.bold,
          color: eval.isCompleted
              ? colorScheme.onPrimaryContainer
              : colorScheme.onSecondaryContainer,
        ),
      ),
    );
  }

  Widget _buildSummaryCard(
      BuildContext context, {
        required List<SavingsGoal> activeGoals,
        required List<SavingsGoal> inactiveGoals,
        required SavingsGoal? selectedGoal,
      }) {
    final colorScheme = Theme.of(context).colorScheme;
    final collected = selectedGoal == null
        ? SavingsCalculator.totalCollected(activeGoals, _entries)
        : _goalBalance(selectedGoal.id);
    final target = selectedGoal == null
        ? SavingsCalculator.totalTarget(activeGoals)
        : selectedGoal.targetAmount;
    final progress = target <= 0 ? 0.0 : (collected / target).clamp(0.0, 1.0);
    final pct = (progress * 100).toStringAsFixed(0);
    final completedActiveCount = activeGoals
        .where((g) => _goalBalance(g.id) >= g.targetAmount)
        .length;

    final title = selectedGoal == null
        ? (widget.isPersonal
        ? 'Total Tabungan Aktif'
        : 'Total Tabungan Bersama Aktif')
        : (selectedGoal.isActive
        ? 'Terkumpul · ${selectedGoal.name}'
        : 'Arsip · ${selectedGoal.name}');

    return Card(
      color: selectedGoal != null && !selectedGoal.isActive
          ? colorScheme.surfaceContainerHighest
          : colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: selectedGoal != null && !selectedGoal.isActive
                    ? colorScheme.onSurfaceVariant
                    : colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              formatRupiah(collected),
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: selectedGoal != null && !selectedGoal.isActive
                    ? colorScheme.onSurface
                    : colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: colorScheme.surface,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  'Target: ${formatRupiah(target)} ($pct%)',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: selectedGoal != null && !selectedGoal.isActive
                        ? colorScheme.onSurfaceVariant
                        : colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (selectedGoal == null && activeGoals.isNotEmpty)
                  Text(
                    '$completedActiveCount/${activeGoals.length} tercapai',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                if (selectedGoal == null && inactiveGoals.isNotEmpty)
                  Text(
                    '${inactiveGoals.length} nonaktif',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                if (selectedGoal != null && !selectedGoal.isActive)
                  Text(
                    selectedGoal.effectiveInactiveReasonLabel(collected),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGoalCard(SavingsGoal goal, DateTime now) {
    final colorScheme = Theme.of(context).colorScheme;
    final balance = _goalBalance(goal.id);
    final eval = SavingsCalculator.evaluateGoal(goal, balance, now: now);
    final hasHistory = SavingsCalculator.isGoalUsed(goal.id, _entries);
    final canReactivate = goal.canReactivate(balance);

    String? dueHint;
    if (goal.isActive && !eval.isCompleted && eval.nextDueDate != null) {
      if (goal.cadence == SavingsCadence.weekly && goal.anchorDay != null) {
        dueHint =
        'Jadwal tiap ${SavingsCalculator.weekdayName(goal.anchorDay!)} '
            '· Berikutnya ${SavingsCalculator.formatShortDate(eval.nextDueDate!)}';
      } else if (goal.cadence == SavingsCadence.monthly &&
          goal.anchorDay != null) {
        dueHint = 'Jadwal tiap tanggal ${goal.anchorDay} '
            '· Berikutnya ${SavingsCalculator.formatShortDate(eval.nextDueDate!)}';
      }
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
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
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _buildGoalStatusBadge(context, goal, eval, balance, now),
                if (widget.canEdit && goal.isActive)
                  PopupMenuButton<String>(
                    tooltip: 'Opsi target',
                    icon: const Icon(Icons.more_vert, size: 20),
                    onSelected: (value) {
                      if (value == 'edit') {
                        _openEditGoalDialog(goal);
                      } else if (value == 'deactivate') {
                        _confirmAndSetGoalActive(goal, false);
                      } else if (value == 'delete') {
                        _confirmAndDeleteGoal(goal);
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem<String>(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 20),
                            SizedBox(width: 10),
                            Text('Ubah Target'),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(),
                      if (hasHistory)
                        const PopupMenuItem<String>(
                          value: 'deactivate',
                          child: Row(
                            children: [
                              Icon(Icons.archive_outlined, size: 20),
                              SizedBox(width: 10),
                              Text('Nonaktifkan Target'),
                            ],
                          ),
                        )
                      else
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline,
                                size: 20,
                                color: colorScheme.error,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Hapus Target',
                                style: TextStyle(color: colorScheme.error),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${formatRupiah(balance)} / ${formatRupiah(goal.targetAmount)}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: eval.progress,
                minHeight: 6,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _scheduleText(goal, eval, balance, now),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (!goal.isActive && goal.deactivatedAt != null) ...[
              const SizedBox(height: 4),
              Text(
                'Nonaktif sejak ${SavingsCalculator.formatDateTimeShort(goal.deactivatedAt!)}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (dueHint != null) ...[
              const SizedBox(height: 4),
              Text(
                dueHint,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (goal.note.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                goal.note,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            if (widget.canEdit && goal.isActive) ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _openAddEntrySheet(
                      goalId: goal.id,
                      type: SavingsEntryType.withdraw,
                    ),
                    icon: const Icon(Icons.arrow_upward, size: 16),
                    label: const Text('Tarik'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => _openAddEntrySheet(
                      goalId: goal.id,
                      type: SavingsEntryType.deposit,
                    ),
                    icon: const Icon(Icons.arrow_downward, size: 16),
                    label: const Text('Setor'),
                  ),
                ],
              ),
            ],
            if (!goal.isActive) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      canReactivate
                          ? 'Riwayat bersifat arsip selama nonaktif.'
                          : 'Target sudah mencapai 100% sehingga tidak dapat diaktifkan kembali.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: canReactivate
                            ? colorScheme.onSurfaceVariant
                            : Colors.teal.shade800,
                        fontWeight: canReactivate
                            ? FontWeight.normal
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (widget.canEdit && canReactivate) ...[
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      onPressed: () => _confirmAndSetGoalActive(goal, true),
                      icon: const Icon(Icons.unarchive_outlined, size: 16),
                      label: const Text('Aktifkan'),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInactiveGoalsSection(
      BuildContext context,
      List<SavingsGoal> inactiveGoals,
      ) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: const Icon(Icons.archive_outlined),
        title: Text(
          'Target Nonaktif (${inactiveGoals.length})',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          'Ketuk target untuk melihat riwayat arsipnya.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        children: inactiveGoals.map((goal) {
          final balance = _goalBalance(goal.id);
          final fillPct = SavingsCalculator.fillPercent(goal, balance);
          final reason = goal.effectiveInactiveReason(balance);
          final isCompleted = reason == SavingsInactiveReason.completed;
          final fg =
          isCompleted ? Colors.teal.shade800 : Colors.orange.shade900;
          final bg = isCompleted
              ? Colors.teal.withValues(alpha: 0.14)
              : Colors.orange.withValues(alpha: 0.16);

          return ListTile(
            title: Text(
              goal.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '${formatRupiah(balance)} / ${formatRupiah(goal.targetAmount)} '
                  '(${fillPct.toStringAsFixed(0)}%)',
            ),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                reason.label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            onTap: () => setState(() => _selectedGoalId = goal.id),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildContributionsCard(
      BuildContext context,
      List<MemberContribution> contributions,
      ) {
    final colorScheme = Theme.of(context).colorScheme;
    final positiveTotal = contributions
        .where((c) => c.netAmount > 0)
        .fold<int>(0, (sum, c) => sum + c.netAmount);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Kontribusi Anggota',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            ...contributions.map((member) {
              final ratio = positiveTotal > 0 && member.netAmount > 0
                  ? (member.netAmount / positiveTotal).clamp(0.0, 1.0)
                  : 0.0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            member.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          formatRupiah(member.netAmount),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${member.entryCount} catatan · '
                          'Setor ${formatRupiah(member.totalDeposit)}'
                          '${member.totalWithdraw > 0 ? ' · Tarik ${formatRupiah(member.totalWithdraw)}' : ''}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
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

  Widget _buildEntryTile(SavingsEntry entry, {required bool allowDelete}) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDeposit = entry.isDeposit;
    final goalName = _goalName(entry.goalId);
    final subtitleParts = <String>[
      if (_selectedGoalId == null) goalName,
      if (!widget.isPersonal) entry.createdByName,
      SavingsCalculator.formatDateTimeShort(entry.createdAt),
    ];

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isDeposit
              ? colorScheme.primaryContainer
              : colorScheme.errorContainer,
          foregroundColor: isDeposit
              ? colorScheme.onPrimaryContainer
              : colorScheme.onErrorContainer,
          child: Icon(
            isDeposit ? Icons.arrow_downward : Icons.arrow_upward,
          ),
        ),
        title: Text(
          entry.note.isNotEmpty
              ? entry.note
              : (isDeposit ? 'Setor tabungan' : 'Tarik tabungan'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          subtitleParts.join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${isDeposit ? '+' : '-'}${formatRupiah(entry.amount)}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDeposit ? colorScheme.primary : colorScheme.error,
              ),
            ),
            if (widget.canEdit && allowDelete)
              IconButton(
                tooltip: 'Hapus',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.delete_outline, size: 18),
                onPressed: () => _confirmAndDeleteEntry(entry),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasActiveGoals = _goals.any((g) => g.isActive);
    final selectedGoal = _selectedGoalId == null
        ? null
        : _goals.where((g) => g.id == _selectedGoalId).firstOrNull;
    final showFab = widget.canEdit &&
        !_isLoading &&
        _loadError == null &&
        hasActiveGoals &&
        (selectedGoal == null || selectedGoal.isActive);

    return Scaffold(
      body: _buildBody(context),
      floatingActionButton: showFab
          ? FloatingActionButton.extended(
        onPressed: () => _openAddEntrySheet(),
        icon: const Icon(Icons.add),
        label: const Text('Setor'),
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
                'Gagal memuat data tabungan',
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
    final activeGoals = _goals.where((g) => g.isActive).toList();
    final inactiveGoals = _goals.where((g) => !g.isActive).toList();
    final selectedGoal = _selectedGoalId == null
        ? null
        : _goals.where((g) => g.id == _selectedGoalId).firstOrNull;
    final viewingInactive = selectedGoal != null && !selectedGoal.isActive;

    final visibleGoals =
    selectedGoal == null ? activeGoals : <SavingsGoal>[selectedGoal];
    final activeGoalIds = activeGoals.map((g) => g.id).toSet();
    final visibleEntries = selectedGoal != null
        ? SavingsCalculator.filterEntries(
      entries: _entries,
      goalId: selectedGoal.id,
    )
        : SavingsCalculator.filterEntries(
      entries: _entries
          .where((e) => activeGoalIds.contains(e.goalId))
          .toList(),
    );
    final contributions = widget.isPersonal
        ? const <MemberContribution>[]
        : SavingsCalculator.summarizeByMember(visibleEntries);
    final pageTitle = widget.isPersonal ? 'Target Tabungan' : 'Tabungan Bersama';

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
                      pageTitle,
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
                        tooltip: 'Kelola Target Tabungan',
                        icon: const Icon(Icons.savings_outlined),
                        onPressed: _openManageGoalsSheet,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildSummaryCard(
                  context,
                  activeGoals: activeGoals,
                  inactiveGoals: inactiveGoals,
                  selectedGoal: selectedGoal,
                ),
                if (_goals.isEmpty) ...[
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Text(
                            widget.isPersonal
                                ? 'Belum ada target tabungan di Laci Pribadi.'
                                : 'Belum ada target tabungan bersama di ruang ini.',
                            textAlign: TextAlign.center,
                          ),
                          if (widget.canEdit) ...[
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: _openAddGoalDialog,
                              icon: const Icon(Icons.add),
                              label: const Text('Buat Target Pertama'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: const Text('Semua Target'),
                            selected: _selectedGoalId == null,
                            onSelected: (_) =>
                                setState(() => _selectedGoalId = null),
                          ),
                        ),
                        ...activeGoals.map(
                              (goal) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(
                                '${goal.name} (${formatRupiah(_goalBalance(goal.id))})',
                              ),
                              selected: _selectedGoalId == goal.id,
                              onSelected: (_) =>
                                  setState(() => _selectedGoalId = goal.id),
                            ),
                          ),
                        ),
                        if (viewingInactive)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              avatar: const Icon(
                                Icons.archive_outlined,
                                size: 16,
                              ),
                              label: Text(selectedGoal.name),
                              selected: true,
                              onSelected: (_) =>
                                  setState(() => _selectedGoalId = null),
                            ),
                          ),
                        if (widget.canEdit)
                          ActionChip(
                            avatar: const Icon(Icons.add, size: 18),
                            label: const Text('Target'),
                            onPressed: _openAddGoalDialog,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (selectedGoal == null && activeGoals.isEmpty) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            const Text(
                              'Semua target tabungan sedang nonaktif.',
                              textAlign: TextAlign.center,
                            ),
                            if (widget.canEdit) ...[
                              const SizedBox(height: 12),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  FilledButton.icon(
                                    onPressed: _openAddGoalDialog,
                                    icon: const Icon(Icons.add),
                                    label: const Text('Buat Target Baru'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _openManageGoalsSheet,
                                    icon: const Icon(Icons.savings_outlined),
                                    label: const Text('Kelola Target'),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ] else ...[
                    Text(
                      selectedGoal == null
                          ? 'Daftar Target Aktif'
                          : (viewingInactive
                          ? 'Detail Target (Arsip)'
                          : 'Detail Target'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...visibleGoals.map((goal) => _buildGoalCard(goal, now)),
                    if (!widget.isPersonal && contributions.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _buildContributionsCard(context, contributions),
                    ],
                    const SizedBox(height: 20),
                    Text(
                      'Riwayat Setor & Tarik',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (visibleEntries.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Text('Belum ada riwayat setor atau tarik.'),
                        ),
                      )
                    else
                      ...visibleEntries.map(
                            (entry) => _buildEntryTile(
                          entry,
                          allowDelete: !viewingInactive,
                        ),
                      ),
                  ],
                  if (selectedGoal == null && inactiveGoals.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _buildInactiveGoalsSection(context, inactiveGoals),
                  ],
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