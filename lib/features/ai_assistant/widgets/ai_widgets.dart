import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/ai_models.dart';
import 'ai_markdown.dart';

class AiQuotaBanner extends StatelessWidget {
  final AiQuotaStatus? quota;
  final bool isLoading;
  final VoidCallback onRefresh;

  const AiQuotaBanner({
    super.key,
    required this.quota,
    required this.isLoading,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final data = quota;

    if (data == null || data.isUnlimited || !data.isExhausted) {
      return const SizedBox.shrink();
    }

    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.error.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.hourglass_bottom_rounded,
              size: 18,
              color: colorScheme.error,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kuota harian Asisten AI sudah habis',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Kuota akan direset otomatis pukul 00.00 WIB. '
                      'Anda dapat melanjutkan percakapan setelah waktu reset.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onErrorContainer.withValues(alpha: 0.9),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Periksa status kuota',
            icon: isLoading
                ? SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colorScheme.onErrorContainer,
              ),
            )
                : Icon(
              Icons.refresh_rounded,
              size: 18,
              color: colorScheme.onErrorContainer,
            ),
            onPressed: isLoading ? null : onRefresh,
          ),
        ],
      ),
    );
  }
}

class AiMessageBubble extends StatelessWidget {
  final AiMessage message;
  final List<AiPendingAction> attachedActions;
  final String? processingActionId;
  final void Function(AiPendingAction action) onConfirmAction;
  final void Function(AiPendingAction action) onCancelAction;

  const AiMessageBubble({
    super.key,
    required this.message,
    this.attachedActions = const [],
    this.processingActionId,
    required this.onConfirmAction,
    required this.onCancelAction,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    if (message.isUser) {
      final maxWidth = MediaQuery.of(context).size.width * 0.82;
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(4),
                  ),
                ),
                child: SelectableText(
                  message.content,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onPrimaryContainer,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  formatTimeHm(message.createdAt),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final attachments = message.attachments;
    final metaText = formatTimeHm(message.createdAt);

    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 11,
                  backgroundColor: colorScheme.primaryContainer,
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    size: 13,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  'Asisten AI',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          SelectionArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: AiMarkdownBody(
                data: message.content,
                baseStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurface,
                  height: 1.48,
                ),
              ),
            ),
          ),
          for (final file in attachments) ...[
            const SizedBox(height: 10),
            AiFileAttachmentCard(attachment: file),
          ],
          const SizedBox(height: 4),
          Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Text(
                  metaText,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: message.content));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Jawaban disalin.')),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Icon(
                    Icons.copy_rounded,
                    size: 14,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          for (final action in attachedActions) ...[
            const SizedBox(height: 8),
            AiPendingActionCard(
              action: action,
              isProcessing: processingActionId == action.id,
              onConfirm: () => onConfirmAction(action),
              onCancel: () => onCancelAction(action),
            ),
          ],
        ],
      ),
    );
  }
}

class AiFileAttachmentCard extends StatefulWidget {
  final AiFileAttachment attachment;

  const AiFileAttachmentCard({
    super.key,
    required this.attachment,
  });

  @override
  State<AiFileAttachmentCard> createState() => _AiFileAttachmentCardState();
}

class _AiFileAttachmentCardState extends State<AiFileAttachmentCard> {
  bool _isSharing = false;

  IconData _formatIcon(String format) {
    switch (format) {
      case 'csv':
        return Icons.table_chart_outlined;
      case 'md':
        return Icons.article_outlined;
      case 'json':
        return Icons.data_object_rounded;
      default:
        return Icons.description_outlined;
    }
  }

  Future<void> _shareOrSave() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    final att = widget.attachment;
    try {
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/${att.safeFilename}');
      // Tambah UTF-8 BOM khusus CSV agar Excel membaca kolom & karakter dengan rapi
      final output = att.format == 'csv' ? '\uFEFF${att.content}' : att.content;
      await file.writeAsString(output, encoding: utf8, flush: true);

      await Share.shareXFiles(
        [
          XFile(
            file.path,
            mimeType: att.mimeType,
            name: att.safeFilename,
          ),
        ],
        subject: att.title,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyiapkan file: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
      }
    }
  }

  void _openPreview() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _FilePreviewSheet(
        attachment: widget.attachment,
        onShare: _shareOrSave,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final att = widget.attachment;

    final metaParts = <String>[
      att.format.toUpperCase(),
      formatFileSize(att.sizeBytes),
      if (att.rowCount > 0) '${att.rowCount} baris',
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _formatIcon(att.format),
                  size: 21,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      att.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${att.safeFilename} · ${metaParts.join(' · ')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _openPreview,
                  icon: const Icon(Icons.visibility_outlined, size: 17),
                  label: const Text('Lihat'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _isSharing ? null : _shareOrSave,
                  icon: _isSharing
                      ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : const Icon(Icons.ios_share_rounded, size: 17),
                  label: Text(_isSharing ? 'Menyiapkan...' : 'Simpan / Kirim'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilePreviewSheet extends StatefulWidget {
  final AiFileAttachment attachment;
  final Future<void> Function() onShare;

  const _FilePreviewSheet({
    required this.attachment,
    required this.onShare,
  });

  @override
  State<_FilePreviewSheet> createState() => _FilePreviewSheetState();
}

class _FilePreviewSheetState extends State<_FilePreviewSheet> {
  bool _showRaw = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final att = widget.attachment;
    final canFormatView = att.format == 'csv' || att.format == 'md';

    Widget contentView;
    if (!_showRaw && att.format == 'md') {
      contentView = SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SelectionArea(
          child: AiMarkdownBody(data: att.content),
        ),
      );
    } else if (!_showRaw && att.format == 'csv') {
      final rows = _parseCsvRows(att.content);
      contentView = _CsvTablePreview(rows: rows);
    } else {
      contentView = SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SelectableText(
            att.content,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontFamily: 'monospace',
              height: 1.45,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.82,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        att.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        att.safeFilename,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (canFormatView)
                  IconButton(
                    tooltip: _showRaw ? 'Tampilan rapi' : 'Teks mentah',
                    icon: Icon(
                      _showRaw
                          ? Icons.table_rows_outlined
                          : Icons.code_rounded,
                    ),
                    onPressed: () => setState(() => _showRaw = !_showRaw),
                  ),
                IconButton(
                  tooltip: 'Salin isi file',
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: att.content));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Isi file disalin.')),
                    );
                  },
                ),
              ],
            ),
          ),
          Divider(height: 1, color: colorScheme.outlineVariant),
          Expanded(child: contentView),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: colorScheme.outlineVariant),
              ),
            ),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: widget.onShare,
                icon: const Icon(Icons.ios_share_rounded, size: 18),
                label: const Text('Simpan / Bagikan File'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CsvTablePreview extends StatelessWidget {
  final List<List<String>> rows;

  const _CsvTablePreview({required this.rows});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    if (rows.isEmpty) {
      return const Center(child: Text('File CSV kosong.'));
    }

    int maxCols = 0;
    for (final r in rows) {
      if (r.length > maxCols) maxCols = r.length;
    }
    if (maxCols == 0) {
      return const Center(child: Text('Tidak ada kolom untuk ditampilkan.'));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SelectionArea(
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              border: TableBorder(
                horizontalInside: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.7),
                  width: 0.8,
                ),
                verticalInside: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                  width: 0.6,
                ),
              ),
              children: [
                for (int r = 0; r < rows.length; r++)
                  TableRow(
                    decoration: BoxDecoration(
                      color: r == 0
                          ? colorScheme.surfaceContainerHighest
                          : (r.isOdd
                          ? Colors.transparent
                          : colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.2)),
                    ),
                    children: [
                      for (int c = 0; c < maxCols; c++)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Text(
                            c < rows[r].length ? rows[r][c] : '',
                            style:
                            Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontWeight: r == 0
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

List<List<String>> _parseCsvRows(String input) {
  final cleaned = input.replaceFirst('\uFEFF', '');
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var inQuotes = false;

  for (int i = 0; i < cleaned.length; i++) {
    final ch = cleaned[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < cleaned.length && cleaned[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        cell.write(ch);
      }
    } else {
      if (ch == '"') {
        inQuotes = true;
      } else if (ch == ',') {
        row.add(cell.toString());
        cell.clear();
      } else if (ch == '\r') {
        continue;
      } else if (ch == '\n') {
        row.add(cell.toString());
        cell.clear();
        if (row.any((v) => v.isNotEmpty)) {
          rows.add(row);
        }
        row = <String>[];
      } else {
        cell.write(ch);
      }
    }
  }

  if (cell.isNotEmpty || row.isNotEmpty) {
    row.add(cell.toString());
    if (row.any((v) => v.isNotEmpty)) {
      rows.add(row);
    }
  }

  return rows;
}

class AiPendingActionCard extends StatelessWidget {
  final AiPendingAction action;
  final bool isProcessing;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  const AiPendingActionCard({
    super.key,
    required this.action,
    required this.isProcessing,
    required this.onConfirm,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final canRespond = action.canRespond;
    final isDestructive = action.isDestructive;

    Color accentColor;
    Color chipBg;
    IconData statusIcon;

    if (canRespond) {
      accentColor = isDestructive ? colorScheme.error : colorScheme.primary;
      chipBg = isDestructive
          ? colorScheme.errorContainer
          : colorScheme.primaryContainer;
      statusIcon = isDestructive
          ? Icons.delete_outline
          : Icons.playlist_add_check_rounded;
    } else if (action.status == 'executed') {
      accentColor = Colors.green.shade700;
      chipBg = Colors.green.withValues(alpha: 0.14);
      statusIcon = Icons.check_circle_outline;
    } else if (action.status == 'failed' || action.isExpired) {
      accentColor = colorScheme.error;
      chipBg = colorScheme.errorContainer;
      statusIcon = Icons.error_outline;
    } else {
      accentColor = colorScheme.onSurfaceVariant;
      chipBg = colorScheme.surfaceContainerHighest;
      statusIcon = Icons.cancel_outlined;
    }

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: canRespond
              ? accentColor.withValues(alpha: 0.55)
              : colorScheme.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(statusIcon, size: 18, color: accentColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    action.actionLabel,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                    ),
                  ),
                ),
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: chipBg,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    action.statusLabel,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: accentColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              action.summary,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
            if (action.errorMessage != null &&
                action.errorMessage!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                action.errorMessage!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.error,
                ),
              ),
            ],
            if (canRespond) ...[
              const SizedBox(height: 6),
              Text(
                'Berlaku s.d. pukul ${formatTimeHm(action.expiresAt)} · Tanpa mengurangi kuota',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: isProcessing ? null : onCancel,
                    child: const Text('Batal'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: isDestructive
                        ? FilledButton.styleFrom(
                      backgroundColor: colorScheme.error,
                      foregroundColor: colorScheme.onError,
                    )
                        : null,
                    onPressed: isProcessing ? null : onConfirm,
                    child: isProcessing
                        ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : Text(isDestructive ? 'Ya, Hapus' : 'Konfirmasi'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class AiEmptyState extends StatelessWidget {
  final String workspaceName;
  final bool isPersonal;
  final List<String> enabledModules;
  final bool canEdit;
  final ValueChanged<String> onSelectPrompt;

  const AiEmptyState({
    super.key,
    required this.workspaceName,
    required this.isPersonal,
    required this.enabledModules,
    required this.canEdit,
    required this.onSelectPrompt,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasCash = enabledModules.contains('cash_tracker');
    final hasSavings = enabledModules.contains('savings');

    final prompts = <String>[
      'Ringkas kondisi keuangan ruang ini',
      if (hasCash) 'Apa saja pengeluaran terbesar bulan ini?',
      if (hasCash) 'Ekspor transaksi bulan ini ke file CSV',
      if (hasCash && canEdit) 'Catat pengeluaran makan siang Rp25.000',
      if (hasSavings) 'Bagaimana progres semua target tabungan saya?',
      if (hasSavings && canEdit) 'Bantu buat target tabungan baru',
    ];

    final spaceLabel = isPersonal ? 'laci pribadi' : 'ruang bersama';

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: colorScheme.primaryContainer,
              child: Icon(
                Icons.auto_awesome_rounded,
                size: 28,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Asisten AI · $workspaceName',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Membaca dan membantu mengelola data $spaceLabel ini. '
                  'Setiap perubahan selalu memerlukan konfirmasi Anda terlebih dahulu.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: prompts
                  .map(
                    (prompt) => ActionChip(
                  label: Text(prompt),
                  onPressed: () => onSelectPrompt(prompt),
                ),
              )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}