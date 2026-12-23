import '../models/savings_models.dart';

class SavingsCalculator {
  static int goalBalance(SavingsGoal goal, List<SavingsEntry> entries) {
    var total = goal.initialAmount;
    for (final entry in entries) {
      if (entry.goalId != goal.id) continue;
      if (entry.isDeposit) {
        total += entry.amount;
      } else {
        total -= entry.amount;
      }
    }
    return total;
  }

  static int totalCollected(
      List<SavingsGoal> goals,
      List<SavingsEntry> entries,
      ) {
    var total = 0;
    for (final goal in goals) {
      total += goalBalance(goal, entries);
    }
    return total;
  }

  static int totalTarget(List<SavingsGoal> goals) {
    var total = 0;
    for (final goal in goals) {
      total += goal.targetAmount;
    }
    return total;
  }

  static int entryCountForGoal(String goalId, List<SavingsEntry> entries) {
    var count = 0;
    for (final entry in entries) {
      if (entry.goalId == goalId) count++;
    }
    return count;
  }

  static bool isGoalUsed(String goalId, List<SavingsEntry> entries) {
    return entryCountForGoal(goalId, entries) > 0;
  }

  static double fillPercent(SavingsGoal goal, int currentAmount) {
    if (goal.targetAmount <= 0) return 0;
    return ((currentAmount / goal.targetAmount) * 100).clamp(0.0, 999.0);
  }

  static List<SavingsEntry> filterEntries({
    required List<SavingsEntry> entries,
    String? goalId,
  }) {
    final filtered = goalId == null
        ? List<SavingsEntry>.from(entries)
        : entries.where((e) => e.goalId == goalId).toList();
    filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return filtered;
  }

  static List<MemberContribution> summarizeByMember(
      List<SavingsEntry> entries,
      ) {
    final map = <String, _MutableContribution>{};
    for (final entry in entries) {
      final key = entry.createdBy ?? 'system';
      final bucket = map.putIfAbsent(
        key,
            () => _MutableContribution(
          userId: key,
          displayName: entry.createdByName,
        ),
      );
      if (entry.isDeposit) {
        bucket.totalDeposit += entry.amount;
      } else {
        bucket.totalWithdraw += entry.amount;
      }
      bucket.entryCount++;
    }

    final result = map.values
        .map(
          (item) => MemberContribution(
        userId: item.userId,
        displayName: item.displayName,
        totalDeposit: item.totalDeposit,
        totalWithdraw: item.totalWithdraw,
        entryCount: item.entryCount,
      ),
    )
        .toList();

    result.sort((a, b) {
      final byNet = b.netAmount.compareTo(a.netAmount);
      if (byNet != 0) return byNet;
      return b.totalDeposit.compareTo(a.totalDeposit);
    });
    return result;
  }

  static SavingsGoalEvaluation evaluateGoal(
      SavingsGoal goal,
      int currentAmount, {
        DateTime? now,
      }) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final isCompleted = currentAmount >= goal.targetAmount;
    final remaining = isCompleted ? 0 : goal.targetAmount - currentAmount;
    final progress = goal.targetAmount <= 0
        ? 0.0
        : (currentAmount / goal.targetAmount).clamp(0.0, 1.0);

    DateTime? nextDueDate;
    if (!isCompleted) {
      if (goal.cadence == SavingsCadence.daily) {
        nextDueDate = today;
      } else if (goal.cadence == SavingsCadence.weekly &&
          goal.anchorDay != null) {
        nextDueDate = _nextWeeklyDate(today, goal.anchorDay!);
      } else if (goal.cadence == SavingsCadence.monthly &&
          goal.anchorDay != null) {
        nextDueDate = _nextMonthlyDate(today, goal.anchorDay!.clamp(1, 28));
      }
    }

    int? suggestedPerPeriod;
    int? remainingPeriods;
    DateTime? estimatedCompletionDate;

    if (!isCompleted) {
      final hasPlan = goal.cadence != SavingsCadence.none &&
          goal.plannedAmount != null &&
          goal.plannedAmount! > 0;

      if (hasPlan) {
        final periods = (remaining / goal.plannedAmount!).ceil();
        remainingPeriods = periods;
        if (goal.cadence == SavingsCadence.daily) {
          // Mengikuti kalender asli tiap bulan (28/29/30/31)
          estimatedCompletionDate =
              DateTime(today.year, today.month, today.day + periods);
        } else if (goal.cadence == SavingsCadence.weekly) {
          final first = nextDueDate ?? today;
          estimatedCompletionDate = DateTime(
            first.year,
            first.month,
            first.day + (periods - 1) * 7,
          );
        } else if (goal.cadence == SavingsCadence.monthly) {
          final first = nextDueDate ?? today;
          estimatedCompletionDate = _addMonthsSafe(
            first,
            periods - 1,
            (goal.anchorDay ?? first.day).clamp(1, 28),
          );
        }
      } else if (goal.targetDate != null) {
        final target = DateTime(
          goal.targetDate!.year,
          goal.targetDate!.month,
          goal.targetDate!.day,
        );
        estimatedCompletionDate = target;

        if (goal.cadence != SavingsCadence.none) {
          final daysLeft = DateTime.utc(target.year, target.month, target.day)
              .difference(DateTime.utc(today.year, today.month, today.day))
              .inDays;
          if (daysLeft <= 0) {
            remainingPeriods = 1;
            suggestedPerPeriod = remaining;
          } else {
            int periods;
            switch (goal.cadence) {
              case SavingsCadence.daily:
                periods = daysLeft;
                break;
              case SavingsCadence.weekly:
                periods = (daysLeft / 7).ceil();
                break;
              case SavingsCadence.monthly:
                periods = (daysLeft / 30).ceil();
                break;
              case SavingsCadence.none:
                periods = 1;
                break;
            }
            if (periods < 1) periods = 1;
            remainingPeriods = periods;
            suggestedPerPeriod = (remaining / periods).ceil();
          }
        }
      }
    }

    return SavingsGoalEvaluation(
      targetAmount: goal.targetAmount,
      currentAmount: currentAmount,
      remaining: remaining,
      progress: progress,
      isCompleted: isCompleted,
      cadence: goal.cadence,
      plannedAmount: goal.plannedAmount,
      suggestedPerPeriod: suggestedPerPeriod,
      remainingPeriods: remainingPeriods,
      estimatedCompletionDate: estimatedCompletionDate,
      nextDueDate: nextDueDate,
    );
  }

  static String formatShortDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  static String formatDateTimeShort(DateTime date) {
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '${formatShortDate(date)} · $hour.$minute';
  }

  static String weekdayName(int weekday) {
    const days = [
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
    return days[(weekday.clamp(1, 7)) - 1];
  }

  static DateTime _nextWeeklyDate(DateTime today, int anchorWeekday) {
    final targetDay = anchorWeekday.clamp(1, 7);
    final diff = (targetDay - today.weekday + 7) % 7;
    return DateTime(today.year, today.month, today.day + diff);
  }

  static DateTime _nextMonthlyDate(DateTime today, int anchorDay) {
    final safeAnchor = anchorDay.clamp(1, 28);
    final candidate = _addMonthsSafe(today, 0, safeAnchor);
    if (!candidate.isBefore(today)) return candidate;
    return _addMonthsSafe(today, 1, safeAnchor);
  }

  static DateTime _addMonthsSafe(DateTime base, int months, int? desiredDay) {
    final totalMonths = base.month - 1 + months;
    final year = base.year + (totalMonths ~/ 12);
    final month = (totalMonths % 12) + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    final day = (desiredDay ?? base.day).clamp(1, lastDay);
    return DateTime(year, month, day);
  }
}

class _MutableContribution {
  final String userId;
  final String displayName;
  int totalDeposit = 0;
  int totalWithdraw = 0;
  int entryCount = 0;

  _MutableContribution({
    required this.userId,
    required this.displayName,
  });
}