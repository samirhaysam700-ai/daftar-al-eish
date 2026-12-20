import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/app_providers.dart';
import '../services/export_service.dart';
import '../services/whatsapp_service.dart';
import '../utils/formatters.dart';
import '../utils/theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/receipt_card.dart';
import 'suppliers_sheets.dart';

enum _SupPeriodFilter { all, today, week, month, custom }

class SupplierStatementScreen extends ConsumerStatefulWidget {
  final int supplierId;

  const SupplierStatementScreen({super.key, required this.supplierId});

  @override
  ConsumerState<SupplierStatementScreen> createState() =>
      _SupplierStatementScreenState();
}

class _SupplierStatementScreenState
    extends ConsumerState<SupplierStatementScreen> {
  _SupPeriodFilter _filter = _SupPeriodFilter.all;
  String? _customFrom;
  String? _customTo;
  bool _sharing = false;

  ({String? from, String? to, String label}) _currentRange() {
    switch (_filter) {
      case _SupPeriodFilter.today:
        final t = AppFormat.todayStr();
        return (from: t, to: t, label: 'النهاردة (${AppFormat.shortDate(t)})');
      case _SupPeriodFilter.week:
        final r = AppFormat.weekRange();
        return (
          from: r.from,
          to: r.to,
          label: 'الأسبوع (${AppFormat.dayMonth(r.from)} - ${AppFormat.dayMonth(r.to)})'
        );
      case _SupPeriodFilter.month:
        final r = AppFormat.monthRange();
        return (
          from: r.from,
          to: r.to,
          label: 'الشهر (${AppFormat.shortMonth(DateTime.now().month)})'
        );
      case _SupPeriodFilter.custom:
        if (_customFrom != null && _customTo != null) {
          return (
            from: _customFrom,
            to: _customTo,
            label:
                '${AppFormat.shortDate(_customFrom!)} - ${AppFormat.shortDate(_customTo!)}'
          );
        }
        return (from: null, to: null, label: 'كل الفترات');
      case _SupPeriodFilter.all:
        return (from: null, to: null, label: 'كل الفترات');
    }
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      initialDateRange: DateTimeRange(
        start: now.subtract(const Duration(days: 7)),
        end: now,
      ),
      locale: const Locale('ar'),
    );
    if (picked != null) {
      setState(() {
        _filter = _SupPeriodFilter.custom;
        _customFrom = AppFormat.toDbDate(picked.start);
        _customTo = AppFormat.toDbDate(picked.end);
      });
    }
  }

  Future<void> _sendToSupplierWhatsApp(
    SupplierStatementData st,
    String label,
  ) async {
    final s = st.supplier;
    String? phone = (s.phone ?? '').trim();
    if (phone.isEmpty) {
      final entered = await promptPhoneForWhatsApp(
        context,
        title: 'إضافة رقم واتساب لـ ${s.name}',
      );
      if (entered == null || entered.trim().isEmpty) return;
      phone = entered.trim();
      await ref.read(dbProvider).updateSupplier(s.copyWith(phone: phone));
      ref.read(dataVersionProvider.notifier).bump();
    }
    final settings = ref.read(settingsProvider);
    final msg = WhatsAppService.buildSupplierReceipt(
      st: st,
      bakeryName: settings.bakeryName,
      currency: settings.currency,
      periodLabel: label,
    );
    setState(() => _sharing = true);
    try {
      await WhatsAppService.openChat(phone: phone, message: msg);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر فتح واتساب: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _shareSheet(SupplierStatementData st, String label) async {
    final settings = ref.read(settingsProvider);
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'مشاركة إيصال الحساب',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFF1B8A4E),
                  foregroundColor: Colors.white,
                  child: Icon(Icons.chat_rounded),
                ),
                title: const Text('إرسال الإيصال لواتساب المورد (مباشرة)',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  (st.supplier.phone ?? '').isNotEmpty
                      ? 'يفتح محادثة ${st.supplier.phone}'
                      : 'سيُطلب منك إدخال أو اختيار الرقم',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _sendToSupplierWhatsApp(st, label);
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                    child: Icon(Icons.picture_as_pdf_rounded)),
                title: const Text('مشاركة كملف PDF',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                onTap: () async {
                  Navigator.pop(ctx);
                  setState(() => _sharing = true);
                  try {
                    await ExportService.shareSupplierStatementPdf(
                      st,
                      bakeryName: settings.bakeryName,
                      currency: settings.currency,
                      periodLabel: label,
                    );
                  } finally {
                    if (mounted) setState(() => _sharing = false);
                  }
                },
              ),
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.share_rounded)),
                title: const Text('مشاركة عبر تطبيق آخر',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                onTap: () async {
                  Navigator.pop(ctx);
                  setState(() => _sharing = true);
                  try {
                    await ExportService.shareSupplierStatementText(
                      st,
                      bakeryName: settings.bakeryName,
                      currency: settings.currency,
                      periodLabel: label,
                    );
                  } finally {
                    if (mounted) setState(() => _sharing = false);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteTx(SupplierTransaction tx) async {
    final ok = await showConfirmDialog(
      context,
      title: 'حذف الحركة',
      message: tx.linkedExpense && tx.type == SupplierTxType.purchase
          ? 'سيتم حذف الحركة والمصروف المرتبط بها تلقائياً. متأكد؟'
          : 'هل أنت متأكد من حذف هذه الحركة؟',
      confirmLabel: 'حذف',
      destructive: true,
    );
    if (!ok || tx.id == null) return;
    await ref.read(dbProvider).deleteSupplierTransaction(tx.id!);
    ref.read(dataVersionProvider.notifier).bump();
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(settingsProvider).currency;
    final range = _currentRange();
    final stAsync = ref.watch(supplierStatementProvider(SupplierStatementQuery(
      supplierId: widget.supplierId,
      fromDate: range.from,
      toDate: range.to,
    )));
    final theme = Theme.of(context);

    return stAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('كشف الحساب')),
        body: Center(child: Text('خطأ: $e')),
      ),
      data: (st) {
        if (st == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('كشف الحساب')),
            body: const Center(child: Text('الحساب غير موجود')),
          );
        }
        final s = st.supplier;
        final balColor = st.overallBalance > 0.005
            ? AppColors.debtColor(context)
            : st.overallBalance < -0.005
                ? AppColors.creditColor(context)
                : AppColors.paidColor(context);

        return Scaffold(
          appBar: AppBar(
            title: Text(s.name),
            actions: [
              IconButton(
                tooltip: 'إرسال الإيصال على واتساب',
                icon: const Icon(Icons.chat_rounded, color: Color(0xFF1B8A4E)),
                onPressed: _sharing
                    ? null
                    : () => _sendToSupplierWhatsApp(st, range.label),
              ),
              IconButton(
                tooltip: 'تعديل الحساب',
                icon: const Icon(Icons.edit_rounded),
                onPressed: () => showSupplierFormSheet(context, existing: s),
              ),
              IconButton(
                tooltip: 'مشاركة',
                icon: _sharing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.share_rounded),
                onPressed: _sharing ? null : () => _shareSheet(st, range.label),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor:
                                AppColors.expense.withValues(alpha: 0.14),
                            child: Icon(
                              supplierCategoryIcon(s.category),
                              color: AppColors.expense,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.name,
                                  style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  [
                                    s.category,
                                    if ((s.phone ?? '').isNotEmpty) s.phone!,
                                  ].join(' • '),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: balColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border:
                              Border.all(color: balColor.withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          AppFormat.supplierBalanceText(
                              st.overallBalance, currency),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: balColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                      ),
                      const Divider(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                Text('إجمالي التوريد (${range.label})',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall),
                                const SizedBox(height: 2),
                                Text(
                                  AppFormat.money(st.periodPurchases, currency),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                Text('إجمالي المدفوع',
                                    style: theme.textTheme.bodySmall),
                                const SizedBox(height: 2),
                                Text(
                                  AppFormat.money(st.periodPayments, currency),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    color: AppColors.paidColor(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48)),
                      onPressed: () => showSupplierTxSheet(
                        context,
                        supplier: s,
                        initialType: SupplierTxType.purchase,
                        currentBalance: st.overallBalance,
                      ),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('توريد / حساب'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: AppColors.paidColor(context),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => showSupplierTxSheet(
                        context,
                        supplier: s,
                        initialType: SupplierTxType.payment,
                        currentBalance: st.overallBalance,
                      ),
                      icon: const Icon(Icons.payments_rounded),
                      label: const Text('تسجيل دفعة'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in const [
                      (_SupPeriodFilter.all, 'الكل'),
                      (_SupPeriodFilter.today, 'النهاردة'),
                      (_SupPeriodFilter.week, 'الأسبوع'),
                      (_SupPeriodFilter.month, 'الشهر'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: Text(entry.$2,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          selected: _filter == entry.$1,
                          onSelected: (_) =>
                              setState(() => _filter = entry.$1),
                        ),
                      ),
                    ChoiceChip(
                      label: const Text('مخصص',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      selected: _filter == _SupPeriodFilter.custom,
                      onSelected: (_) => _pickCustomRange(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'سجل الحركات (${st.transactions.length})',
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 8),
              if (st.transactions.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('لا توجد حركات في هذه الفترة')),
                  ),
                )
              else
                ...st.transactions.map((t) {
                  final isPurchase = t.type == SupplierTxType.purchase;
                  final qtyText = (isPurchase &&
                          t.quantity != null &&
                          t.quantity! > 0)
                      ? '${t.quantity! % 1 == 0 ? t.quantity!.toInt() : t.quantity} ${t.unit ?? ''}'
                          .trim()
                      : null;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: (isPurchase
                                  ? AppColors.expense
                                  : AppColors.paidColor(context))
                              .withValues(alpha: 0.14),
                          child: Icon(
                            isPurchase
                                ? Icons.add_shopping_cart_rounded
                                : Icons.payments_rounded,
                            size: 20,
                            color: isPurchase
                                ? AppColors.expense
                                : AppColors.paidColor(context),
                          ),
                        ),
                        title: Text(
                          qtyText != null
                              ? '${t.type.labelAr} ($qtyText)'
                              : t.type.labelAr,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        subtitle: Text(
                          [
                            AppFormat.shortDate(t.date),
                            if (isPurchase && t.linkedExpense) 'مضاف للمصاريف',
                            if ((t.notes ?? '').isNotEmpty) t.notes!,
                          ].join(' • '),
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              isPurchase
                                  ? AppFormat.money(t.amount, currency)
                                  : '-${AppFormat.money(t.amount, currency)}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: isPurchase
                                    ? null
                                    : AppColors.paidColor(context),
                              ),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (v) {
                                if (v == 'edit') {
                                  showSupplierTxSheet(
                                    context,
                                    supplier: s,
                                    initialType: t.type,
                                    existing: t,
                                    currentBalance: st.overallBalance,
                                  );
                                } else if (v == 'delete') {
                                  _deleteTx(t);
                                }
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                    value: 'edit', child: Text('تعديل')),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('حذف',
                                      style: TextStyle(
                                          color: AppColors.debtColor(context))),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}
