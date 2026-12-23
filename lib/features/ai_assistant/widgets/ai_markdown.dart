import 'package:flutter/material.dart';

class AiMarkdownBody extends StatelessWidget {
  final String data;
  final TextStyle? baseStyle;

  const AiMarkdownBody({
    super.key,
    required this.data,
    this.baseStyle,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final defaultStyle = (baseStyle ??
        Theme.of(context).textTheme.bodyMedium ??
        const TextStyle(fontSize: 14))
        .copyWith(
      color: baseStyle?.color ?? colorScheme.onSurface,
      height: 1.45,
    );

    final blocks = _parseBlocks(data);
    if (blocks.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < blocks.length; i++) ...[
          _buildBlock(context, blocks[i], defaultStyle, colorScheme),
          if (i < blocks.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildBlock(
      BuildContext context,
      _MdBlock block,
      TextStyle baseStyle,
      ColorScheme colorScheme,
      ) {
    switch (block.type) {
      case _MdBlockType.heading:
        final level = block.level;
        final fontSize = switch (level) {
          1 => (baseStyle.fontSize ?? 14) + 5,
          2 => (baseStyle.fontSize ?? 14) + 3,
          3 => (baseStyle.fontSize ?? 14) + 1.5,
          _ => (baseStyle.fontSize ?? 14) + 0.5,
        };
        return Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 2),
          child: Text.rich(
            TextSpan(
              children: _parseInlineSpans(
                block.text,
                baseStyle.copyWith(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
                colorScheme,
              ),
            ),
          ),
        );

      case _MdBlockType.hr:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Divider(
            height: 1,
            thickness: 1,
            color: colorScheme.outlineVariant,
          ),
        );

      case _MdBlockType.codeBlock:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              block.text,
              style: baseStyle.copyWith(
                fontFamily: 'monospace',
                fontSize: (baseStyle.fontSize ?? 14) - 1,
                height: 1.4,
              ),
            ),
          ),
        );

      case _MdBlockType.blockquote:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: colorScheme.primary, width: 3),
            ),
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: const BorderRadius.only(
              topRight: Radius.circular(8),
              bottomRight: Radius.circular(8),
            ),
          ),
          child: AiMarkdownBody(
            data: block.text,
            baseStyle: baseStyle.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        );

      case _MdBlockType.bulletItem:
        final bulletChar = block.level == 0 ? '•' : '◦';
        return Padding(
          padding: EdgeInsets.only(left: (block.level * 14).toDouble()),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 16,
                child: Text(
                  bulletChar,
                  style: baseStyle.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: _parseInlineSpans(
                      block.text,
                      baseStyle,
                      colorScheme,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

      case _MdBlockType.orderedItem:
        return Padding(
          padding: EdgeInsets.only(left: (block.level * 14).toDouble()),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 22),
                child: Text(
                  '${block.orderLabel}.',
                  style: baseStyle.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: _parseInlineSpans(
                      block.text,
                      baseStyle,
                      colorScheme,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

      case _MdBlockType.table:
        return _buildTable(block, baseStyle, colorScheme);

      case _MdBlockType.paragraph:
        return Text.rich(
          TextSpan(
            children: _parseInlineSpans(block.text, baseStyle, colorScheme),
          ),
        );
    }
  }

  Widget _buildTable(
      _MdBlock block,
      TextStyle baseStyle,
      ColorScheme colorScheme,
      ) {
    final headers = block.headers;
    final colCount = headers.length;
    if (colCount == 0) return const SizedBox.shrink();

    final cellStyle = baseStyle.copyWith(
      fontSize: (baseStyle.fontSize ?? 14) - 1,
      height: 1.35,
    );
    final headerStyle = cellStyle.copyWith(fontWeight: FontWeight.w700);

    TextAlign alignAt(int index) {
      if (index < block.alignments.length) return block.alignments[index];
      return TextAlign.left;
    }

    TableCell buildCell(
        String text, {
          required TextStyle style,
          required TextAlign align,
          Color? bgColor,
        }) {
      return TableCell(
        verticalAlignment: TableCellVerticalAlignment.middle,
        child: Container(
          color: bgColor,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Text.rich(
            TextSpan(children: _parseInlineSpans(text, style, colorScheme)),
            textAlign: align,
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder(
            horizontalInside: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.7),
              width: 0.8,
            ),
          ),
          children: [
            TableRow(
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
              ),
              children: [
                for (int c = 0; c < colCount; c++)
                  buildCell(
                    headers[c],
                    style: headerStyle,
                    align: alignAt(c),
                  ),
              ],
            ),
            for (int r = 0; r < block.rows.length; r++)
              TableRow(
                decoration: BoxDecoration(
                  color: r.isOdd
                      ? colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.25)
                      : Colors.transparent,
                ),
                children: [
                  for (int c = 0; c < colCount; c++)
                    buildCell(
                      c < block.rows[r].length ? block.rows[r][c] : '',
                      style: cellStyle,
                      align: alignAt(c),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

enum _MdBlockType {
  heading,
  hr,
  codeBlock,
  blockquote,
  bulletItem,
  orderedItem,
  table,
  paragraph,
}

class _MdBlock {
  final _MdBlockType type;
  final String text;
  final int level;
  final String orderLabel;
  final List<String> headers;
  final List<TextAlign> alignments;
  final List<List<String>> rows;

  const _MdBlock(
      this.type, {
        this.text = '',
        this.level = 0,
        this.orderLabel = '',
        this.headers = const [],
        this.alignments = const [],
        this.rows = const [],
      });
}

final _headingRe = RegExp(r'^(#{1,4})\s+(.+)$');
final _hrRe = RegExp(r'^(-{3,}|\*{3,}|_{3,})$');
final _bulletRe = RegExp(r'^(\s*)([-*•])\s+(.+)$');
final _orderedRe = RegExp(r'^(\s*)(\d+)\.\s+(.+)$');
final _tableSepRe =
RegExp(r'^\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)+\|?$');

bool _isTableSeparator(String line) => _tableSepRe.hasMatch(line.trim());

List<String> _splitTableRow(String line) {
  var s = line.trim();
  if (s.startsWith('|')) s = s.substring(1);
  if (s.endsWith('|') && !s.endsWith(r'\|')) {
    s = s.substring(0, s.length - 1);
  }

  final cells = <String>[];
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (s[i] == r'\' && i + 1 < s.length && s[i + 1] == '|') {
      buf.write('|');
      i++;
      continue;
    }
    if (s[i] == '|') {
      cells.add(buf.toString().trim());
      buf.clear();
      continue;
    }
    buf.write(s[i]);
  }
  cells.add(buf.toString().trim());
  return cells;
}

List<TextAlign> _parseTableAlignments(String sepLine) {
  return _splitTableRow(sepLine).map((raw) {
    final t = raw.trim();
    final left = t.startsWith(':');
    final right = t.endsWith(':');
    if (left && right) return TextAlign.center;
    if (right) return TextAlign.right;
    return TextAlign.left;
  }).toList();
}

List<_MdBlock> _parseBlocks(String raw) {
  final lines = raw
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n');
  final blocks = <_MdBlock>[];
  final paragraphBuf = <String>[];

  void flushParagraph() {
    if (paragraphBuf.isNotEmpty) {
      blocks.add(
        _MdBlock(_MdBlockType.paragraph, text: paragraphBuf.join('\n')),
      );
      paragraphBuf.clear();
    }
  }

  int i = 0;
  while (i < lines.length) {
    final line = lines[i];
    final trimmed = line.trim();

    if (trimmed.isEmpty) {
      flushParagraph();
      i++;
      continue;
    }

    if (trimmed.startsWith('```')) {
      flushParagraph();
      final codeLines = <String>[];
      i++;
      while (i < lines.length && !lines[i].trim().startsWith('```')) {
        codeLines.add(lines[i]);
        i++;
      }
      if (i < lines.length) i++;
      blocks.add(_MdBlock(_MdBlockType.codeBlock, text: codeLines.join('\n')));
      continue;
    }

    if (_hrRe.hasMatch(trimmed)) {
      flushParagraph();
      blocks.add(const _MdBlock(_MdBlockType.hr));
      i++;
      continue;
    }

    final headingMatch = _headingRe.firstMatch(trimmed);
    if (headingMatch != null) {
      flushParagraph();
      blocks.add(
        _MdBlock(
          _MdBlockType.heading,
          level: headingMatch.group(1)!.length,
          text: headingMatch.group(2)!.trim(),
        ),
      );
      i++;
      continue;
    }

    if (i + 1 < lines.length &&
        line.contains('|') &&
        _isTableSeparator(lines[i + 1])) {
      flushParagraph();
      final headers = _splitTableRow(line);
      final alignments = _parseTableAlignments(lines[i + 1]);
      i += 2;
      final rows = <List<String>>[];
      while (i < lines.length &&
          lines[i].trim().isNotEmpty &&
          lines[i].contains('|')) {
        final cells = _splitTableRow(lines[i]);
        while (cells.length < headers.length) {
          cells.add('');
        }
        rows.add(cells);
        i++;
      }
      blocks.add(
        _MdBlock(
          _MdBlockType.table,
          headers: headers,
          alignments: alignments,
          rows: rows,
        ),
      );
      continue;
    }

    if (trimmed.startsWith('>')) {
      flushParagraph();
      final quoteLines = <String>[];
      while (i < lines.length && lines[i].trim().startsWith('>')) {
        final q = lines[i].trim();
        quoteLines.add(q.replaceFirst(RegExp(r'^>\s?'), ''));
        i++;
      }
      blocks.add(
        _MdBlock(_MdBlockType.blockquote, text: quoteLines.join('\n')),
      );
      continue;
    }

    final bulletMatch = _bulletRe.firstMatch(line);
    if (bulletMatch != null) {
      flushParagraph();
      final indent = (bulletMatch.group(1)!.length ~/ 2).clamp(0, 3);
      blocks.add(
        _MdBlock(
          _MdBlockType.bulletItem,
          level: indent,
          text: bulletMatch.group(3)!.trim(),
        ),
      );
      i++;
      continue;
    }

    final orderedMatch = _orderedRe.firstMatch(line);
    if (orderedMatch != null) {
      flushParagraph();
      final indent = (orderedMatch.group(1)!.length ~/ 2).clamp(0, 3);
      blocks.add(
        _MdBlock(
          _MdBlockType.orderedItem,
          level: indent,
          orderLabel: orderedMatch.group(2)!,
          text: orderedMatch.group(3)!.trim(),
        ),
      );
      i++;
      continue;
    }

    paragraphBuf.add(trimmed);
    i++;
  }

  flushParagraph();
  return blocks;
}

int _findClosingMarker(String text, String marker, int start) {
  int j = start;
  while (j <= text.length - marker.length) {
    if (text[j] == '`') {
      final closeCode = text.indexOf('`', j + 1);
      if (closeCode != -1) {
        j = closeCode + 1;
        continue;
      }
    }
    if (text.startsWith(marker, j)) {
      return j;
    }
    j++;
  }
  return -1;
}

int _findClosingSingleStar(String text, int start) {
  int j = start;
  while (j < text.length) {
    if (text[j] == '`') {
      final closeCode = text.indexOf('`', j + 1);
      if (closeCode != -1) {
        j = closeCode + 1;
        continue;
      }
    }
    if (text.startsWith('**', j)) {
      j += 2;
      continue;
    }
    if (text[j] == '*' && j > start && text[j - 1].trim().isNotEmpty) {
      return j;
    }
    j++;
  }
  return -1;
}

List<InlineSpan> _parseInlineSpans(
    String text,
    TextStyle baseStyle,
    ColorScheme colorScheme,
    ) {
  final spans = <InlineSpan>[];
  final buffer = StringBuffer();

  void flush() {
    if (buffer.isNotEmpty) {
      spans.add(TextSpan(text: buffer.toString(), style: baseStyle));
      buffer.clear();
    }
  }

  int i = 0;
  while (i < text.length) {
    final ch = text[i];

    if (ch == '`') {
      final close = text.indexOf('`', i + 1);
      if (close > i + 1) {
        flush();
        spans.add(
          TextSpan(
            text: text.substring(i + 1, close),
            style: baseStyle.copyWith(
              fontFamily: 'monospace',
              fontSize: (baseStyle.fontSize ?? 14) - 1,
              backgroundColor: colorScheme.surfaceContainerHighest,
            ),
          ),
        );
        i = close + 1;
        continue;
      }
    }

    if (text.startsWith('***', i)) {
      final close = _findClosingMarker(text, '***', i + 3);
      if (close > i + 3) {
        flush();
        spans.addAll(
          _parseInlineSpans(
            text.substring(i + 3, close),
            baseStyle.copyWith(
              fontWeight: FontWeight.w700,
              fontStyle: FontStyle.italic,
            ),
            colorScheme,
          ),
        );
        i = close + 3;
        continue;
      }
    }

    if (text.startsWith('**', i)) {
      final close = _findClosingMarker(text, '**', i + 2);
      if (close > i + 2) {
        flush();
        spans.addAll(
          _parseInlineSpans(
            text.substring(i + 2, close),
            baseStyle.copyWith(fontWeight: FontWeight.w700),
            colorScheme,
          ),
        );
        i = close + 2;
        continue;
      }
    }

    if (ch == '*' &&
        i + 1 < text.length &&
        text[i + 1] != '*' &&
        text[i + 1].trim().isNotEmpty) {
      final close = _findClosingSingleStar(text, i + 1);
      if (close > i + 1) {
        flush();
        spans.addAll(
          _parseInlineSpans(
            text.substring(i + 1, close),
            baseStyle.copyWith(fontStyle: FontStyle.italic),
            colorScheme,
          ),
        );
        i = close + 1;
        continue;
      }
    }

    buffer.write(ch);
    i++;
  }

  flush();
  return spans;
}