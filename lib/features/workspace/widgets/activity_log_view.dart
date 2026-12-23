import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../../../core/laci_theme.dart';
import '../../../core/laci_widgets.dart';
import '../data/workspace_repository.dart';
import '../models/workspace_models.dart';

class ActivityLogView extends StatefulWidget {
  final String workspaceId;
  final WorkspaceRepository repository;
  final bool isOwner;
  final bool canEdit;
  final VoidCallback? onDataRestored;

  const ActivityLogView({
    super.key,
    required this.workspaceId,
    required this.repository,
    required this.isOwner,
    required this.canEdit,
    this.onDataRestored,
  });

  @override
  State<ActivityLogView> createState() => _ActivityLogViewState();
}

class _ActivityLogViewState extends State<ActivityLogView> {
  final List<ActivityLogItem> _logs = [];
  bool _isLoading = true;
  bool _isClearing = false;
  String? _busyLogId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _loadLogs() async {
    try {
      final rows = await widget.repository.fetchActivityLogs(widget.workspaceId);
      if (!mounted) return;
      setState(() {
        _logs
          ..clear()
          ..addAll(rows);
        _error = null;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = WorkspaceRepository.friendlyError(error);
        _isLoading = false;
      });
    }
  }

  Future<void> _confirmAndRestore(ActivityLogItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pulihkan Data'),
        content: Text(
          'Pulihkan kembali data dari aktivitas:\n"${item.summary}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.restore_from_trash_rounded, size: 18),
            label: const Text('Pulihkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busyLogId = item.id);
    try {
      final summary = await widget.repository.restoreDeletedActivity(
        workspaceId: widget.workspaceId,
        logId: item.id,
      );
      if (!mounted) return;
      widget.onDataRestored?.call();
      await _loadLogs();
      if (!mounted) return;
      setState(() => _busyLogId = null);
      _showSnack('$summary.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyLogId = null);
      _showSnack(
        'Gagal memulihkan: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _confirmAndDeleteLog(ActivityLogItem item) async {
    final warning = item.canRestore
        ? 'Hapus log ini? Cadangan data untuk fitur Pulihkan pada aktivitas ini '
            'akan ikut terhapus permanen dan tidak dapat dipulihkan lagi.'
        : 'Hapus log aktivitas ini secara permanen?';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Log Aktivitas'),
        content: Text(warning),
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

    setState(() => _busyLogId = item.id);
    try {
      await widget.repository.deleteActivityLog(
        workspaceId: widget.workspaceId,
        logId: item.id,
      );
      if (!mounted) return;
      setState(() {
        _logs.removeWhere((l) => l.id == item.id);
        _busyLogId = null;
      });
      _showSnack('Log aktivitas dihapus permanen.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyLogId = null);
      _showSnack(
        'Gagal menghapus log: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _confirmAndClearAll() async {
    final restorableCount = _logs.where((l) => l.canRestore).length;
    final extraNote = restorableCount > 0
        ? '\n\nTermasuk $restorableCount log yang masih menyimpan cadangan pemulihan — '
            'data tersebut tidak akan dapat dipulihkan lagi.'
        : '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bersihkan Semua Log'),
        content: Text(
          'Hapus semua (${_logs.length}) log aktivitas di ruang ini secara permanen?'
          '$extraNote',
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
            child: const Text('Hapus Semua'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isClearing = true);
    try {
      final deleted = await widget.repository.clearActivityLogs(
        widget.workspaceId,
      );
      if (!mounted) return;
      setState(() {
        _logs.clear();
        _isClearing = false;
      });
      _showSnack('$deleted log aktivitas berhasil dihapus.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isClearing = false);
      _showSnack(
        'Gagal membersihkan log: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  IconData _actionIcon(String action) {
    switch (action) {
      case 'create':
        return Icons.add_circle_outline_rounded;
      case 'update':
        return Icons.edit_outlined;
      case 'delete':
        return Icons.delete_outline_rounded;
      case 'restore':
        return Icons.restore_rounded;
      case 'join':
        return Icons.person_add_alt_1_outlined;
      case 'leave':
        return Icons.logout_rounded;
      default:
        return Icons.history_rounded;
    }
  }

  (Color fg, Color bg) _actionPalette(String action) {
    switch (action) {
      case 'create':
      case 'join':
        return (LaciColors.positiveDark, LaciColors.positiveSoft);
      case 'delete':
      case 'leave':
        return (LaciColors.dangerDark, LaciColors.dangerSoft);
      case 'restore':
        return (LaciColors.orangeDark, LaciColors.orangeSoft);
      case 'update':
        return (LaciColors.info, LaciColors.infoSoft);
      default:
        return (LaciColors.ink, LaciColors.surfaceMuted);
    }
  }

  String _moduleLabel(String moduleId) {
    if (moduleId == 'workspace') return 'Ruang';
    return AppModuleOption.fromId(moduleId)?.label ?? moduleId;
  }

  String _sourceLabel(String source) {
    if (source == 'whatsapp') return 'WhatsApp';
    return 'Aplikasi';
  }

  Widget _buildLogCard(ActivityLogItem item) {
    final (fg, bg) = _actionPalette(item.action);
    final isItemBusy = _busyLogId == item.id;
    final disableActions = isItemBusy || _isClearing;
    final showRestore = item.canRestore && widget.canEdit;
    final showDelete = widget.isOwner;
    final showFooter = item.isRestored || showRestore || showDelete;

    return LaciSurfaceCard(
      borderRadius: 20,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(_actionIcon(item.action), color: fg, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.summary,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${item.actorName} · ${_moduleLabel(item.module)} · '
                      '${_sourceLabel(item.source)} · '
                      '${formatDateTime(item.createdAt)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (showFooter) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                if (item.isRestored)
                  LaciPillBadge(
                    icon: Icons.check_circle_outline_rounded,
                    label: item.restoredByName != null
                        ? 'Dipulihkan · ${item.restoredByName}'
                        : 'Dipulihkan',
                    backgroundColor: LaciColors.positiveSoft,
                    textColor: LaciColors.positiveDark,
                  ),
                if (showRestore)
                  OutlinedButton.icon(
                    onPressed:
                        disableActions ? null : () => _confirmAndRestore(item),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    icon: isItemBusy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: LaciColors.ink,
                            ),
                          )
                        : const Icon(
                            Icons.restore_from_trash_rounded,
                            size: 16,
                          ),
                    label: const Text('Pulihkan'),
                  ),
                if (showDelete)
                  TextButton.icon(
                    onPressed: disableActions
                        ? null
                        : () => _confirmAndDeleteLog(item),
                    style: TextButton.styleFrom(
                      foregroundColor: LaciColors.danger,
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                    label: const Text('Hapus'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: LaciColors.ink),
      );
    }

    if (_error != null) {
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
                  'Gagal memuat aktivitas',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    setState(() {
                      _isLoading = true;
                      _error = null;
                    });
                    _loadLogs();
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Coba Lagi'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        if (_isClearing)
          const LinearProgressIndicator(
            color: LaciColors.orangeDeep,
            backgroundColor: LaciColors.surfaceMuted,
            minHeight: 3,
          ),
        Expanded(
          child: RefreshIndicator(
            color: LaciColors.ink,
            onRefresh: _loadLogs,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
              children: [
                Row(
                  children: [
                    Text(
                      'Riwayat Aktivitas',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(width: 8),
                    LaciPillBadge(
                      label: '${_logs.length} log',
                      backgroundColor: LaciColors.surface,
                      textColor: LaciColors.inkSecondary,
                    ),
                    if (!widget.canEdit) ...[
                      const SizedBox(width: 6),
                      const LaciPillBadge(
                        label: 'Hanya lihat',
                        backgroundColor: LaciColors.orangeSoft,
                        textColor: LaciColors.orangeDark,
                      ),
                    ],
                    const Spacer(),
                    LaciHeaderIconButton(
                      icon: Icons.refresh_rounded,
                      tooltip: 'Segarkan',
                      size: 38,
                      onPressed: _isClearing ? null : _loadLogs,
                    ),
                    if (widget.isOwner && _logs.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      LaciHeaderIconButton(
                        icon: Icons.delete_sweep_outlined,
                        tooltip: 'Bersihkan Semua Log',
                        iconColor: LaciColors.danger,
                        size: 38,
                        onPressed: _isClearing ? null : _confirmAndClearAll,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                if (_logs.isEmpty)
                  LaciSurfaceCard(
                    borderRadius: 22,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 42,
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: const BoxDecoration(
                            color: LaciColors.surfaceMuted,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.history_rounded,
                            size: 28,
                            color: LaciColors.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Belum ada aktivitas di ruang ini.',
                          textAlign: TextAlign.center,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Setiap perubahan dompet, transaksi, atau tabungan '
                          'akan tercatat otomatis di sini.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  )
                else
                  ..._logs.map(_buildLogCard),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
