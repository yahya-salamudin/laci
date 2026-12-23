import 'package:flutter/material.dart';

class WorkspaceCategoryOption {
  final String id;
  final String label;
  final IconData icon;
  final List<String> defaultModules;

  const WorkspaceCategoryOption({
    required this.id,
    required this.label,
    required this.icon,
    required this.defaultModules,
  });

  static const WorkspaceCategoryOption personal = WorkspaceCategoryOption(
    id: 'personal',
    label: 'Pribadi',
    icon: Icons.person_outline,
    defaultModules: ['cash_tracker'],
  );

  static const List<WorkspaceCategoryOption> sharedOptions = [
    WorkspaceCategoryOption(
      id: 'savings',
      label: 'Tabungan Bersama',
      icon: Icons.savings_outlined,
      defaultModules: ['savings'],
    ),
    WorkspaceCategoryOption(
      id: 'files',
      label: 'File Bersama',
      icon: Icons.folder_outlined,
      defaultModules: ['files'],
    ),
    WorkspaceCategoryOption(
      id: 'project',
      label: 'Proyek / Tim',
      icon: Icons.workspaces_outlined,
      defaultModules: ['cash_tracker', 'notes', 'files'],
    ),
    WorkspaceCategoryOption(
      id: 'other',
      label: 'Lainnya',
      icon: Icons.inventory_2_outlined,
      defaultModules: ['cash_tracker'],
    ),
  ];

  static WorkspaceCategoryOption fromId(String id) {
    if (id == personal.id) return personal;
    for (final option in sharedOptions) {
      if (option.id == id) return option;
    }
    return sharedOptions.last;
  }
}

class AppModuleOption {
  final String id;
  final String label;
  final String navLabel;
  final IconData icon;
  final IconData selectedIcon;
  final bool isReady;

  const AppModuleOption({
    required this.id,
    required this.label,
    required this.navLabel,
    required this.icon,
    required this.selectedIcon,
    this.isReady = false,
  });

  String labelFor({required bool isPersonal}) {
    if (id == 'savings') {
      return isPersonal ? 'Target Tabungan' : 'Tabungan Bersama';
    }
    return label;
  }

  static const List<AppModuleOption> all = [
    AppModuleOption(
      id: 'cash_tracker',
      label: 'Cash Tracker',
      navLabel: 'Uang',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet,
      isReady: true,
    ),
    AppModuleOption(
      id: 'savings',
      label: 'Tabungan Bersama',
      navLabel: 'Tabungan',
      icon: Icons.savings_outlined,
      selectedIcon: Icons.savings,
      isReady: true,
    ),
    AppModuleOption(
      id: 'ai_assistant',
      label: 'Asisten AI',
      navLabel: 'AI',
      icon: Icons.auto_awesome_outlined,
      selectedIcon: Icons.auto_awesome,
      isReady: true,
    ),
    AppModuleOption(
      id: 'files',
      label: 'File Bersama',
      navLabel: 'File',
      icon: Icons.folder_outlined,
      selectedIcon: Icons.folder,
    ),
    AppModuleOption(
      id: 'notes',
      label: 'Catatan & Link',
      navLabel: 'Catatan',
      icon: Icons.note_alt_outlined,
      selectedIcon: Icons.note_alt,
    ),
    AppModuleOption(
      id: 'inventory',
      label: 'Inventaris & Stok',
      navLabel: 'Stok',
      icon: Icons.inventory_2_outlined,
      selectedIcon: Icons.inventory_2,
    ),
  ];

  static AppModuleOption? fromId(String id) {
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }
}

class UserProfile {
  final String id;
  final String displayName;

  const UserProfile({
    required this.id,
    required this.displayName,
  });
}

class WhatsappLinkInfo {
  final String? whatsappJid;
  final String? linkCode;

  const WhatsappLinkInfo({
    this.whatsappJid,
    this.linkCode,
  });

  bool get isLinked => whatsappJid != null && whatsappJid!.isNotEmpty;
}

class Workspace {
  final String id;
  final String name;
  final String category;
  final List<String> enabledModules;
  final bool isPersonal;
  final String? inviteCode;
  final String? whatsappGroupJid;
  final String createdBy;
  final String role;
  final DateTime createdAt;

  const Workspace({
    required this.id,
    required this.name,
    required this.category,
    required this.enabledModules,
    required this.isPersonal,
    this.inviteCode,
    this.whatsappGroupJid,
    required this.createdBy,
    required this.role,
    required this.createdAt,
  });

  bool get isOwner => role == 'owner';

  bool get canEdit => role == 'owner' || role == 'member';

  bool get isGroupLinked =>
      whatsappGroupJid != null && whatsappGroupJid!.isNotEmpty;

  WorkspaceCategoryOption get categoryOption =>
      WorkspaceCategoryOption.fromId(category);

  String get roleLabel {
    switch (role) {
      case 'owner':
        return 'Pemilik';
      case 'viewer':
        return 'Penonton';
      case 'member':
      default:
        return 'Anggota';
    }
  }
}

class WorkspaceMember {
  final String userId;
  final String displayName;
  final String role;
  final DateTime joinedAt;

  const WorkspaceMember({
    required this.userId,
    required this.displayName,
    required this.role,
    required this.joinedAt,
  });

  String get roleLabel {
    switch (role) {
      case 'owner':
        return 'Pemilik';
      case 'viewer':
        return 'Penonton';
      case 'member':
      default:
        return 'Anggota';
    }
  }
}

class ActivityLogItem {
  final String id;
  final String workspaceId;
  final String? actorId;
  final String actorName;
  final String module;
  final String action;
  final String entityType;
  final String? entityId;
  final String summary;
  final String source;
  final DateTime createdAt;
  final bool hasSnapshot;
  final DateTime? restoredAt;
  final String? restoredBy;
  final String? restoredByName;

  const ActivityLogItem({
    required this.id,
    required this.workspaceId,
    this.actorId,
    required this.actorName,
    required this.module,
    required this.action,
    required this.entityType,
    this.entityId,
    required this.summary,
    required this.source,
    required this.createdAt,
    this.hasSnapshot = false,
    this.restoredAt,
    this.restoredBy,
    this.restoredByName,
  });

  bool get isRestored => restoredAt != null;

  bool get canRestore => action == 'delete' && hasSnapshot && restoredAt == null;
}