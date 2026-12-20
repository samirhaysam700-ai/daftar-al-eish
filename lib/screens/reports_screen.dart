import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/app_providers.dart';
import '../utils/formatters.dart';
import '../utils/theme.dart';
import '../widgets/common_widgets.dart';
import 'customer_statement_screen.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String _period = 'weekly'; // daily | weekly | monthly
  bool _showRevenueChart = false;

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(settingsProvider).currency;
    final reportAsync = ref.watch(reportProvider(_period));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('التقارير والأرباح')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'daily', label: Text('يومي')),
                ButtonSegment(value: 'weekly', label: Text('أسبوعي')),
                ButtonSegment(value: 'monthly', label: Text('شهري')),
              ],
              selected: {_period},
              onSelectionChanged: (s) => setState(() => _period = s.first),
            ),
          ),
          Expanded(
            child: reportAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('خطأ: $e')),
              data: (report) {
                final profitColor = report.netProfit >= 0
                    ? AppColors.paidColor(context)
                    : AppColors.debtColor(context);

                return RefreshIndicator(
                  onRefresh: () async {
                    ref.read(dataVersionProvider.notifier).bump();
                    await ref.read(reportProvider(_period).future);
                  },
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                    children: [
                      // Net Profit Hero Card
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              profitColor.withValues(alpha: 0.9),
                              profitColor.withValues(alpha: 0.72),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          children: [
                            const Text(
                              'صافي الربح (الإيرادات − المصاريف)',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              AppFormat.money(report.netProfit, currency),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 28,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              report.fromDate == report.toDate
                                  ? AppFormat.shortDate(report.fromDate)
                                  : '${AppFormat.shortDate(report.fromDate)} — ${AppFormat.shortDate(report.toDate)}',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.88),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // KPI Grid
                      Row(
                        children: [
                          Expanded(
                            child: StatCard(
                              label: 'الأرغفة المنتجة',
                              value: AppFormat.number(report.totalLoaves),
                              subtitle: 'رغيف',
                              icon: Icons.bakery_dining_rounded,
                              accent: AppColors.gold,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: StatCard(
                              label: 'الإيرادات',
                              value: AppFormat.money(
                                  report.totalRevenue, currency),
                              icon: Icons.trending_up_rounded,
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
                              label: 'المحصّل',
                              value: AppFormat.money(
                                  report.totalCollected, currency),
                              icon: Icons.payments_rounded,
                              accent: AppColors.paidColor(context),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: StatCard(
                              label: 'المتبقي بالفترة',
                              value:
                                  AppFormat.money(report.remaining, currency),
                              icon: Icons.hourglass_bottom_rounded,
                              accent: AppColors.debtColor(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: StatCard(
                              label: 'إجمالي المصاريف',
                              value: AppFormat.money(
                                  report.totalExpenses, currency),
                              icon: Icons.receipt_long_rounded,
                              accent: AppColors.expense,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: StatCard(
                              label: 'المتبقي للموردين',
                              value: AppFormat.money(
                                ref.watch(totalSuppliersOwedProvider).value ?? 0,
                                currency,
                              ),
                              subtitle: 'غاز/دقيق/مناديب',
                              icon: Icons.local_shipping_rounded,
                              accent: AppColors.debtColor(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Interactive Chart Card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'الرسم البياني',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16),
                                  ),
                                  Row(
                                    children: [
                                      ChoiceChip(
                                        label: const Text('الأرغفة',
                                            style: TextStyle(fontSize: 12)),
                                        selected: !_showRevenueChart,
                                        onSelected: (_) => setState(
                                            () => _showRevenueChart = false),
                                      ),
                                      const SizedBox(width: 6),
                                      ChoiceChip(
                                        label: const Text('الإيراد',
                                            style: TextStyle(fontSize: 12)),
                                        selected: _showRevenueChart,
                                        onSelected: (_) => setState(
                                            () => _showRevenueChart = true),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              SizedBox(
                                height: 220,
                                child: _ReportBarChart(
                                  points: report.chartPoints,
                                  showRevenue: _showRevenueChart,
                                  currency: currency,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Top Customers by Loaves
                      if (report.topByLoaves.isNotEmpty) ...[
                        const Text(
                          'أكتر العملاء سحباً في الفترة',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        const SizedBox(height: 8),
                        ...report.topByLoaves.asMap().entries.map((entry) {
                          final rank = entry.key + 1;
                          final item = entry.value;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Card(
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: theme.colorScheme.secondary
                                      .withValues(alpha: 0.25),
                                  child: Text(
                                    '$rank',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800),
                                  ),
                                ),
                                title: Text(item.customer.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                                subtitle: Text(
                                    AppFormat.loaves(item.totalLoaves),
                                    style: const TextStyle(fontSize: 12)),
                                trailing: Text(
                                  AppFormat.money(
                                      item.totalWithdrawals, currency),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800),
                                ),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => CustomerStatementScreen(
                                        customerId: item.customer.id!),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                        const SizedBox(height: 10),
                      ],

                      // Top Debtors
                      if (report.topDebtors.isNotEmpty) ...[
                        const Text(
                          'أكبر المديونيات الحالية',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        const SizedBox(height: 8),
                        ...report.topDebtors.map((item) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Card(
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor:
                                        AppColors.debtColor(context)
                                            .withValues(alpha: 0.14),
                                    child: Icon(Icons.priority_high_rounded,
                                        color: AppColors.debtColor(context)),
                                  ),
                                  title: Text(item.customer.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  trailing: BalanceBadge(
                                    balance: item.balance,
                                    currency: currency,
                                  ),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => CustomerStatementScreen(
                                          customerId: item.customer.id!),
                                    ),
                                  ),
                                ),
                              ),
                            )),
                      ],

                      // Expenses breakdown
                      if (report.expensesByCategory.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'توزيع المصاريف',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        const SizedBox(height: 8),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              children:
                                  report.expensesByCategory.entries.map((e) {
                                final pct = report.totalExpenses > 0
                                    ? (e.value / report.totalExpenses)
                                        .clamp(0.0, 1.0)
                                    : 0.0;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Column(
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(e.key,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w700)),
                                          Text(
                                            AppFormat.money(e.value, currency),
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      LinearProgressIndicator(
                                        value: pct,
                                        color: AppColors.expense,
                                        borderRadius: BorderRadius.circular(99),
                                        minHeight: 7,
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportBarChart extends StatelessWidget {
  final List<ChartPoint> points;
  final bool showRevenue;
  final String currency;

  const _ReportBarChart({
    required this.points,
    required this.showRevenue,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return const Center(child: Text('لا توجد بيانات كافية'));
    }

    double maxVal = 0;
    for (final pt in points) {
      final v = showRevenue ? pt.revenue : pt.loaves.toDouble();
      if (v > maxVal) maxVal = v;
    }
    final chartMax = maxVal <= 0 ? 10.0 : maxVal * 1.25;
    final barColor = showRevenue
        ? Theme.of(context).colorScheme.primary
        : AppColors.gold;

    return Directionality(
      textDirection: TextDirection.ltr,
      child: BarChart(
        BarChartData(
          maxY: chartMax,
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: chartMax / 4,
          ),
          borderData: FlBorderData(show: false),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final pt = points[group.x.toInt()];
                final text = showRevenue
                    ? AppFormat.money(pt.revenue, currency)
                    : AppFormat.loaves(pt.loaves);
                return BarTooltipItem(
                  '${pt.label}\n$text',
                  const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                );
              },
            ),
          ),
          titlesData: FlTitlesData(
            topTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                getTitlesWidget: (val, meta) {
                  if (val == 0) return const SizedBox.shrink();
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(
                      val >= 1000
                          ? '${(val / 1000).toStringAsFixed(1)}k'
                          : val.toInt().toString(),
                      style: const TextStyle(fontSize: 10),
                    ),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 30,
                getTitlesWidget: (val, meta) {
                  final idx = val.toInt();
                  if (idx < 0 || idx >= points.length) {
                    return const SizedBox.shrink();
                  }
                  return SideTitleWidget(
                    meta: meta,
                    space: 6,
                    child: Text(
                      points[idx].label,
                      style: const TextStyle(
                          fontSize: 10, fontWeight: FontWeight.w600),
                    ),
                  );
                },
              ),
            ),
          ),
          barGroups: List.generate(points.length, (i) {
            final v = showRevenue ? points[i].revenue : points[i].loaves.toDouble();
            return BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: v,
                  width: 18,
                  color: barColor,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(6)),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}
