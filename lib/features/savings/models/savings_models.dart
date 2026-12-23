enum SavingsCadence {
  none,
  daily,
  weekly,
  monthly;

  String get id => name;

  String get label {
    switch (this) {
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

  String get unit {
    switch (this) {
      case SavingsCadence.none:
        return 'periode';
      case SavingsCadence.daily:
        return 'hari';
      case SavingsCadence.weekly:
        return 'minggu';
      case SavingsCadence.monthly:
        return 'bulan';
    }
  }

  static SavingsCadence fromId(String? value) {
    switch (value) {
      case 'daily':
        return SavingsCadence.daily;
      case 'weekly':
        return SavingsCadence.weekly;
      case 'monthly':
        return SavingsCadence.monthly;
      case 'none':
      default:
        return SavingsCadence.none;
    }
  }
}

enum SavingsEntryType {
  deposit,
  withdraw;

  String get id => name;

  String get label {
    switch (this) {
      case SavingsEntryType.deposit:
        return 'Setor';
      case SavingsEntryType.withdraw:
        return 'Tarik';
    }
  }

  static SavingsEntryType fromId(String? value) {
    return value == 'withdraw'
        ? SavingsEntryType.withdraw
        : SavingsEntryType.deposit;
  }
}

enum SavingsInactiveReason {
  manual,
  completed;

  String get id => name;

  String get label {
    switch (this) {
      case SavingsInactiveReason.manual:
        return 'Dinonaktifkan manual';
      case SavingsInactiveReason.completed:
        return 'Tercapai 100%';
    }
  }

  static SavingsInactiveReason? fromId(String? raw) {
    if (raw == 'manual') return SavingsInactiveReason.manual;
    if (raw == 'completed') return SavingsInactiveReason.completed;
    return null;
  }
}

class SavingsGoal {
  final String id;
  final String workspaceId;
  final String name;
  final int targetAmount;
  final int initialAmount;
  final DateTime? targetDate;
  final SavingsCadence cadence;
  final int? plannedAmount;
  final int? anchorDay;
  final String note;
  final bool isActive;
  final SavingsInactiveReason? inactiveReason;
  final DateTime? completedAt;
  final DateTime? deactivatedAt;
  final String? createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  const SavingsGoal({
    required this.id,
    required this.workspaceId,
    required this.name,
    required this.targetAmount,
    required this.initialAmount,
    this.targetDate,
    this.cadence = SavingsCadence.none,
    this.plannedAmount,
    this.anchorDay,
    this.note = '',
    this.isActive = true,
    this.inactiveReason,
    this.completedAt,
    this.deactivatedAt,
    this.createdBy,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isManualInactive =>
      !isActive && inactiveReason == SavingsInactiveReason.manual;

  bool get isCompletedInactive =>
      !isActive && inactiveReason == SavingsInactiveReason.completed;

  bool get isPendingAutoDeactivate =>
      isActive && targetAmount > 0 && completedAt != null;

  String get inactiveReasonLabel =>
      inactiveReason?.label ?? 'Dinonaktifkan manual';

  bool isReachedTarget(int currentAmount) =>
      targetAmount > 0 && currentAmount >= targetAmount;

  SavingsInactiveReason effectiveInactiveReason(int currentAmount) {
    if (inactiveReason == SavingsInactiveReason.completed ||
        isReachedTarget(currentAmount)) {
      return SavingsInactiveReason.completed;
    }
    return SavingsInactiveReason.manual;
  }

  bool isEffectivelyCompletedInactive(int currentAmount) =>
      !isActive &&
          effectiveInactiveReason(currentAmount) == SavingsInactiveReason.completed;

  String effectiveInactiveReasonLabel(int currentAmount) =>
      effectiveInactiveReason(currentAmount).label;

  bool canReactivate(int currentAmount) {
    if (isActive) return false;
    if (isCompletedInactive) return false;
    if (isReachedTarget(currentAmount)) return false;
    return true;
  }

  int? daysUntilAutoDeactivate({DateTime? now}) {
    if (!isPendingAutoDeactivate) return null;
    final deadline = completedAt!.add(const Duration(days: 7));
    final diff = deadline.difference(now ?? DateTime.now());
    if (diff.inSeconds <= 0) return 0;
    return (diff.inSeconds / 86400).ceil();
  }
}

class SavingsEntry {
  final String id;
  final String workspaceId;
  final String goalId;
  final SavingsEntryType type;
  final int amount;
  final String note;
  final String source;
  final String? createdBy;
  final String createdByName;
  final DateTime createdAt;

  const SavingsEntry({
    required this.id,
    required this.workspaceId,
    required this.goalId,
    required this.type,
    required this.amount,
    this.note = '',
    this.source = 'manual',
    this.createdBy,
    this.createdByName = 'Pengguna',
    required this.createdAt,
  });

  bool get isDeposit => type == SavingsEntryType.deposit;
}

class SavingsGoalEvaluation {
  final int targetAmount;
  final int currentAmount;
  final int remaining;
  final double progress;
  final bool isCompleted;
  final SavingsCadence cadence;
  final int? plannedAmount;
  final int? suggestedPerPeriod;
  final int? remainingPeriods;
  final DateTime? estimatedCompletionDate;
  final DateTime? nextDueDate;

  const SavingsGoalEvaluation({
    required this.targetAmount,
    required this.currentAmount,
    required this.remaining,
    required this.progress,
    required this.isCompleted,
    required this.cadence,
    this.plannedAmount,
    this.suggestedPerPeriod,
    this.remainingPeriods,
    this.estimatedCompletionDate,
    this.nextDueDate,
  });
}

class MemberContribution {
  final String userId;
  final String displayName;
  final int totalDeposit;
  final int totalWithdraw;
  final int entryCount;

  const MemberContribution({
    required this.userId,
    required this.displayName,
    required this.totalDeposit,
    required this.totalWithdraw,
    required this.entryCount,
  });

  int get netAmount => totalDeposit - totalWithdraw;
}

class SavingsGoalFormResult {
  final String name;
  final int targetAmount;
  final int initialAmount;
  final DateTime? targetDate;
  final SavingsCadence cadence;
  final int? plannedAmount;
  final int? anchorDay;
  final String note;

  const SavingsGoalFormResult({
    required this.name,
    required this.targetAmount,
    required this.initialAmount,
    this.targetDate,
    required this.cadence,
    this.plannedAmount,
    this.anchorDay,
    this.note = '',
  });
}

class SavingsEntryFormResult {
  final String goalId;
  final SavingsEntryType type;
  final int amount;
  final String note;

  const SavingsEntryFormResult({
    required this.goalId,
    required this.type,
    required this.amount,
    required this.note,
  });
}