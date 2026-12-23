import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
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
            icon: const Icon(Icons.restore_from_trash, size: 18),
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
        'akan ikut terhapus permanen dan tidak bisa dipulihkan lagi.'
        : 'Hapus log aktivitas ini secara permanen dari database?';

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
              backgroundColor: Theme.of(ctx).colorScheme.error,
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
        ? '\n\nTermasuk $restorableCount log yang masih menyimpan cadangan recycle — '
        'data tersebut tidak akan bisa dipulihkan lagi.'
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
              backgroundColor: Theme.of(ctx).colorScheme.error,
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
        return Icons.add_circle_outline;
      case 'update':
        return Icons.edit_outlined;
      case 'delete':
        return Icons.delete_outline;
      case 'restore':
        return Icons.restore;
      case 'join':
        return Icons.person_add_alt_1_outlined;
      case 'leave':
        return Icons.logout;
      default:
        return Icons.history;
    }
  }

  Color _actionColor(String action, ColorScheme colorScheme) {
    switch (action) {
      case 'create':
      case 'join':
        return Colors.green.shade700;
      case 'delete':
      case 'leave':
        return Colors.red.shade700;
      case 'restore':
        return Colors.teal.shade700;
      case 'update':
        return Colors.blue.shade700;
      default:
        return colorScheme.primary;
    }
  }

  String _moduleLabel(String moduleId) {
    if (moduleId == 'workspace') return 'Ruang';
    return AppModuleOption.fromId(moduleId)?.label ?? moduleId;
  }

  String _sourceLabel(String source) {
    if (source == 'whatsapp') return 'WhatsApp';
    return 'App';
  }

  Widget _buildLogCard(ActivityLogItem item, ColorScheme colorScheme) {
    final color = _actionColor(item.action, colorScheme);
    final isItemBusy = _busyLogId == item.id;
    final disableActions = isItemBusy || _isClearing;
    final showRestore = item.canRestore && widget.canEdit;
    final showDelete = widget.isOwner;
    final showFooter = item.isRestored || showRestore || showDelete;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Icon(_actionIcon(item.action), color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.summary,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${item.actorName} · ${_moduleLabel(item.module)} · '
                            '${_sourceLabel(item.source)} · '
                            '${formatDateTime(item.createdAt)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (showFooter) ...[
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (item.isRestored)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.teal.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            size: 14,
                            color: Colors.teal.shade700,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            item.restoredByName != null
                                ? 'Dipulihkan · ${item.restoredByName}'
                                : 'Dipulihkan',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                              color: Colors.teal.shade700,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (showRestore)
                    OutlinedButton.icon(
                      onPressed: disableActions
                          ? null
                          : () => _confirmAndRestore(item),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: isItemBusy
                          ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                          : const Icon(Icons.restore_from_trash, size: 16),
                      label: const Text('Pulihkan'),
                    ),
                  if (showDelete)
                    TextButton.icon(
                      onPressed: disableActions
                          ? null
                          : () => _confirmAndDeleteLog(item),
                      style: TextButton.styleFrom(
                        foregroundColor: colorScheme.error,
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Hapus'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off, size: 44, color: colorScheme.error),
              const SizedBox(height: 12),
              Text(
                'Gagal memuat aktivitas',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  setState(() {
                    _isLoading = true;
                    _error = null;
                  });
                  _loadLogs();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        if (_isClearing) const LinearProgressIndicator(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadLogs,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Text(
                      'Aktivitas',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_logs.length} log',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (!widget.canEdit) ...[
                      const SizedBox(width: 8),
                      const Chip(
                        label: Text('Hanya lihat'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                    const Spacer(),
                    IconButton(
                      tooltip: 'Segarkan',
                      icon: const Icon(Icons.refresh),
                      onPressed: _isClearing ? null : _loadLogs,
                    ),
                    if (widget.isOwner && _logs.isNotEmpty)
                      IconButton(
                        tooltip: 'Bersihkan Semua Log',
                        icon: Icon(
                          Icons.delete_sweep_outlined,
                          color: colorScheme.error,
                        ),
                        onPressed: _isClearing ? null : _confirmAndClearAll,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_logs.isEmpty) ...[
                  const SizedBox(height: 64),
                  Icon(
                    Icons.history,
                    size: 48,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Belum ada aktivitas di ruang ini.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ] else
                  ..._logs.map((item) => _buildLogCard(item, colorScheme)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}