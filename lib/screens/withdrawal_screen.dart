import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/app_providers.dart';
import '../utils/formatters.dart';
import '../utils/theme.dart';
import '../widgets/common_widgets.dart';
import 'customer_form_sheet.dart';

class WithdrawalScreen extends ConsumerStatefulWidget {
  final Customer? initialCustomer;
  final Withdrawal? existing;

  const WithdrawalScreen({
    super.key,
    this.initialCustomer,
    this.existing,
  });

  @override
  ConsumerState<WithdrawalScreen> createState() => _WithdrawalScreenState();
}

class _WithdrawalScreenState extends ConsumerState<WithdrawalScreen> {
  Customer? _selectedCustomer;
  late String _date;
  late EntryMode _entryMode;
  late PricingMode _effectivePricingMode;
  bool _overridePrice = false;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _overridePriceCtrl;
  late final TextEditingController _notesCtrl;
  List<Withdrawal> _todayEntries = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _date = ex?.date ?? AppFormat.todayStr();
    _entryMode = ex?.entryMode ?? EntryMode.bundle;
    _effectivePricingMode = ex?.pricingModeSnapshot ?? PricingMode.loaf;
    _overridePrice = ex?.isPriceOverride ?? false;
    _qtyCtrl = TextEditingController(text: ex != null ? '${ex.quantity}' : '1');
    _overridePriceCtrl = TextEditingController(
      text: ex != null && ex.isPriceOverride ? '${ex.unitPriceSnapshot}' : '',
    );
    _notesCtrl = TextEditingController(text: ex?.notes ?? '');

    if (widget.initialCustomer != null) {
      _applyCustomer(widget.initialCustomer!, resetMode: ex == null);
    } else if (ex != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final c = await ref.read(dbProvider).getCustomerById(ex.customerId);
        if (c != null && mounted) {
          setState(() => _selectedCustomer = c);
          _loadCustomerDayEntries();
        }
      });
    }
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _overridePriceCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _applyCustomer(Customer c, {bool resetMode = true}) {
    _selectedCustomer = c;
    if (resetMode) {
      _effectivePricingMode = c.pricingMode;
      _entryMode = c.pricingMode == PricingMode.bundle
          ? EntryMode.bundle
          : EntryMode.loaf;
      _overridePrice = false;
      _overridePriceCtrl.text = c.unitPrice.toString();
    }
    _loadCustomerDayEntries();
  }

  Future<void> _loadCustomerDayEntries() async {
    final c = _selectedCustomer;
    if (c?.id == null) return;
    final list = await ref
        .read(dbProvider)
        .getWithdrawalsForCustomerOnDate(c!.id!, _date);
    if (mounted) {
      setState(() => _todayEntries = list);
    }
  }

  WithdrawalCalc _computePreview() {
    final c = _selectedCustomer;
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final perBundle = widget.existing != null
        ? widget.existing!.loavesPerBundleSnapshot
        : (c?.loavesPerBundle ?? 5);
    final pMode = _overridePrice
        ? _effectivePricingMode
        : (c?.pricingMode ?? PricingMode.loaf);
    final price = _overridePrice
        ? (double.tryParse(_overridePriceCtrl.text.trim().replaceAll(',', '.')) ??
            0)
        : (c?.unitPrice ?? 0);

    return WithdrawalCalc.compute(
      entryMode: _entryMode,
      quantity: qty,
      loavesPerBundle: perBundle,
      pricingMode: pMode,
      unitPrice: price,
    );
  }

  void _bumpQty(int delta) {
    final current = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final next = (current + delta).clamp(1, 100000);
    setState(() => _qtyCtrl.text = next.toString());
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: AppFormat.parseDbDate(_date),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('ar'),
    );
    if (picked != null) {
      setState(() => _date = AppFormat.toDbDate(picked));
      _loadCustomerDayEntries();
    }
  }

  Future<void> _save() async {
    final c = _selectedCustomer;
    if (c == null || c.id == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر العميل أولاً')),
      );
      return;
    }
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    if (qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل كمية صحيحة أكبر من صفر')),
      );
      return;
    }
    final price = _overridePrice
        ? (double.tryParse(_overridePriceCtrl.text.trim().replaceAll(',', '.')) ??
            -1)
        : c.unitPrice;
    if (price < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل سعراً استثنائياً صحيحاً')),
      );
      return;
    }

    setState(() => _saving = true);

    final perBundle = widget.existing != null
        ? widget.existing!.loavesPerBundleSnapshot
        : c.loavesPerBundle;
    final pMode = _overridePrice ? _effectivePricingMode : c.pricingMode;
    final calc = WithdrawalCalc.compute(
      entryMode: _entryMode,
      quantity: qty,
      loavesPerBundle: perBundle,
      pricingMode: pMode,
      unitPrice: price,
    );

    final entry = Withdrawal(
      id: widget.existing?.id,
      customerId: c.id!,
      date: _date,
      createdAt: widget.existing?.createdAt ?? DateTime.now().toIso8601String(),
      entryMode: _entryMode,
      quantity: qty,
      loavesPerBundleSnapshot: perBundle,
      totalLoaves: calc.totalLoaves,
      pricingModeSnapshot: pMode,
      unitPriceSnapshot: price,
      isPriceOverride: _overridePrice,
      totalAmount: calc.totalAmount,
      notes: _notesCtrl.text.trim(),
    );

    final db = ref.read(dbProvider);
    if (widget.existing == null) {
      await db.insertWithdrawal(entry);
    } else {
      await db.updateWithdrawal(entry);
    }
    ref.read(dataVersionProvider.notifier).bump();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.existing == null
                ? 'تم تسجيل السحب: ${AppFormat.loaves(calc.totalLoaves)}'
                : 'تم تعديل العملية بنجاح',
          ),
        ),
      );
      Navigator.pop(context, true);
    }
  }

  Future<void> _deleteEntry(Withdrawal w) async {
    final ok = await showConfirmDialog(
      context,
      title: 'حذف عملية السحب',
      message: 'هل أنت متأكد من حذف هذه العملية؟',
      confirmLabel: 'حذف',
      destructive: true,
    );
    if (!ok || w.id == null) return;
    await ref.read(dbProvider).deleteWithdrawal(w.id!);
    ref.read(dataVersionProvider.notifier).bump();
    await _loadCustomerDayEntries();
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(settingsProvider).currency;
    final customersAsync = ref.watch(customersProvider);
    final preview = _computePreview();
    final theme = Theme.of(context);
    final isEdit = widget.existing != null;

    final dayTotalLoaves = _todayEntries.fold<int>(0, (s, w) => s + w.totalLoaves);
    final dayTotalAmount =
        _todayEntries.fold<double>(0, (s, w) => s + w.totalAmount);

    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? 'تعديل عملية سحب' : 'تسجيل سحب جديد'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Customer Picker Card
          customersAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text('خطأ: $e'),
            data: (customers) {
              return Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: isEdit
                      ? null
                      : () async {
                          if (customers.isEmpty) {
                            final added = await showCustomerFormSheet(context);
                            if (added != null && mounted) {
                              setState(() => _applyCustomer(added));
                            }
                            return;
                          }
                          final picked = await showCustomerPickerSheet(
                            context,
                            customers,
                            currency,
                            selectedId: _selectedCustomer?.id,
                          );
                          if (picked != null && mounted) {
                            setState(() => _applyCustomer(picked));
                          }
                        },
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.secondary
                                .withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.person_rounded,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _selectedCustomer == null
                              ? const Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'اضغط لاختيار العميل',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16,
                                      ),
                                    ),
                                    Text(
                                      'أو أضف عميلاً جديداً',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ],
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _selectedCustomer!.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                      ),
                                    ),
                                    Text(
                                      '${AppFormat.money(_selectedCustomer!.unitPrice, currency)} ${_selectedCustomer!.pricingMode.labelAr} • ${_selectedCustomer!.loavesPerBundle} رغيف/ربطة',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                        if (!isEdit)
                          IconButton(
                            tooltip: 'عميل جديد',
                            onPressed: () async {
                              final added = await showCustomerFormSheet(context);
                              if (added != null && mounted) {
                                setState(() => _applyCustomer(added));
                              }
                            },
                            icon: const Icon(Icons.person_add_rounded),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),

          // Date selector
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: Icon(
                Icons.calendar_today_rounded,
                color: theme.colorScheme.primary,
              ),
              title: const Text('التاريخ',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              subtitle: Text(
                AppFormat.friendlyDate(_date),
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              trailing: const Icon(Icons.edit_calendar_rounded),
              onTap: _pickDate,
            ),
          ),
          const SizedBox(height: 16),

          // Entry Mode (bundle vs loaf)
          const Text(
            'طريقة الإدخال',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          const SizedBox(height: 8),
          SegmentedButton<EntryMode>(
            segments: const [
              ButtonSegment(
                value: EntryMode.bundle,
                label: Text('بالربطة'),
                icon: Icon(Icons.inventory_2_rounded),
              ),
              ButtonSegment(
                value: EntryMode.loaf,
                label: Text('بالرغيف'),
                icon: Icon(Icons.bakery_dining_rounded),
              ),
            ],
            selected: {_entryMode},
            onSelectionChanged: (sel) => setState(() => _entryMode = sel.first),
          ),
          const SizedBox(height: 14),

          // Quantity Input + Quick Steppers
          Row(
            children: [
              IconButton.filledTonal(
                onPressed: () => _bumpQty(-1),
                icon: const Icon(Icons.remove_rounded),
                style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _qtyCtrl,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800),
                  decoration: InputDecoration(
                    labelText: _entryMode == EntryMode.bundle
                        ? 'عدد الربطات'
                        : 'عدد الأرغفة',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filledTonal(
                onPressed: () => _bumpQty(1),
                icon: const Icon(Icons.add_rounded),
                style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final q in (_entryMode == EntryMode.bundle
                  ? [1, 2, 5, 10, 15, 20]
                  : [10, 20, 25, 50, 100]))
                ActionChip(
                  label: Text('+$q',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  onPressed: () => _bumpQty(q),
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Price Override Card
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'استثناء السعر لهذه العملية فقط',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'لا يغيّر سعر العميل الأساسي المحفوظ',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: _overridePrice,
                    onChanged: (val) {
                      setState(() {
                        _overridePrice = val;
                        if (val &&
                            _selectedCustomer != null &&
                            _overridePriceCtrl.text.trim().isEmpty) {
                          _effectivePricingMode =
                              _selectedCustomer!.pricingMode;
                          _overridePriceCtrl.text =
                              _selectedCustomer!.unitPrice.toString();
                        }
                      });
                    },
                  ),
                  if (_overridePrice) ...[
                    const SizedBox(height: 6),
                    SegmentedButton<PricingMode>(
                      segments: const [
                        ButtonSegment(
                          value: PricingMode.loaf,
                          label: Text('سعر الرغيف'),
                        ),
                        ButtonSegment(
                          value: PricingMode.bundle,
                          label: Text('سعر الربطة'),
                        ),
                      ],
                      selected: {_effectivePricingMode},
                      onSelectionChanged: (s) =>
                          setState(() => _effectivePricingMode = s.first),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _overridePriceCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: _effectivePricingMode == PricingMode.loaf
                            ? 'سعر الرغيف الاستثنائي ($currency)'
                            : 'سعر الربطة الاستثنائي ($currency)',
                        prefixIcon: const Icon(Icons.edit_note_rounded),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 6),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _notesCtrl,
            decoration: const InputDecoration(
              labelText: 'ملاحظة (اختياري) - مثلاً: دفعة الصبح',
              prefixIcon: Icon(Icons.note_alt_rounded),
            ),
          ),
          const SizedBox(height: 16),

          // Live Calculation Summary
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  theme.colorScheme.primary,
                  theme.brightness == Brightness.dark
                      ? const Color(0xFFB58235)
                      : AppColors.brownDeep,
                ],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'إجمالي الأرغفة',
                      style: TextStyle(
                        color: theme.colorScheme.onPrimary
                            .withValues(alpha: 0.85),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      AppFormat.loaves(preview.totalLoaves),
                      style: TextStyle(
                        color: theme.colorScheme.onPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 20, color: Colors.white24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'إجمالي السعر',
                      style: TextStyle(
                        color: theme.colorScheme.onPrimary
                            .withValues(alpha: 0.85),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      AppFormat.money(preview.totalAmount, currency),
                      style: TextStyle(
                        color: theme.colorScheme.onPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                if (_overridePrice) ...[
                  const SizedBox(height: 6),
                  Text(
                    'تم تطبيق سعر استثنائي لهذه العملية فقط',
                    style: TextStyle(
                      color: theme.colorScheme.onPrimary.withValues(alpha: 0.9),
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save_rounded),
            label: Text(isEdit ? 'حفظ التعديل' : 'حفظ السحب'),
          ),

          // Today's existing entries for the selected customer
          if (_selectedCustomer != null && _todayEntries.isNotEmpty) ...[
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'مسحوبات العميل في ${AppFormat.shortDate(_date)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  '${AppFormat.number(dayTotalLoaves)} رغيف • ${AppFormat.money(dayTotalAmount, currency)}',
                  style: TextStyle(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ..._todayEntries.map((w) {
              final unit = w.entryMode == EntryMode.bundle ? 'ربطة' : 'رغيف';
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    title: Text(
                      '${w.quantity} $unit (${w.totalLoaves} رغيف) — ${AppFormat.money(w.totalAmount, currency)}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    subtitle: Text(
                      [
                        if (w.isPriceOverride) 'سعر استثنائي',
                        if ((w.notes ?? '').isNotEmpty) w.notes!,
                      ].join(' • '),
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_rounded, size: 20),
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => WithdrawalScreen(
                                  initialCustomer: _selectedCustomer,
                                  existing: w,
                                ),
                              ),
                            );
                            _loadCustomerDayEntries();
                          },
                        ),
                        IconButton(
                          icon: Icon(Icons.delete_outline_rounded,
                              size: 20, color: AppColors.debtColor(context)),
                          onPressed: () => _deleteEntry(w),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
