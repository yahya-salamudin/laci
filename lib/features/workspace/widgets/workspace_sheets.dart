import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/laci_theme.dart';
import '../../../core/laci_widgets.dart';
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
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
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
                  final selected = _selectedCategory == option.id;
                  return ChoiceChip(
                    avatar: Icon(
                      option.icon,
                      size: 16,
                      color: selected ? Colors.white : LaciColors.ink,
                    ),
                    showCheckmark: false,
                    label: Text(option.label),
                    selected: selected,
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
                  labelStyle: TextStyle(
                    color: !mod.isReady
                        ? LaciColors.inkTertiary
                        : (selected ? Colors.white : LaciColors.ink),
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 13,
                  ),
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
              const SizedBox(height: 12),
              LaciNoticeBox(
                message: _errorText!,
                icon: Icons.error_outline_rounded,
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Minta kode undangan dari pemilik ruang, lalu masukkan di bawah ini.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _codeController,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Kode Undangan',
              hintText: 'Contoh: A1B2C3D4',
              prefixIcon: Icon(Icons.key_outlined),
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 10),
            LaciNoticeBox(
              message: _errorText!,
              icon: Icons.error_outline_rounded,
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
    final bottomPadding = MediaQuery.of(context).padding.bottom + 18;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LaciSheetHeader(
              title: 'Pilih Ruang Laci',
              subtitle: 'Ketuk ruang untuk berpindah tampilan',
              onClose: () => Navigator.pop(context),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: workspaces.length,
                itemBuilder: (context, index) {
                  final ws = workspaces[index];
                  final isSelected = ws.id == activeWorkspaceId;
                  return LaciSurfaceCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    borderRadius: 20,
                    color: isSelected
                        ? LaciColors.surface
                        : LaciColors.surface.withValues(alpha: 0.9),
                    borderColor:
                        isSelected ? LaciColors.ink : LaciColors.border,
                    borderWidth: isSelected ? 1.5 : 0.8,
                    onTap: () {
                      Navigator.pop(context);
                      onSelect(ws);
                    },
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? LaciColors.ink
                                : LaciColors.surfaceMuted,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            ws.categoryOption.icon,
                            size: 20,
                            color: isSelected ? Colors.white : LaciColors.ink,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ws.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                  color: LaciColors.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${ws.categoryOption.label} · ${ws.roleLabel}'
                                '${ws.isGroupLinked ? ' · WhatsApp terhubung' : ''}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (isSelected)
                          const Icon(
                            Icons.check_circle_rounded,
                            color: LaciColors.positive,
                            size: 22,
                          )
                        else
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: LaciColors.inkTertiary,
                            size: 20,
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        onCreate();
                      },
                      icon: const Icon(Icons.add_rounded, size: 19),
                      label: const Text('Buat Ruang'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        onJoin();
                      },
                      icon: const Icon(Icons.group_add_outlined, size: 18),
                      label: const Text('Pakai Kode'),
                    ),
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
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom +
        MediaQuery.of(context).padding.bottom +
        18;
    final email = widget.repository.currentUserEmail ?? '-';

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaciSheetHeader(
            title: 'Akun Saya',
            subtitle: email,
            onClose: () => Navigator.pop(context),
          ),
          const SizedBox(height: 16),
          LaciSurfaceCard(
            borderRadius: 22,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Profil Tampilan',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _nameController,
                        enabled: !_isBusy,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Nama Tampilan',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      onPressed: _isBusy ? null : _saveName,
                      child: const Text('Simpan'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          LaciSurfaceCard(
            borderRadius: 22,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: _waLink.isLinked
                            ? LaciColors.positiveSoft
                            : LaciColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 17,
                        color: _waLink.isLinked
                            ? LaciColors.positiveDark
                            : LaciColors.inkSecondary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Verifikasi WhatsApp Pribadi',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    if (!_isLoadingWa)
                      LaciPillBadge(
                        label: _waLink.isLinked ? 'Terhubung' : 'Belum',
                        backgroundColor: _waLink.isLinked
                            ? LaciColors.positiveSoft
                            : LaciColors.orangeSoft,
                        textColor: _waLink.isLinked
                            ? LaciColors.positiveDark
                            : LaciColors.orangeDark,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_isLoadingWa)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: CircularProgressIndicator(color: LaciColors.ink),
                    ),
                  )
                else ...[
                  Text(
                    _waLink.isLinked
                        ? 'Terhubung ke: ${_waLink.whatsappJid}'
                        : 'Hubungkan WhatsApp Anda agar bisa mencatat langsung dari grup.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  if (_waLink.linkCode != null &&
                      _waLink.linkCode!.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: LaciColors.surfaceSoft,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: LaciColors.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              _waLink.linkCode!,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 2.0,
                                color: LaciColors.ink,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Salin kode',
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            onPressed: () => _copyText(
                              _waLink.linkCode!,
                              'Kode verifikasi WhatsApp',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else
                    Text(
                      'Kode sudah terpakai atau belum dibuat.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  const SizedBox(height: 8),
                  Text(
                    'Kirim "verif <KODE>" ke bot WhatsApp Laci agar akun Anda dikenali di grup.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _isBusy ? null : _regenerateWaCode,
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: const Text('Buat Kode Baru'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: _isBusy ? null : _signOut,
              style: OutlinedButton.styleFrom(
                foregroundColor: LaciColors.danger,
                side: BorderSide(
                  color: LaciColors.danger.withValues(alpha: 0.35),
                ),
                backgroundColor: LaciColors.dangerSoft.withValues(alpha: 0.5),
              ),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Keluar Akun'),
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
              backgroundColor: LaciColors.danger,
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
    final bottomPadding = MediaQuery.of(context).padding.bottom + 18;
    final currentUid = widget.repository.currentUserId;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaciSheetHeader(
            title: _workspace.name,
            subtitle:
                '${_workspace.categoryOption.label} · ${_workspace.roleLabel}',
            onClose: () => Navigator.pop(context),
            trailing: _workspace.isOwner
                ? LaciHeaderIconButton(
                    icon: Icons.edit_outlined,
                    tooltip: _workspace.isPersonal
                        ? 'Ubah Laci Pribadi'
                        : 'Ubah ruang',
                    size: 38,
                    onPressed: _isBusy ? null : _editWorkspace,
                  )
                : null,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _workspace.enabledModules.map((id) {
              final label = AppModuleOption.fromId(id)
                      ?.labelFor(isPersonal: _workspace.isPersonal) ??
                  id;
              return LaciPillBadge(
                label: label,
                backgroundColor: LaciColors.surface,
                textColor: LaciColors.ink,
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
              );
            }).toList(),
          ),
          if (!_workspace.isPersonal &&
              _workspace.isOwner &&
              _workspace.inviteCode != null) ...[
            const SizedBox(height: 14),
            LaciSurfaceCard(
              borderRadius: 22,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kode Undangan Anggota',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 6),
                        SelectableText(
                          _workspace.inviteCode!,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2.0,
                            color: LaciColors.ink,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  LaciHeaderIconButton(
                    icon: Icons.copy_rounded,
                    tooltip: 'Salin kode undangan',
                    backgroundColor: LaciColors.surfaceSoft,
                    onPressed: () =>
                        _copyText(_workspace.inviteCode!, 'Kode undangan'),
                  ),
                ],
              ),
            ),
          ],
          if (_workspace.isOwner) ...[
            const SizedBox(height: 12),
            LaciSurfaceCard(
              borderRadius: 22,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _workspace.isPersonal
                              ? 'Grup WhatsApp Pribadi'
                              : 'Grup WhatsApp Ruang',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      LaciPillBadge(
                        label: _workspace.isGroupLinked ? 'Terhubung' : 'Belum',
                        backgroundColor: _workspace.isGroupLinked
                            ? LaciColors.positiveSoft
                            : LaciColors.orangeSoft,
                        textColor: _workspace.isGroupLinked
                            ? LaciColors.positiveDark
                            : LaciColors.orangeDark,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_workspace.isGroupLinked) ...[
                    Text(
                      'Terhubung ke: ${_workspace.whatsappGroupJid}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _isBusy ? null : _unlinkGroup,
                      icon: const Icon(Icons.link_off_rounded, size: 17),
                      label: const Text('Lepas Grup'),
                    ),
                  ] else ...[
                    if (_isLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: LinearProgressIndicator(
                          color: LaciColors.ink,
                          backgroundColor: LaciColors.surfaceMuted,
                        ),
                      )
                    else if (_groupCode != null && _groupCode!.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: LaciColors.surfaceSoft,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: LaciColors.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                _groupCode!,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 2.0,
                                  color: LaciColors.ink,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Salin kode grup',
                              icon: const Icon(Icons.copy_rounded, size: 18),
                              onPressed: () => _copyText(
                                'sambung ${_groupCode!}',
                                'Perintah tautan grup',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else
                      Text(
                        'Kode tautan sudah terpakai atau belum dibuat.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    const SizedBox(height: 8),
                    Text(
                      'Masukkan bot WhatsApp ke grup ini, lalu kirim "sambung <KODE>".',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _isBusy ? null : _regenerateGroupCode,
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: const Text('Buat Kode Grup'),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (!_workspace.isPersonal) ...[
            const SizedBox(height: 18),
            Text(
              'Anggota Ruang',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(color: LaciColors.ink),
                ),
              )
            else
              ..._members.map((member) {
                final isSelf = member.userId == currentUid;
                final canManage = _workspace.isOwner && !isSelf;
                final isOwnerRole = member.role == 'owner';
                final isViewerRole = member.role == 'viewer';

                final badgeBg = isOwnerRole
                    ? LaciColors.ink
                    : (isViewerRole
                        ? LaciColors.surfaceMuted
                        : LaciColors.positiveSoft);
                final badgeFg = isOwnerRole
                    ? Colors.white
                    : (isViewerRole
                        ? LaciColors.inkSecondary
                        : LaciColors.positiveDark);

                return LaciSurfaceCard(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  borderRadius: 18,
                  child: Row(
                    children: [
                      LaciMonogramDot(
                        label: member.displayName,
                        size: 38,
                        hasRing: false,
                        backgroundColor: isOwnerRole
                            ? LaciColors.ink
                            : LaciColors.surfaceMuted,
                        textColor:
                            isOwnerRole ? Colors.white : LaciColors.ink,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isSelf
                                  ? '${member.displayName} (Anda)'
                                  : member.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            LaciPillBadge(
                              label: member.roleLabel,
                              backgroundColor: badgeBg,
                              textColor: badgeFg,
                            ),
                          ],
                        ),
                      ),
                      if (canManage)
                        PopupMenuButton<String>(
                          tooltip: 'Kelola anggota',
                          enabled: !_isBusy,
                          icon: const Icon(Icons.more_vert_rounded),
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
                                    size: 19,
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
                            const PopupMenuItem<String>(
                              value: 'remove',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.person_remove_outlined,
                                    size: 19,
                                    color: LaciColors.danger,
                                  ),
                                  SizedBox(width: 10),
                                  Text(
                                    'Keluarkan',
                                    style: TextStyle(color: LaciColors.danger),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: OutlinedButton.icon(
                onPressed: _isBusy
                    ? null
                    : (_workspace.isOwner ? _deleteWorkspace : _leaveWorkspace),
                style: OutlinedButton.styleFrom(
                  foregroundColor: LaciColors.danger,
                  side: BorderSide(
                    color: LaciColors.danger.withValues(alpha: 0.35),
                  ),
                  backgroundColor: LaciColors.dangerSoft.withValues(alpha: 0.5),
                ),
                icon: Icon(
                  _workspace.isOwner
                      ? Icons.delete_outline_rounded
                      : Icons.logout_rounded,
                  size: 18,
                ),
                label: Text(
                  _workspace.isOwner
                      ? 'Hapus Ruang Bersama'
                      : 'Keluar dari Ruang',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
