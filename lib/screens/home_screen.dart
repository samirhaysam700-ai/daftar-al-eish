import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../utils/formatters.dart';
import '../utils/theme.dart';
import '../widgets/common_widgets.dart';
import 'customer_statement_screen.dart';
import 'notes_screen.dart';
import 'payment_screen.dart';
import 'settings_screen.dart';
import 'withdrawal_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final dashboardAsync = ref.watch(todayDashboardProvider);
    final suppliersOwed = ref.watch(totalSuppliersOwedProvider).value ?? 0;
    final theme = Theme.of(context);
    final currency = settings.currency;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(settings.bakeryName),
            Text(
              AppFormat.friendlyDate(AppFormat.todayStr()),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'النوتة والملاحظات',
            icon: const Icon(Icons.sticky_note_2_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NotesScreen()),
            ),
          ),
          IconButton(
            tooltip: 'الإعدادات',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.read(dataVersionProvider.notifier).bump();
          await ref.read(todayDashboardProvider.future);
        },
        child: dashboardAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('حدث خطأ: $e')),
          data: (data) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              // 2x2 Summary KPI Cards
              Row(
                children: [
                  Expanded(
                    child: StatCard(
                      label: 'أرغفة النهاردة',
                      value: AppFormat.number(data.totalLoaves),
                      subtitle: 'رغيف',
                      icon: Icons.bakery_dining_rounded,
                      accent: AppColors.gold,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatCard(
                      label: 'مبلغ النهاردة',
                      value: AppFormat.money(data.totalSales, currency),
                      subtitle: 'إجمالي السحب',
                      icon: Icons.receipt_long_rounded,
                      accent: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: StatCard(
                      label: 'المحصّل النهاردة',
                      value: AppFormat.money(data.totalCollected, currency),
                      subtitle: 'دفعات مستلمة',
                      icon: Icons.payments_rounded,
                      accent: AppColors.paidColor(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatCard(
                      label: 'المتبقي على العملاء',
                      value:
                          AppFormat.money(data.totalOutstandingAllTime, currency),
                      subtitle: 'إجمالي المديونيات',
                      icon: Icons.account_balance_wallet_rounded,
                      accent: AppColors.debtColor(context),
                    ),
                  ),
                ],
              ),
              if (suppliersOwed > 0.005 || data.todayExpenses > 0.005) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (data.todayExpenses > 0.005)
                      Expanded(
                        child: StatCard(
                          label: 'مصاريف النهاردة',
                          value: AppFormat.money(data.todayExpenses, currency),
                          icon: Icons.receipt_long_rounded,
                          accent: AppColors.expense,
                        ),
                      ),
                    if (data.todayExpenses > 0.005 && suppliersOwed > 0.005)
                      const SizedBox(width: 10),
                    if (suppliersOwed > 0.005)
                      Expanded(
                        child: StatCard(
                          label: 'للموردين والمناديب',
                          value: AppFormat.money(suppliersOwed, currency),
                          subtitle: 'متبقي علينا',
                          icon: Icons.local_shipping_rounded,
                          accent: AppColors.expense,
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),

              // Big One-Handed Action Buttons
              Row(
                children: [
                  Expanded(
                    flex: 6,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(60),
                        backgroundColor: theme.colorScheme.primary,
                        foregroundColor: theme.colorScheme.onPrimary,
                      ),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const WithdrawalScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.add_circle_rounded, size: 24),
                      label: const Text('تسجيل سحب جديد'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 4,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(60),
                        backgroundColor: AppColors.paidColor(context),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const PaymentScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.attach_money_rounded, size: 22),
                      label: const Text('تسجيل دفعة'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Today's Customers Section Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'عملاء النهاردة',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (data.customers.isNotEmpty)
                    Text(
                      '${data.customers.length} عميل',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),

              if (data.customers.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        vertical: 28, horizontal: 18),
                    child: Column(
                      children: [
                        Icon(
                          Icons.storefront_rounded,
                          size: 46,
                          color: theme.colorScheme.secondary,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'مفيش عمليات مسجلة النهاردة لسه',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'ابدأ بتسجيل أول سحب أو دفعة لعملائك.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...data.customers.map((row) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.secondary
                              .withValues(alpha: 0.22),
                          child: Text(
                            row.customerName.isEmpty
                                ? '؟'
                                : row.customerName.characters.first,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                row.customerName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                            if (row.entriesCount > 1)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.secondary
                                      .withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  '${row.entriesCount} مرات',
                                  style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 2,
                            children: [
                              if (row.totalLoaves > 0)
                                Text(
                                  '🍞 ${AppFormat.loaves(row.totalLoaves)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13),
                                ),
                              if (row.paidToday > 0)
                                Text(
                                  '💵 دفع ${AppFormat.money(row.paidToday, currency)}',
                                  style: TextStyle(
                                    color: AppColors.paidColor(context),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              AppFormat.money(row.totalAmount, currency),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'كشف حساب',
                              style: TextStyle(
                                fontSize: 11,
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CustomerStatementScreen(
                              customerId: row.customerId,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}
