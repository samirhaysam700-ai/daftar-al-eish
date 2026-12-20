import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/app_providers.dart';
import '../utils/formatters.dart';
import '../utils/theme.dart';
import '../widgets/common_widgets.dart';

class PaymentScreen extends ConsumerStatefulWidget {
  final Customer? initialCustomer;
  final PaymentRecord? existing;

  const PaymentScreen({
    super.key,
    this.initialCustomer,
    this.existing,
  });

  @override
  ConsumerState<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends ConsumerState<PaymentScreen> {
  Customer? _selectedCustomer;
  double _currentBalance = 0;
  late String _date;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _notesCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _date = ex?.date ?? AppFormat.todayStr();
    _amountCtrl = TextEditingController(
      text: ex != null ? ex.amount.toString() : '',
    );
    _notesCtrl = TextEditingController(text: ex?.notes ?? '');

    if (widget.initialCustomer != null) {
      _selectedCustomer = widget.initialCustomer;
      _refreshBalance();
    } else if (ex != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final c = await ref.read(dbProvider).getCustomerById(ex.customerId);
        if (c != null && mounted) {
          setState(() => _selectedCustomer = c);
          _refreshBalance();
        }
      });
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshBalance() async {
    final c = _selectedCustomer;
    if (c?.id == null) return;
    final bal = await ref.read(dbProvider).getCustomerBalance(c!.id!);
    if (mounted) {
      setState(() => _currentBalance = bal);
    }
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
    final amount =
        double.tryParse(_amountCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل مبلغاً صحيحاً أكبر من صفر')),
      );
      return;
    }

    setState(() => _saving = true);
    final payment = PaymentRecord(
      id: widget.existing?.id,
      customerId: c.id!,
      amount: roundMoney(amount),
      date: _date,
      createdAt: widget.existing?.createdAt ?? DateTime.now().toIso8601String(),
      notes: _notesCtrl.text.trim(),
    );

    final db = ref.read(dbProvider);
    if (widget.existing == null) {
      await db.insertPayment(payment);
    } else {
      await db.updatePayment(payment);
    }
    ref.read(dataVersionProvider.notifier).bump();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.existing == null
                ? 'تم تسجيل الدفعة بنجاح'
                : 'تم تعديل الدفعة بنجاح',
          ),
        ),
      );
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(settingsProvider).currency;
    final customersAsync = ref.watch(customersProvider);
    final isEdit = widget.existing != null;
    final entered =
        double.tryParse(_amountCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    final oldAmount = widget.existing?.amount ?? 0;
    final projectedBalance = roundMoney(_currentBalance + oldAmount - entered);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? 'تعديل دفعة' : 'تسجيل دفعة جديدة'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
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
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('أضف عميلاً أولاً من شاشة العملاء')),
                            );
                            return;
                          }
                          final picked = await showCustomerPickerSheet(
                            context,
                            customers,
                            currency,
                            selectedId: _selectedCustomer?.id,
                          );
                          if (picked != null && mounted) {
                            setState(() => _selectedCustomer = picked);
                            _refreshBalance();
                          }
                        },
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.paidColor(context)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.person_rounded,
                            color: AppColors.paidColor(context),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _selectedCustomer == null
                              ? const Text(
                                  'اضغط لاختيار العميل',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16),
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _selectedCustomer!.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 16),
                                    ),
                                    const SizedBox(height: 4),
                                    BalanceBadge(
                                      balance: _currentBalance,
                                      currency: currency,
                                    ),
                                  ],
                                ),
                        ),
                        if (!isEdit) const Icon(Icons.chevron_left_rounded),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 14),

          TextField(
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            decoration: InputDecoration(
              labelText: 'المبلغ المدفوع ($currency)',
              prefixIcon: const Icon(Icons.payments_rounded),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (_selectedCustomer != null && _currentBalance > 0.005) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: ActionChip(
                avatar: const Icon(Icons.done_all_rounded, size: 18),
                label: Text(
                  'سداد كامل المديونية (${AppFormat.money(_currentBalance, currency)})',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                onPressed: () {
                  setState(() {
                    _amountCtrl.text =
                        (_currentBalance + oldAmount).toStringAsFixed(2);
                  });
                },
              ),
            ),
          ],
          const SizedBox(height: 12),

          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: Icon(Icons.calendar_today_rounded,
                  color: theme.colorScheme.primary),
              title: const Text('تاريخ الدفعة',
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
          const SizedBox(height: 12),

          TextField(
            controller: _notesCtrl,
            decoration: const InputDecoration(
              labelText: 'ملاحظة (اختياري) - مثلاً: نقدي / تحويل',
              prefixIcon: Icon(Icons.note_alt_rounded),
            ),
          ),
          const SizedBox(height: 16),

          if (_selectedCustomer != null && entered > 0)
            Card(
              color: (projectedBalance > 0.005
                      ? AppColors.debtColor(context)
                      : projectedBalance < -0.005
                          ? AppColors.creditColor(context)
                          : AppColors.paidColor(context))
                  .withValues(alpha: 0.10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('الرصيد بعد تسجيل الدفعة:',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Text(
                      AppFormat.balanceText(projectedBalance, currency),
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: projectedBalance > 0.005
                            ? AppColors.debtColor(context)
                            : projectedBalance < -0.005
                                ? AppColors.creditColor(context)
                                : AppColors.paidColor(context),
                      ),
                    ),
                    if (projectedBalance < -0.005)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text(
                          'المبلغ أكبر من المديونية وسيُحفظ كرصيد دائن للعميل.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),

          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.paidColor(context),
              foregroundColor: Colors.white,
            ),
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.check_circle_rounded),
            label: Text(isEdit ? 'حفظ تعديل الدفعة' : 'تسجيل الدفعة'),
          ),
        ],
      ),
    );
  }
}
