import 'package:flutter/services.dart';

import '../models/models.dart';
import '../utils/formatters.dart';

class PickedContact {
  final String name;
  final String phone;

  const PickedContact({required this.name, required this.phone});
}

class WhatsAppService {
  WhatsAppService._();

  static const MethodChannel _channel =
      MethodChannel('daftar_al_eish/platform');

  /// Converts Arabic-Indic & Persian digits to ASCII digits.
  static String toLatinDigits(String input) {
    const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    final sb = StringBuffer();
    for (final ch in input.split('')) {
      final aIdx = arabicIndic.indexOf(ch);
      if (aIdx >= 0) {
        sb.write(aIdx);
        continue;
      }
      final pIdx = persian.indexOf(ch);
      if (pIdx >= 0) {
        sb.write(pIdx);
        continue;
      }
      sb.write(ch);
    }
    return sb.toString();
  }

  /// Normalizes a phone number into digits-only international format for WhatsApp.
  /// Defaults local Egyptian numbers (01xxxxxxxxx / 1xxxxxxxxx) to country code 20.
  static String normalizePhone(String raw) {
    final latin = toLatinDigits(raw).trim();
    final hasPlus = latin.startsWith('+');
    var digits = latin.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';

    if (digits.startsWith('00')) {
      digits = digits.substring(2);
      return digits;
    }
    if (hasPlus) {
      return digits;
    }
    // Local Egyptian mobile: 010/011/012/015 + 8 digits = 11 digits
    if (digits.length == 11 && digits.startsWith('01')) {
      return '20${digits.substring(1)}';
    }
    // Egyptian mobile missing leading zero: 10 digits starting with 1
    if (digits.length == 10 && digits.startsWith('1')) {
      return '20$digits';
    }
    // Already starts with Egypt code 20 + 10 digits
    if (digits.length == 12 && digits.startsWith('201')) {
      return digits;
    }
    // Local Egyptian landline starting with 0
    if (digits.startsWith('0') && digits.length >= 9 && digits.length <= 10) {
      return '20${digits.substring(1)}';
    }
    return digits;
  }

  /// Opens the native Android contact picker (no READ_CONTACTS permission required).
  static Future<PickedContact?> pickContact() async {
    final res = await _channel.invokeMapMethod<String, dynamic>('pickContact');
    if (res == null) return null;
    final name = ((res['name'] as String?) ?? '').trim();
    final rawPhone = ((res['phone'] as String?) ?? '').trim();
    final cleanPhone = toLatinDigits(rawPhone).replaceAll(RegExp(r'[\s\-().]'), '');
    return PickedContact(
      name: name,
      phone: cleanPhone.isNotEmpty ? cleanPhone : rawPhone,
    );
  }

  /// Opens the specific contact's WhatsApp chat with the receipt message pre-filled.
  static Future<void> openChat({
    required String phone,
    required String message,
  }) async {
    final normalized = normalizePhone(phone);
    if (normalized.isEmpty) {
      throw Exception('رقم التليفون غير صحيح');
    }
    await _channel.invokeMethod<bool>('openWhatsApp', {
      'phone': normalized,
      'message': message,
    });
  }

  /// Sends a receipt image or PDF straight to the contact's WhatsApp chat.
  /// Returns true if WhatsApp/WhatsApp Business was found and launched.
  static Future<bool> shareFileToChat({
    required String phone,
    required String filePath,
    required String mimeType,
    String caption = '',
  }) async {
    final normalized = normalizePhone(phone);
    final launched = await _channel.invokeMethod<bool>('shareFileToWhatsApp', {
      'phone': normalized,
      'path': filePath,
      'mimeType': mimeType,
      'caption': caption,
    });
    return launched ?? false;
  }

  /// Builds a crisp, receipt-style Arabic WhatsApp message for a customer.
  static String buildCustomerReceipt({
    required CustomerStatementData st,
    required String bakeryName,
    required String currency,
    required String periodLabel,
  }) {
    final c = st.customer;
    final today = AppFormat.shortDate(AppFormat.todayStr());
    final sb = StringBuffer();
    sb.writeln('🧾 *إيصال حساب — $bakeryName*');
    sb.writeln('━━━━━━━━━━━━━━━━');
    sb.writeln('👤 *العميل:* ${c.name}');
    if ((c.phone ?? '').isNotEmpty) {
      sb.writeln('📞 *الهاتف:* ${c.phone}');
    }
    sb.writeln('📅 *تاريخ الإيصال:* $today');
    sb.writeln('🗓️ *الفترة:* $periodLabel');
    sb.writeln(
      '💵 *التسعير:* ${AppFormat.money(c.unitPrice, currency)} ${c.pricingMode.labelAr} (${c.loavesPerBundle} رغيف/ربطة)',
    );
    sb.writeln('━━━━━━━━━━━━━━━━');

    if (st.entries.isEmpty) {
      sb.writeln('لا توجد عمليات مسجلة في هذه الفترة.');
    } else {
      sb.writeln('*تفاصيل العمليات:*');
      for (final e in st.entries) {
        if (e.isWithdrawal) {
          final w = e.withdrawal!;
          final unit = w.entryMode == EntryMode.bundle ? 'ربطة' : 'رغيف';
          final overrideTag = w.isPriceOverride ? ' (سعر خاص)' : '';
          sb.writeln(
            '• ${AppFormat.shortDate(w.date)} | سحب ${w.quantity} $unit (${w.totalLoaves} رغيف) = *${AppFormat.money(w.totalAmount, currency)}*$overrideTag',
          );
          if ((w.notes ?? '').isNotEmpty) {
            sb.writeln('   ↳ ${w.notes}');
          }
        } else {
          final pay = e.payment!;
          sb.writeln(
            '• ${AppFormat.shortDate(pay.date)} | دفعة مسددة = *-${AppFormat.money(pay.amount, currency)}*',
          );
          if ((pay.notes ?? '').isNotEmpty) {
            sb.writeln('   ↳ ${pay.notes}');
          }
        }
      }
    }

    sb.writeln('━━━━━━━━━━━━━━━━');
    sb.writeln('🍞 إجمالي الأرغفة: *${AppFormat.number(st.periodLoaves)} رغيف*');
    sb.writeln('🧾 إجمالي السحب: *${AppFormat.money(st.periodWithdrawals, currency)}*');
    sb.writeln('💵 إجمالي الدفعات: *${AppFormat.money(st.periodPayments, currency)}*');
    sb.writeln('━━━━━━━━━━━━━━━━');
    sb.writeln(
      '📌 *الصافي الحالي:* *${AppFormat.balanceText(st.overallBalance, currency)}*',
    );
    sb.writeln('شكراً لتعاملكم معنا 🤍');
    return sb.toString();
  }

  /// Builds a crisp receipt-style Arabic WhatsApp message for a supplier/agent.
  static String buildSupplierReceipt({
    required SupplierStatementData st,
    required String bakeryName,
    required String currency,
    required String periodLabel,
  }) {
    final s = st.supplier;
    final today = AppFormat.shortDate(AppFormat.todayStr());
    final sb = StringBuffer();
    sb.writeln('🧾 *إيصال كشف حساب — $bakeryName*');
    sb.writeln('━━━━━━━━━━━━━━━━');
    sb.writeln('🏷️ *الحساب:* ${s.name} (${s.category})');
    if ((s.phone ?? '').isNotEmpty) {
      sb.writeln('📞 *الهاتف:* ${s.phone}');
    }
    sb.writeln('📅 *تاريخ الإيصال:* $today');
    sb.writeln('🗓️ *الفترة:* $periodLabel');
    sb.writeln('━━━━━━━━━━━━━━━━');

    if (st.transactions.isEmpty) {
      sb.writeln('لا توجد حركات مسجلة في هذه الفترة.');
    } else {
      sb.writeln('*تفاصيل الحركات:*');
      for (final t in st.transactions) {
        if (t.type == SupplierTxType.purchase) {
          final qtyPart = (t.quantity != null && t.quantity! > 0)
              ? ' (${t.quantity! % 1 == 0 ? t.quantity!.toInt() : t.quantity} ${t.unit ?? ''})'
              : '';
          sb.writeln(
            '• ${AppFormat.shortDate(t.date)} | توريد/حساب$qtyPart = *${AppFormat.money(t.amount, currency)}*',
          );
        } else {
          sb.writeln(
            '• ${AppFormat.shortDate(t.date)} | دفعة مسددة = *-${AppFormat.money(t.amount, currency)}*',
          );
        }
        if ((t.notes ?? '').isNotEmpty) {
          sb.writeln('   ↳ ${t.notes}');
        }
      }
    }

    sb.writeln('━━━━━━━━━━━━━━━━');
    sb.writeln('📦 إجمالي التوريد/الحسابات: *${AppFormat.money(st.periodPurchases, currency)}*');
    sb.writeln('💵 إجمالي المدفوع: *${AppFormat.money(st.periodPayments, currency)}*');
    sb.writeln('━━━━━━━━━━━━━━━━');
    sb.writeln(
      '📌 *الرصيد الحالي:* *${AppFormat.supplierBalanceText(st.overallBalance, currency)}*',
    );
    sb.writeln('شكراً لتعاونكم معنا 🤍');
    return sb.toString();
  }
}
