import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/formatters.dart';
import '../models/cash_models.dart';

class AddTransactionSheet extends StatefulWidget {
  final List<Wallet> wallets;
  final String? initialWalletId;
  final int Function(String walletId) getBalance;
  final ValueChanged<TransactionItem> onSave;

  const AddTransactionSheet({
    super.key,
    required this.wallets,
    this.initialWalletId,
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
  TransactionType _type = TransactionType.expense;
  DateTime _selectedDate = DateTime.now();
  String? _singleWalletId;
  String? _targetWalletId;
  String? _errorText;

  @override
  void initState() {
    super.initState();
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

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom +
        MediaQuery.of(context).padding.bottom +
        20;
    final quickCategories = _type == TransactionType.expense
        ? _expenseCategories
        : _incomeCategories;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 20, 16, bottomPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Tambah Transaksi',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          SegmentedButton<TransactionType>(
            segments: const [
              ButtonSegment(
                value: TransactionType.expense,
                label: Text('Keluar'),
              ),
              ButtonSegment(
                value: TransactionType.income,
                label: Text('Masuk'),
              ),
              ButtonSegment(
                value: TransactionType.transfer,
                label: Text('Transfer'),
              ),
            ],
            selected: {_type},
            onSelectionChanged: (selection) {
              setState(() {
                _type = selection.first;
                _errorText = null;
              });
            },
          ),
          const SizedBox(height: 12),
          if (_type == TransactionType.expense) ...[
            Text(
              'Dompet (dapat pilih lebih dari 1)',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: _activeWallets.map((w) {
                final isSelected = _selectedExpenseWalletIds.contains(w.id);
                return FilterChip(
                  label: Text(w.name),
                  selected: isSelected,
                  onSelected: (selected) =>
                      _toggleExpenseWallet(w.id, selected),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            if (_selectedExpenseWalletIds.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Pilih minimal 1 dompet di atas untuk mengisi nominal.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              ..._selectedExpenseWalletIds.map((walletId) {
                final balance = widget.getBalance(walletId);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: _expenseAmountControllers[walletId],
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() => _errorText = null),
                    decoration: InputDecoration(
                      labelText: 'Nominal ${_walletName(walletId)}',
                      prefixText: 'Rp ',
                      helperText: 'Saldo saat ini: ${formatRupiah(balance)}',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                );
              }),
            if (_selectedExpenseWalletIds.length >= 2)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Total Pengeluaran (${_selectedExpenseWalletIds.length} dompet)',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    Text(
                      formatRupiah(_expenseSplitTotal),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
          ] else ...[
            TextField(
              controller: _singleAmountController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() => _errorText = null),
              decoration: const InputDecoration(
                labelText: 'Nominal',
                prefixText: 'Rp ',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _type == TransactionType.transfer ? 'Dompet Asal' : 'Dompet',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: _activeWallets.map((w) {
                return ChoiceChip(
                  label: Text(w.name),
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
              const SizedBox(height: 12),
              Text(
                'Dompet Tujuan',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: _activeWallets.map((w) {
                  return ChoiceChip(
                    label: Text(w.name),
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
          if (_type != TransactionType.transfer) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _categoryController,
              decoration: const InputDecoration(
                labelText: 'Kategori',
                hintText: 'Ketik kategori atau pilih di bawah',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: quickCategories.map((cat) {
                return ActionChip(
                  label: Text(cat),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    setState(() => _categoryController.text = cat);
                  },
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today, size: 18),
            label: Text(
              'Tanggal: ${formatShortDate(_selectedDate, includeYear: true)}',
            ),
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteController,
            decoration: const InputDecoration(
              labelText: 'Catatan',
              hintText: 'Contoh: Beli makan siang',
              border: OutlineInputBorder(),
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 8),
            Text(
              _errorText!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _submit,
            child: const Text('Simpan Transaksi'),
          ),
        ],
      ),
    );
  }
}