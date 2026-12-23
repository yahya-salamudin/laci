import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/workspace_repository.dart';
import '../models/workspace_models.dart';

class WorkspaceFormResult {
  final String name;
  final String category;
  final List<String> enabledModules;

  const WorkspaceFormResult({
    required this.name,
    required this.category,
    required this.enabledModules,
  });
}

class WorkspaceFormDialog extends StatefulWidget {
  final Workspace? existing;

  const WorkspaceFormDialog({super.key, this.existing});

  @override
  State<WorkspaceFormDialog> createState() => _WorkspaceFormDialogState();
}

class _WorkspaceFormDialogState extends State<WorkspaceFormDialog> {
  late final TextEditingController _nameController;
  late String _selectedCategory;
  late final Set<String> _selectedModules;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _selectedCategory = existing?.category ?? 'savings';

    if (existing != null) {
      _selectedModules = {...existing.enabledModules};
    } else {
      final readyDefaults = WorkspaceCategoryOption.fromId(_selectedCategory)
          .defaultModules
          .where((id) => AppModuleOption.fromId(id)?.isReady ?? false);
      _selectedModules = {...readyDefaults};
      if (_selectedModules.isEmpty) {
        _selectedModules.add('cash_tracker');
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _selectCategory(WorkspaceCategoryOption option) {
    setState(() {
      _selectedCategory = option.id;
      if (widget.existing == null) {
        final readyDefaults = option.defaultModules
            .where((id) => AppModuleOption.fromId(id)?.isReady ?? false);
        _selectedModules
          ..clear()
          ..addAll(readyDefaults);
        if (_selectedModules.isEmpty) {
          _selectedModules.add('cash_tracker');
        }
      }
      _errorText = null;
    });
  }

  void _submit() {
    final isPersonal = widget.existing?.isPersonal ?? false;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(
            () => _errorText = isPersonal
            ? 'Nama laci tidak boleh kosong.'
            : 'Nama ruang tidak boleh kosong.',
      );
      return;
    }
    if (_selectedModules.isEmpty) {
      setState(
            () => _errorText = isPersonal
            ? 'Pilih minimal 1 fitur untuk laci ini.'
            : 'Pilih minimal 1 fitur untuk ruang ini.',
      );
      return;
    }

    final orderedModules = [
      ...AppModuleOption.all
          .map((m) => m.id)
          .where(_selectedModules.contains),
      ..._selectedModules.where((id) => AppModuleOption.fromId(id) == null),
    ];

    Navigator.pop(
      context,
      WorkspaceFormResult(
        name: name,
        category: isPersonal ? 'personal' : _selectedCategory,
        enabledModules: orderedModules,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final isPersonal = widget.existing?.isPersonal ?? false;

    return AlertDialog(
      title: Text(
        isPersonal
            ? 'Ubah Laci Pribadi'
            : (isEdit ? 'Ubah Ruang Bersama' : 'Buat Ruang Bersama'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: isPersonal ? 'Nama Laci' : 'Nama Ruang',
                hintText: isPersonal
                    ? 'Contoh: Laci Pribadi'
                    : 'Contoh: Tabungan Liburan',
                border: const OutlineInputBorder(),
              ),
            ),
            if (!isPersonal) ...[
              const SizedBox(height: 16),
              Text(
                'Kategori Ruang',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: WorkspaceCategoryOption.sharedOptions.map((option) {
                  return ChoiceChip(
                    avatar: Icon(option.icon, size: 18),
                    label: Text(option.label),
                    selected: _selectedCategory == option.id,
                    onSelected: (_) => _selectCategory(option),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              isPersonal ? 'Fitur Aktif di Laci Ini' : 'Fitur Aktif di Ruang Ini',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: AppModuleOption.all.map((mod) {
                final selected = _selectedModules.contains(mod.id);
                final displayLabel = mod.labelFor(isPersonal: isPersonal);
                final label = mod.isReady
                    ? displayLabel
                    : '$displayLabel (Segera Hadir)';

                return FilterChip(
                  label: Text(label),
                  selected: selected,
                  onSelected: !mod.isReady
                      ? null
                      : (value) {
                    setState(() {
                      if (value) {
                        _selectedModules.add(mod.id);
                      } else {
                        _selectedModules.remove(mod.id);
                      }
                      _errorText = null;
                    });
                  },
                );
              }).toList(),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorText!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(isEdit ? 'Simpan' : 'Buat'),
        ),
      ],
    );
  }
}

class JoinWorkspaceDialog extends StatefulWidget {
  const JoinWorkspaceDialog({super.key});

  @override
  State<JoinWorkspaceDialog> createState() => _JoinWorkspaceDialogState();
}

class _JoinWorkspaceDialogState extends State<JoinWorkspaceDialog> {
  final _codeController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _submit() {
    final code = _codeController.text.trim().toUpperCase();
    if (code.length < 4) {
      setState(() => _errorText = 'Masukkan kode undangan yang valid.');
      return;
    }
    Navigator.pop(context, code);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Gabung Ruang Bersama'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _codeController,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Kode Undangan',
              hintText: 'Contoh: A1B2C3D4',
              border: OutlineInputBorder(),
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _errorText!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Gabung'),
        ),
      ],
    );
  }
}

class WorkspaceSwitcherSheet extends StatelessWidget {
  final List<Workspace> workspaces;
  final String activeWorkspaceId;
  final ValueChanged<Workspace> onSelect;
  final VoidCallback onCreate;
  final VoidCallback onJoin;

  const WorkspaceSwitcherSheet({
    super.key,
    required this.workspaces,
    required this.activeWorkspaceId,
    required this.onSelect,
    required this.onCreate,
    required this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom + 16;
    final colorScheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 20, 16, bottomPadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Pilih Ruang Laci',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: workspaces.length,
                itemBuilder: (context, index) {
                  final ws = workspaces[index];
                  final isSelected = ws.id == activeWorkspaceId;
                  return Card(
                    color: isSelected ? colorScheme.primaryContainer : null,
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: Icon(ws.categoryOption.icon),
                      title: Text(ws.name),
                      subtitle: Text(
                        '${ws.categoryOption.label} · ${ws.roleLabel}'
                            '${ws.isGroupLinked ? ' · WhatsApp terhubung' : ''}',
                      ),
                      trailing: isSelected
                          ? Icon(Icons.check_circle, color: colorScheme.primary)
                          : null,
                      onTap: () {
                        Navigator.pop(context);
                        onSelect(ws);
                      },
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      onCreate();
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Buat Ruang'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      onJoin();
                    },
                    icon: const Icon(Icons.group_add_outlined),
                    label: const Text('Gunakan Kode'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class AccountProfileSheet extends StatefulWidget {
  final WorkspaceRepository repository;
  final UserProfile initialProfile;
  final ValueChanged<UserProfile> onProfileUpdated;

  const AccountProfileSheet({
    super.key,
    required this.repository,
    required this.initialProfile,
    required this.onProfileUpdated,
  });

  @override
  State<AccountProfileSheet> createState() => _AccountProfileSheetState();
}

class _AccountProfileSheetState extends State<AccountProfileSheet> {
  late final TextEditingController _nameController;
  WhatsappLinkInfo _waLink = const WhatsappLinkInfo();
  bool _isLoadingWa = true;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.initialProfile.displayName,
    );
    _loadWaLink();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _loadWaLink() async {
    try {
      final info = await widget.repository.fetchMyWhatsappLink();
      if (!mounted) return;
      setState(() {
        _waLink = info;
        _isLoadingWa = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoadingWa = false);
      _showSnack(
        'Gagal memuat status WhatsApp: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _saveName() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _showSnack('Nama tampilan tidak boleh kosong.');
      return;
    }

    setState(() => _isBusy = true);
    try {
      final updated = await widget.repository.updateDisplayName(name);
      if (!mounted) return;
      widget.onProfileUpdated(updated);
      setState(() => _isBusy = false);
      _showSnack('Nama tampilan disimpan.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _showSnack(
        'Gagal menyimpan nama: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _regenerateWaCode() async {
    setState(() => _isBusy = true);
    try {
      final code = await widget.repository.regenerateMyWhatsappCode();
      if (!mounted) return;
      setState(() {
        _waLink = WhatsappLinkInfo(
          whatsappJid: _waLink.whatsappJid,
          linkCode: code,
        );
        _isBusy = false;
      });
      _showSnack('Kode verifikasi WhatsApp baru telah dibuat.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _showSnack(
        'Gagal membuat kode: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _copyText(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: 'verif $text'));
    _showSnack('$label disalin.');
  }

  Future<void> _signOut() async {
    Navigator.pop(context);
    await widget.repository.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding =
        MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            16;
    final email = widget.repository.currentUserEmail ?? '-';

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 20, 16, bottomPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Akun Saya', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            email,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nameController,
                  enabled: !_isBusy,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nama Tampilan',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _isBusy ? null : _saveName,
                child: const Text('Simpan'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Verifikasi WhatsApp Pribadi',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (_isLoadingWa)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else ...[
                    Text(
                      _waLink.isLinked
                          ? 'Status: Terhubung (${_waLink.whatsappJid})'
                          : 'Status: Belum terhubung',
                    ),
                    const SizedBox(height: 8),
                    if (_waLink.linkCode != null &&
                        _waLink.linkCode!.isNotEmpty) ...[
                      Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              _waLink.linkCode!,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Salin kode',
                            icon: const Icon(Icons.copy),
                            onPressed: () => _copyText(
                              _waLink.linkCode!,
                              'Kode verifikasi WhatsApp',
                            ),
                          ),
                        ],
                      ),
                    ] else
                      const Text('Kode sudah terpakai atau belum dibuat.'),
                    const SizedBox(height: 4),
                    Text(
                      'Kirim "verif <KODE>" ke bot WhatsApp Laci agar akun Anda dikenali di grup.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _isBusy ? null : _regenerateWaCode,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Buat Kode Baru'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _isBusy ? null : _signOut,
            icon: Icon(
              Icons.logout,
              color: Theme.of(context).colorScheme.error,
            ),
            label: Text(
              'Keluar Akun',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }
}

class WorkspaceSettingsSheet extends StatefulWidget {
  final WorkspaceRepository repository;
  final Workspace workspace;
  final Future<void> Function() onChanged;
  final Future<void> Function() onLeftOrDeleted;

  const WorkspaceSettingsSheet({
    super.key,
    required this.repository,
    required this.workspace,
    required this.onChanged,
    required this.onLeftOrDeleted,
  });

  @override
  State<WorkspaceSettingsSheet> createState() => _WorkspaceSettingsSheetState();
}

class _WorkspaceSettingsSheetState extends State<WorkspaceSettingsSheet> {
  late Workspace _workspace;
  List<WorkspaceMember> _members = [];
  String? _groupCode;
  bool _isLoading = true;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _workspace = widget.workspace;
    _loadDetails();
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _loadDetails() async {
    try {
      final membersFuture = _workspace.isPersonal
          ? Future<List<WorkspaceMember>>.value(const [])
          : widget.repository.fetchWorkspaceMembers(_workspace.id);
      final codeFuture = _workspace.isOwner
          ? widget.repository.fetchGroupLinkCode(_workspace.id)
          : Future<String?>.value(null);

      final members = await membersFuture;
      final groupCode = await codeFuture;
      if (!mounted) return;
      setState(() {
        _members = members;
        _groupCode = groupCode;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnack(
        'Gagal memuat info: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _copyText(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    _showSnack('$label disalin.');
  }

  Future<void> _editWorkspace() async {
    final result = await showDialog<WorkspaceFormResult>(
      context: context,
      builder: (_) => WorkspaceFormDialog(existing: _workspace),
    );
    if (result == null) return;

    setState(() => _isBusy = true);
    try {
      final updated = await widget.repository.updateWorkspace(
        workspaceId: _workspace.id,
        name: result.name,
        category: result.category,
        enabledModules: result.enabledModules,
      );
      if (!mounted) return;
      setState(() {
        _workspace = updated;
        _isBusy = false;
      });
      await widget.onChanged();
      _showSnack(
        _workspace.isPersonal
            ? 'Pengaturan laci diperbarui.'
            : 'Pengaturan ruang diperbarui.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _showSnack(
        '${_workspace.isPersonal ? 'Gagal mengubah laci' : 'Gagal mengubah ruang'}: '
            '${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _regenerateGroupCode() async {
    setState(() => _isBusy = true);
    try {
      final code =
      await widget.repository.regenerateGroupLinkCode(_workspace.id);
      if (!mounted) return;
      setState(() {
        _groupCode = code;
        _isBusy = false;
      });
      _showSnack('Kode tautan grup WhatsApp baru telah dibuat.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _showSnack(
        'Gagal membuat kode grup: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _unlinkGroup() async {
    setState(() => _isBusy = true);
    try {
      await widget.repository.unlinkWorkspaceGroup(_workspace.id);
      if (!mounted) return;
      setState(() {
        _workspace = Workspace(
          id: _workspace.id,
          name: _workspace.name,
          category: _workspace.category,
          enabledModules: _workspace.enabledModules,
          isPersonal: _workspace.isPersonal,
          inviteCode: _workspace.inviteCode,
          whatsappGroupJid: null,
          createdBy: _workspace.createdBy,
          role: _workspace.role,
          createdAt: _workspace.createdAt,
        );
        _isBusy = false;
      });
      await widget.onChanged();
      _showSnack('Koneksi grup WhatsApp dilepas.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _showSnack(
        'Gagal melepas grup: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _toggleMemberRole(WorkspaceMember member) async {
    final nextRole = member.role == 'viewer' ? 'member' : 'viewer';
    setState(() => _isBusy = true);
    try {
      await widget.repository.updateMemberRole(
        workspaceId: _workspace.id,
        userId: member.userId,
        role: nextRole,
        memberName: member.displayName,
      );
      await _loadDetails();
      if (!mounted) return;
      setState(() => _isBusy = false);
      await widget.onChanged();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _showSnack(
        'Gagal mengubah peran: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _removeMember(WorkspaceMember member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluarkan Anggota'),
        content: Text('Keluarkan ${member.displayName} dari ${_workspace.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluarkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isBusy = true);
    try {
      await widget.repository.removeMember(
        workspaceId: _workspace.id,
        userId: member.userId,
        memberName: member.displayName,
      );
      await _loadDetails();
      if (!mounted) return;
      setState(() => _isBusy = false);
      await widget.onChanged();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _showSnack(
        'Gagal mengeluarkan anggota: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _leaveWorkspace() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Ruang'),
        content: Text('Keluar dari ${_workspace.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isBusy = true);
    try {
      await widget.repository.leaveWorkspace(_workspace);
      if (!mounted) return;
      Navigator.pop(context);
      await widget.onLeftOrDeleted();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _showSnack(
        'Gagal keluar ruang: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  Future<void> _deleteWorkspace() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Ruang Bersama'),
        content: Text(
          'Hapus "${_workspace.name}" beserta seluruh dompet, transaksi, '
              'target tabungan, dan riwayat aktivitas di dalamnya? Tindakan ini tidak dapat dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isBusy = true);
    try {
      await widget.repository.deleteWorkspace(_workspace.id);
      if (!mounted) return;
      Navigator.pop(context);
      await widget.onLeftOrDeleted();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _showSnack(
        'Gagal menghapus ruang: ${WorkspaceRepository.friendlyError(error)}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom + 16;
    final currentUid = widget.repository.currentUserId;
    final colorScheme = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 20, 16, bottomPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(_workspace.categoryOption.icon),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _workspace.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '${_workspace.categoryOption.label} · ${_workspace.roleLabel}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (_workspace.isOwner)
                IconButton(
                  tooltip: _workspace.isPersonal
                      ? 'Ubah Laci Pribadi'
                      : 'Ubah ruang',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: _isBusy ? null : _editWorkspace,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _workspace.enabledModules.map((id) {
              final label = AppModuleOption.fromId(id)
                  ?.labelFor(isPersonal: _workspace.isPersonal) ??
                  id;
              return Chip(
                label: Text(label),
                visualDensity: VisualDensity.compact,
              );
            }).toList(),
          ),
          if (!_workspace.isPersonal &&
              _workspace.isOwner &&
              _workspace.inviteCode != null) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                title: const Text('Kode Undangan Anggota'),
                subtitle: SelectableText(
                  _workspace.inviteCode!,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                  ),
                ),
                trailing: IconButton(
                  tooltip: 'Salin kode undangan',
                  icon: const Icon(Icons.copy),
                  onPressed: () =>
                      _copyText(_workspace.inviteCode!, 'Kode undangan'),
                ),
              ),
            ),
          ],
          if (_workspace.isOwner) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _workspace.isPersonal
                          ? 'Grup WhatsApp Pribadi'
                          : 'Grup WhatsApp Ruang',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (_workspace.isGroupLinked) ...[
                      Text(
                        'Status: Terhubung (${_workspace.whatsappGroupJid})',
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _isBusy ? null : _unlinkGroup,
                        icon: const Icon(Icons.link_off),
                        label: const Text('Lepas Grup'),
                      ),
                    ] else ...[
                      const Text('Status: Belum terhubung'),
                      const SizedBox(height: 8),
                      if (_isLoading)
                        const LinearProgressIndicator()
                      else if (_groupCode != null && _groupCode!.isNotEmpty) ...[
                        Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                _groupCode!,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Salin kode grup',
                              icon: const Icon(Icons.copy),
                              onPressed: () => _copyText(
                                'sambung ${_groupCode!}',
                                'Perintah tautan grup',
                              ),
                            ),
                          ],
                        ),
                      ] else
                        const Text('Kode tautan sudah terpakai atau belum dibuat.'),
                      const SizedBox(height: 4),
                      Text(
                        'Masukkan bot WhatsApp ke grup ini, lalu kirim "sambung <KODE>".',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _isBusy ? null : _regenerateGroupCode,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Buat Kode Grup'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          if (!_workspace.isPersonal) ...[
            const SizedBox(height: 16),
            Text(
              'Anggota Ruang',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              )
            else
              ..._members.map((member) {
                final isSelf = member.userId == currentUid;
                final canManage = _workspace.isOwner && !isSelf;
                final isOwnerRole = member.role == 'owner';
                final isViewerRole = member.role == 'viewer';

                final badgeBg = isOwnerRole
                    ? colorScheme.primaryContainer
                    : isViewerRole
                    ? colorScheme.surfaceContainerHighest
                    : colorScheme.secondaryContainer;
                final badgeFg = isOwnerRole
                    ? colorScheme.onPrimaryContainer
                    : isViewerRole
                    ? colorScheme.onSurfaceVariant
                    : colorScheme.onSecondaryContainer;

                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: colorScheme.primaryContainer,
                      foregroundColor: colorScheme.onPrimaryContainer,
                      child: const Icon(Icons.person_outline),
                    ),
                    title: Text(
                      isSelf
                          ? '${member.displayName} (Anda)'
                          : member.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            member.roleLabel,
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                              color: badgeFg,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                    trailing: canManage
                        ? PopupMenuButton<String>(
                      tooltip: 'Kelola anggota',
                      enabled: !_isBusy,
                      icon: const Icon(Icons.more_vert),
                      onSelected: (value) {
                        if (value == 'toggle_role') {
                          _toggleMemberRole(member);
                        } else if (value == 'remove') {
                          _removeMember(member);
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem<String>(
                          value: 'toggle_role',
                          child: Row(
                            children: [
                              Icon(
                                isViewerRole
                                    ? Icons.edit_outlined
                                    : Icons.visibility_outlined,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                isViewerRole
                                    ? 'Jadikan Anggota'
                                    : 'Jadikan Penonton',
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuDivider(),
                        PopupMenuItem<String>(
                          value: 'remove',
                          child: Row(
                            children: [
                              Icon(
                                Icons.person_remove_outlined,
                                size: 20,
                                color: colorScheme.error,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Keluarkan',
                                style: TextStyle(
                                  color: colorScheme.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                        : null,
                  ),
                );
              }),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _isBusy
                  ? null
                  : (_workspace.isOwner ? _deleteWorkspace : _leaveWorkspace),
              icon: Icon(
                _workspace.isOwner ? Icons.delete_outline : Icons.logout,
                color: colorScheme.error,
              ),
              label: Text(
                _workspace.isOwner ? 'Hapus Ruang Bersama' : 'Keluar dari Ruang',
                style: TextStyle(color: colorScheme.error),
              ),
            ),
          ],
        ],
      ),
    );
  }
}