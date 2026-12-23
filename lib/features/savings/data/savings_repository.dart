import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/savings_models.dart';

typedef _ProfileNameMap = Map<String, String>;

class SavingsRepository {
  final String workspaceId;
  final SupabaseClient _client;

  static const String _goalSelectColumns =
      'id, workspace_id, name, target_amount, initial_amount, target_date, '
      'cadence, planned_amount, anchor_day, note, is_active, '
      'inactive_reason, completed_at, deactivated_at, created_by, '
      'created_at, updated_at';

  SavingsRepository({
    required this.workspaceId,
    SupabaseClient? client,
  }) : _client = client ?? Supabase.instance.client;

  String? get currentUserId => _client.auth.currentUser?.id;

  Future<int> syncAutoDeactivateTargets() async {
    try {
      final result = await _client.rpc(
        'sync_auto_deactivate_targets',
        params: {'p_workspace_id': workspaceId},
      );
      if (result is Map) {
        return _toInt(result['goals']);
      }
      return 0;
    } catch (_) {
      return 0;
    }
  }

  Future<List<SavingsGoal>> fetchGoals() async {
    final rows = await _client
        .from('savings_goals')
        .select(_goalSelectColumns)
        .eq('workspace_id', workspaceId)
        .order('created_at', ascending: true);

    return rows
        .map<SavingsGoal>((raw) => _goalFromMap(Map<String, dynamic>.from(raw)))
        .toList();
  }

  Future<SavingsGoal?> fetchGoalById(String goalId) async {
    final row = await _client
        .from('savings_goals')
        .select(_goalSelectColumns)
        .eq('id', goalId)
        .eq('workspace_id', workspaceId)
        .maybeSingle();

    if (row == null) return null;
    return _goalFromMap(Map<String, dynamic>.from(row));
  }

  Future<List<SavingsEntry>> fetchEntries() async {
    final rows = await _client
        .from('savings_entries')
        .select(
      'id, workspace_id, goal_id, type, amount, note, source, '
          'created_by, created_at',
    )
        .eq('workspace_id', workspaceId)
        .order('created_at', ascending: false);

    final actorIds = rows
        .map((r) => r['created_by']?.toString())
        .whereType<String>()
        .toSet()
        .toList();
    final nameMap = await _fetchProfileNames(actorIds);

    return rows.map<SavingsEntry>((raw) {
      final map = Map<String, dynamic>.from(raw);
      final uid = map['created_by']?.toString();
      return _entryFromMap(
        map,
        uid != null ? (nameMap[uid] ?? 'Pengguna') : 'Sistem',
      );
    }).toList();
  }

  Future<SavingsGoal> addGoal(SavingsGoalFormResult input) async {
    final row = await _client
        .from('savings_goals')
        .insert({
      'workspace_id': workspaceId,
      'name': input.name.trim(),
      'target_amount': input.targetAmount,
      'initial_amount': input.initialAmount,
      'target_date': input.targetDate != null
          ? _formatDateOnly(input.targetDate!)
          : null,
      'cadence': input.cadence.id,
      'planned_amount': input.plannedAmount,
      'anchor_day': input.anchorDay,
      'note': input.note.trim(),
    })
        .select(_goalSelectColumns)
        .single();

    var goal = _goalFromMap(Map<String, dynamic>.from(row));
    if (goal.targetAmount > 0 && goal.initialAmount >= goal.targetAmount) {
      goal = (await fetchGoalById(goal.id)) ?? goal;
    }

    await _tryAddActivityLog(
      action: 'create',
      entityType: 'savings_goal',
      entityId: goal.id,
      summary: 'Membuat target tabungan ${goal.name}',
    );
    return goal;
  }

  Future<SavingsGoal> updateGoal(
      String goalId,
      SavingsGoalFormResult input,
      ) async {
    final row = await _client
        .from('savings_goals')
        .update({
      'name': input.name.trim(),
      'target_amount': input.targetAmount,
      'initial_amount': input.initialAmount,
      'target_date': input.targetDate != null
          ? _formatDateOnly(input.targetDate!)
          : null,
      'cadence': input.cadence.id,
      'planned_amount': input.plannedAmount,
      'anchor_day': input.anchorDay,
      'note': input.note.trim(),
    })
        .eq('id', goalId)
        .eq('workspace_id', workspaceId)
        .select(_goalSelectColumns)
        .single();

    var goal = _goalFromMap(Map<String, dynamic>.from(row));
    goal = (await fetchGoalById(goal.id)) ?? goal;

    await _tryAddActivityLog(
      action: 'update',
      entityType: 'savings_goal',
      entityId: goal.id,
      summary: 'Memperbarui target tabungan ${goal.name}',
    );
    return goal;
  }

  Future<void> setGoalActive(
      String goalId, {
        required bool isActive,
      }) async {
    await _client.rpc(
      'set_savings_goal_active',
      params: {
        'p_workspace_id': workspaceId,
        'p_goal_id': goalId,
        'p_is_active': isActive,
      },
    );
  }

  Future<void> deleteGoal(String goalId, {required String goalName}) async {
    await _client.rpc(
      'delete_savings_goal_with_log',
      params: {
        'p_workspace_id': workspaceId,
        'p_goal_id': goalId,
        'p_summary': 'Menghapus target tabungan $goalName',
      },
    );
  }

  Future<SavingsEntry> addEntry(
      SavingsEntryFormResult input, {
        required String summary,
      }) async {
    final row = await _client
        .from('savings_entries')
        .insert({
      'workspace_id': workspaceId,
      'goal_id': input.goalId,
      'type': input.type.id,
      'amount': input.amount,
      'note': input.note.trim(),
      'source': 'manual',
    })
        .select(
      'id, workspace_id, goal_id, type, amount, note, source, '
          'created_by, created_at',
    )
        .single();

    final map = Map<String, dynamic>.from(row);
    final uid = map['created_by']?.toString();
    String actorName = 'Anda';
    if (uid != null) {
      final names = await _fetchProfileNames([uid]);
      actorName = names[uid] ?? 'Anda';
    }

    final entry = _entryFromMap(map, actorName);
    await _tryAddActivityLog(
      action: 'create',
      entityType: 'savings_entry',
      entityId: entry.id,
      summary: summary,
    );
    return entry;
  }

  Future<void> deleteEntry(String entryId, {required String summary}) async {
    await _client.rpc(
      'delete_savings_entry_with_log',
      params: {
        'p_workspace_id': workspaceId,
        'p_entry_id': entryId,
        'p_summary': summary,
      },
    );
  }

  Future<_ProfileNameMap> _fetchProfileNames(List<String> userIds) async {
    if (userIds.isEmpty) return {};
    try {
      final rows = await _client
          .from('profiles')
          .select('id, display_name')
          .inFilter('id', userIds);

      final map = <String, String>{};
      for (final row in rows) {
        map[row['id'].toString()] = row['display_name'].toString();
      }
      return map;
    } catch (_) {
      return {};
    }
  }

  Future<void> _tryAddActivityLog({
    required String action,
    required String entityType,
    String? entityId,
    required String summary,
  }) async {
    try {
      await _client.from('activity_logs').insert({
        'workspace_id': workspaceId,
        'module': 'savings',
        'action': action,
        'entity_type': entityType,
        'entity_id': entityId,
        'summary': summary,
        'source': 'app',
      });
    } catch (_) {
      // Log bersifat pendukung agar aksi utama tidak dianggap gagal.
    }
  }

  SavingsGoal _goalFromMap(Map<String, dynamic> map) {
    final rawDate = map['target_date']?.toString();
    final parsedDate = rawDate != null ? DateTime.tryParse(rawDate) : null;

    final rawActive = map['is_active'];
    final isActive = rawActive == null
        ? true
        : (rawActive is bool
        ? rawActive
        : rawActive.toString().toLowerCase() == 'true');

    return SavingsGoal(
      id: map['id'].toString(),
      workspaceId: map['workspace_id'].toString(),
      name: map['name'].toString(),
      targetAmount: _toInt(map['target_amount']),
      initialAmount: _toInt(map['initial_amount']),
      targetDate: parsedDate != null
          ? DateTime(parsedDate.year, parsedDate.month, parsedDate.day)
          : null,
      cadence: SavingsCadence.fromId(map['cadence']?.toString()),
      plannedAmount: _toNullableInt(map['planned_amount']),
      anchorDay: _toNullableInt(map['anchor_day']),
      note: map['note']?.toString() ?? '',
      isActive: isActive,
      inactiveReason:
      SavingsInactiveReason.fromId(map['inactive_reason']?.toString()),
      completedAt: _parseNullableTimestamp(map['completed_at']),
      deactivatedAt: _parseNullableTimestamp(map['deactivated_at']),
      createdBy: map['created_by']?.toString(),
      createdAt: DateTime.parse(map['created_at'].toString()).toLocal(),
      updatedAt: DateTime.parse(map['updated_at'].toString()).toLocal(),
    );
  }

  SavingsEntry _entryFromMap(Map<String, dynamic> map, String actorName) {
    return SavingsEntry(
      id: map['id'].toString(),
      workspaceId: map['workspace_id'].toString(),
      goalId: map['goal_id'].toString(),
      type: SavingsEntryType.fromId(map['type']?.toString()),
      amount: _toInt(map['amount']),
      note: map['note']?.toString() ?? '',
      source: map['source']?.toString() ?? 'manual',
      createdBy: map['created_by']?.toString(),
      createdByName: actorName,
      createdAt: DateTime.parse(map['created_at'].toString()).toLocal(),
    );
  }

  DateTime? _parseNullableTimestamp(dynamic value) {
    final raw = value?.toString();
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  int? _toNullableInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  String _formatDateOnly(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String friendlyError(Object error) {
    if (error is PostgrestException) {
      if (error.code == '42501') {
        return 'Akses ditolak. Peran Anda di ruang ini tidak mengizinkan aksi tersebut.';
      }
      if (error.code == '23505') {
        return 'Nama target tabungan sudah digunakan di ruang ini.';
      }
      if (error.code == '23514') {
        return 'Data nominal atau jadwal tidak valid.';
      }
      return error.message;
    }
    if (error is AuthException) {
      return error.message;
    }
    return error.toString();
  }
}