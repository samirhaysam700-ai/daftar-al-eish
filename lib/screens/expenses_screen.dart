import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/app_providers.dart';
import '../utils/formatters.dart';
import '../utils/theme.dart';
import '../widgets/common_widgets.dart';
import 'supplier_statement_screen.dart';
import 'suppliers_sheets.dart';

class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  int _tab = 0; // 0 = المصاريف, 1 = حسابات الموردين والمناديب
  String _selectedCategory = 'الكل';
  String _selectedSupplierCat = 'الكل';
  final TextEditingController _supSearchCtrl = TextEditingController();

  @override
  void dispose() {
    _supSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openExpenseForm({ExpenseRecord? existing}) async {
    final currency = ref.read(settingsProvider).currency;
    String category = existing?.category ?? ExpenseCategories.all.first;
    String date = existing?.date ?? AppFormat.todayStr();
    final amountCtrl = TextEditingController(
      text: existing != null ? existing.amount.toString() : '',
    );
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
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
                    existing == null ? 'تسجيل مصروف سريع' : 'تعديل المصروف',
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  if (existing?.supplierTxId != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'مرتبط بحساب مورد (${existing?.supplierName ?? ''}) — يُفضّل التعديل من كشف حساب المورد.',
                        style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                              color: AppColors.expense,
                            ),
                      ),
                    ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ExpenseCategories.all.map((cat) {
                      return ChoiceChip(
                        avatar: Icon(supplierCategoryIcon(cat), size: 17),
                        label: Text(cat,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        selected: category == cat,
                        onSelected: (_) => setModalState(() => category = cat),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w800),
                    decoration: InputDecoration(
                      labelText: 'المبلغ ($currency)',
                      prefixIcon: const Icon(Icons.payments_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      leading: const Icon(Icons.calendar_today_rounded),
                      title: const Text('التاريخ',
                          style: TextStyle(fontSize: 13)),
                      subtitle: Text(
                        AppFormat.friendlyDate(date),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: AppFormat.parseDbDate(date),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                          locale: const Locale('ar'),
                        );
                        if (picked != null) {
                          setModalState(() => date = AppFormat.toDbDate(picked));
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظة (اختياري)',
                      prefixIcon: Icon(Icons.note_alt_rounded),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: () async {
                      final amount = double.tryParse(
                              amountCtrl.text.trim().replaceAll(',', '.')) ??
                          0;
                      if (amount <= 0) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                              content: Text('أدخل مبلغاً صحيحاً أكبر من صفر')),
                        );
                        return;
                      }
                      final rec = ExpenseRecord(
                        id: existing?.id,
                        category: category,
                        amount: roundMoney(amount),
                        date: date,
                        createdAt: existing?.createdAt ??
                            DateTime.now().toIso8601String(),
                        notes: notesCtrl.text.trim(),
                        supplierId: existing?.supplierId,
                        supplierTxId: existing?.supplierTxId,
                      );
                      final db = ref.read(dbProvider);
                      if (existing == null) {
                        await db.insertExpense(rec);
                      } else {
                        await db.updateExpense(rec);
                      }
                      ref.read(dataVersionProvider.notifier).bump();
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.save_rounded),
                    label: Text(existing == null ? 'حفظ المصروف' : 'حفظ التعديل'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _deleteExpense(ExpenseRecord e) async {
    final ok = await showConfirmDialog(
      context,
      title: 'حذف المصروف',
      message: e.supplierTxId != null
          ? 'هذا المصروف مرتبط بحركة مورد. سيتم حذف الحركة المرتبطة أيضاً للحفاظ على دقة الحساب.'
          : 'هل أنت متأكد من حذف هذا المصروف؟',
      confirmLabel: 'حذف',
      destructive: true,
    );
    if (!ok || e.id == null) return;
    final db = ref.read(dbProvider);
    if (e.supplierTxId != null) {
      await db.deleteSupplierTransaction(e.supplierTxId!);
    } else {
      await db.deleteExpense(e.id!);
    }
    ref.read(dataVersionProvider.notifier).bump();
  }

  Future<void> _deleteSupplier(SupplierWithBalance item) async {
    final ok = await showConfirmDialog(
      context,
      title: 'حذف حساب المورد / المندوب',
      message:
          'سيتم حذف «${item.supplier.name}» مع كل حركاته والمصاريف المرتبطة به نهائياً. متأكد؟',
      confirmLabel: 'حذف نهائي',
      destructive: true,
    );
    if (!ok || item.supplier.id == null) return;
    await ref.read(dbProvider).deleteSupplier(item.supplier.id!);
    ref.read(dataVersionProvider.notifier).bump();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المصاريف وحسابات الموردين'),
      ),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              onPressed: () => _openExpenseForm(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('مصروف جديد',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            )
          : FloatingActionButton.extended(
              onPressed: () => showSupplierFormSheet(context),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('حساب مورد/مندوب',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(
                  value: 0,
                  label: Text('المصاريف'),
                  icon: Icon(Icons.receipt_long_rounded),
                ),
                ButtonSegment(
                  value: 1,
                  label: Text('حسابات المناديب'),
                  icon: Icon(Icons.local_shipping_rounded),
                ),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
          ),
          Expanded(
            child: _tab == 0 ? _buildExpensesView() : _buildSuppliersView(),
          ),
        ],
      ),
    );
  }

  Widget _buildExpensesView() {
    final currency = ref.watch(settingsProvider).currency;
    final summaryAsync = ref.watch(expensesSummaryProvider);
    final listAsync = ref.watch(expensesProvider(_selectedCategory));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: summaryAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text('خطأ: $e'),
            data: (sum) => Row(
              children: [
                Expanded(
                  child: StatCard(
                    label: 'مصاريف النهاردة',
                    value: AppFormat.money(sum.today, currency),
                    icon: Icons.today_rounded,
                    accent: AppColors.expense,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatCard(
                    label: 'مصاريف الشهر',
                    value: AppFormat.money(sum.month, currency),
                    icon: Icons.calendar_month_rounded,
                    accent: AppColors.debtColor(context),
                  ),
                ),
              ],
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: ['الكل', ...ExpenseCategories.all].map((cat) {
              return Padding(
                padding: const EdgeInsets.only(left: 8),
                child: ChoiceChip(
                  label: Text(cat,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  selected: _selectedCategory == cat,
                  onSelected: (_) => setState(() => _selectedCategory = cat),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: listAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('خطأ: $e')),
            data: (items) {
              if (items.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.receipt_long_outlined,
                  title: 'لا توجد مصاريف مسجلة',
                  message:
                      'سجّل مصاريف الدقيق والغاز والوقود والعمال، أو افتح تبويب «حسابات المناديب» لتتبع حساب كل مورد.',
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, idx) {
                  final e = items[idx];
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor:
                            AppColors.expense.withValues(alpha: 0.14),
                        child: Icon(supplierCategoryIcon(e.category),
                            color: AppColors.expense, size: 20),
                      ),
                      title: Text(
                        e.category,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        [
                          AppFormat.shortDate(e.date),
                          if ((e.supplierName ?? '').isNotEmpty)
                            'مورد: ${e.supplierName}',
                          if ((e.notes ?? '').isNotEmpty) e.notes!,
                        ].join(' • '),
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            AppFormat.money(e.amount, currency),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.debtColor(context),
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (v) {
                              if (v == 'edit') {
                                _openExpenseForm(existing: e);
                              } else if (v == 'delete') {
                                _deleteExpense(e);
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
                      onTap: e.supplierId != null
                          ? () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => SupplierStatementScreen(
                                    supplierId: e.supplierId!,
                                  ),
                                ),
                              )
                          : null,
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSuppliersView() {
    final currency = ref.watch(settingsProvider).currency;
    final totalOwedAsync = ref.watch(totalSuppliersOwedProvider);
    final suppliersAsync = ref.watch(suppliersProvider(_selectedSupplierCat));
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: totalOwedAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text('خطأ: $e'),
            data: (owed) => StatCard(
              label: 'إجمالي المتبقي للموردين والمناديب',
              value: AppFormat.money(owed, currency),
              subtitle: 'حسابات الغاز والدقيق والمواد الخام وغيرها',
              icon: Icons.account_balance_rounded,
              accent: owed > 0.005
                  ? AppColors.debtColor(context)
                  : AppColors.paidColor(context),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _supSearchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'ابحث باسم مندوب الغاز، مطحن الدقيق...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _supSearchCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        _supSearchCtrl.clear();
                        setState(() {});
                      },
                    ),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: ['الكل', ...ExpenseCategories.all].map((cat) {
              return Padding(
                padding: const EdgeInsets.only(left: 8),
                child: ChoiceChip(
                  label: Text(cat,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  selected: _selectedSupplierCat == cat,
                  onSelected: (_) => setState(() => _selectedSupplierCat = cat),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: suppliersAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('خطأ: $e')),
            data: (all) {
              final q = _supSearchCtrl.text.trim().toLowerCase();
              final items = all.where((s) {
                if (q.isEmpty) return true;
                return s.supplier.name.toLowerCase().contains(q) ||
                    s.supplier.category.toLowerCase().contains(q) ||
                    (s.supplier.phone ?? '').contains(q);
              }).toList()
                ..sort((a, b) => b.balance.compareTo(a.balance));

              if (items.isEmpty) {
                return EmptyStateView(
                  icon: Icons.local_shipping_outlined,
                  title: 'لا توجد حسابات موردين أو مناديب',
                  message:
                      'أضف حساب مندوب الغاز أو الدقيق أو أي مورد لمتابعة التوريد والدفعات والرصيد المتبقي.',
                  action: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(200, 48)),
                    onPressed: () => showSupplierFormSheet(context),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('إضافة أول حساب'),
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, idx) {
                  final item = items[idx];
                  final s = item.supplier;
                  final balColor = item.weOwe
                      ? AppColors.debtColor(context)
                      : item.hasCredit
                          ? AppColors.creditColor(context)
                          : AppColors.paidColor(context);

                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              SupplierStatementScreen(supplierId: s.id!),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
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
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 16),
                                      ),
                                      Text(
                                        [
                                          s.category,
                                          if ((s.phone ?? '').isNotEmpty)
                                            s.phone!,
                                        ].join(' • '),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  onSelected: (v) {
                                    if (v == 'edit') {
                                      showSupplierFormSheet(context,
                                          existing: s);
                                    } else if (v == 'delete') {
                                      _deleteSupplier(item);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(
                                      value: 'edit',
                                      child: Text('تعديل البيانات'),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('حذف الحساب',
                                          style: TextStyle(
                                              color: AppColors.debtColor(
                                                  context))),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: balColor.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                        color:
                                            balColor.withValues(alpha: 0.32)),
                                  ),
                                  child: Text(
                                    AppFormat.supplierBalanceText(
                                        item.balance, currency),
                                    style: TextStyle(
                                      color: balColor,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                Row(
                                  children: [
                                    IconButton.filledTonal(
                                      tooltip: 'توريد / حساب جديد',
                                      onPressed: () => showSupplierTxSheet(
                                        context,
                                        supplier: s,
                                        initialType: SupplierTxType.purchase,
                                        currentBalance: item.balance,
                                      ),
                                      icon: const Icon(
                                          Icons.add_shopping_cart_rounded,
                                          size: 20),
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton.filledTonal(
                                      tooltip: 'تسجيل دفعة له',
                                      onPressed: () => showSupplierTxSheet(
                                        context,
                                        supplier: s,
                                        initialType: SupplierTxType.payment,
                                        currentBalance: item.balance,
                                      ),
                                      icon: Icon(Icons.payments_rounded,
                                          size: 20,
                                          color: AppColors.paidColor(context)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
