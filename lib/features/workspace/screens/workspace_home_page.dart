import 'package:flutter/material.dart';

import '../../../core/laci_theme.dart';
import '../../../core/laci_widgets.dart';
import '../../ai_assistant/screens/ai_assistant_page.dart';
import '../../cash_tracker/screens/cash_tracker_page.dart';
import '../../savings/screens/savings_page.dart';
import '../data/workspace_repository.dart';
import '../models/workspace_models.dart';
import '../widgets/activity_log_view.dart';
import '../widgets/workspace_sheets.dart';

class WorkspaceHomePage extends StatefulWidget {
  const WorkspaceHomePage({super.key});

  @override
  State<WorkspaceHomePage> createState() => _WorkspaceHomePageState();
}

class _WorkspaceHomePageState extends State<WorkspaceHomePage> {
  final WorkspaceRepository _repository = WorkspaceRepository();

  UserProfile? _profile;
  List<Workspace> _workspaces = [];
  String? _activeWorkspaceId;

  int _selectedTabIndex = 0;
  int _activityRefreshTick = 0;
  int _dataRefreshTick = 0;

  bool _isLoading = true;
  bool _isBusy = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  Workspace? get _activeWorkspace {
    if (_workspaces.isEmpty) return null;
    for (final ws in _workspaces) {
      if (ws.id == _activeWorkspaceId) return ws;
    }
    return _workspaces.first;
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _loadInitial({String? preferWorkspaceId}) async {
    try {
      final profileFuture = _repository.fetchCurrentProfile();
      final workspacesFuture = _repository.fetchWorkspaces();
      final profile = await profileFuture;
      final workspaces = await workspacesFuture;
      if (!mounted) return;

      String? nextActiveId = preferWorkspaceId ?? _activeWorkspaceId;
      if (nextActiveId == null ||
          !workspaces.any((w) => w.id == nextActiveId)) {
        nextActiveId = workspaces.isNotEmpty ? workspaces.first.id : null;
      }

      setState(() {
        _profile = profile;
        _workspaces = workspaces;
        _activeWorkspaceId = nextActiveId;
        _selectedTabIndex = 0;
        _isLoading = false;
        _loadError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = WorkspaceRepository.friendlyError(error);
        _isLoading = false;
      });
    }
  }

  Future<void> _refreshWorkspaces({String? preferWorkspaceId}) async {
    try {
      final workspaces = await _repository.fetchWorkspaces();
      if (!mounted) return;
      String? nextActiveId = preferWorkspaceId ?? _activeWorkspaceId;
      if (nextActiveId == null ||
          !workspaces.any((w) => w.id == nextActiveId)) {
        nextActiveId = workspaces.isNotEmpty ? workspaces.first.id : null;
      }
      setState(() {
        _workspaces = workspaces;
        _activeWorkspaceId = nextActiveId;
        _activityRefreshTick++;
      });
    } catch (error) {
      _showSnack(
        'Gagal menyegarkan ruang: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _openCreateWorkspace() async {
    final result = await showDialog<WorkspaceFormResult>(
      context: context,
      builder: (_) => const WorkspaceFormDialog(),
    );
    if (result == null) return;

    setState(() => _isBusy = true);
    try {
      final created = await _repository.createWorkspace(
        name: result.name,
        category: result.category,
        enabledModules: result.enabledModules,
      );
      if (!mounted) return;
      await _refreshWorkspaces(preferWorkspaceId: created.id);
      if (!mounted) return;
      setState(() {
        _selectedTabIndex = 0;
        _isBusy = false;
      });
      _showSnack('Ruang "${created.name}" berhasil dibuat.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _showSnack(
        'Gagal membuat ruang: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _openJoinWorkspace() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const JoinWorkspaceDialog(),
    );
    if (code == null) return;

    setState(() => _isBusy = true);
    try {
      final joinedId = await _repository.joinWorkspaceByCode(code);
      if (!mounted) return;
      await _refreshWorkspaces(preferWorkspaceId: joinedId);
      if (!mounted) return;
      setState(() {
        _selectedTabIndex = 0;
        _isBusy = false;
      });
      _showSnack('Berhasil bergabung ke ruang.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _showSnack(
        'Gagal bergabung: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  void _openSwitcher() {
    final active = _activeWorkspace;
    if (active == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => WorkspaceSwitcherSheet(
        workspaces: _workspaces,
        activeWorkspaceId: active.id,
        onSelect: (ws) {
          setState(() {
            _activeWorkspaceId = ws.id;
            _selectedTabIndex = 0;
          });
        },
        onCreate: _openCreateWorkspace,
        onJoin: _openJoinWorkspace,
      ),
    );
  }

  void _openWorkspaceSettings() {
    final active = _activeWorkspace;
    if (active == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => WorkspaceSettingsSheet(
        repository: _repository,
        workspace: active,
        onChanged: () => _refreshWorkspaces(preferWorkspaceId: active.id),
        onLeftOrDeleted: () async {
          await _refreshWorkspaces();
          if (!mounted) return;
          setState(() => _selectedTabIndex = 0);
        },
      ),
    );
  }

  void _openAccountSheet() {
    final profile = _profile;
    if (profile == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AccountProfileSheet(
        repository: _repository,
        initialProfile: profile,
        onProfileUpdated: (updated) {
          setState(() => _profile = updated);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: LaciColors.background,
        body: Center(
          child: CircularProgressIndicator(color: LaciColors.ink),
        ),
      );
    }

    if (_loadError != null || _activeWorkspace == null) {
      return Scaffold(
        backgroundColor: LaciColors.background,
        appBar: AppBar(
          title: const Text(
            'Laci',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: LaciHeaderIconButton(
                icon: Icons.logout_rounded,
                tooltip: 'Keluar Akun',
                onPressed: _repository.signOut,
              ),
            ),
          ],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: LaciSurfaceCard(
              borderRadius: 24,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: const BoxDecoration(
                      color: LaciColors.dangerSoft,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.cloud_off_rounded,
                      size: 28,
                      color: LaciColors.danger,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _loadError ?? 'Belum ada ruang aktif pada akun ini.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: LaciColors.inkSecondary,
                        ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: () {
                      setState(() {
                        _isLoading = true;
                        _loadError = null;
                      });
                      _loadInitial();
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Coba Lagi'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final workspace = _activeWorkspace!;
    final activeModules = AppModuleOption.all
        .where((mod) => workspace.enabledModules.contains(mod.id))
        .toList();
    if (activeModules.isEmpty) {
      activeModules.add(AppModuleOption.all.first);
    }

    final destinations = <NavigationDestination>[
      ...activeModules.map(
        (mod) => NavigationDestination(
          icon: Icon(mod.icon),
          selectedIcon: Icon(mod.selectedIcon),
          label: mod.navLabel,
        ),
      ),
      const NavigationDestination(
        icon: Icon(Icons.history_rounded),
        selectedIcon: Icon(Icons.history_rounded),
        label: 'Aktivitas',
      ),
    ];

    final safeIndex =
        _selectedTabIndex >= destinations.length ? 0 : _selectedTabIndex;
    final isActivityTab = safeIndex == activeModules.length;

    Widget body;
    if (isActivityTab) {
      body = ActivityLogView(
        key: ValueKey('${workspace.id}_$_activityRefreshTick'),
        workspaceId: workspace.id,
        repository: _repository,
        isOwner: workspace.isOwner,
        canEdit: workspace.canEdit,
        onDataRestored: () {
          setState(() => _dataRefreshTick++);
        },
      );
    } else {
      final mod = activeModules[safeIndex];
      if (mod.id == 'cash_tracker') {
        body = CashTrackerPage(
          key: ValueKey('cash_${workspace.id}_$_dataRefreshTick'),
          workspaceId: workspace.id,
          canEdit: workspace.canEdit,
          onActivityChanged: () {
            setState(() => _activityRefreshTick++);
          },
        );
      } else if (mod.id == 'savings') {
        body = SavingsPage(
          key: ValueKey('savings_${workspace.id}_$_dataRefreshTick'),
          workspaceId: workspace.id,
          isPersonal: workspace.isPersonal,
          canEdit: workspace.canEdit,
          onActivityChanged: () {
            setState(() => _activityRefreshTick++);
          },
        );
      } else if (mod.id == 'ai_assistant') {
        body = AiAssistantPage(
          key: ValueKey('ai_${workspace.id}'),
          workspace: workspace,
          onDataChanged: () {
            if (!mounted) return;
            setState(() {
              _dataRefreshTick++;
              _activityRefreshTick++;
            });
          },
        );
      } else {
        body = _ModulePlaceholderView(
          module: mod,
          workspaceName: workspace.name,
          isPersonal: workspace.isPersonal,
        );
      }
    }

    final greetingName = firstNameOf(_profile?.displayName);
    final headerDate = formatFriendlyHeaderDate(DateTime.now());
    final avatarInitial = (_profile?.displayName.trim().isNotEmpty ?? false)
        ? _profile!.displayName.trim()[0].toUpperCase()
        : 'L';

    return Scaffold(
      backgroundColor: LaciColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Header hangat bergaya layar utama referensi: sapaan + tanggal + tombol pengaturan & profil
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Halo, $greetingName!',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.6,
                                color: LaciColors.ink,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              headerDate,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: LaciColors.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      LaciHeaderIconButton(
                        icon: workspace.isPersonal
                            ? Icons.tune_rounded
                            : Icons.group_outlined,
                        tooltip: workspace.isPersonal
                            ? 'Pengaturan Laci & WhatsApp'
                            : 'Kelola Ruang & Grup WhatsApp',
                        onPressed: _openWorkspaceSettings,
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'Akun & WhatsApp Pribadi',
                        child: Material(
                          color: LaciColors.ink,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: _openAccountSheet,
                            child: SizedBox(
                              width: 42,
                              height: 42,
                              child: Center(
                                child: Text(
                                  avatarInitial,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Pill pemilih ruang/laci agar orang awam langsung paham bisa berganti ruang
                  Material(
                    color: LaciColors.surface,
                    borderRadius: BorderRadius.circular(999),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: _openSwitcher,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: LaciColors.border.withValues(alpha: 0.9),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: const BoxDecoration(
                                color: LaciColors.surfaceMuted,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                workspace.categoryOption.icon,
                                size: 14,
                                color: LaciColors.ink,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                workspace.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: LaciColors.ink,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '· ${workspace.roleLabel}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: LaciColors.inkSecondary,
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 18,
                              color: LaciColors.inkSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_isBusy)
              const LinearProgressIndicator(
                color: LaciColors.orangeDeep,
                backgroundColor: LaciColors.surfaceMuted,
                minHeight: 3,
              ),
            Expanded(child: body),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: LaciColors.surface,
          border: Border(
            top: BorderSide(color: LaciColors.divider, width: 1),
          ),
        ),
        child: NavigationBar(
          selectedIndex: safeIndex,
          onDestinationSelected: (index) {
            setState(() => _selectedTabIndex = index);
          },
          destinations: destinations,
        ),
      ),
    );
  }
}

class _ModulePlaceholderView extends StatelessWidget {
  final AppModuleOption module;
  final String workspaceName;
  final bool isPersonal;

  const _ModulePlaceholderView({
    required this.module,
    required this.workspaceName,
    required this.isPersonal,
  });

  @override
  Widget build(BuildContext context) {
    final spaceLabel = isPersonal ? 'laci' : 'ruang';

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
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  color: LaciColors.orangeSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  module.icon,
                  size: 30,
                  color: LaciColors.orangeDark,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                module.labelFor(isPersonal: isPersonal),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                'Modul ini telah aktif di $spaceLabel "$workspaceName" dan akan '
                'tersedia pada pembaruan berikutnya.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: LaciColors.inkSecondary,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
