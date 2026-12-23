class AiQuotaStatus {
  final String workspaceId;
  final String usageDate;
  final int dailyLimit;
  final int usedTokens;
  final int remainingTokens;
  final int requestCount;
  final DateTime? resetsAt;
  final bool isUnlimited;

  const AiQuotaStatus({
    required this.workspaceId,
    required this.usageDate,
    required this.dailyLimit,
    required this.usedTokens,
    required this.remainingTokens,
    required this.requestCount,
    this.resetsAt,
    this.isUnlimited = false,
  });

  factory AiQuotaStatus.fromMap(Map<String, dynamic> map) {
    return AiQuotaStatus(
      workspaceId: map['workspace_id']?.toString() ?? '',
      usageDate: map['usage_date']?.toString() ?? '',
      dailyLimit: _toInt(map['daily_limit']),
      usedTokens: _toInt(map['used_tokens']),
      remainingTokens: _toInt(map['remaining_tokens']),
      requestCount: _toInt(map['request_count']),
      resetsAt: _parseNullableTimestamp(map['resets_at']),
      isUnlimited: map['is_unlimited'] == true,
    );
  }

  AiQuotaStatus copyWith({
    bool? isUnlimited,
  }) {
    return AiQuotaStatus(
      workspaceId: workspaceId,
      usageDate: usageDate,
      dailyLimit: dailyLimit,
      usedTokens: usedTokens,
      remainingTokens: remainingTokens,
      requestCount: requestCount,
      resetsAt: resetsAt,
      isUnlimited: isUnlimited ?? this.isUnlimited,
    );
  }

  double get usageRatio {
    if (isUnlimited || dailyLimit <= 0) return 0;
    return (usedTokens / dailyLimit).clamp(0.0, 1.0);
  }

  bool get isExhausted => !isUnlimited && remainingTokens <= 0;

  bool get isLow =>
      !isUnlimited &&
          dailyLimit > 0 &&
          remainingTokens > 0 &&
          (remainingTokens / dailyLimit) <= 0.15;
}

class AiFileAttachment {
  final String id;
  final String filename;
  final String title;
  final String format; // csv | md | txt | json
  final String mimeType;
  final int sizeBytes;
  final int rowCount;
  final String content;

  const AiFileAttachment({
    required this.id,
    required this.filename,
    required this.title,
    required this.format,
    required this.mimeType,
    required this.sizeBytes,
    required this.rowCount,
    required this.content,
  });

  factory AiFileAttachment.fromMap(Map<String, dynamic> map) {
    final fmt = (map['format']?.toString() ?? 'txt').toLowerCase();
    return AiFileAttachment(
      id: map['id']?.toString() ?? '',
      filename: map['filename']?.toString() ?? 'data-laci.$fmt',
      title: map['title']?.toString() ?? 'File Data',
      format: fmt,
      mimeType: map['mime_type']?.toString() ?? _defaultMimeType(fmt),
      sizeBytes: _toInt(map['size_bytes']),
      rowCount: _toInt(map['row_count']),
      content: map['content']?.toString() ?? '',
    );
  }

  String get safeFilename {
    final cleaned = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return cleaned.isEmpty ? 'data-laci.$format' : cleaned;
  }

  static String _defaultMimeType(String fmt) {
    switch (fmt) {
      case 'csv':
        return 'text/csv';
      case 'md':
        return 'text/markdown';
      case 'json':
        return 'application/json';
      default:
        return 'text/plain';
    }
  }
}

class AiMessage {
  final String id;
  final String role;
  final String content;
  final int totalTokens;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;

  const AiMessage({
    required this.id,
    required this.role,
    required this.content,
    this.totalTokens = 0,
    this.metadata = const {},
    required this.createdAt,
  });

  factory AiMessage.fromMap(Map<String, dynamic> map) {
    final rawMeta = map['metadata'];
    return AiMessage(
      id: map['id'].toString(),
      role: map['role']?.toString() ?? 'model',
      content: map['content']?.toString() ?? '',
      totalTokens: _toInt(map['total_tokens']),
      metadata: rawMeta is Map
          ? Map<String, dynamic>.from(rawMeta)
          : const <String, dynamic>{},
      createdAt: _parseNullableTimestamp(map['created_at']) ?? DateTime.now(),
    );
  }

  bool get isUser => role == 'user';

  bool get isModel => role == 'model';

  List<AiFileAttachment> get attachments {
    final raw = metadata['attachments'];
    if (raw is! List) return const [];
    final out = <AiFileAttachment>[];
    for (final item in raw) {
      if (item is Map) {
        final att = AiFileAttachment.fromMap(Map<String, dynamic>.from(item));
        if (att.content.isNotEmpty) {
          out.add(att);
        }
      }
    }
    return out;
  }
}

class AiPendingAction {
  final String id;
  final String workspaceId;
  final String? messageId;
  final String actionType;
  final String summary;
  final Map<String, dynamic> payload;
  final String status;
  final String? errorMessage;
  final DateTime expiresAt;
  final DateTime? resolvedAt;
  final DateTime createdAt;

  const AiPendingAction({
    required this.id,
    required this.workspaceId,
    this.messageId,
    required this.actionType,
    required this.summary,
    this.payload = const {},
    required this.status,
    this.errorMessage,
    required this.expiresAt,
    this.resolvedAt,
    required this.createdAt,
  });

  factory AiPendingAction.fromMap(Map<String, dynamic> map) {
    final rawPayload = map['payload'];
    return AiPendingAction(
      id: map['id'].toString(),
      workspaceId: map['workspace_id']?.toString() ?? '',
      messageId: map['message_id']?.toString(),
      actionType: map['action_type']?.toString() ?? '',
      summary: map['summary']?.toString() ?? '',
      payload: rawPayload is Map
          ? Map<String, dynamic>.from(rawPayload)
          : const <String, dynamic>{},
      status: map['status']?.toString() ?? 'pending',
      errorMessage: map['error_message']?.toString(),
      expiresAt: _parseNullableTimestamp(map['expires_at']) ?? DateTime.now(),
      resolvedAt: _parseNullableTimestamp(map['resolved_at']),
      createdAt: _parseNullableTimestamp(map['created_at']) ?? DateTime.now(),
    );
  }

  bool get isExpired =>
      status == 'expired' ||
          (status == 'pending' && !DateTime.now().isBefore(expiresAt));

  bool get canRespond => status == 'pending' && !isExpired;

  bool get isDestructive => actionType.startsWith('delete_');

  String get actionLabel {
    switch (actionType) {
      case 'add_transaction':
        return 'Tambah Transaksi';
      case 'delete_transaction':
        return 'Hapus Transaksi';
      case 'add_wallet':
        return 'Tambah Dompet';
      case 'update_wallet':
        return 'Ubah Dompet';
      case 'set_wallet_active':
        return 'Status Dompet';
      case 'delete_wallet':
        return 'Hapus Dompet';
      case 'add_savings_goal':
        return 'Buat Target Tabungan';
      case 'update_savings_goal':
        return 'Ubah Target Tabungan';
      case 'set_savings_goal_active':
        return 'Status Target Tabungan';
      case 'delete_savings_goal':
        return 'Hapus Target Tabungan';
      case 'add_savings_entry':
        return 'Setor / Tarik Tabungan';
      case 'delete_savings_entry':
        return 'Hapus Riwayat Tabungan';
      default:
        return 'Perubahan Data';
    }
  }

  String get statusLabel {
    if (isExpired) return 'Kedaluwarsa';
    switch (status) {
      case 'executed':
        return 'Berhasil disimpan';
      case 'cancelled':
        return 'Dibatalkan';
      case 'failed':
        return 'Gagal';
      case 'pending':
      default:
        return 'Menunggu konfirmasi';
    }
  }
}

class AiChatResult {
  final AiMessage userMessage;
  final AiMessage assistantMessage;
  final List<AiPendingAction> pendingActions;
  final int totalTokensUsed;
  final AiQuotaStatus? quota;

  const AiChatResult({
    required this.userMessage,
    required this.assistantMessage,
    required this.pendingActions,
    required this.totalTokensUsed,
    this.quota,
  });
}

class AiActionResult {
  final AiPendingAction pendingAction;
  final String message;

  const AiActionResult({
    required this.pendingAction,
    required this.message,
  });
}

class AiAssistantException implements Exception {
  final String message;
  final String? code;
  final int? statusCode;
  final AiQuotaStatus? quota;
  final AiPendingAction? pendingAction;

  const AiAssistantException(
      this.message, {
        this.code,
        this.statusCode,
        this.quota,
        this.pendingAction,
      });

  @override
  String toString() => message;
}

String formatTokenCount(int value) {
  final isNegative = value < 0;
  final raw = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    final posFromEnd = raw.length - i;
    buffer.write(raw[i]);
    if (posFromEnd > 1 && posFromEnd % 3 == 1) {
      buffer.write('.');
    }
  }
  return isNegative ? '-$buffer' : buffer.toString();
}

String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

String formatTimeHm(DateTime date) {
  final h = date.hour.toString().padLeft(2, '0');
  final m = date.minute.toString().padLeft(2, '0');
  return '$h.$m';
}

int _toInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

DateTime? _parseNullableTimestamp(dynamic value) {
  final raw = value?.toString();
  if (raw == null || raw.isEmpty) return null;
  return DateTime.tryParse(raw)?.toLocal();
}