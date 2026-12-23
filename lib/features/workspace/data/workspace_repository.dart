import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/workspace_models.dart';

typedef NameMap = Map<String, String>;

class WorkspaceRepository {
  final SupabaseClient _client;

  WorkspaceRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  String get currentUserId {
    final id = _client.auth.currentUser?.id;
    if (id == null) {
      throw StateError('Sesi Anda tidak ditemukan. Silakan masuk kembali.');
    }
    return id;
  }

  String? get currentUserEmail => _client.auth.currentUser?.email;

  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  Future<UserProfile> fetchCurrentProfile() async {
    final uid = currentUserId;
    final row = await _client
        .from('profiles')
        .select('id, display_name')
        .eq('id', uid)
        .single();

    return UserProfile(
      id: row['id'].toString(),
      displayName: row['display_name'].toString(),
    );
  }

  Future<UserProfile> updateDisplayName(String displayName) async {
    final uid = currentUserId;
    final row = await _client
        .from('profiles')
        .update({'display_name': displayName.trim()})
        .eq('id', uid)
        .select('id, display_name')
        .single();

    return UserProfile(
      id: row['id'].toString(),
      displayName: row['display_name'].toString(),
    );
  }

  Future<WhatsappLinkInfo> fetchMyWhatsappLink() async {
    final uid = currentUserId;
    final row = await _client
        .from('user_whatsapp_links')
        .select('whatsapp_jid, link_code')
        .eq('user_id', uid)
        .maybeSingle();

    if (row == null) return const WhatsappLinkInfo();
    return WhatsappLinkInfo(
      whatsappJid: row['whatsapp_jid']?.toString(),
      linkCode: row['link_code']?.toString(),
    );
  }

  Future<String> regenerateMyWhatsappCode() async {
    final result = await _client.rpc('regenerate_wa_link_code');
    return result.toString();
  }

  Future<List<Workspace>> fetchWorkspaces() async {
    final uid = currentUserId;
    final memberRows = await _client
        .from('workspace_members')
        .select('workspace_id, role')
        .eq('user_id', uid);

    if (memberRows.isEmpty) return [];

    final roleByWorkspace = <String, String>{};
    for (final row in memberRows) {
      roleByWorkspace[row['workspace_id'].toString()] = row['role'].toString();
    }

    final wsRows = await _client
        .from('workspaces')
        .select(
      'id, name, category, enabled_modules, is_personal, invite_code, '
          'whatsapp_group_jid, created_by, created_at',
    )
        .inFilter('id', roleByWorkspace.keys.toList())
        .order('is_personal', ascending: false)
        .order('created_at', ascending: true);

    return wsRows.map<Workspace>((raw) {
      final map = Map<String, dynamic>.from(raw);
      final id = map['id'].toString();
      return _workspaceFromMap(map, roleByWorkspace[id] ?? 'member');
    }).toList();
  }

  Future<Workspace> createWorkspace({
    required String name,
    required String category,
    required List<String> enabledModules,
  }) async {
    final uid = currentUserId;
    final row = await _client
        .from('workspaces')
        .insert({
      'name': name.trim(),
      'category': category,
      'enabled_modules': enabledModules,
      'is_personal': false,
      'created_by': uid,
    })
        .select(
      'id, name, category, enabled_modules, is_personal, invite_code, '
          'whatsapp_group_jid, created_by, created_at',
    )
        .single();

    final ws = _workspaceFromMap(Map<String, dynamic>.from(row), 'owner');
    await tryAddActivityLog(
      workspaceId: ws.id,
      module: 'workspace',
      action: 'create',
      entityType: 'workspace',
      entityId: ws.id,
      summary: 'Membuat ruang ${ws.name}',
    );
    return ws;
  }

  Future<Workspace> updateWorkspace({
    required String workspaceId,
    required String name,
    required String category,
    required List<String> enabledModules,
  }) async {
    final row = await _client
        .from('workspaces')
        .update({
      'name': name.trim(),
      'category': category,
      'enabled_modules': enabledModules,
    })
        .eq('id', workspaceId)
        .select(
      'id, name, category, enabled_modules, is_personal, invite_code, '
          'whatsapp_group_jid, created_by, created_at',
    )
        .single();

    final ws = _workspaceFromMap(Map<String, dynamic>.from(row), 'owner');
    await tryAddActivityLog(
      workspaceId: ws.id,
      module: 'workspace',
      action: 'update',
      entityType: 'workspace',
      entityId: ws.id,
      summary: 'Memperbarui pengaturan ruang ${ws.name}',
    );
    return ws;
  }

  Future<String> joinWorkspaceByCode(String code) async {
    final wsId = await _client.rpc(
      'join_workspace_by_code',
      params: {'p_code': code.trim().toUpperCase()},
    );
    return wsId.toString();
  }

  Future<String?> fetchGroupLinkCode(String workspaceId) async {
    final row = await _client
        .from('workspace_group_codes')
        .select('link_code')
        .eq('workspace_id', workspaceId)
        .maybeSingle();

    return row?['link_code']?.toString();
  }

  Future<String> regenerateGroupLinkCode(String workspaceId) async {
    final res = await _client.rpc(
      'regenerate_group_link_code',
      params: {'p_workspace_id': workspaceId},
    );
    return res.toString();
  }

  Future<void> unlinkWorkspaceGroup(String workspaceId) async {
    await _client.rpc(
      'unlink_workspace_group',
      params: {'p_workspace_id': workspaceId},
    );
    await tryAddActivityLog(
      workspaceId: workspaceId,
      module: 'workspace',
      action: 'update',
      entityType: 'whatsapp_group',
      entityId: workspaceId,
      summary: 'Melepas koneksi grup WhatsApp',
    );
  }

  Future<List<WorkspaceMember>> fetchWorkspaceMembers(
      String workspaceId,
      ) async {
    final rows = await _client
        .from('workspace_members')
        .select('user_id, role, joined_at')
        .eq('workspace_id', workspaceId)
        .order('joined_at', ascending: true);

    final userIds = rows.map((r) => r['user_id'].toString()).toSet().toList();
    final nameMap = await _fetchProfileNames(userIds);

    return rows.map<WorkspaceMember>((row) {
      final uid = row['user_id'].toString();
      return WorkspaceMember(
        userId: uid,
        displayName: nameMap[uid] ?? 'Pengguna',
        role: row['role'].toString(),
        joinedAt: DateTime.parse(row['joined_at'].toString()).toLocal(),
      );
    }).toList();
  }

  Future<void> updateMemberRole({
    required String workspaceId,
    required String userId,
    required String role,
    required String memberName,
  }) async {
    await _client
        .from('workspace_members')
        .update({'role': role})
        .eq('workspace_id', workspaceId)
        .eq('user_id', userId);

    final label = role == 'viewer' ? 'Penonton' : 'Anggota';
    await tryAddActivityLog(
      workspaceId: workspaceId,
      module: 'workspace',
      action: 'update',
      entityType: 'member',
      entityId: userId,
      summary: 'Mengubah peran $memberName menjadi $label',
    );
  }

  Future<void> removeMember({
    required String workspaceId,
    required String userId,
    required String memberName,
  }) async {
    await _client
        .from('workspace_members')
        .delete()
        .eq('workspace_id', workspaceId)
        .eq('user_id', userId);

    await tryAddActivityLog(
      workspaceId: workspaceId,
      module: 'workspace',
      action: 'leave',
      entityType: 'member',
      entityId: userId,
      summary: 'Mengeluarkan $memberName dari ruang',
    );
  }

  Future<void> leaveWorkspace(Workspace workspace) async {
    final uid = currentUserId;
    if (workspace.canEdit) {
      await tryAddActivityLog(
        workspaceId: workspace.id,
        module: 'workspace',
        action: 'leave',
        entityType: 'member',
        entityId: uid,
        summary: 'Keluar dari ruang ${workspace.name}',
      );
    }

    await _client
        .from('workspace_members')
        .delete()
        .eq('workspace_id', workspace.id)
        .eq('user_id', uid);
  }

  Future<void> deleteWorkspace(String workspaceId) async {
    // Hapus transaksi dulu karena FK wallet memakai ON DELETE RESTRICT.
    await _client
        .from('transactions')
        .delete()
        .eq('workspace_id', workspaceId);
    await _client.from('wallets').delete().eq('workspace_id', workspaceId);
    await _client.from('workspaces').delete().eq('id', workspaceId);
  }

  Future<List<ActivityLogItem>> fetchActivityLogs(
      String workspaceId, {
        int limit = 100,
      }) async {
    final rows = await _client
        .from('activity_logs')
        .select(
      'id, workspace_id, actor_id, module, action, entity_type, '
          'entity_id, summary, source, created_at, has_snapshot, '
          'restored_at, restored_by',
    )
        .eq('workspace_id', workspaceId)
        .order('created_at', ascending: false)
        .limit(limit);

    final userIds = <String>{
      ...rows.map((r) => r['actor_id']?.toString()).whereType<String>(),
      ...rows.map((r) => r['restored_by']?.toString()).whereType<String>(),
    }.toList();
    final nameMap = await _fetchProfileNames(userIds);

    return rows.map<ActivityLogItem>((row) {
      final actorId = row['actor_id']?.toString();
      final restoredBy = row['restored_by']?.toString();
      final rawRestoredAt = row['restored_at']?.toString();

      return ActivityLogItem(
        id: row['id'].toString(),
        workspaceId: row['workspace_id'].toString(),
        actorId: actorId,
        actorName: actorId != null ? (nameMap[actorId] ?? 'Pengguna') : 'Sistem',
        module: row['module']?.toString() ?? 'workspace',
        action: row['action']?.toString() ?? 'update',
        entityType: row['entity_type']?.toString() ?? '',
        entityId: row['entity_id']?.toString(),
        summary: row['summary']?.toString() ?? '',
        source: row['source']?.toString() ?? 'app',
        createdAt: DateTime.parse(row['created_at'].toString()).toLocal(),
        hasSnapshot: (row['has_snapshot'] as bool?) ?? false,
        restoredAt: rawRestoredAt != null
            ? DateTime.parse(rawRestoredAt).toLocal()
            : null,
        restoredBy: restoredBy,
        restoredByName:
        restoredBy != null ? (nameMap[restoredBy] ?? 'Pengguna') : null,
      );
    }).toList();
  }

  Future<String> restoreDeletedActivity({
    required String workspaceId,
    required String logId,
  }) async {
    final result = await _client.rpc(
      'restore_deleted_activity',
      params: {
        'p_workspace_id': workspaceId,
        'p_log_id': logId,
      },
    );
    if (result is Map && result['summary'] != null) {
      return result['summary'].toString();
    }
    return 'Data berhasil dipulihkan.';
  }

  Future<void> deleteActivityLog({
    required String workspaceId,
    required String logId,
  }) async {
    final rows = await _client
        .from('activity_logs')
        .delete()
        .eq('id', logId)
        .eq('workspace_id', workspaceId)
        .select('id');

    if (rows.isEmpty) {
      throw StateError(
        'Log tidak dapat dihapus. Hanya Pemilik yang dapat menghapus aktivitas.',
      );
    }
  }

  Future<int> clearActivityLogs(String workspaceId) async {
    final rows = await _client
        .from('activity_logs')
        .delete()
        .eq('workspace_id', workspaceId)
        .select('id');

    return rows.length;
  }

  Future<void> tryAddActivityLog({
    required String workspaceId,
    required String module,
    required String action,
    required String entityType,
    String? entityId,
    required String summary,
    String source = 'app',
  }) async {
    try {
      await _client.from('activity_logs').insert({
        'workspace_id': workspaceId,
        'module': module,
        'action': action,
        'entity_type': entityType,
        'entity_id': entityId,
        'summary': summary,
        'source': source,
      });
    } catch (_) {
      // Log bersifat pendukung agar aksi utama tidak dianggap gagal.
    }
  }

  Future<NameMap> _fetchProfileNames(List<String> userIds) async {
    if (userIds.isEmpty) return {};
    final profileRows = await _client
        .from('profiles')
        .select('id, display_name')
        .inFilter('id', userIds);

    final map = <String, String>{};
    for (final p in profileRows) {
      map[p['id'].toString()] = p['display_name'].toString();
    }
    return map;
  }

  Workspace _workspaceFromMap(Map<String, dynamic> map, String role) {
    final rawModules = (map['enabled_modules'] as List<dynamic>?) ?? const [];
    final modules = rawModules.map((e) => e.toString()).toList();
    return Workspace(
      id: map['id'].toString(),
      name: map['name'].toString(),
      category: map['category']?.toString() ?? 'other',
      enabledModules: modules.isEmpty ? ['cash_tracker'] : modules,
      isPersonal: (map['is_personal'] as bool?) ?? false,
      inviteCode: map['invite_code']?.toString(),
      whatsappGroupJid: map['whatsapp_group_jid']?.toString(),
      createdBy: map['created_by'].toString(),
      role: role,
      createdAt: DateTime.parse(map['created_at'].toString()).toLocal(),
    );
  }

  static String friendlyError(Object error) {
    if (error is PostgrestException) {
      if (error.code == '42501') {
        return 'Akses ditolak. Peran Anda di ruang ini tidak mengizinkan aksi tersebut.';
      }
      if (error.code == '23505') {
        return error.message.isNotEmpty
            ? error.message
            : 'Data tersebut sudah terdaftar.';
      }
      if (error.code == '23503') {
        return error.message.isNotEmpty
            ? error.message
            : 'Data terkait sudah tidak tersedia.';
      }
      return error.message;
    }
    if (error is AuthException) {
      return error.message;
    }
    if (error is StateError) {
      return error.message;
    }
    return error.toString();
  }
}