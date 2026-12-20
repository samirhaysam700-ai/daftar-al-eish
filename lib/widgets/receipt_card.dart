import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/whatsapp_service.dart';
import '../utils/formatters.dart';

/// Prompts the user to enter or pick a phone number from Contacts when missing,
/// and returns the selected phone number (or null if cancelled).
Future<String?> promptPhoneForWhatsApp(
  BuildContext context, {
  required String title,
  String? currentPhone,
}) async {
  final ctrl = TextEditingController(text: currentPhone ?? '');
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'أضف رقم واتساب للعميل لإرسال الإيصال مباشرة لمحادثته وحفظ الرقم في ملفه.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            keyboardType: TextInputType.phone,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'رقم الهاتف / واتساب',
              hintText: '01xxxxxxxxx',
              prefixIcon: const Icon(Icons.phone_rounded),
              suffixIcon: IconButton(
                tooltip: 'اختيار من جهات الاتصال',
                icon: const Icon(Icons.contacts_rounded),
                onPressed: () async {
                  try {
                    final picked = await WhatsAppService.pickContact();
                    if (picked != null && picked.phone.isNotEmpty) {
                      ctrl.text = picked.phone;
                    }
                  } catch (_) {}
                },
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF1B8A4E),
            foregroundColor: Colors.white,
            minimumSize: const Size(110, 42),
          ),
          onPressed: () {
            final v = ctrl.text.trim();
            if (v.isEmpty) return;
            Navigator.pop(ctx, v);
          },
          icon: const Icon(Icons.chat_rounded, size: 18),
          label: const Text('حفظ وإرسال'),
        ),
      ],
    ),
  );
}

/// Crisp printable-style receipt widget suitable for capturing to PNG and sharing.
class CustomerReceiptCard extends StatelessWidget {
  final CustomerStatementData st;
  final String bakeryName;
  final String currency;
  final String periodLabel;

  const CustomerReceiptCard({
    super.key,
    required this.st,
    required this.bakeryName,
    required this.currency,
    required this.periodLabel,
  });

  @override
  Widget build(BuildContext context) {
    final c = st.customer;
    final brown = const Color(0xFF4E342E);
    final cream = const Color(0xFFFBF7F0);
    final border = const Color(0xFFD9C9B2);
    final debtCol = const Color(0xFFC62828);
    final paidCol = const Color(0xFF2E7D32);
    final creditCol = const Color(0xFF00796B);
    final balCol = st.overallBalance > 0.005
        ? debtCol
        : st.overallBalance < -0.005
            ? creditCol
            : paidCol;

    // Show up to 25 most recent entries inside the receipt image to stay crisp
    final shownEntries = st.entries.take(25).toList();
    final extraCount = st.entries.length - shownEntries.length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.all(16),
        child: Container(
          decoration: BoxDecoration(
            color: cream,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border, width: 1.4),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: brown,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(14),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      bakeryName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'إيصال كشف حساب عميل',
                      style: TextStyle(
                        color: Color(0xFFF6E6C4),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _kv('العميل', c.name),
                    if ((c.phone ?? '').isNotEmpty) _kv('الهاتف', c.phone!),
                    _kv('تاريخ الإيصال', AppFormat.shortDate(AppFormat.todayStr())),
                    _kv('الفترة', periodLabel),
                    _kv(
                      'التسعير',
                      '${AppFormat.money(c.unitPrice, currency)} ${c.pricingMode.labelAr} (${c.loavesPerBundle}/ربطة)',
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(height: 1, color: Color(0xFFD9C9B2)),
                    ),
                    if (shownEntries.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          'لا توجد عمليات في هذه الفترة',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.black54),
                        ),
                      )
                    else ...[
                      const Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Text(
                              'التاريخ',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                                color: Colors.black54,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 5,
                            child: Text(
                              'البيان',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                                color: Colors.black54,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              'المبلغ',
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                                color: Colors.black54,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ...shownEntries.map((e) {
                        if (e.isWithdrawal) {
                          final w = e.withdrawal!;
                          final unit =
                              w.entryMode == EntryMode.bundle ? 'ربطة' : 'رغيف';
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    AppFormat.dayMonth(w.date),
                                    style: const TextStyle(
                                        fontSize: 11, color: Colors.black87),
                                  ),
                                ),
                                Expanded(
                                  flex: 5,
                                  child: Text(
                                    'سحب ${w.quantity} $unit (${w.totalLoaves} ر)',
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.black87),
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    AppFormat.moneyPlain(w.totalAmount),
                                    textAlign: TextAlign.end,
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.black87),
                                  ),
                                ),
                              ],
                            ),
                          );
                        } else {
                          final p = e.payment!;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    AppFormat.dayMonth(p.date),
                                    style: const TextStyle(
                                        fontSize: 11, color: Colors.black87),
                                  ),
                                ),
                                const Expanded(
                                  flex: 5,
                                  child: Text(
                                    'دفعة مسددة',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF2E7D32),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    '-${AppFormat.moneyPlain(p.amount)}',
                                    textAlign: TextAlign.end,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF2E7D32),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                      }),
                      if (extraCount > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '+ $extraCount عمليات أخرى (راجع PDF للتفاصيل الكاملة)',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 10, color: Colors.black54),
                          ),
                        ),
                    ],
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Divider(height: 1, color: Color(0xFFD9C9B2)),
                    ),
                    _kv('إجمالي الأرغفة', AppFormat.loaves(st.periodLoaves)),
                    _kv('إجمالي السحب', AppFormat.money(st.periodWithdrawals, currency)),
                    _kv('إجمالي الدفعات', AppFormat.money(st.periodPayments, currency)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: balCol.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: balCol.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'الصافي الحالي:',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: Colors.black87,
                            ),
                          ),
                          Text(
                            AppFormat.balanceText(st.overallBalance, currency),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: balCol,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'شكراً لتعاملكم معنا',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kv(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
