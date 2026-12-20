import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/app_providers.dart';
import '../services/whatsapp_service.dart';
import '../utils/formatters.dart';
import '../utils/theme.dart';

IconData supplierCategoryIcon(String cat) {
  switch (cat) {
    case 'دقيق':
      return Icons.grain_rounded;
    case 'غاز':
      return Icons.propane_tank_rounded;
    case 'وقود':
      return Icons.local_fire_department_rounded;
    case 'مواد خام':
      return Icons.inventory_2_rounded;
    case 'مناديب':
      return Icons.delivery_dining_rounded;
    case 'عمال':
      return Icons.engineering_rounded;
    case 'إيجار':
      return Icons.home_work_rounded;
    case 'صيانة':
      return Icons.build_rounded;
    default:
      return Icons.receipt_rounded;
  }
}

Future<Supplier?> showSupplierFormSheet(
  BuildContext context, {
  Supplier? existing,
}) {
  return showModalBottomSheet<Supplier>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _SupplierFormSheet(existing: existing),
  );
}

class _SupplierFormSheet extends ConsumerStatefulWidget {
  final Supplier? existing;

  const _SupplierFormSheet({this.existing});

  @override
  ConsumerState<_SupplierFormSheet> createState() => _SupplierFormSheetState();
}

class _SupplierFormSheetState extends ConsumerState<_SupplierFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _notesCtrl;
  late String _category;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.existing;
    _nameCtrl = TextEditingController(text: s?.name ?? '');
    _phoneCtrl = TextEditingController(text: s?.phone ?? '');
    _notesCtrl = TextEditingController(text: s?.notes ?? '');
    _category = s?.category ?? 'دقيق';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickContact() async {
    try {
      final picked = await WhatsAppService.pickContact();
      if (picked == null || !mounted) return;
      setState(() {
        if (picked.phone.isNotEmpty) {
          _phoneCtrl.text = picked.phone;
        }
        if (picked.name.isNotEmpty) {
          _nameCtrl.text = picked.name;
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر فتح جهات الاتصال: $e')),
        );
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final supplier = Supplier(
      id: widget.existing?.id,
      name: _nameCtrl.text.trim(),
      category: _category,
      phone: _phoneCtrl.text.trim(),
      notes: _notesCtrl.text.trim(),
      createdAt: widget.existing?.createdAt ?? DateTime.now().toIso8601String(),
    );

    final db = ref.read(dbProvider);
    Supplier saved;
    if (widget.existing == null) {
      final id = await db.insertSupplier(supplier);
      saved = supplier.copyWith(id: id);
    } else {
      await db.updateSupplier(supplier);
      saved = supplier;
    }

    ref.read(dataVersionProvider.notifier).bump();
    if (mounted) Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isEdit = widget.existing != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                isEdit ? 'تعديل حساب المورد / المندوب' : 'إضافة حساب مورد / مندوب',
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameCtrl,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'الاسم * (مثال: مندوب الغاز - أحمد)',
                  prefixIcon: Icon(Icons.person_rounded),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'أدخل اسم الحساب' : null,
              ),
              const SizedBox(height: 14),
              const Text(
                'نوع الحساب / التصنيف',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ExpenseCategories.all.map((cat) {
                  return ChoiceChip(
                    avatar: Icon(supplierCategoryIcon(cat), size: 16),
                    label: Text(cat, style: const TextStyle(fontWeight: FontWeight.w700)),
                    selected: _category == cat,
                    onSelected: (_) => setState(() => _category = cat),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'رقم التليفون / واتساب (اختياري)',
                  hintText: '01xxxxxxxxx',
                  prefixIcon: const Icon(Icons.phone_rounded),
                  suffixIcon: IconButton(
                    tooltip: 'اختيار من جهات الاتصال',
                    icon: const Icon(Icons.contacts_rounded),
                    onPressed: _pickContact,
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _pickContact,
                  icon: const Icon(Icons.contact_phone_rounded, size: 18),
                  label: const Text(
                    'اختيار من أرقام الهاتف (يملأ الاسم والرقم تلقائياً)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'ملاحظات (اختياري)',
                  prefixIcon: Icon(Icons.note_alt_rounded),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.check_rounded),
                label: Text(isEdit ? 'حفظ التعديلات' : 'إضافة الحساب'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<bool?> showSupplierTxSheet(
  BuildContext context, {
  required Supplier supplier,
  required SupplierTxType initialType,
  SupplierTransaction? existing,
  double currentBalance = 0,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _SupplierTxSheet(
      supplier: supplier,
      initialType: existing?.type ?? initialType,
      existing: existing,
      currentBalance: currentBalance,
    ),
  );
}

class _SupplierTxSheet extends ConsumerStatefulWidget {
  final Supplier supplier;
  final SupplierTxType initialType;
  final SupplierTransaction? existing;
  final double currentBalance;

  const _SupplierTxSheet({
    required this.supplier,
    required this.initialType,
    this.existing,
    required this.currentBalance,
  });

  @override
  ConsumerState<_SupplierTxSheet> createState() => _SupplierTxSheetState();
}

class _SupplierTxSheetState extends ConsumerState<_SupplierTxSheet> {
  late SupplierTxType _type;
  late String _date;
  late bool _linkedExpense;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _unitCtrl;
  late final TextEditingController _unitPriceCtrl;
  late final TextEditingController _notesCtrl;
  bool _saving = false;

  String _defaultUnit(String category) {
    switch (category) {
      case 'دقيق':
        return 'شيكارة';
      case 'غاز':
        return 'أسطوانة';
      case 'وقود':
        return 'لتر';
      case 'عمال':
        return 'يومية';
      default:
        return '';
    }
  }

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _type = ex?.type ?? widget.initialType;
    _date = ex?.date ?? AppFormat.todayStr();
    _linkedExpense = ex?.linkedExpense ?? true;
    _amountCtrl = TextEditingController(
      text: ex != null ? ex.amount.toString() : '',
    );
    _qtyCtrl = TextEditingController(
      text: ex?.quantity != null
          ? (ex!.quantity! % 1 == 0
              ? ex.quantity!.toInt().toString()
              : ex.quantity.toString())
          : '',
    );
    _unitCtrl = TextEditingController(
      text: ex?.unit ?? _defaultUnit(widget.supplier.category),
    );
    _unitPriceCtrl = TextEditingController(
      text: ex?.unitPrice != null ? ex!.unitPrice.toString() : '',
    );
    _notesCtrl = TextEditingController(text: ex?.notes ?? '');
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _qtyCtrl.dispose();
    _unitCtrl.dispose();
    _unitPriceCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _recalcAmountFromQtyPrice() {
    final q = double.tryParse(_qtyCtrl.text.trim().replaceAll(',', '.'));
    final p = double.tryParse(_unitPriceCtrl.text.trim().replaceAll(',', '.'));
    if (q != null && p != null && q > 0 && p >= 0) {
      final total = roundMoney(q * p);
      _amountCtrl.text =
          total % 1 == 0 ? total.toInt().toString() : total.toString();
    }
    setState(() {});
  }

  Future<void> _save() async {
    final amount =
        double.tryParse(_amountCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل مبلغاً صحيحاً أكبر من صفر')),
      );
      return;
    }

    setState(() => _saving = true);
    final qty = double.tryParse(_qtyCtrl.text.trim().replaceAll(',', '.'));
    final unitPrice =
        double.tryParse(_unitPriceCtrl.text.trim().replaceAll(',', '.'));

    final tx = SupplierTransaction(
      id: widget.existing?.id,
      supplierId: widget.supplier.id!,
      type: _type,
      amount: roundMoney(amount),
      quantity: _type == SupplierTxType.purchase ? qty : null,
      unit: _type == SupplierTxType.purchase ? _unitCtrl.text.trim() : null,
      unitPrice: _type == SupplierTxType.purchase ? unitPrice : null,
      linkedExpense: _type == SupplierTxType.purchase ? _linkedExpense : false,
      date: _date,
      createdAt: widget.existing?.createdAt ?? DateTime.now().toIso8601String(),
      notes: _notesCtrl.text.trim(),
    );

    final db = ref.read(dbProvider);
    if (widget.existing == null) {
      await db.insertSupplierTransaction(
        tx,
        supplierCategory: widget.supplier.category,
        supplierName: widget.supplier.name,
      );
    } else {
      await db.updateSupplierTransaction(
        tx,
        supplierCategory: widget.supplier.category,
        supplierName: widget.supplier.name,
      );
    }

    ref.read(dataVersionProvider.notifier).bump();
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(settingsProvider).currency;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final entered =
        double.tryParse(_amountCtrl.text.trim().replaceAll(',', '.')) ?? 0;

    double oldSigned = 0;
    if (widget.existing != null) {
      oldSigned = widget.existing!.type == SupplierTxType.purchase
          ? widget.existing!.amount
          : -widget.existing!.amount;
    }
    final newSigned = _type == SupplierTxType.purchase ? entered : -entered;
    final projected = roundMoney(widget.currentBalance - oldSigned + newSigned);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              widget.supplier.name,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            Text(
              'التصنيف: ${widget.supplier.category} • ${AppFormat.supplierBalanceText(widget.currentBalance, currency)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            SegmentedButton<SupplierTxType>(
              segments: const [
                ButtonSegment(
                  value: SupplierTxType.purchase,
                  label: Text('توريد / حساب'),
                  icon: Icon(Icons.add_shopping_cart_rounded),
                ),
                ButtonSegment(
                  value: SupplierTxType.payment,
                  label: Text('دفعة مسددة'),
                  icon: Icon(Icons.payments_rounded),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: 14),
            if (_type == SupplierTxType.purchase) ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _qtyCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'الكمية (اختياري)',
                      ),
                      onChanged: (_) => _recalcAmountFromQtyPrice(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _unitCtrl,
                      decoration: const InputDecoration(
                        labelText: 'الوحدة',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _unitPriceCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'السعر',
                      ),
                      onChanged: (_) => _recalcAmountFromQtyPrice(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
              decoration: InputDecoration(
                labelText: _type == SupplierTxType.purchase
                    ? 'إجمالي الحساب ($currency)'
                    : 'المبلغ المدفوع له ($currency)',
                prefixIcon: const Icon(Icons.attach_money_rounded),
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (_type == SupplierTxType.payment &&
                widget.currentBalance > 0.005) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: ActionChip(
                  avatar: const Icon(Icons.done_all_rounded, size: 17),
                  label: Text(
                    'سداد كامل المستحق (${AppFormat.money(widget.currentBalance, currency)})',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onPressed: () {
                    setState(() {
                      _amountCtrl.text = widget.currentBalance.toStringAsFixed(2);
                    });
                  },
                ),
              ),
            ],
            const SizedBox(height: 12),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(Icons.calendar_today_rounded),
                title: const Text('التاريخ', style: TextStyle(fontSize: 13)),
                subtitle: Text(
                  AppFormat.friendlyDate(_date),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: AppFormat.parseDbDate(_date),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                    locale: const Locale('ar'),
                  );
                  if (picked != null) {
                    setState(() => _date = AppFormat.toDbDate(picked));
                  }
                },
              ),
            ),
            if (_type == SupplierTxType.purchase) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: const Text(
                  'تُسجّل تلقائياً كمصروف في التقارير',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                subtitle: const Text(
                  'لإدخالها في صافي الربح دون تكرار',
                  style: TextStyle(fontSize: 12),
                ),
                value: _linkedExpense,
                onChanged: (v) => setState(() => _linkedExpense = v),
              ),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: _notesCtrl,
              decoration: const InputDecoration(
                labelText: 'ملاحظة (اختياري)',
                prefixIcon: Icon(Icons.note_alt_rounded),
              ),
            ),
            if (entered > 0) ...[
              const SizedBox(height: 12),
              Card(
                color: (projected > 0.005
                        ? AppColors.debtColor(context)
                        : AppColors.paidColor(context))
                    .withValues(alpha: 0.1),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('الرصيد بعد العملية:',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      Text(
                        AppFormat.supplierBalanceText(projected, currency),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: projected > 0.005
                              ? AppColors.debtColor(context)
                              : projected < -0.005
                                  ? AppColors.creditColor(context)
                                  : AppColors.paidColor(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              style: _type == SupplierTxType.payment
                  ? FilledButton.styleFrom(
                      backgroundColor: AppColors.paidColor(context),
                      foregroundColor: Colors.white,
                    )
                  : null,
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.save_rounded),
              label: Text(widget.existing == null
                  ? (_type == SupplierTxType.purchase
                      ? 'حفظ التوريد / الحساب'
                      : 'حفظ الدفعة')
                  : 'حفظ التعديل'),
            ),
          ],
        ),
      ),
    );
  }
}
