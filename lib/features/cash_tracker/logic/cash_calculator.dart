import '../models/cash_models.dart';

class CategorySummary {
  final String key;
  final String label;
  final int total;
  final int transactionCount;
  final double percentage;

  const CategorySummary({
    required this.key,
    required this.label,
    required this.total,
    required this.transactionCount,
    required this.percentage,
  });
}

class _CategoryBucket {
  final String label;
  int total = 0;
  int count = 0;

  _CategoryBucket(this.label);
}

class WalletGoalSummary {
  final int targetAmount;
  final int currentBalance;
  final int remaining;
  final double progress; // 0.0 - 1.0
  final SavingsCadence cadence;
  final int? plannedAmount;
  final int? suggestedPerPeriod;
  final DateTime? estimatedCompletionDate;
  final int? periodsRemaining;
  final bool isCompleted;

  const WalletGoalSummary({
    required this.targetAmount,
    required this.currentBalance,
    required this.remaining,
    required this.progress,
    required this.cadence,
    this.plannedAmount,
    this.suggestedPerPeriod,
    this.estimatedCompletionDate,
    this.periodsRemaining,
    required this.isCompleted,
  });
}

class CashCalculator {
  static DateTime startOfDay(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  static DateTime endOfDay(DateTime date) {
    return DateTime(date.year, date.month, date.day, 23, 59, 59, 999);
  }

  static (DateTime?, DateTime?) resolveBounds(
      DateFilter filter, {
        DateTime? now,
      }) {
    final current = now ?? DateTime.now();
    switch (filter.preset) {
      case DateFilterPreset.all:
        return (null, null);
      case DateFilterPreset.today:
        return (startOfDay(current), endOfDay(current));
      case DateFilterPreset.last7Days:
        final start = startOfDay(current.subtract(const Duration(days: 6)));
        return (start, endOfDay(current));
      case DateFilterPreset.thisMonth:
        final start = DateTime(current.year, current.month, 1);
        final end = DateTime(current.year, current.month + 1, 0, 23, 59, 59, 999);
        return (start, end);
      case DateFilterPreset.custom:
        if (filter.startDate == null || filter.endDate == null) {
          return (null, null);
        }
        return (startOfDay(filter.startDate!), endOfDay(filter.endDate!));
    }
  }

  static bool matchesDateFilter(
      TransactionItem tx,
      DateFilter filter, {
        DateTime? now,
      }) {
    final (start, end) = resolveBounds(filter, now: now);
    if (start == null || end == null) return true;
    return !tx.createdAt.isBefore(start) && !tx.createdAt.isAfter(end);
  }

  static String walletName(String id, List<Wallet> wallets) {
    final matches = wallets.where((w) => w.id == id);
    return matches.isEmpty ? 'Dompet terhapus' : matches.first.name;
  }

  static bool isWalletUsed(String walletId, List<TransactionItem> transactions) {
    return transactions.any((tx) => tx.involvesWallet(walletId));
  }

  static int walletBalance(
      String walletId,
      List<Wallet> wallets,
      List<TransactionItem> allTransactions,
      ) {
    final matches = wallets.where((w) => w.id == walletId);
    if (matches.isEmpty) return 0;

    int balance = matches.first.initialBalance;
    for (final tx in allTransactions) {
      final part = tx.amountForWallet(walletId);
      if (tx.type == TransactionType.income) {
        balance += part;
      } else if (tx.type == TransactionType.expense) {
        balance -= part;
      } else if (tx.type == TransactionType.transfer) {
        balance -= part;
        if (tx.targetWalletId == walletId) {
          balance += tx.totalAmount;
        }
      }
    }
    return balance;
  }

  static int totalBalance(
      List<Wallet> wallets,
      List<TransactionItem> allTransactions, {
        bool activeOnly = true,
      }) {
    final targetWallets =
    activeOnly ? wallets.where((w) => w.isActive) : wallets;
    return targetWallets.fold(
      0,
          (sum, w) => sum + walletBalance(w.id, wallets, allTransactions),
    );
  }

  static List<TransactionItem> filterTransactions({
    required List<TransactionItem> transactions,
    String? walletId,
    Set<String>? activeWalletIds,
    required DateFilter dateFilter,
    String? categoryKey,
    DateTime? now,
  }) {
    final filtered = transactions.where((tx) {
      final bool walletMatch;
      if (walletId != null) {
        walletMatch = tx.involvesWallet(walletId);
      } else if (activeWalletIds != null) {
        walletMatch = tx.involvesAnyWallet(activeWalletIds);
      } else {
        walletMatch = true;
      }
      final dateMatch = matchesDateFilter(tx, dateFilter, now: now);
      final normalizedCategory = tx.category.trim().isEmpty
          ? 'lainnya'
          : tx.category.trim().toLowerCase();
      final categoryMatch =
          categoryKey == null || normalizedCategory == categoryKey;
      return walletMatch && dateMatch && categoryMatch;
    }).toList();

    filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return filtered;
  }

  static int sumByType({
    required List<TransactionItem> transactions,
    required TransactionType type,
    String? walletId,
    Set<String>? activeWalletIds,
  }) {
    int total = 0;
    for (final tx in transactions) {
      if (tx.type != type) continue;
      if (walletId != null) {
        total += tx.amountForWallet(walletId);
      } else if (activeWalletIds != null) {
        total += tx.amountForWallets(activeWalletIds);
      } else {
        total += tx.totalAmount;
      }
    }
    return total;
  }

  static List<CategorySummary> summarizeExpensesByCategory({
    required List<TransactionItem> transactions,
    String? walletId,
    Set<String>? activeWalletIds,
  }) {
    final Map<String, _CategoryBucket> buckets = {};
    int grandTotal = 0;

    for (final tx in transactions) {
      if (tx.type != TransactionType.expense) continue;
      final amount = walletId != null
          ? tx.amountForWallet(walletId)
          : (activeWalletIds != null
          ? tx.amountForWallets(activeWalletIds)
          : tx.totalAmount);
      if (amount <= 0) continue;

      final label = tx.category.trim().isEmpty ? 'Lainnya' : tx.category.trim();
      final key = label.toLowerCase();

      final bucket = buckets.putIfAbsent(key, () => _CategoryBucket(label));
      bucket.total += amount;
      bucket.count += 1;
      grandTotal += amount;
    }

    final summaries = buckets.entries.map((entry) {
      final percentage = grandTotal == 0 ? 0.0 : entry.value.total / grandTotal;
      return CategorySummary(
        key: entry.key,
        label: entry.value.label,
        total: entry.value.total,
        transactionCount: entry.value.count,
        percentage: percentage,
      );
    }).toList();

    summaries.sort((a, b) => b.total.compareTo(a.total));
    return summaries;
  }

  static WalletGoalSummary? evaluateWalletGoal(
      Wallet wallet,
      int currentBalance, {
        DateTime? now,
      }) {
    final target = wallet.targetAmount;
    if (target == null || target <= 0) return null;

    final current = now ?? DateTime.now();
    final today = startOfDay(current);
    final remaining = (target - currentBalance) < 0 ? 0 : (target - currentBalance);
    final progress = (currentBalance / target).clamp(0.0, 1.0);
    final isCompleted = currentBalance >= target;

    if (isCompleted) {
      return WalletGoalSummary(
        targetAmount: target,
        currentBalance: currentBalance,
        remaining: 0,
        progress: 1.0,
        cadence: wallet.savingsCadence,
        plannedAmount: wallet.plannedAmount,
        isCompleted: true,
      );
    }

    final cadence = wallet.savingsCadence;
    final planned = wallet.plannedAmount;

    if (cadence != SavingsCadence.none && planned != null && planned > 0) {
      final periods = (remaining / planned).ceil();
      final estimatedDate = _addPeriods(today, cadence, periods);
      return WalletGoalSummary(
        targetAmount: target,
        currentBalance: currentBalance,
        remaining: remaining,
        progress: progress,
        cadence: cadence,
        plannedAmount: planned,
        estimatedCompletionDate: estimatedDate,
        periodsRemaining: periods,
        isCompleted: false,
      );
    }

    if (wallet.targetDate != null) {
      final targetDay = startOfDay(wallet.targetDate!);
      final daysLeft = targetDay.difference(today).inDays;
      final effectiveCadence =
      cadence == SavingsCadence.none ? SavingsCadence.monthly : cadence;

      int periods;
      switch (effectiveCadence) {
        case SavingsCadence.daily:
          periods = daysLeft <= 0 ? 1 : daysLeft;
          break;
        case SavingsCadence.weekly:
          periods = daysLeft <= 0 ? 1 : (daysLeft / 7).ceil();
          break;
        case SavingsCadence.monthly:
          final months = (targetDay.year - today.year) * 12 +
              (targetDay.month - today.month) +
              (targetDay.day > today.day ? 1 : 0);
          periods = months <= 0 ? 1 : months;
          break;
        case SavingsCadence.none:
          periods = 1;
      }

      final suggested = (remaining / periods).ceil();
      return WalletGoalSummary(
        targetAmount: target,
        currentBalance: currentBalance,
        remaining: remaining,
        progress: progress,
        cadence: effectiveCadence,
        plannedAmount: planned,
        suggestedPerPeriod: suggested,
        estimatedCompletionDate: targetDay,
        periodsRemaining: periods,
        isCompleted: false,
      );
    }

    return WalletGoalSummary(
      targetAmount: target,
      currentBalance: currentBalance,
      remaining: remaining,
      progress: progress,
      cadence: cadence,
      plannedAmount: planned,
      isCompleted: false,
    );
  }

  static DateTime _addPeriods(
      DateTime start,
      SavingsCadence cadence,
      int count,
      ) {
    switch (cadence) {
      case SavingsCadence.daily:
        return start.add(Duration(days: count));
      case SavingsCadence.weekly:
        return start.add(Duration(days: count * 7));
      case SavingsCadence.monthly:
        final targetMonthTotal = start.month - 1 + count;
        final year = start.year + (targetMonthTotal ~/ 12);
        final month = (targetMonthTotal % 12) + 1;
        final lastDay = DateTime(year, month + 1, 0).day;
        final day = start.day > lastDay ? lastDay : start.day;
        return DateTime(year, month, day);
      case SavingsCadence.none:
        return start;
    }
  }
}