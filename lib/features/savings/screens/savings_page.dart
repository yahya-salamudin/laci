import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../../../core/laci_skeleton.dart';
import '../../../core/laci_theme.dart';
import '../../../core/laci_widgets.dart';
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
  static const int _initialHistoryLimit = 5;

  late final SavingsRepository _repository;
  final List<SavingsGoal> _goals = [];
  final List<SavingsEntry> _entries = [];

  String? _selectedGoalId;
  bool _showAllEntries = false;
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
              backgroundColor: LaciColors.danger,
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
          _showAllEntries = false;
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
          setState(() {
            _selectedGoalId = goal.id;
            _showAllEntries = false;
          });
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
              backgroundColor: LaciColors.danger,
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

    final pct = (eval.progress * 100).toStringAsFixed(0);
    return LaciPillBadge(
      label: '$pct%',
      backgroundColor:
          eval.isCompleted ? LaciColors.positive : LaciColors.surfaceMuted,
      textColor: eval.isCompleted ? Colors.white : LaciColors.ink,
    );
  }

  Widget _buildSummaryCard(
    BuildContext context, {
    required List<SavingsGoal> activeGoals,
    required List<SavingsGoal> inactiveGoals,
    required SavingsGoal? selectedGoal,
  }) {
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

    final isArchivedView = selectedGoal != null && !selectedGoal.isActive;
    final title = selectedGoal == null
        ? (widget.isPersonal
            ? 'Total Tabungan Aktif'
            : 'Tabungan Bersama Aktif')
        : (selectedGoal.isActive
            ? 'Terkumpul · ${selectedGoal.name}'
            : 'Arsip · ${selectedGoal.name}');

    return LaciSurfaceCard(
      borderRadius: 26,
      color: isArchivedView ? LaciColors.surfaceSoft : LaciColors.surface,
      padding: const EdgeInsets.all(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: LaciColors.inkSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatRupiah(collected),
                    style: laciNumberStyle(
                      context,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.9,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Target: ${formatRupiah(target)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: LaciColors.inkSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (selectedGoal == null && activeGoals.isNotEmpty)
                      LaciPillBadge(
                        label: '$completedActiveCount/${activeGoals.length} tercapai',
                        backgroundColor: completedActiveCount == activeGoals.length
                            ? LaciColors.positive
                            : LaciColors.positiveSoft,
                        textColor: completedActiveCount == activeGoals.length
                            ? Colors.white
                            : LaciColors.positiveDark,
                      ),
                    if (selectedGoal == null && inactiveGoals.isNotEmpty)
                      LaciPillBadge(
                        label: '${inactiveGoals.length} nonaktif',
                        backgroundColor: LaciColors.surfaceMuted,
                        textColor: LaciColors.inkSecondary,
                      ),
                    if (isArchivedView)
                      LaciPillBadge(
                        label: selectedGoal.effectiveInactiveReasonLabel(collected),
                        backgroundColor: LaciColors.orangeSoft,
                        textColor: LaciColors.orangeDark,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          LaciArcGauge(
            progress: progress,
            centerText: target > 0 ? '$pct%' : '—',
            size: 104,
            hasData: target > 0,
            invertedColors: true,
          ),
        ],
      ),
    );
  }

  Widget _buildGoalCard(SavingsGoal goal, DateTime now) {
    final balance = _goalBalance(goal.id);
    final eval = SavingsCalculator.evaluateGoal(goal, balance, now: now);
    final hasHistory = SavingsCalculator.isGoalUsed(goal.id, _entries);
    final canReactivate = goal.canReactivate(balance);

    String? dueHint;
    if (goal.isActive && !eval.isCompleted && eval.nextDueDate != null) {
      if (goal.cadence == SavingsCadence.weekly && goal.anchorDay != null) {
        dueHint =
            'Tiap ${SavingsCalculator.weekdayName(goal.anchorDay!)} '
            '· Berikutnya ${SavingsCalculator.formatShortDate(eval.nextDueDate!)}';
      } else if (goal.cadence == SavingsCadence.monthly &&
          goal.anchorDay != null) {
        dueHint = 'Tiap tanggal ${goal.anchorDay} '
            '· Berikutnya ${SavingsCalculator.formatShortDate(eval.nextDueDate!)}';
      }
    }

    return LaciSurfaceCard(
      borderRadius: 22,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: eval.isCompleted
                      ? LaciColors.positiveSoft
                      : LaciColors.orangeSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  eval.isCompleted
                      ? Icons.emoji_events_outlined
                      : Icons.savings_outlined,
                  size: 19,
                  color: eval.isCompleted
                      ? LaciColors.positiveDark
                      : LaciColors.orangeDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      goal.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15.5,
                        color: LaciColors.ink,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${formatRupiah(balance)} / ${formatRupiah(goal.targetAmount)}',
                      style: laciNumberStyle(
                        context,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: LaciColors.inkSecondary,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _buildGoalStatusBadge(context, goal, eval, balance, now),
              if (widget.canEdit && goal.isActive)
                PopupMenuButton<String>(
                  tooltip: 'Opsi target',
                  icon: const Icon(
                    Icons.more_vert_rounded,
                    size: 20,
                    color: LaciColors.inkSecondary,
                  ),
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
                          Icon(Icons.edit_outlined, size: 19),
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
                            Icon(Icons.archive_outlined, size: 19),
                            SizedBox(width: 10),
                            Text('Nonaktifkan Target'),
                          ],
                        ),
                      )
                    else
                      const PopupMenuItem<String>(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline_rounded,
                              size: 19,
                              color: LaciColors.danger,
                            ),
                            SizedBox(width: 10),
                            Text(
                              'Hapus Target',
                              style: TextStyle(color: LaciColors.danger),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 14),
          LaciTickBar(
            progress: eval.progress,
            totalTicks: 26,
            height: 10,
            activeColor:
                eval.isCompleted ? LaciColors.positive : LaciColors.orangeDeep,
          ),
          const SizedBox(height: 10),
          Text(
            _scheduleText(goal, eval, balance, now),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: LaciColors.inkSecondary,
                ),
          ),
          if (!goal.isActive && goal.deactivatedAt != null) ...[
            const SizedBox(height: 3),
            Text(
              'Nonaktif sejak ${SavingsCalculator.formatDateTimeShort(goal.deactivatedAt!)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (dueHint != null) ...[
            const SizedBox(height: 3),
            Row(
              children: [
                const Icon(
                  Icons.event_repeat_rounded,
                  size: 13.5,
                  color: LaciColors.inkTertiary,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    dueHint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ],
          if (goal.note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              goal.note,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontStyle: FontStyle.italic,
                  ),
            ),
          ],
          if (widget.canEdit && goal.isActive) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openAddEntrySheet(
                      goalId: goal.id,
                      type: SavingsEntryType.withdraw,
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                    ),
                    icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                    label: const Text('Tarik'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _openAddEntrySheet(
                      goalId: goal.id,
                      type: SavingsEntryType.deposit,
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                    ),
                    icon: const Icon(Icons.arrow_downward_rounded, size: 16),
                    label: const Text('Setor'),
                  ),
                ),
              ],
            ),
          ],
          if (!goal.isActive) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    canReactivate
                        ? 'Riwayat bersifat arsip selama nonaktif.'
                        : 'Target sudah mencapai 100% sehingga tidak dapat diaktifkan kembali.',
                    style: TextStyle(
                      fontSize: 12,
                      color: canReactivate
                          ? LaciColors.inkSecondary
                          : LaciColors.positiveDark,
                      fontWeight: canReactivate
                          ? FontWeight.normal
                          : FontWeight.w600,
                    ),
                  ),
                ),
                if (widget.canEdit && canReactivate) ...[
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => _confirmAndSetGoalActive(goal, true),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    icon: const Icon(Icons.unarchive_outlined, size: 16),
                    label: const Text('Aktifkan'),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInactiveGoalsSection(
    BuildContext context,
    List<SavingsGoal> inactiveGoals,
  ) {
    return LaciSurfaceCard(
      borderRadius: 22,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: LaciColors.surfaceMuted,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.archive_outlined,
              size: 18,
              color: LaciColors.ink,
            ),
          ),
          title: Text(
            'Target Nonaktif (${inactiveGoals.length})',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
          ),
          subtitle: Text(
            'Ketuk target untuk melihat riwayat arsipnya.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          children: inactiveGoals.map((goal) {
            final balance = _goalBalance(goal.id);
            final fillPct = SavingsCalculator.fillPercent(goal, balance);
            final reason = goal.effectiveInactiveReason(balance);
            final isCompleted = reason == SavingsInactiveReason.completed;

            return ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 2,
              ),
              title: Text(
                goal.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${formatRupiah(balance)} / ${formatRupiah(goal.targetAmount)} '
                '(${fillPct.toStringAsFixed(0)}%)',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              trailing: LaciPillBadge(
                label: reason.label,
                backgroundColor: isCompleted
                    ? LaciColors.positiveSoft
                    : LaciColors.orangeSoft,
                textColor: isCompleted
                    ? LaciColors.positiveDark
                    : LaciColors.orangeDark,
              ),
              onTap: () => setState(() {
                _selectedGoalId = goal.id;
                _showAllEntries = false;
              }),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildContributionsCard(
    BuildContext context,
    List<MemberContribution> contributions,
  ) {
    final positiveTotal = contributions
        .where((c) => c.netAmount > 0)
        .fold<int>(0, (sum, c) => sum + c.netAmount);

    return LaciSurfaceCard(
      borderRadius: 22,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Kontribusi Anggota',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 12),
          ...contributions.map((member) {
            final ratio = positiveTotal > 0 && member.netAmount > 0
                ? (member.netAmount / positiveTotal).clamp(0.0, 1.0)
                : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LaciMonogramDot(
                    label: member.displayName,
                    size: 34,
                    hasRing: false,
                    backgroundColor: LaciColors.surfaceMuted,
                    textColor: LaciColors.ink,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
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
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                            Text(
                              formatRupiah(member.netAmount),
                              style: laciNumberStyle(
                                context,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LaciTickBar(
                          progress: ratio,
                          totalTicks: 22,
                          height: 7,
                          activeColor: LaciColors.positive,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${member.entryCount} catatan · '
                          'Setor ${formatRupiah(member.totalDeposit)}'
                          '${member.totalWithdraw > 0 ? ' · Tarik ${formatRupiah(member.totalWithdraw)}' : ''}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildEntryTile(SavingsEntry entry, {required bool allowDelete}) {
    final isDeposit = entry.isDeposit;
    final goalName = _goalName(entry.goalId);
    final subtitleParts = <String>[
      if (_selectedGoalId == null) goalName,
      if (!widget.isPersonal) entry.createdByName,
      SavingsCalculator.formatDateTimeShort(entry.createdAt),
    ];

    return LaciSurfaceCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderRadius: 20,
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color:
                  isDeposit ? LaciColors.positiveSoft : LaciColors.dangerSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              isDeposit
                  ? Icons.arrow_downward_rounded
                  : Icons.arrow_upward_rounded,
              color:
                  isDeposit ? LaciColors.positiveDark : LaciColors.dangerDark,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.note.isNotEmpty
                      ? entry.note
                      : (isDeposit ? 'Setor tabungan' : 'Tarik tabungan'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitleParts.join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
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
                '${isDeposit ? '+' : '-'}${formatRupiah(entry.amount)}',
                style: laciNumberStyle(
                  context,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: isDeposit ? LaciColors.positiveDark : LaciColors.ink,
                  letterSpacing: -0.2,
                ),
              ),
              if (widget.canEdit && allowDelete) ...[
                const SizedBox(height: 2),
                Tooltip(
                  message: 'Hapus',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _confirmAndDeleteEntry(entry),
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
      backgroundColor: Colors.transparent,
      body: _buildBody(context),
      floatingActionButton: showFab
          ? FloatingActionButton.extended(
              onPressed: () => _openAddEntrySheet(),
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Setor'),
            )
          : null,
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading) {
      return const LaciSavingsSkeleton();
    }

    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: LaciSurfaceCard(
            borderRadius: 24,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(
                    color: LaciColors.dangerSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.cloud_off_rounded,
                    size: 26,
                    color: LaciColors.danger,
                  ),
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
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Coba Lagi'),
                ),
              ],
            ),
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
    final hasMoreEntries = visibleEntries.length > _initialHistoryLimit;
    final displayedEntries = (_showAllEntries || !hasMoreEntries)
        ? visibleEntries
        : visibleEntries.take(_initialHistoryLimit).toList();

    return Column(
      children: [
        if (_isSyncing) const LaciSyncSkeletonBar(),
        Expanded(
          child: RefreshIndicator(
            color: LaciColors.ink,
            onRefresh: _loadData,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
              children: [
                Row(
                  children: [
                    Text(
                      pageTitle,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    if (!widget.canEdit) ...[
                      const SizedBox(width: 8),
                      const LaciPillBadge(
                        label: 'Hanya lihat',
                        backgroundColor: LaciColors.orangeSoft,
                        textColor: LaciColors.orangeDark,
                      ),
                    ],
                    const Spacer(),
                    LaciHeaderIconButton(
                      icon: Icons.refresh_rounded,
                      tooltip: 'Segarkan Data',
                      size: 38,
                      onPressed: _isSyncing ? null : _loadData,
                    ),
                    if (widget.canEdit) ...[
                      const SizedBox(width: 8),
                      LaciHeaderIconButton(
                        icon: Icons.savings_outlined,
                        tooltip: 'Kelola Target Tabungan',
                        size: 38,
                        onPressed: _openManageGoalsSheet,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                _buildSummaryCard(
                  context,
                  activeGoals: activeGoals,
                  inactiveGoals: inactiveGoals,
                  selectedGoal: selectedGoal,
                ),
                if (_goals.isEmpty) ...[
                  const SizedBox(height: 14),
                  LaciWarmBanner(
                    title: 'Mulai target tabungan pertamamu',
                    subtitle: widget.isPersonal
                        ? 'Tentukan impian, pasang jadwal setor, dan pantau progresnya tiap hari.'
                        : 'Ajak anggota menabung bareng dengan progres yang transparan.',
                    actionLabel: widget.canEdit ? 'Buat Target' : null,
                    onAction: widget.canEdit ? _openAddGoalDialog : null,
                    icon: Icons.savings_rounded,
                  ),
                ] else ...[
                  const SizedBox(height: 16),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: const Text('Semua Target'),
                            showCheckmark: false,
                            selected: _selectedGoalId == null,
                            onSelected: (_) => setState(() {
                              _selectedGoalId = null;
                              _showAllEntries = false;
                            }),
                          ),
                        ),
                        ...activeGoals.map(
                          (goal) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(
                                '${goal.name} (${formatRupiah(_goalBalance(goal.id))})',
                              ),
                              showCheckmark: false,
                              selected: _selectedGoalId == goal.id,
                              onSelected: (_) => setState(() {
                                _selectedGoalId = goal.id;
                                _showAllEntries = false;
                              }),
                            ),
                          ),
                        ),
                        if (viewingInactive)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              avatar: const Icon(
                                Icons.archive_outlined,
                                size: 15,
                                color: Colors.white,
                              ),
                              showCheckmark: false,
                              label: Text(selectedGoal.name),
                              selected: true,
                              onSelected: (_) => setState(() {
                                _selectedGoalId = null;
                                _showAllEntries = false;
                              }),
                            ),
                          ),
                        if (widget.canEdit)
                          ActionChip(
                            avatar: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Target'),
                            onPressed: _openAddGoalDialog,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (selectedGoal == null && activeGoals.isEmpty)
                    LaciSurfaceCard(
                      borderRadius: 22,
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          const Text(
                            'Semua target tabungan sedang nonaktif.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontWeight: FontWeight.w600),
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
                                  icon: const Icon(Icons.add_rounded, size: 17),
                                  label: const Text('Buat Target Baru'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _openManageGoalsSheet,
                                  icon: const Icon(
                                    Icons.savings_outlined,
                                    size: 17,
                                  ),
                                  label: const Text('Kelola Target'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    )
                  else ...[
                    Text(
                      selectedGoal == null
                          ? 'Daftar Target Aktif'
                          : (viewingInactive
                              ? 'Detail Target (Arsip)'
                              : 'Detail Target'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 10),
                    ...visibleGoals.map((goal) => _buildGoalCard(goal, now)),
                    if (!widget.isPersonal && contributions.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _buildContributionsCard(context, contributions),
                    ],
                    const SizedBox(height: 20),
                    Text(
                      'Riwayat Setor & Tarik',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 10),
                    if (visibleEntries.isEmpty)
                      LaciSurfaceCard(
                        borderRadius: 20,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 28,
                        ),
                        child: Text(
                          'Belum ada riwayat setor atau tarik.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      )
                    else ...[
                      ...displayedEntries.map(
                        (entry) => _buildEntryTile(
                          entry,
                          allowDelete: !viewingInactive,
                        ),
                      ),
                      if (hasMoreEntries) ...[
                        const SizedBox(height: 4),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              setState(() {
                                _showAllEntries = !_showAllEntries;
                              });
                            },
                            icon: Icon(
                              _showAllEntries
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              size: 20,
                            ),
                            label: Text(
                              _showAllEntries
                                  ? 'Tampilkan $_initialHistoryLimit terbaru'
                                  : 'Lihat semua riwayat (${visibleEntries.length})',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                  if (selectedGoal == null && inactiveGoals.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _buildInactiveGoalsSection(context, inactiveGoals),
                  ],
                ],
                const SizedBox(height: 76),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
