import 'package:flutter/services.dart';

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

String _groupThousands(String digits) {
  final buffer = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

String formatRupiah(int amount) {
  final isNegative = amount < 0;
  return '${isNegative ? '-' : ''}Rp${_groupThousands(amount.abs().toString())}';
}

String formatRupiahDigits(int amount) {
  final isNegative = amount < 0;
  return '${isNegative ? '-' : ''}${_groupThousands(amount.abs().toString())}';
}

int? parseRupiahDigits(String raw) {
  final cleaned = raw.trim().replaceAll('.', '');
  if (cleaned.isEmpty) return null;
  return int.tryParse(cleaned);
}

class RupiahInputFormatter extends TextInputFormatter {
  const RupiahInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digitsOnly = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
        composing: TextRange.empty,
      );
    }

    final rawBase = newValue.selection.baseOffset;
    int digitsBeforeCursor = 0;
    if (rawBase < 0) {
      digitsBeforeCursor = digitsOnly.length;
    } else {
      final limit = rawBase.clamp(0, newValue.text.length);
      for (int i = 0; i < limit; i++) {
        final code = newValue.text.codeUnitAt(i);
        if (code >= 48 && code <= 57) {
          digitsBeforeCursor++;
        }
      }
    }

    final normalized = digitsOnly.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final removedLeadingZeros = digitsOnly.length - normalized.length;
    final adjustedDigitsBeforeCursor =
        (digitsBeforeCursor - removedLeadingZeros).clamp(0, normalized.length);

    final formatted = _groupThousands(normalized);

    int newCursorOffset = 0;
    int seenDigits = 0;
    while (newCursorOffset < formatted.length &&
        seenDigits < adjustedDigitsBeforeCursor) {
      final code = formatted.codeUnitAt(newCursorOffset);
      if (code >= 48 && code <= 57) {
        seenDigits++;
      }
      newCursorOffset++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCursorOffset),
      composing: TextRange.empty,
    );
  }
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