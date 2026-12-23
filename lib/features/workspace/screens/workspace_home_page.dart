import 'package:flutter/material.dart';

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
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_loadError != null || _activeWorkspace == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Laci'),
          actions: [
            IconButton(
              tooltip: 'Keluar Akun',
              icon: const Icon(Icons.logout),
              onPressed: _repository.signOut,
            ),
          ],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.cloud_off,
                  size: 48,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: 12),
                Text(
                  _loadError ?? 'Belum ada ruang aktif pada akun ini.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    setState(() {
                      _isLoading = true;
                      _loadError = null;
                    });
                    _loadInitial();
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Coba Lagi'),
                ),
              ],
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
        icon: Icon(Icons.history),
        selectedIcon: Icon(Icons.history),
        label: 'Aktivitas',
      ),
    ];

    final safeIndex = _selectedTabIndex >= destinations.length
        ? 0
        : _selectedTabIndex;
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

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 8,
        title: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: _openSwitcher,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(workspace.categoryOption.icon, size: 22),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              workspace.name,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          const Icon(Icons.keyboard_arrow_down, size: 20),
                        ],
                      ),
                      Text(
                        '${workspace.categoryOption.label} · ${workspace.roleLabel}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: workspace.isPersonal
                ? 'Pengaturan Laci & WhatsApp'
                : 'Kelola Ruang & Grup WhatsApp',
            icon: Icon(
              workspace.isPersonal ? Icons.tune_outlined : Icons.group_outlined,
            ),
            onPressed: _openWorkspaceSettings,
          ),
          IconButton(
            tooltip: 'Akun & WhatsApp Pribadi',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: _openAccountSheet,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isBusy) const LinearProgressIndicator(),
          Expanded(child: body),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedTabIndex = index);
        },
        destinations: destinations,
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
    final colorScheme = Theme.of(context).colorScheme;
    final spaceLabel = isPersonal ? 'laci' : 'ruang';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 34,
              backgroundColor: colorScheme.primaryContainer,
              child: Icon(module.icon, size: 32, color: colorScheme.primary),
            ),
            const SizedBox(height: 16),
            Text(
              module.labelFor(isPersonal: isPersonal),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Modul ini telah aktif di $spaceLabel "$workspaceName" dan akan '
                  'tersedia pada pembaruan berikutnya.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}