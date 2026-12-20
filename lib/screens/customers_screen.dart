import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/app_providers.dart';
import '../services/whatsapp_service.dart';
import '../utils/formatters.dart';
import '../utils/theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/receipt_card.dart';
import 'customer_form_sheet.dart';
import 'customer_statement_screen.dart';
import 'payment_screen.dart';
import 'withdrawal_screen.dart';

enum _CustomerSort { name, debt }

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  _CustomerSort _sort = _CustomerSort.debt;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendQuickWhatsAppReceipt(CustomerWithBalance item) async {
    final c = item.customer;
    String? phone = (c.phone ?? '').trim();
    if (phone.isEmpty) {
      final entered = await promptPhoneForWhatsApp(
        context,
        title: 'إضافة رقم واتساب لـ ${c.name}',
      );
      if (entered == null || entered.trim().isEmpty) return;
      phone = entered.trim();
      await ref.read(dbProvider).updateCustomer(c.copyWith(phone: phone));
      ref.read(dataVersionProvider.notifier).bump();
    }
    final st = await ref.read(dbProvider).getCustomerStatement(c.id!);
    if (st == null || !mounted) return;
    final settings = ref.read(settingsProvider);
    final msg = WhatsAppService.buildCustomerReceipt(
      st: st,
      bakeryName: settings.bakeryName,
      currency: settings.currency,
      periodLabel: 'كل الفترات',
    );
    try {
      await WhatsAppService.openChat(phone: phone, message: msg);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر فتح واتساب: $e')),
        );
      }
    }
  }

  Future<void> _deleteCustomer(CustomerWithBalance item) async {
    final ok = await showConfirmDialog(
      context,
      title: 'حذف العميل',
      message:
          'سيتم حذف «${item.customer.name}» مع كل عمليات السحب والدفعات الخاصة به نهائياً. هل أنت متأكد؟',
      confirmLabel: 'حذف نهائي',
      destructive: true,
    );
    if (!ok || item.customer.id == null) return;
    await ref.read(dbProvider).deleteCustomer(item.customer.id!);
    ref.read(dataVersionProvider.notifier).bump();
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(settingsProvider).currency;
    final customersAsync = ref.watch(customersProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('العملاء'),
        actions: [
          PopupMenuButton<_CustomerSort>(
            tooltip: 'ترتيب',
            icon: const Icon(Icons.sort_rounded),
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _CustomerSort.debt,
                child: Text('ترتيب: أكبر مديونية'),
              ),
              PopupMenuItem(
                value: _CustomerSort.name,
                child: Text('ترتيب: بالاسم'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showCustomerFormSheet(context),
        icon: const Icon(Icons.person_add_rounded),
        label: const Text('عميل جديد',
            style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'بحث باسم العميل أو رقم التليفون...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {});
                        },
                      ),
              ),
            ),
          ),
          Expanded(
            child: customersAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('خطأ: $e')),
              data: (all) {
                if (all.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.people_outline_rounded,
                    title: 'لا يوجد عملاء بعد',
                    message:
                        'أضف عملاءك ولكل عميل سعره الخاص وعدد الأرغفة في الربطة.',
                    action: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          minimumSize: const Size(180, 48)),
                      onPressed: () => showCustomerFormSheet(context),
                      icon: const Icon(Icons.person_add_rounded),
                      label: const Text('إضافة أول عميل'),
                    ),
                  );
                }

                final q = _searchCtrl.text.trim().toLowerCase();
                final filtered = all.where((item) {
                  if (q.isEmpty) return true;
                  return item.customer.name.toLowerCase().contains(q) ||
                      (item.customer.phone ?? '').contains(q);
                }).toList();

                if (_sort == _CustomerSort.debt) {
                  filtered.sort((a, b) => b.balance.compareTo(a.balance));
                } else {
                  filtered.sort(
                      (a, b) => a.customer.name.compareTo(b.customer.name));
                }

                if (filtered.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.search_off_rounded,
                    title: 'لا توجد نتائج',
                    message: 'جرّب البحث باسم آخر.',
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final item = filtered[idx];
                    final c = item.customer;
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CustomerStatementScreen(
                              customerId: c.id!,
                            ),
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
                                    backgroundColor: theme.colorScheme.secondary
                                        .withValues(alpha: 0.22),
                                    child: Text(
                                      c.name.isEmpty ? '؟' : c.name.characters.first,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: theme.colorScheme.primary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          c.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 16,
                                          ),
                                        ),
                                        Text(
                                          '${AppFormat.money(c.unitPrice, currency)} ${c.pricingMode.labelAr} • ${c.loavesPerBundle} رغيف/ربطة',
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
                                    onSelected: (action) {
                                      if (action == 'edit') {
                                        showCustomerFormSheet(context,
                                            existing: c);
                                      } else if (action == 'delete') {
                                        _deleteCustomer(item);
                                      }
                                    },
                                    itemBuilder: (_) => [
                                      const PopupMenuItem(
                                        value: 'edit',
                                        child: Text('تعديل البيانات والتسعير'),
                                      ),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text(
                                          'حذف العميل',
                                          style: TextStyle(
                                            color:
                                                AppColors.debtColor(context),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  BalanceBadge(
                                    balance: item.balance,
                                    currency: currency,
                                    large: true,
                                  ),
                                  Row(
                                    children: [
                                      IconButton.filledTonal(
                                        tooltip: 'إرسال الإيصال على واتساب',
                                        onPressed: () =>
                                            _sendQuickWhatsAppReceipt(item),
                                        icon: const Icon(
                                          Icons.chat_rounded,
                                          size: 19,
                                          color: Color(0xFF1B8A4E),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      IconButton.filledTonal(
                                        tooltip: 'تسجيل سحب',
                                        onPressed: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => WithdrawalScreen(
                                                initialCustomer: c),
                                          ),
                                        ),
                                        icon: const Icon(
                                            Icons.bakery_dining_rounded,
                                            size: 20),
                                      ),
                                      const SizedBox(width: 6),
                                      IconButton.filledTonal(
                                        tooltip: 'تسجيل دفعة',
                                        onPressed: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => PaymentScreen(
                                                initialCustomer: c),
                                          ),
                                        ),
                                        icon: Icon(Icons.payments_rounded,
                                            size: 20,
                                            color:
                                                AppColors.paidColor(context)),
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
      ),
    );
  }
}
