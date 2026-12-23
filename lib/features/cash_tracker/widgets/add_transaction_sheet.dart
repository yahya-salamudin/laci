import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/formatters.dart';
import '../../../core/laci_theme.dart';
import '../../../core/laci_widgets.dart';
import '../models/cash_models.dart';

class AddTransactionSheet extends StatefulWidget {
  final List<Wallet> wallets;
  final String? initialWalletId;
  final TransactionType initialType;
  final int Function(String walletId) getBalance;
  final ValueChanged<TransactionItem> onSave;

  const AddTransactionSheet({
    super.key,
    required this.wallets,
    this.initialWalletId,
    this.initialType = TransactionType.expense,
    required this.getBalance,
    required this.onSave,
  });

  @override
  State<AddTransactionSheet> createState() => _AddTransactionSheetState();
}

class _AddTransactionSheetState extends State<AddTransactionSheet> {
  static const List<String> _expenseCategories = [
    'Makan',
    'Transport',
    'Belanja',
    'Tagihan',
    'Lainnya',
  ];
  static const List<String> _incomeCategories = [
    'Gaji',
    'Bonus',
    'Hadiah',
    'Lainnya',
  ];

  final _noteController = TextEditingController();
  final _categoryController = TextEditingController();
  final _singleAmountController = TextEditingController();
  final Map<String, TextEditingController> _expenseAmountControllers = {};
  final List<String> _selectedExpenseWalletIds = [];

  late final List<Wallet> _activeWallets;
  late TransactionType _type;
  DateTime _selectedDate = DateTime.now();
  String? _singleWalletId;
  String? _targetWalletId;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    _activeWallets = widget.wallets.where((w) => w.isActive).toList();
    for (final w in _activeWallets) {
      _expenseAmountControllers[w.id] = TextEditingController();
    }

    final activeId = widget.initialWalletId;
    final isValidActive =
        activeId != null && _activeWallets.any((w) => w.id == activeId);
    if (isValidActive) {
      _selectedExpenseWalletIds.add(activeId);
      _singleWalletId = activeId;
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    _categoryController.dispose();
    _singleAmountController.dispose();
    for (final controller in _expenseAmountControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _walletName(String id) {
    final matches = _activeWallets.where((w) => w.id == id);
    return matches.isEmpty ? 'Dompet terhapus' : matches.first.name;
  }

  int get _expenseSplitTotal {
    int total = 0;
    for (final id in _selectedExpenseWalletIds) {
      final text = _expenseAmountControllers[id]?.text.trim() ?? '';
      total += int.tryParse(text) ?? 0;
    }
    return total;
  }

  void _toggleExpenseWallet(String walletId, bool selected) {
    setState(() {
      if (selected) {
        if (!_selectedExpenseWalletIds.contains(walletId)) {
          _selectedExpenseWalletIds.add(walletId);
        }
      } else {
        _selectedExpenseWalletIds.remove(walletId);
      }
      _errorText = null;
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: 'Pilih Tanggal Transaksi',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (picked == null) return;

    setState(() {
      _selectedDate = DateTime(
        picked.year,
        picked.month,
        picked.day,
        now.hour,
        now.minute,
        now.second,
      );
    });
  }

  void _submit() {
    final note = _noteController.text.trim();
    final rawCategory = _categoryController.text.trim();
    final List<PaymentSplit> splits = [];
    String? targetWalletId;
    String category = rawCategory.isEmpty ? 'Lainnya' : rawCategory;

    if (_type == TransactionType.expense) {
      if (_selectedExpenseWalletIds.isEmpty) {
        setState(() => _errorText = 'Pilih minimal 1 dompet.');
        return;
      }
      for (final walletId in _selectedExpenseWalletIds) {
        final rawAmount =
            _expenseAmountControllers[walletId]?.text.trim() ?? '';
        final amount = int.tryParse(rawAmount) ?? 0;
        if (amount <= 0) {
          setState(() {
            _errorText =
                'Isi nominal lebih dari 0 untuk ${_walletName(walletId)}.';
          });
          return;
        }
        splits.add(PaymentSplit(walletId: walletId, amount: amount));
      }
    } else if (_type == TransactionType.income) {
      final walletId = _singleWalletId;
      if (walletId == null) {
        setState(() => _errorText = 'Pilih dompet terlebih dahulu.');
        return;
      }
      final amount = int.tryParse(_singleAmountController.text.trim()) ?? 0;
      if (amount <= 0) {
        setState(() => _errorText = 'Masukkan nominal lebih dari 0.');
        return;
      }
      splits.add(PaymentSplit(walletId: walletId, amount: amount));
    } else {
      if (_activeWallets.length < 2) {
        setState(() {
          _errorText = 'Minimal harus ada 2 dompet aktif untuk transfer.';
        });
        return;
      }
      final originWalletId = _singleWalletId;
      if (originWalletId == null) {
        setState(() => _errorText = 'Pilih dompet asal terlebih dahulu.');
        return;
      }
      final selectedTargetId = _targetWalletId;
      if (selectedTargetId == null) {
        setState(() => _errorText = 'Pilih dompet tujuan terlebih dahulu.');
        return;
      }
      if (originWalletId == selectedTargetId) {
        setState(() => _errorText = 'Dompet asal dan tujuan harus berbeda.');
        return;
      }
      final amount = int.tryParse(_singleAmountController.text.trim()) ?? 0;
      if (amount <= 0) {
        setState(() => _errorText = 'Masukkan nominal lebih dari 0.');
        return;
      }
      splits.add(PaymentSplit(walletId: originWalletId, amount: amount));
      targetWalletId = selectedTargetId;
      category = 'Transfer';
    }

    final tx = TransactionItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: _type,
      splits: splits,
      targetWalletId: targetWalletId,
      category: category,
      note: note,
      createdAt: _selectedDate,
    );

    widget.onSave(tx);
    Navigator.pop(context);
  }

  Widget _buildBigAmountCard({
    required TextEditingController controller,
    required String label,
    String? badgeText,
    bool autofocus = false,
  }) {
    return LaciSurfaceCard(
      borderRadius: 22,
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: LaciColors.inkSecondary,
                  ),
                ),
              ),
              if (badgeText != null)
                LaciPillBadge(
                  label: badgeText,
                  backgroundColor: LaciColors.surfaceMuted,
                  textColor: LaciColors.inkSecondary,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              const Text(
                'Rp',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: LaciColors.inkSecondary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: controller,
                  autofocus: autofocus,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() => _errorText = null),
                  style: laciNumberStyle(
                    context,
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.9,
                  ),
                  decoration: const InputDecoration(
                    hintText: '0',
                    hintStyle: TextStyle(
                      color: LaciColors.inkTertiary,
                      fontWeight: FontWeight.w600,
                    ),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom +
        MediaQuery.of(context).padding.bottom +
        20;
    final quickCategories = _type == TransactionType.expense
        ? _expenseCategories
        : _incomeCategories;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaciSheetHeader(
            title: 'Catat Transaksi',
            onClose: () => Navigator.pop(context),
            trailing: LaciHeaderIconButton(
              icon: Icons.calendar_today_outlined,
              tooltip: 'Pilih Tanggal',
              size: 38,
              onPressed: _pickDate,
            ),
          ),
          const SizedBox(height: 16),
          // Segmented pill bergaya lembut seperti layar tengah di referensi
          LaciPillSegment<TransactionType>(
            options: const [
              LaciSegmentedOption(
                value: TransactionType.expense,
                label: 'Keluar',
              ),
              LaciSegmentedOption(
                value: TransactionType.income,
                label: 'Masuk',
              ),
              LaciSegmentedOption(
                value: TransactionType.transfer,
                label: 'Transfer',
              ),
            ],
            selected: _type,
            onSelected: (value) {
              setState(() {
                _type = value;
                _errorText = null;
              });
            },
          ),
          const SizedBox(height: 14),
          if (_type == TransactionType.expense) ...[
            LaciSurfaceCard(
              borderRadius: 20,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Pilih Dompet',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: LaciColors.ink,
                          ),
                        ),
                      ),
                      const LaciPillBadge(
                        label: 'Bisa lebih dari 1',
                        backgroundColor: LaciColors.surfaceMuted,
                        textColor: LaciColors.inkSecondary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _activeWallets.map((w) {
                      final isSelected =
                          _selectedExpenseWalletIds.contains(w.id);
                      return FilterChip(
                        label: Text(w.name),
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.white : LaciColors.ink,
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w500,
                          fontSize: 13,
                        ),
                        showCheckmark: false,
                        selected: isSelected,
                        onSelected: (selected) =>
                            _toggleExpenseWallet(w.id, selected),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (_selectedExpenseWalletIds.isEmpty)
              const LaciNoticeBox(
                message: 'Pilih minimal 1 dompet di atas untuk mengisi nominal.',
                icon: Icons.touch_app_outlined,
                backgroundColor: LaciColors.orangeSoft,
                accentColor: LaciColors.orangeDark,
              )
            else
              ..._selectedExpenseWalletIds.map((walletId) {
                final balance = widget.getBalance(walletId);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _buildBigAmountCard(
                    controller: _expenseAmountControllers[walletId]!,
                    label: 'Nominal dari ${_walletName(walletId)}',
                    badgeText: 'Saldo ${formatRupiah(balance)}',
                  ),
                );
              }),
            if (_selectedExpenseWalletIds.length >= 2)
              LaciSurfaceCard(
                borderRadius: 18,
                color: LaciColors.surfaceSoft,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Total (${_selectedExpenseWalletIds.length} dompet)',
                      style: const TextStyle(
                        fontSize: 13,
                        color: LaciColors.inkSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      formatRupiah(_expenseSplitTotal),
                      style: laciNumberStyle(
                        context,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
          ] else ...[
            _buildBigAmountCard(
              controller: _singleAmountController,
              label: _type == TransactionType.transfer
                  ? 'Nominal Transfer'
                  : 'Nominal Pemasukan',
              badgeText: _singleWalletId != null
                  ? 'Saldo ${formatRupiah(widget.getBalance(_singleWalletId!))}'
                  : null,
            ),
            const SizedBox(height: 10),
            LaciSurfaceCard(
              borderRadius: 20,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _type == TransactionType.transfer
                        ? 'Dari Dompet (Asal)'
                        : 'Masuk ke Dompet',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: LaciColors.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _activeWallets.map((w) {
                      return ChoiceChip(
                        label: Text(w.name),
                        showCheckmark: false,
                        selected: _singleWalletId == w.id,
                        onSelected: (_) {
                          setState(() {
                            _singleWalletId = w.id;
                            _errorText = null;
                          });
                        },
                      );
                    }).toList(),
                  ),
                  if (_type == TransactionType.transfer) ...[
                    const SizedBox(height: 14),
                    const Divider(height: 1),
                    const SizedBox(height: 12),
                    const Text(
                      'Ke Dompet (Tujuan)',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: LaciColors.ink,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: _activeWallets.map((w) {
                        return ChoiceChip(
                          label: Text(w.name),
                          showCheckmark: false,
                          selected: _targetWalletId == w.id,
                          onSelected: (_) {
                            setState(() {
                              _targetWalletId = w.id;
                              _errorText = null;
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (_type != TransactionType.transfer) ...[
            const SizedBox(height: 10),
            LaciSurfaceCard(
              borderRadius: 20,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Kategori',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: LaciColors.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _categoryController,
                    decoration: const InputDecoration(
                      hintText: 'Ketik kategori atau pilih di bawah',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: quickCategories.map((cat) {
                      final active = _categoryController.text.trim() == cat;
                      return ChoiceChip(
                        label: Text(cat),
                        showCheckmark: false,
                        selected: active,
                        onSelected: (_) {
                          setState(() => _categoryController.text = cat);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          LaciSurfaceCard(
            borderRadius: 20,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _pickDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: LaciColors.surfaceSoft,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: LaciColors.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.calendar_today_outlined,
                          size: 17,
                          color: LaciColors.inkSecondary,
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'Tanggal',
                          style: TextStyle(
                            color: LaciColors.inkSecondary,
                            fontSize: 13.5,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          formatShortDate(_selectedDate, includeYear: true),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: LaciColors.ink,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: LaciColors.inkTertiary,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _noteController,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (Opsional)',
                    hintText: 'Contoh: Makan siang',
                  ),
                ),
              ],
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 12),
            LaciNoticeBox(
              message: _errorText!,
              icon: Icons.error_outline_rounded,
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 54,
            child: FilledButton(
              onPressed: _submit,
              child: const Text('Simpan Transaksi'),
            ),
          ),
        ],
      ),
    );
  }
}
