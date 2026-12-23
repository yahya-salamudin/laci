import 'package:flutter/material.dart';

import '../../../core/laci_theme.dart';
import '../../../core/laci_widgets.dart';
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
              backgroundColor: LaciColors.danger,
              foregroundColor: Colors.white,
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
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Text(
                      'Asisten AI',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(width: 8),
                    if (!ws.canEdit)
                      const LaciPillBadge(
                        label: 'Hanya baca',
                        backgroundColor: LaciColors.orangeSoft,
                        textColor: LaciColors.orangeDark,
                      )
                    else
                      const LaciPillBadge(
                        icon: Icons.auto_awesome_rounded,
                        label: 'Pintar',
                        backgroundColor: LaciColors.orangeSoft,
                        textColor: LaciColors.orangeDark,
                      ),
                  ],
                ),
              ),
              LaciHeaderIconButton(
                icon: Icons.refresh_rounded,
                tooltip: 'Segarkan',
                size: 38,
                onPressed: _isRefreshing || _isSending ? null : () => _loadAll(),
              ),
              const SizedBox(width: 8),
              LaciHeaderIconButton(
                icon: Icons.delete_sweep_outlined,
                tooltip: 'Hapus riwayat chat',
                size: 38,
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: const LaciNoticeBox(
              message:
                  'Peran Anda adalah Penonton. AI tetap dapat membaca data dan berdiskusi, namun tidak dapat mengubah data.',
              icon: Icons.visibility_outlined,
              backgroundColor: LaciColors.orangeSoft,
              accentColor: LaciColors.orangeDark,
            ),
          ),
        Expanded(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: LaciColors.ink),
                )
              : _loadError != null
                  ? Center(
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
                                _loadError!,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: () => _loadAll(initial: true),
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 18,
                                ),
                                label: const Text('Coba Lagi'),
                              ),
                            ],
                          ),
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
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
                          children: [
                            for (final msg in _messages) ...[
                              AiMessageBubble(
                                message: msg,
                                attachedActions:
                                    actionsByMessage[msg.id] ?? const [],
                                processingActionId: _processingActionId,
                                onConfirmAction: (action) =>
                                    _resolveAction(action, confirm: true),
                                onCancelAction: (action) =>
                                    _resolveAction(action, confirm: false),
                              ),
                              const SizedBox(height: 14),
                            ],
                            for (final orphan in orphanPending) ...[
                              AiPendingActionCard(
                                action: orphan,
                                isProcessing:
                                    _processingActionId == orphan.id,
                                onConfirm: () =>
                                    _resolveAction(orphan, confirm: true),
                                onCancel: () =>
                                    _resolveAction(orphan, confirm: false),
                              ),
                              const SizedBox(height: 14),
                            ],
                            if (_isSending)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: LaciSurfaceCard(
                                  borderRadius: 18,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: LaciColors.orangeDeep,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        'Sedang memproses dan memeriksa data...',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          decoration: const BoxDecoration(
            color: LaciColors.surface,
            border: Border(
              top: BorderSide(color: LaciColors.divider, width: 1),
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
                    fillColor: LaciColors.surfaceSoft,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: LaciColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: LaciColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(
                        color: LaciColors.ink,
                        width: 1.2,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 44,
                height: 44,
                child: Material(
                  color: _isSending || quotaExhausted
                      ? LaciColors.ink.withValues(alpha: 0.25)
                      : LaciColors.ink,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _isSending || quotaExhausted
                        ? null
                        : () => _sendMessage(),
                    child: const Icon(
                      Icons.arrow_upward_rounded,
                      color: Colors.white,
                      size: 21,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
