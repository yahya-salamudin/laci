const List<String> _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

String formatRupiah(int amount) {
  final isNegative = amount < 0;
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }
  return '${isNegative ? '-' : ''}Rp$buffer';
}

String formatShortDate(DateTime date, {bool includeYear = false}) {
  final day = date.day.toString().padLeft(2, '0');
  final month = _monthNames[date.month - 1];
  return includeYear ? '$day $month ${date.year}' : '$day $month';
}

String formatDateTime(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '$day/$month $hour:$minute';
}

String formatDateRangeLabel(DateTime start, DateTime end) {
  final sameDay = start.year == end.year &&
      start.month == end.month &&
      start.day == end.day;
  if (sameDay) {
    return formatShortDate(start, includeYear: true);
  }
  if (start.year == end.year) {
    return '${formatShortDate(start)} – ${formatShortDate(end, includeYear: true)}';
  }
  return '${formatShortDate(start, includeYear: true)} – ${formatShortDate(end, includeYear: true)}';
}