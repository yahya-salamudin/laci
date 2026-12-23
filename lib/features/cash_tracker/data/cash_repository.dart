import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/formatters.dart';
import '../models/cash_models.dart';

class CashRepository {
  static const String _walletColumns =
      'id, name, initial_balance, target_amount, target_date, '
      'savings_cadence, planned_amount, anchor_day, is_active, '
      'inactive_reason, completed_at, deactivated_at';

  final SupabaseClient _client;
  final String workspaceId;

  CashRepository({
    required this.workspaceId,
    SupabaseClient? client,
  }) : _client = client ?? Supabase.instance.client;

  Future<void> syncAutoDeactivateTargets() async {
    await _client.rpc(
      'sync_auto_deactivate_targets',
      params: {'p_workspace_id': workspaceId},
    );
  }

  Future<List<Wallet>> fetchWallets() async {
    final rows = await _client
        .from('wallets')
        .select(_walletColumns)
        .eq('workspace_id', workspaceId)
        .order('created_at', ascending: true);

    return rows.map<Wallet>(_walletFromMap).toList();
  }

  Future<Wallet> addWallet({
    required String name,
    required int initialBalance,
    int? targetAmount,
    DateTime? targetDate,
    SavingsCadence savingsCadence = SavingsCadence.none,
    int? plannedAmount,
    int? anchorDay,
  }) async {
    final cleanName = name.trim();
    final data = await _client
        .from('wallets')
        .insert({
      'workspace_id': workspaceId,
      'name': cleanName,
      'initial_balance': initialBalance,
      'target_amount': targetAmount,
      'target_date': targetDate != null ? _toDateOnly(targetDate) : null,
      'savings_cadence': savingsCadence.name,
      'planned_amount': plannedAmount,
      'anchor_day': anchorDay,
    })
        .select(_walletColumns)
        .single();

    final wallet = _walletFromMap(data);
    await _tryLog(
      action: 'create',
      entityType: 'wallet',
      entityId: wallet.id,
      summary:
      'Menambah dompet ${wallet.name} (saldo awal ${formatRupiah(wallet.initialBalance)})',
    );
    return wallet;
  }

  Future<Wallet> updateWallet({
    required String id,
    required String name,
    required int initialBalance,
    int? targetAmount,
    DateTime? targetDate,
    SavingsCadence savingsCadence = SavingsCadence.none,
    int? plannedAmount,
    int? anchorDay,
  }) async {
    final cleanName = name.trim();
    final data = await _client
        .from('wallets')
        .update({
      'name': cleanName,
      'initial_balance': initialBalance,
      'target_amount': targetAmount,
      'target_date': targetDate != null ? _toDateOnly(targetDate) : null,
      'savings_cadence': savingsCadence.name,
      'planned_amount': plannedAmount,
      'anchor_day': anchorDay,
    })
        .eq('id', id)
        .eq('workspace_id', workspaceId)
        .select(_walletColumns)
        .single();

    final wallet = _walletFromMap(data);
    await _tryLog(
      action: 'update',
      entityType: 'wallet',
      entityId: wallet.id,
      summary:
      'Mengubah dompet ${wallet.name} (saldo awal ${formatRupiah(wallet.initialBalance)})',
    );
    return wallet;
  }

  Future<void> setWalletActive({
    required String id,
    required bool isActive,
  }) async {
    await _client.rpc(
      'set_wallet_active',
      params: {
        'p_workspace_id': workspaceId,
        'p_wallet_id': id,
        'p_is_active': isActive,
      },
    );
  }

  Future<void> deleteWallet(String id, {String? walletName}) async {
    await _client.rpc(
      'delete_wallet_with_log',
      params: {
        'p_workspace_id': workspaceId,
        'p_wallet_id': id,
        'p_summary': 'Menghapus dompet ${walletName ?? id}',
      },
    );
  }

  Future<List<TransactionItem>> fetchTransactions() async {
    final rows = await _client
        .from('transactions')
        .select(
      'id, type, target_wallet_id, category, note, source, raw_text, created_at, '
          'transaction_splits(wallet_id, amount)',
    )
        .eq('workspace_id', workspaceId)
        .order('created_at', ascending: false);

    return rows.map<TransactionItem>(_transactionFromMap).toList();
  }

  Future<TransactionItem> addTransaction(TransactionItem tx) async {
    await _client.from('transactions').insert({
      'id': tx.id,
      'workspace_id': workspaceId,
      'type': tx.type.name,
      'target_wallet_id': tx.targetWalletId,
      'category': tx.category,
      'note': tx.note,
      'source': tx.source,
      'raw_text': tx.rawText,
      'created_at': tx.createdAt.toUtc().toIso8601String(),
    });

    try {
      final splitRows = tx.splits
          .map(
            (s) => {
          'transaction_id': tx.id,
          'wallet_id': s.walletId,
          'amount': s.amount,
          'workspace_id': workspaceId,
        },
      )
          .toList();
      await _client.from('transaction_splits').insert(splitRows);

      final typeLabel = tx.type == TransactionType.expense
          ? 'pengeluaran'
          : (tx.type == TransactionType.income ? 'pemasukan' : 'transfer');
      final desc =
      tx.note.isNotEmpty ? '${tx.category} (${tx.note})' : tx.category;
      await _tryLog(
        action: 'create',
        entityType: 'transaction',
        entityId: tx.id,
        summary: 'Mencatat $typeLabel $desc ${formatRupiah(tx.totalAmount)}',
      );
      return tx;
    } catch (_) {
      try {
        await _client
            .from('transactions')
            .delete()
            .eq('id', tx.id)
            .eq('workspace_id', workspaceId);
      } catch (_) {
        // Biarkan error asli dari insert splits tetap diteruskan ke pemanggil.
      }
      rethrow;
    }
  }

  Future<void> deleteTransaction(String id, {String? summary}) async {
    await _client.rpc(
      'delete_transaction_with_log',
      params: {
        'p_workspace_id': workspaceId,
        'p_transaction_id': id,
        'p_summary': summary ?? 'Menghapus transaksi',
      },
    );
  }

  Future<void> _tryLog({
    required String action,
    required String entityType,
    required String entityId,
    required String summary,
  }) async {
    try {
      await _client.from('activity_logs').insert({
        'workspace_id': workspaceId,
        'module': 'cash_tracker',
        'action': action,
        'entity_type': entityType,
        'entity_id': entityId,
        'summary': summary,
        'source': 'app',
      });
    } catch (_) {
      // Log bersifat pendukung agar transaksi utama tetap sukses.
    }
  }

  static String friendlyError(Object error) {
    if (error is PostgrestException) {
      if (error.code == '42501') {
        return 'Peran Anda di ruang ini hanya dapat melihat data.';
      }
      if (error.code == '23505') {
        return 'Nama dompet sudah digunakan di ruang ini.';
      }
      if (error.code == '23503') {
        return error.message.toLowerCase().contains('nonaktifkan')
            ? error.message
            : 'Dompet masih digunakan pada riwayat transaksi.';
      }
      if (error.code == '22023') {
        return error.message;
      }
      return error.message;
    }
    if (error is AuthException) {
      return error.message;
    }
    return error.toString();
  }

  Wallet _walletFromMap(Map<String, dynamic> map) {
    final rawCadence = map['savings_cadence']?.toString() ?? 'none';
    final cadence = SavingsCadence.values.firstWhere(
          (e) => e.name == rawCadence,
      orElse: () => SavingsCadence.none,
    );
    final rawDate = map['target_date']?.toString();
    final targetDate =
    (rawDate == null || rawDate.isEmpty) ? null : DateTime.tryParse(rawDate);
    final rawCompleted = map['completed_at']?.toString();
    final rawDeactivated = map['deactivated_at']?.toString();

    return Wallet(
      id: map['id'].toString(),
      name: map['name'].toString(),
      initialBalance: _toInt(map['initial_balance']),
      targetAmount:
      map['target_amount'] == null ? null : _toInt(map['target_amount']),
      targetDate: targetDate == null
          ? null
          : DateTime(targetDate.year, targetDate.month, targetDate.day),
      savingsCadence: cadence,
      plannedAmount:
      map['planned_amount'] == null ? null : _toInt(map['planned_amount']),
      anchorDay: map['anchor_day'] == null ? null : _toInt(map['anchor_day']),
      isActive: (map['is_active'] as bool?) ?? true,
      inactiveReason:
      WalletInactiveReason.fromId(map['inactive_reason']?.toString()),
      completedAt:
      rawCompleted != null ? DateTime.tryParse(rawCompleted)?.toLocal() : null,
      deactivatedAt: rawDeactivated != null
          ? DateTime.tryParse(rawDeactivated)?.toLocal()
          : null,
    );
  }

  String _toDateOnly(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  TransactionItem _transactionFromMap(Map<String, dynamic> map) {
    final rawSplits = (map['transaction_splits'] as List<dynamic>?) ?? const [];
    final splits = rawSplits
        .map((item) => _splitFromMap(Map<String, dynamic>.from(item as Map)))
        .toList();

    return TransactionItem(
      id: map['id'].toString(),
      type: _parseType(map['type']?.toString() ?? 'expense'),
      splits: splits,
      targetWalletId: map['target_wallet_id']?.toString(),
      category: map['category']?.toString() ?? 'Lainnya',
      note: map['note']?.toString() ?? '',
      source: map['source']?.toString() ?? 'manual',
      rawText: map['raw_text']?.toString(),
      createdAt: DateTime.parse(map['created_at'].toString()).toLocal(),
    );
  }

  PaymentSplit _splitFromMap(Map<String, dynamic> map) {
    return PaymentSplit(
      walletId: map['wallet_id'].toString(),
      amount: _toInt(map['amount']),
    );
  }

  TransactionType _parseType(String raw) {
    switch (raw) {
      case 'income':
        return TransactionType.income;
      case 'transfer':
        return TransactionType.transfer;
      case 'expense':
      default:
        return TransactionType.expense;
    }
  }

  int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}