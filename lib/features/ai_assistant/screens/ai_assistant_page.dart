import 'package:flutter/material.dart';

import '../../workspace/models/workspace_models.dart';
import '../data/ai_repository.dart';
import '../models/ai_models.dart';
import '../widgets/ai_widgets.dart';

class AiAssistantPage extends StatefulWidget {
  final Workspace workspace;
  final VoidCallback onDataChanged;

  const AiAssistantPage({
    super.key,
    required this.workspace,
    required this.onDataChanged,
  });

  @override
  State<AiAssistantPage> createState() => _AiAssistantPageState();
}

class _AiAssistantPageState extends State<AiAssistantPage> {
  late final AiRepository _repository;
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  AiQuotaStatus? _quota;
  List<AiMessage> _messages = [];
  List<AiPendingAction> _pendingActions = [];

  bool _isLoading = true;
  bool _isRefreshing = false;
  bool _isSending = false;
  String? _processingActionId;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _repository = AiRepository(workspaceId: widget.workspace.id);
    _loadAll(initial: true);
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _loadAll({bool initial = false}) async {
    if (initial) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    } else {
      setState(() => _isRefreshing = true);
    }

    try {
      final quotaFuture = _repository.fetchQuotaStatus();
      final messagesFuture = _repository.fetchMessages();
      final actionsFuture = _repository.fetchPendingActions();

      final quota = await quotaFuture;
      final messages = await messagesFuture;
      final actions = await actionsFuture;
      if (!mounted) return;

      setState(() {
        _quota = quota;
        _messages = messages;
        _pendingActions = actions;
        _isLoading = false;
        _isRefreshing = false;
        _loadError = null;
      });
      _scrollToBottom();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isRefreshing = false;
        if (initial) {
          _loadError = AiRepository.friendlyError(error);
        }
      });
      if (!initial) {
        _showSnack(
          'Gagal menyegarkan data AI: ${AiRepository.friendlyError(error)}',
        );
      }
    }
  }

  Future<void> _sendMessage([String? presetText]) async {
    final text = (presetText ?? _inputController.text).trim();
    if (text.isEmpty || _isSending) return;

    if (_quota?.isExhausted ?? false) {
      _showSnack(
        'Kuota harian Asisten AI sudah habis. Kuota akan direset otomatis pukul 00.00 WIB.',
      );
      return;
    }

    final tempId = 'temp_${DateTime.now().microsecondsSinceEpoch}';
    final tempMsg = AiMessage(
      id: tempId,
      role: 'user',
      content: text,
      createdAt: DateTime.now(),
    );

    if (presetText == null) {
      _inputController.clear();
    }

    setState(() {
      _isSending = true;
      _messages = [..._messages, tempMsg];
    });
    _scrollToBottom();

    try {
      final result = await _repository.sendMessage(text);
      if (!mounted) return;

      final updatedMessages = [
        ..._messages.where((m) => m.id != tempId),
        result.userMessage,
        result.assistantMessage,
      ];

      final actionMap = <String, AiPendingAction>{
        for (final a in _pendingActions) a.id: a,
        for (final a in result.pendingActions) a.id: a,
      };

      setState(() {
        _messages = updatedMessages;
        _pendingActions = actionMap.values.toList();
        if (result.quota != null) {
          _quota = result.quota;
        }
        _isSending = false;
      });
      _scrollToBottom();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _messages = _messages.where((m) => m.id != tempId).toList();
        if (error is AiAssistantException && error.quota != null) {
          _quota = error.quota;
        }
        _isSending = false;
      });
      if (_inputController.text.trim().isEmpty) {
        _inputController.text = text;
        _inputController.selection = TextSelection.fromPosition(
          TextPosition(offset: text.length),
        );
      }
      _showSnack(AiRepository.friendlyError(error));
    }
  }

  Future<void> _resolveAction(
      AiPendingAction action, {
        required bool confirm,
      }) async {
    if (_processingActionId != null) return;
    setState(() => _processingActionId = action.id);

    try {
      final result = await _repository.resolvePendingAction(
        pendingActionId: action.id,
        confirm: confirm,
      );
      if (!mounted) return;

      setState(() {
        _pendingActions = _pendingActions
            .map((item) => item.id == action.id ? result.pendingAction : item)
            .toList();
        _processingActionId = null;
      });

      if (confirm && result.pendingAction.status == 'executed') {
        widget.onDataChanged();
      }
      _showSnack(result.message);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (error is AiAssistantException && error.pendingAction != null) {
          final updated = error.pendingAction!;
          _pendingActions = _pendingActions
              .map((item) => item.id == action.id ? updated : item)
              .toList();
        }
        _processingActionId = null;
      });
      _showSnack(AiRepository.friendlyError(error));
    }
  }

  Future<void> _confirmClearChat() async {
    if (_messages.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Riwayat Chat?'),
        content: const Text(
          'Semua pesan AI milik Anda di ruang ini akan dihapus. '
              'Kuota harian Asisten AI tidak ikut direset.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await _repository.clearChatHistory();
      if (!mounted) return;
      setState(() => _messages = []);
      _showSnack('Riwayat chat berhasil dihapus.');
    } catch (error) {
      _showSnack(
        'Gagal menghapus riwayat: ${AiRepository.friendlyError(error)}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ws = widget.workspace;
    final colorScheme = Theme.of(context).colorScheme;
    final quotaExhausted = _quota?.isExhausted ?? false;

    final messageIds = _messages.map((m) => m.id).toSet();
    final actionsByMessage = <String, List<AiPendingAction>>{};
    final orphanPending = <AiPendingAction>[];

    for (final action in _pendingActions) {
      final mid = action.messageId;
      if (mid != null && messageIds.contains(mid)) {
        actionsByMessage.putIfAbsent(mid, () => []).add(action);
      } else if (action.canRespond) {
        orphanPending.add(action);
      }
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Asisten AI',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (!ws.canEdit)
                      Text(
                        'Mode Penonton (hanya baca)',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Hapus riwayat chat',
                icon: const Icon(Icons.delete_sweep_outlined),
                onPressed:
                _messages.isEmpty || _isSending ? null : _confirmClearChat,
              ),
            ],
          ),
        ),
        AiQuotaBanner(
          quota: _quota,
          isLoading: _isRefreshing,
          onRefresh: () => _loadAll(),
        ),
        if (!ws.canEdit)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: colorScheme.secondaryContainer,
            child: Text(
              'Peran Anda di ruang ini adalah Penonton. AI tetap dapat membaca data dan berdiskusi, namun tidak dapat mengubah data.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _loadError != null
              ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.cloud_off,
                    size: 44,
                    color: colorScheme.error,
                  ),
                  const SizedBox(height: 12),
                  Text(_loadError!, textAlign: TextAlign.center),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => _loadAll(initial: true),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Coba Lagi'),
                  ),
                ],
              ),
            ),
          )
              : (_messages.isEmpty && orphanPending.isEmpty)
              ? AiEmptyState(
            workspaceName: ws.name,
            isPersonal: ws.isPersonal,
            enabledModules: ws.enabledModules,
            canEdit: ws.canEdit,
            onSelectPrompt: _sendMessage,
          )
              : ListView(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
            children: [
              for (final msg in _messages) ...[
                AiMessageBubble(
                  message: msg,
                  attachedActions: actionsByMessage[msg.id] ?? const [],
                  processingActionId: _processingActionId,
                  onConfirmAction: (action) =>
                      _resolveAction(action, confirm: true),
                  onCancelAction: (action) =>
                      _resolveAction(action, confirm: false),
                ),
                const SizedBox(height: 12),
              ],
              for (final orphan in orphanPending) ...[
                AiPendingActionCard(
                  action: orphan,
                  isProcessing: _processingActionId == orphan.id,
                  onConfirm: () => _resolveAction(orphan, confirm: true),
                  onCancel: () => _resolveAction(orphan, confirm: false),
                ),
                const SizedBox(height: 12),
              ],
              if (_isSending)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Sedang memproses dan memeriksa data...',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            border: Border(
              top: BorderSide(color: colorScheme.outlineVariant),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _inputController,
                  enabled: !_isSending && !quotaExhausted,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendMessage(),
                  decoration: InputDecoration(
                    hintText: quotaExhausted
                        ? 'Kuota habis, reset pukul 00.00 WIB'
                        : (ws.canEdit
                        ? 'Tanyakan data atau catat transaksi...'
                        : 'Tanyakan analisis data ruang ini...'),
                    isDense: true,
                    filled: true,
                    fillColor: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.6,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                tooltip: 'Kirim',
                onPressed: _isSending || quotaExhausted
                    ? null
                    : () => _sendMessage(),
                icon: const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}