import 'package:intl/intl.dart';

class AppFormat {
  static final _moneyFormat = NumberFormat('#,##0.##', 'en_US');
  static final _intFormat = NumberFormat('#,##0', 'en_US');
  static final _dbDateFormat = DateFormat('yyyy-MM-dd', 'en_US');

  static String todayStr() => _dbDateFormat.format(DateTime.now());

  static String toDbDate(DateTime dt) => _dbDateFormat.format(dt);

  static DateTime parseDbDate(String s) {
    try {
      return DateTime.parse(s);
    } catch (_) {
      return DateTime.now();
    }
  }

  static String money(double amount, String currency) {
    final absVal = amount.abs();
    final formatted = _moneyFormat.format(absVal);
    if (amount < 0) return '-$formatted $currency';
    return '$formatted $currency';
  }

  static String moneyPlain(double amount) => _moneyFormat.format(amount);

  static String loaves(int count) {
    final f = _intFormat.format(count);
    if (count == 0) return '0 رغيف';
    if (count == 1) return 'رغيف واحد';
    if (count == 2) return 'رغيفين';
    if (count >= 3 && count <= 10) return '$f أرغفة';
    return '$f رغيف';
  }

  static String number(num n) => _intFormat.format(n);

  static String friendlyDate(String dbDate) {
    final dt = parseDbDate(dbDate);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'النهاردة (${shortDate(dbDate)})';
    if (diff == 1) return 'أمس (${shortDate(dbDate)})';
    return '${arabicWeekday(dt.weekday)}، ${shortDate(dbDate)}';
  }

  static String shortDate(String dbDate) {
    final dt = parseDbDate(dbDate);
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  static String dayMonth(String dbDate) {
    final dt = parseDbDate(dbDate);
    return '${dt.day}/${dt.month}';
  }

  static String arabicWeekday(int weekday) {
    switch (weekday) {
      case DateTime.saturday:
        return 'السبت';
      case DateTime.sunday:
        return 'الأحد';
      case DateTime.monday:
        return 'الاثنين';
      case DateTime.tuesday:
        return 'الثلاثاء';
      case DateTime.wednesday:
        return 'الأربعاء';
      case DateTime.thursday:
        return 'الخميس';
      case DateTime.friday:
        return 'الجمعة';
      default:
        return '';
    }
  }

  static String shortMonth(int month) {
    const months = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    if (month < 1 || month > 12) return '';
    return months[month - 1];
  }

  static ({String from, String to}) weekRange([DateTime? anchor]) {
    final now = anchor ?? DateTime.now();
    // Week starts Saturday in Egypt/Middle East
    final daysSinceSaturday = (now.weekday + 1) % 7;
    final start = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: daysSinceSaturday));
    final end = start.add(const Duration(days: 6));
    return (from: toDbDate(start), to: toDbDate(end));
  }

  static ({String from, String to}) monthRange([DateTime? anchor]) {
    final now = anchor ?? DateTime.now();
    final start = DateTime(now.year, now.month, 1);
    final end = DateTime(now.year, now.month + 1, 0);
    return (from: toDbDate(start), to: toDbDate(end));
  }

  static String balanceText(double balance, String currency) {
    if (balance > 0.005) {
      return 'عليه ${money(balance, currency)}';
    }
    if (balance < -0.005) {
      return 'له رصيد ${money(balance.abs(), currency)}';
    }
    return 'خالص';
  }

  static String supplierBalanceText(double balance, String currency) {
    if (balance > 0.005) {
      return 'له عندنا ${money(balance, currency)}';
    }
    if (balance < -0.005) {
      return 'لنا عنده ${money(balance.abs(), currency)}';
    }
    return 'خالص';
  }
}
