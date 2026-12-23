import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/laci_theme.dart';
import '../../../core/laci_widgets.dart';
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

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: LaciColors.dangerSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: LaciColors.danger.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.hourglass_bottom_rounded,
              size: 18,
              color: LaciColors.dangerDark,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Kuota harian Asisten AI sudah habis',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: LaciColors.dangerDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Kuota akan direset otomatis pukul 00.00 WIB. '
                  'Anda dapat melanjutkan percakapan setelah waktu reset.',
                  style: TextStyle(
                    fontSize: 12,
                    color: LaciColors.dangerDark.withValues(alpha: 0.9),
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
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: LaciColors.dangerDark,
                    ),
                  )
                : const Icon(
                    Icons.refresh_rounded,
                    size: 18,
                    color: LaciColors.dangerDark,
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
                    const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                decoration: const BoxDecoration(
                  color: LaciColors.ink,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                    bottomLeft: Radius.circular(20),
                    bottomRight: Radius.circular(6),
                  ),
                ),
                child: SelectableText(
                  message.content,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    height: 1.42,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  formatTimeHm(message.createdAt),
                  style: const TextStyle(
                    fontSize: 11,
                    color: LaciColors.inkTertiary,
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
          LaciSurfaceCard(
            borderRadius: 22,
            padding: const EdgeInsets.fromLTRB(15, 13, 15, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: const BoxDecoration(
                        color: LaciColors.orangeSoft,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.auto_awesome_rounded,
                        size: 13,
                        color: LaciColors.orangeDark,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Asisten AI',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: LaciColors.ink,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      metaText,
                      style: const TextStyle(
                        fontSize: 11,
                        color: LaciColors.inkTertiary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Tooltip(
                      message: 'Salin jawaban',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(99),
                        onTap: () {
                          Clipboard.setData(
                            ClipboardData(text: message.content),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Jawaban disalin.')),
                          );
                        },
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.copy_rounded,
                            size: 14,
                            color: LaciColors.inkSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SelectionArea(
                  child: AiMarkdownBody(
                    data: message.content,
                    baseStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: LaciColors.ink,
                          height: 1.48,
                        ),
                  ),
                ),
                for (final file in attachments) ...[
                  const SizedBox(height: 12),
                  AiFileAttachmentCard(attachment: file),
                ],
              ],
            ),
          ),
          for (final action in attachedActions) ...[
            const SizedBox(height: 10),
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
      showDragHandle: false,
      builder: (_) => _FilePreviewSheet(
        attachment: widget.attachment,
        onShare: _shareOrSave,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
        color: LaciColors.surfaceSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: LaciColors.border),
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
                  color: LaciColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: LaciColors.border),
                ),
                child: Icon(
                  _formatIcon(att.format),
                  size: 20,
                  color: LaciColors.ink,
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
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: LaciColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${att.safeFilename} · ${metaParts.join(' · ')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: LaciColors.inkSecondary,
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
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                  ),
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text('Lihat'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _isSharing ? null : _shareOrSave,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 40),
                  ),
                  icon: _isSharing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.ios_share_rounded, size: 16),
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
                  color: LaciColors.ink,
                ),
          ),
        ),
      );
    }

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.84,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: LaciSheetHeader(
              title: att.title,
              subtitle: att.safeFilename,
              onClose: () => Navigator.pop(context),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (canFormatView) ...[
                    LaciHeaderIconButton(
                      icon: _showRaw
                          ? Icons.table_rows_outlined
                          : Icons.code_rounded,
                      tooltip: _showRaw ? 'Tampilan rapi' : 'Teks mentah',
                      size: 36,
                      onPressed: () => setState(() => _showRaw = !_showRaw),
                    ),
                    const SizedBox(width: 6),
                  ],
                  LaciHeaderIconButton(
                    icon: Icons.copy_rounded,
                    tooltip: 'Salin isi file',
                    size: 36,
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
          ),
          const Divider(height: 1),
          Expanded(
            child: Container(
              color: LaciColors.surface,
              child: contentView,
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              MediaQuery.of(context).padding.bottom + 14,
            ),
            decoration: const BoxDecoration(
              color: LaciColors.surface,
              border: Border(
                top: BorderSide(color: LaciColors.divider, width: 1),
              ),
            ),
            child: SizedBox(
              width: double.infinity,
              height: 52,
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
          color: LaciColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: LaciColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SelectionArea(
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              border: TableBorder(
                horizontalInside: const BorderSide(
                  color: LaciColors.divider,
                  width: 0.8,
                ),
                verticalInside: BorderSide(
                  color: LaciColors.divider.withValues(alpha: 0.6),
                  width: 0.6,
                ),
              ),
              children: [
                for (int r = 0; r < rows.length; r++)
                  TableRow(
                    decoration: BoxDecoration(
                      color: r == 0
                          ? LaciColors.surfaceMuted
                          : (r.isOdd
                              ? Colors.transparent
                              : LaciColors.surfaceSoft),
                    ),
                    children: [
                      for (int c = 0; c < maxCols; c++)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 8,
                          ),
                          child: Text(
                            c < rows[r].length ? rows[r][c] : '',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight:
                                  r == 0 ? FontWeight.w700 : FontWeight.w400,
                              color: LaciColors.ink,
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
    final canRespond = action.canRespond;
    final isDestructive = action.isDestructive;

    Color accentColor;
    Color chipBg;
    IconData statusIcon;

    if (canRespond) {
      accentColor = isDestructive ? LaciColors.danger : LaciColors.orangeDark;
      chipBg = isDestructive ? LaciColors.dangerSoft : LaciColors.orangeSoft;
      statusIcon = isDestructive
          ? Icons.delete_outline_rounded
          : Icons.playlist_add_check_rounded;
    } else if (action.status == 'executed') {
      accentColor = LaciColors.positiveDark;
      chipBg = LaciColors.positiveSoft;
      statusIcon = Icons.check_circle_outline_rounded;
    } else if (action.status == 'failed' || action.isExpired) {
      accentColor = LaciColors.dangerDark;
      chipBg = LaciColors.dangerSoft;
      statusIcon = Icons.error_outline_rounded;
    } else {
      accentColor = LaciColors.inkSecondary;
      chipBg = LaciColors.surfaceMuted;
      statusIcon = Icons.cancel_outlined;
    }

    return LaciSurfaceCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(14),
      borderColor: canRespond
          ? accentColor.withValues(alpha: 0.45)
          : LaciColors.border,
      borderWidth: canRespond ? 1.2 : 0.8,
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
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ),
              LaciPillBadge(
                label: action.statusLabel,
                backgroundColor: chipBg,
                textColor: accentColor,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            action.summary,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: LaciColors.ink,
              height: 1.4,
            ),
          ),
          if (action.errorMessage != null &&
              action.errorMessage!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            LaciNoticeBox(
              message: action.errorMessage!,
              icon: Icons.error_outline_rounded,
            ),
          ],
          if (canRespond) ...[
            const SizedBox(height: 8),
            Text(
              'Berlaku s.d. pukul ${formatTimeHm(action.expiresAt)} · Tanpa mengurangi kuota',
              style: const TextStyle(
                fontSize: 11.5,
                color: LaciColors.inkSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: isProcessing ? null : onCancel,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                    ),
                    child: const Text('Batal'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      backgroundColor:
                          isDestructive ? LaciColors.danger : LaciColors.ink,
                      foregroundColor: Colors.white,
                    ),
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
                ),
              ],
            ),
          ],
        ],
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
    final hasCash = enabledModules.contains('cash_tracker');
    final hasSavings = enabledModules.contains('savings');
    final spaceLabel = isPersonal ? 'laci pribadi' : 'ruang bersama';

    final promptItems = <(IconData, String)>[
      (Icons.pie_chart_outline_rounded, 'Ringkas kondisi keuangan ruang ini'),
      if (hasCash)
        (
          Icons.trending_down_rounded,
          'Apa saja pengeluaran terbesar bulan ini?',
        ),
      if (hasCash)
        (
          Icons.table_chart_outlined,
          'Ekspor transaksi bulan ini ke file CSV',
        ),
      if (hasCash && canEdit)
        (
          Icons.edit_note_rounded,
          'Catat pengeluaran makan siang Rp25.000',
        ),
      if (hasSavings)
        (
          Icons.savings_outlined,
          'Bagaimana progres semua target tabungan saya?',
        ),
      if (hasSavings && canEdit)
        (
          Icons.add_task_rounded,
          'Bantu buat target tabungan baru',
        ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaciWarmBanner(
            title: 'Tanya apa saja soal $workspaceName',
            subtitle:
                'Membantu membaca dan merapikan data $spaceLabel ini. '
                'Setiap perubahan selalu minta konfirmasimu dulu.',
            icon: Icons.auto_awesome_rounded,
          ),
          const SizedBox(height: 18),
          const Padding(
            padding: EdgeInsets.only(left: 2, bottom: 10),
            child: Text(
              'Coba ketuk salah satu contoh:',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: LaciColors.inkSecondary,
              ),
            ),
          ),
          ...promptItems.map(
            (item) => LaciSurfaceCard(
              margin: const EdgeInsets.only(bottom: 9),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              borderRadius: 18,
              onTap: () => onSelectPrompt(item.$2),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: LaciColors.surfaceSoft,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      item.$1,
                      size: 18,
                      color: LaciColors.ink,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      item.$2,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: LaciColors.ink,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    size: 17,
                    color: LaciColors.inkTertiary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
