import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/ai_models.dart';

class AiRepository {
  static const String _functionName = 'ai-assistant';

  final SupabaseClient _client;
  final String workspaceId;

  AiRepository({
    required this.workspaceId,
    SupabaseClient? client,
  }) : _client = client ?? Supabase.instance.client;

  String get _currentUserId {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw const AiAssistantException('Sesi login tidak ditemukan.');
    }
    return uid;
  }

  Future<AiQuotaStatus> fetchQuotaStatus() async {
    final raw = await _client.rpc(
      'get_ai_quota_status',
      params: {'p_workspace_id': workspaceId},
    );
    return AiQuotaStatus.fromMap(_asJsonMap(raw));
  }

  Future<List<AiMessage>> fetchMessages({int limit = 60}) async {
    final uid = _currentUserId;
    final rows = await _client
        .from('ai_messages')
        .select('id, role, content, total_tokens, metadata, created_at')
        .eq('workspace_id', workspaceId)
        .eq('user_id', uid)
        .inFilter('role', ['user', 'model'])
        .order('created_at', ascending: false)
        .limit(limit);

    final messages = rows
        .map<AiMessage>(
          (row) => AiMessage.fromMap(Map<String, dynamic>.from(row as Map)),
    )
        .toList();
    return messages.reversed.toList();
  }

  Future<List<AiPendingAction>> fetchPendingActions({int limit = 100}) async {
    final uid = _currentUserId;
    final rows = await _client
        .from('ai_pending_actions')
        .select(
      'id, workspace_id, message_id, action_type, summary, payload, '
          'status, error_message, expires_at, resolved_at, created_at',
    )
        .eq('workspace_id', workspaceId)
        .eq('user_id', uid)
        .order('created_at', ascending: true)
        .limit(limit);

    return rows
        .map<AiPendingAction>(
          (row) =>
          AiPendingAction.fromMap(Map<String, dynamic>.from(row as Map)),
    )
        .toList();
  }

  Future<void> clearChatHistory() async {
    final uid = _currentUserId;
    await _client
        .from('ai_messages')
        .delete()
        .eq('workspace_id', workspaceId)
        .eq('user_id', uid);
  }

  Future<AiChatResult> sendMessage(String message) async {
    try {
      final response = await _client.functions.invoke(
        _functionName,
        body: {
          'action': 'chat',
          'workspace_id': workspaceId,
          'message': message,
        },
      );
      final data = _asJsonMap(response.data);
      final userMap = _asJsonMap(data['user_message']);
      final assistantMap = _asJsonMap(data['assistant_message']);
      final rawActions = (data['pending_actions'] as List<dynamic>?) ?? const [];
      final actions = rawActions
          .map((item) => AiPendingAction.fromMap(_asJsonMap(item)))
          .toList();
      final usageMap = _asJsonMap(data['usage']);
      final quotaMap = _asJsonMap(data['quota']);

      final tokensRaw = usageMap['total_tokens'];
      final totalTokensUsed = tokensRaw is num
          ? tokensRaw.toInt()
          : (int.tryParse(tokensRaw?.toString() ?? '') ?? 0);

      return AiChatResult(
        userMessage: AiMessage.fromMap(userMap),
        assistantMessage: AiMessage.fromMap(assistantMap),
        pendingActions: actions,
        totalTokensUsed: totalTokensUsed,
        quota: quotaMap.isNotEmpty ? AiQuotaStatus.fromMap(quotaMap) : null,
      );
    } on FunctionException catch (err) {
      throw _mapFunctionException(err);
    }
  }

  Future<AiActionResult> resolvePendingAction({
    required String pendingActionId,
    required bool confirm,
  }) async {
    try {
      final response = await _client.functions.invoke(
        _functionName,
        body: {
          'action': confirm ? 'confirm_action' : 'cancel_action',
          'workspace_id': workspaceId,
          'pending_action_id': pendingActionId,
        },
      );
      final data = _asJsonMap(response.data);
      final actionMap = _asJsonMap(data['pending_action']);
      return AiActionResult(
        pendingAction: AiPendingAction.fromMap(actionMap),
        message: data['message']?.toString() ??
            (confirm ? 'Perubahan berhasil disimpan.' : 'Perubahan dibatalkan.'),
      );
    } on FunctionException catch (err) {
      throw _mapFunctionException(err);
    }
  }

  AiAssistantException _mapFunctionException(FunctionException err) {
    final details = _asJsonMap(err.details);
    final quotaMap = _asJsonMap(details['quota']);
    final pendingMap = _asJsonMap(details['pending_action']);

    String message = details['error']?.toString().trim() ?? '';
    if (message.isEmpty) {
      if (err.status == 401) {
        message =
        'Akses ditolak (401). Coba login ulang atau cek opsi verifikasi JWT di Settings Edge Function.';
      } else {
        message = err.reasonPhrase?.trim().isNotEmpty == true
            ? err.reasonPhrase!.trim()
            : 'Gagal menghubungi asisten AI (kode ${err.status}).';
      }
    }

    return AiAssistantException(
      message,
      code: details['code']?.toString(),
      statusCode: err.status,
      quota: quotaMap.isNotEmpty ? AiQuotaStatus.fromMap(quotaMap) : null,
      pendingAction:
      pendingMap.isNotEmpty ? AiPendingAction.fromMap(pendingMap) : null,
    );
  }

  Map<String, dynamic> _asJsonMap(dynamic raw) {
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        // Biarkan jatuh ke map kosong.
      }
    }
    return <String, dynamic>{};
  }

  static String friendlyError(Object error) {
    if (error is AiAssistantException) {
      return error.message;
    }
    if (error is PostgrestException) {
      return error.message;
    }
    if (error is AuthException) {
      return error.message;
    }
    return error.toString();
  }
}