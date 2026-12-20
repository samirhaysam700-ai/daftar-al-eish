import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/app_providers.dart';
import '../services/export_service.dart';
import '../utils/formatters.dart';
import '../utils/theme.dart';
import '../widgets/common_widgets.dart';
import 'customer_form_sheet.dart';
import 'payment_screen.dart';
import 'withdrawal_screen.dart';

enum _PeriodFilter { all, today, week, month, custom }

class CustomerStatementScreen extends ConsumerStatefulWidget {
  final int customerId;

  const CustomerStatementScreen({super.key, required this.customerId});

  @override
  ConsumerState<CustomerStatementScreen> createState() =>
      _CustomerStatementScreenState();
}

class _CustomerStatementScreenState
    extends ConsumerState<CustomerStatementScreen> {
  _PeriodFilter _filter = _PeriodFilter.all;
  String? _customFrom;
  String? _customTo;
  final GlobalKey _receiptKey = GlobalKey();
  bool _sharing = false;

  ({String? from, String? to, String label}) _currentRange() {
    switch (_filter) {
      case _PeriodFilter.today:
        final t = AppFormat.todayStr();
        return (from: t, to: t, label: 'النهاردة (${AppFormat.shortDate(t)})');
      case _PeriodFilter.week:
        final r = AppFormat.weekRange();
        return (
          from: r.from,
          to: r.to,
          label:
              'الأسبوع (${AppFormat.dayMonth(r.from)} - ${AppFormat.dayMonth(r.to)})'
        );
      case _PeriodFilter.month:
        final r = AppFormat.monthRange();
        return (
          from: r.from,
          to: r.to,
          label:
              'الشهر (${AppFormat.shortMonth(DateTime.now().month)} ${DateTime.now().year})'
        );
      case _PeriodFilter.custom:
        if (_customFrom != null && _customTo != null) {
          return (
            from: _customFrom,
            to: _customTo,
            label:
                '${AppFormat.shortDate(_customFrom!)} إلى ${AppFormat.shortDate(_customTo!)}'
          );
        }
        return (from: null, to: null, label: 'الكل');
      case _PeriodFilter.all:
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
        _filter = _PeriodFilter.custom;
        _customFrom = AppFormat.toDbDate(picked.start);
        _customTo = AppFormat.toDbDate(picked.end);
      });
    }
  }

  Future<void> _showShareSheet(CustomerStatementData st, String periodLabel) async {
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
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'مشاركة كشف الحساب',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              ListTile(
                leading: const CircleAvatar(
                  child: Icon(Icons.chat_rounded),
                ),
                title: const Text('مشاركة كنص (واتساب)',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('ملخص مرتب وجاهز للإرسال فوراً'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _runShare(() => ExportService.shareStatementText(
                        st,
                        bakeryName: settings.bakeryName,
                        currency: settings.currency,
                        periodLabel: periodLabel,
                      ));
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  child: Icon(Icons.picture_as_pdf_rounded),
                ),
                title: const Text('مشاركة كملف PDF',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('كشف رسمي منسق بخط عربي واضح'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _runShare(() => ExportService.shareStatementPdf(
                        st,
                        bakeryName: settings.bakeryName,
                        currency: settings.currency,
                        periodLabel: periodLabel,
                      ));
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  child: Icon(Icons.image_rounded),
                ),
                title: const Text('مشاركة كصورة (PNG)',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('صورة ملخص أنيقة سهلة الإرسال'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _runShare(() => ExportService.shareWidgetAsImage(
                        _receiptKey,
                        fileName: 'statement_${st.customer.id}',
                        title: 'كشف حساب ${st.customer.name}',
                      ));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _runShare(Future<void> Function() task) async {
    setState(() => _sharing = true);
    try {
      await task();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّرت المشاركة: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _deleteEntry(StatementEntry entry) async {
    final ok = await showConfirmDialog(
      context,
      title: entry.isWithdrawal ? 'حذف عملية السحب' : 'حذف الدفعة',
      message: 'هل أنت متأكد من حذف هذه العملية؟ سيتم تحديث الرصيد تلقائياً.',
      confirmLabel: 'حذف',
      destructive: true,
    );
    if (!ok) return;
    final db = ref.read(dbProvider);
    if (entry.isWithdrawal && entry.withdrawal?.id != null) {
      await db.deleteWithdrawal(entry.withdrawal!.id!);
    } else if (!entry.isWithdrawal && entry.payment?.id != null) {
      await db.deletePayment(entry.payment!.id!);
    }
    ref.read(dataVersionProvider.notifier).bump();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final currency = settings.currency;
    final range = _currentRange();
    final statementAsync = ref.watch(customerStatementProvider(StatementQuery(
      customerId: widget.customerId,
      fromDate: range.from,
      toDate: range.to,
    )));
    final theme = Theme.of(context);

    return statementAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('كشف الحساب')),
        body: Center(child: Text('خطأ: $e')),
      ),
      data: (st) {
        if (st == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('كشف الحساب')),
            body: const Center(child: Text('العميل غير موجود')),
          );
        }
        final c = st.customer;
        return Scaffold(
          appBar: AppBar(
            title: Text(c.name),
            actions: [
              IconButton(
                tooltip: 'تعديل العميل',
                icon: const Icon(Icons.edit_rounded),
                onPressed: () => showCustomerFormSheet(context, existing: c),
              ),
              IconButton(
                tooltip: 'مشاركة كشف الحساب',
                icon: _sharing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.share_rounded),
                onPressed:
                    _sharing ? null : () => _showShareSheet(st, range.label),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              // Capturable summary card for Image sharing
              RepaintBoundary(
                key: _receiptKey,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.cardTheme.color ?? theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: theme.colorScheme.secondary.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  settings.bakeryName,
                                  style: TextStyle(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  c.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 18,
                                  ),
                                ),
                                if ((c.phone ?? '').isNotEmpty)
                                  Text(
                                    c.phone!,
                                    style: theme.textTheme.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                          BalanceBadge(
                            balance: st.overallBalance,
                            currency: currency,
                            large: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'التسعير: ${AppFormat.money(c.unitPrice, currency)} ${c.pricingMode.labelAr} (${c.loavesPerBundle} رغيف/ربطة) • الفترة: ${range.label}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const Divider(height: 22),
                      Row(
                        children: [
                          _MiniStat(
                            label: 'الأرغفة',
                            value: AppFormat.number(st.periodLoaves),
                          ),
                          _MiniStat(
                            label: 'السحب',
                            value: AppFormat.money(st.periodWithdrawals, currency),
                          ),
                          _MiniStat(
                            label: 'الدفعات',
                            value: AppFormat.money(st.periodPayments, currency),
                            color: AppColors.paidColor(context),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Quick action buttons for this customer
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48)),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => WithdrawalScreen(initialCustomer: c),
                        ),
                      ),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('سحب جديد'),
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
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PaymentScreen(initialCustomer: c),
                        ),
                      ),
                      icon: const Icon(Icons.payments_rounded),
                      label: const Text('تسجيل دفعة'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Period filter chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _FilterChip(
                      label: 'الكل',
                      selected: _filter == _PeriodFilter.all,
                      onTap: () => setState(() => _filter = _PeriodFilter.all),
                    ),
                    _FilterChip(
                      label: 'النهاردة',
                      selected: _filter == _PeriodFilter.today,
                      onTap: () =>
                          setState(() => _filter = _PeriodFilter.today),
                    ),
                    _FilterChip(
                      label: 'الأسبوع',
                      selected: _filter == _PeriodFilter.week,
                      onTap: () => setState(() => _filter = _PeriodFilter.week),
                    ),
                    _FilterChip(
                      label: 'الشهر',
                      selected: _filter == _PeriodFilter.month,
                      onTap: () =>
                          setState(() => _filter = _PeriodFilter.month),
                    ),
                    _FilterChip(
                      label: 'مخصص',
                      selected: _filter == _PeriodFilter.custom,
                      onTap: _pickCustomRange,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              Text(
                'سجل العمليات (${st.entries.length})',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 8),

              if (st.entries.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: Text('لا توجد عمليات في هذه الفترة'),
                    ),
                  ),
                )
              else
                ...st.entries.map((entry) {
                  if (entry.isWithdrawal) {
                    final w = entry.withdrawal!;
                    final unit = w.entryMode == EntryMode.bundle ? 'ربطة' : 'رغيف';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: theme.colorScheme.secondary
                                .withValues(alpha: 0.2),
                            child: Icon(Icons.bakery_dining_rounded,
                                color: theme.colorScheme.primary, size: 20),
                          ),
                          title: Text(
                            'سحب ${w.quantity} $unit (${w.totalLoaves} رغيف)',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                          subtitle: Text(
                            [
                              AppFormat.shortDate(w.date),
                              '${AppFormat.money(w.unitPriceSnapshot, currency)}/${w.pricingModeSnapshot == PricingMode.loaf ? 'رغيف' : 'ربطة'}',
                              if (w.isPriceOverride) 'سعر استثنائي',
                              if ((w.notes ?? '').isNotEmpty) w.notes!,
                            ].join(' • '),
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                AppFormat.money(w.totalAmount, currency),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 14),
                              ),
                              PopupMenuButton<String>(
                                onSelected: (v) {
                                  if (v == 'edit') {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => WithdrawalScreen(
                                          initialCustomer: c,
                                          existing: w,
                                        ),
                                      ),
                                    );
                                  } else if (v == 'delete') {
                                    _deleteEntry(entry);
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'edit',
                                    child: Text('تعديل'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text(
                                      'حذف',
                                      style: TextStyle(
                                          color: AppColors.debtColor(context)),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  } else {
                    final pay = entry.payment!;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: AppColors.paidColor(context)
                                .withValues(alpha: 0.14),
                            child: Icon(Icons.payments_rounded,
                                color: AppColors.paidColor(context), size: 20),
                          ),
                          title: const Text(
                            'دفعة مسددة',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                          subtitle: Text(
                            [
                              AppFormat.shortDate(pay.date),
                              if ((pay.notes ?? '').isNotEmpty) pay.notes!,
                            ].join(' • '),
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '-${AppFormat.money(pay.amount, currency)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  color: AppColors.paidColor(context),
                                ),
                              ),
                              PopupMenuButton<String>(
                                onSelected: (v) {
                                  if (v == 'edit') {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => PaymentScreen(
                                          initialCustomer: c,
                                          existing: pay,
                                        ),
                                      ),
                                    );
                                  } else if (v == 'delete') {
                                    _deleteEntry(entry);
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'edit',
                                    child: Text('تعديل'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text(
                                      'حذف',
                                      style: TextStyle(
                                          color: AppColors.debtColor(context)),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }
                }),
            ],
          ),
        );
      },
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const _MiniStat({
    required this.label,
    required this.value,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }
}
