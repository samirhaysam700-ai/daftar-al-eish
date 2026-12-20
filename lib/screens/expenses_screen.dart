import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/app_providers.dart';
import '../utils/formatters.dart';
import '../utils/theme.dart';
import '../widgets/common_widgets.dart';

class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  String _selectedCategory = 'الكل';

  IconData _iconForCategory(String cat) {
    switch (cat) {
      case 'دقيق':
        return Icons.grain_rounded;
      case 'وقود':
        return Icons.local_fire_department_rounded;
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

  Future<void> _openForm({ExpenseRecord? existing}) async {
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
                    existing == null ? 'تسجيل مصروف جديد' : 'تعديل المصروف',
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ExpenseCategories.all.map((cat) {
                      return ChoiceChip(
                        avatar: Icon(_iconForCategory(cat), size: 17),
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
      message: 'هل أنت متأكد من حذف هذا المصروف؟',
      confirmLabel: 'حذف',
      destructive: true,
    );
    if (!ok || e.id == null) return;
    await ref.read(dbProvider).deleteExpense(e.id!);
    ref.read(dataVersionProvider.notifier).bump();
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(settingsProvider).currency;
    final summaryAsync = ref.watch(expensesSummaryProvider);
    final listAsync = ref.watch(expensesProvider(_selectedCategory));

    return Scaffold(
      appBar: AppBar(title: const Text('المصاريف')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('مصروف جديد',
            style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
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
                    message: 'سجّل مصاريف الدقيق والوقود والعمال لحساب صافي الربح.',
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
                          child: Icon(_iconForCategory(e.category),
                              color: AppColors.expense, size: 20),
                        ),
                        title: Text(
                          e.category,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          [
                            AppFormat.shortDate(e.date),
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
                                  _openForm(existing: e);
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
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
