enum TransactionType { income, expense, transfer }

enum DateFilterPreset { all, today, last7Days, thisMonth, custom }

class DateFilter {
  final DateFilterPreset preset;
  final DateTime? startDate;
  final DateTime? endDate;

  const DateFilter({
    required this.preset,
    this.startDate,
    this.endDate,
  });

  const DateFilter.all()
      : preset = DateFilterPreset.all,
        startDate = null,
        endDate = null;

  const DateFilter.preset(this.preset)
      : startDate = null,
        endDate = null;

  const DateFilter.custom(DateTime start, DateTime end)
      : preset = DateFilterPreset.custom,
        startDate = start,
        endDate = end;
}

enum SavingsCadence { none, daily, weekly, monthly }

// Dipertahankan sementara untuk kompatibilitas dengan wallet_sheets.dart sebelum dirapikan.
enum WalletInactiveReason {
  manual,
  completed;

  String get id => name;

  String get label => 'Nonaktif';

  static WalletInactiveReason? fromId(String? raw) {
    if (raw == 'manual') return WalletInactiveReason.manual;
    if (raw == 'completed') return WalletInactiveReason.completed;
    return null;
  }
}

class Wallet {
  final String id;
  final String name;
  final int initialBalance;
  final int? targetAmount;
  final DateTime? targetDate;
  final SavingsCadence savingsCadence;
  final int? plannedAmount;
  final int? anchorDay;
  final bool isActive;
  final WalletInactiveReason? inactiveReason;
  final DateTime? completedAt;
  final DateTime? deactivatedAt;

  const Wallet({
    required this.id,
    required this.name,
    this.initialBalance = 0,
    this.targetAmount,
    this.targetDate,
    this.savingsCadence = SavingsCadence.none,
    this.plannedAmount,
    this.anchorDay,
    this.isActive = true,
    this.inactiveReason,
    this.completedAt,
    this.deactivatedAt,
  });

  bool get hasTarget => targetAmount != null && targetAmount! > 0;

  bool get isManualInactive => !isActive;

  bool get isCompletedInactive => false;

  bool get isPendingAutoDeactivate => false;

  String get inactiveReasonLabel => 'Nonaktif';

  int? daysUntilAutoDeactivate({DateTime? now}) => null;

  Wallet copyWith({
    String? name,
    int? initialBalance,
    int? targetAmount,
    bool clearTargetAmount = false,
    DateTime? targetDate,
    bool clearTargetDate = false,
    SavingsCadence? savingsCadence,
    int? plannedAmount,
    bool clearPlannedAmount = false,
    int? anchorDay,
    bool clearAnchorDay = false,
    bool? isActive,
    WalletInactiveReason? inactiveReason,
    bool clearInactiveReason = false,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    DateTime? deactivatedAt,
    bool clearDeactivatedAt = false,
  }) {
    return Wallet(
      id: id,
      name: name ?? this.name,
      initialBalance: initialBalance ?? this.initialBalance,
      targetAmount:
      clearTargetAmount ? null : (targetAmount ?? this.targetAmount),
      targetDate: clearTargetDate ? null : (targetDate ?? this.targetDate),
      savingsCadence: savingsCadence ?? this.savingsCadence,
      plannedAmount:
      clearPlannedAmount ? null : (plannedAmount ?? this.plannedAmount),
      anchorDay: clearAnchorDay ? null : (anchorDay ?? this.anchorDay),
      isActive: isActive ?? this.isActive,
      inactiveReason:
      clearInactiveReason ? null : (inactiveReason ?? this.inactiveReason),
      completedAt:
      clearCompletedAt ? null : (completedAt ?? this.completedAt),
      deactivatedAt:
      clearDeactivatedAt ? null : (deactivatedAt ?? this.deactivatedAt),
    );
  }
}

class PaymentSplit {
  final String walletId;
  final int amount;

  const PaymentSplit({
    required this.walletId,
    required this.amount,
  });
}

class TransactionItem {
  final String id;
  final TransactionType type;
  final List<PaymentSplit> splits;
  final String? targetWalletId;
  final String category;
  final String note;
  final String source;
  final String? rawText;
  final DateTime createdAt;

  const TransactionItem({
    required this.id,
    required this.type,
    required this.splits,
    this.targetWalletId,
    required this.category,
    required this.note,
    this.source = 'manual',
    this.rawText,
    required this.createdAt,
  });

  int get totalAmount => splits.fold(0, (sum, s) => sum + s.amount);

  int amountForWallet(String walletId) {
    return splits
        .where((s) => s.walletId == walletId)
        .fold(0, (sum, s) => sum + s.amount);
  }

  int amountForWallets(Set<String> walletIds) {
    return splits
        .where((s) => walletIds.contains(s.walletId))
        .fold(0, (sum, s) => sum + s.amount);
  }

  bool involvesWallet(String walletId) {
    return splits.any((s) => s.walletId == walletId) ||
        targetWalletId == walletId;
  }

  bool involvesAnyWallet(Set<String> walletIds) {
    return splits.any((s) => walletIds.contains(s.walletId)) ||
        (targetWalletId != null && walletIds.contains(targetWalletId));
  }
}