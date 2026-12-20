enum PricingMode {
  loaf,
  bundle;

  String get dbValue => name;

  String get labelAr => this == PricingMode.loaf ? 'بالرغيف' : 'بالربطة';

  static PricingMode fromDb(String? value) =>
      value == 'bundle' ? PricingMode.bundle : PricingMode.loaf;
}

enum EntryMode {
  bundle,
  loaf;

  String get dbValue => name;

  String get labelAr => this == EntryMode.bundle ? 'ربطة' : 'رغيف';

  static EntryMode fromDb(String? value) =>
      value == 'loaf' ? EntryMode.loaf : EntryMode.bundle;
}

class ExpenseCategories {
  static const List<String> all = [
    'دقيق',
    'غاز',
    'وقود',
    'مواد خام',
    'مناديب',
    'عمال',
    'إيجار',
    'صيانة',
    'أخرى',
  ];
}

enum SupplierTxType {
  purchase,
  payment;

  String get dbValue => name;

  String get labelAr => this == SupplierTxType.purchase ? 'توريد / حساب' : 'دفعة مسددة';

  static SupplierTxType fromDb(String? value) =>
      value == 'payment' ? SupplierTxType.payment : SupplierTxType.purchase;
}

class Supplier {
  final int? id;
  final String name;
  final String category;
  final String? phone;
  final String? notes;
  final String createdAt;

  const Supplier({
    this.id,
    required this.name,
    required this.category,
    this.phone,
    this.notes,
    required this.createdAt,
  });

  Supplier copyWith({
    int? id,
    String? name,
    String? category,
    String? phone,
    String? notes,
    String? createdAt,
  }) {
    return Supplier(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      phone: phone ?? this.phone,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name.trim(),
        'category': category,
        'phone': (phone ?? '').trim().isEmpty ? null : phone!.trim(),
        'notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
        'created_at': createdAt,
      };

  factory Supplier.fromMap(Map<String, Object?> map) => Supplier(
        id: map['id'] as int?,
        name: (map['name'] as String?) ?? '',
        category: (map['category'] as String?) ?? 'أخرى',
        phone: map['phone'] as String?,
        notes: map['notes'] as String?,
        createdAt: (map['created_at'] as String?) ?? '',
      );
}

class SupplierWithBalance {
  final Supplier supplier;
  final double totalPurchases;
  final double totalPayments;
  final int txCount;

  const SupplierWithBalance({
    required this.supplier,
    required this.totalPurchases,
    required this.totalPayments,
    this.txCount = 0,
  });

  /// Positive = we owe the supplier/agent money ("له عندنا")
  /// Zero = settled ("خالص")
  /// Negative = we overpaid / credit with the supplier ("لنا عنده")
  double get balance => roundMoney(totalPurchases - totalPayments);
  bool get weOwe => balance > 0.005;
  bool get hasCredit => balance < -0.005;
}

class SupplierTransaction {
  final int? id;
  final int supplierId;
  final String? supplierName;
  final String? supplierCategory;
  final SupplierTxType type;
  final double amount;
  final double? quantity;
  final String? unit;
  final double? unitPrice;
  final bool linkedExpense;
  final String date; // YYYY-MM-DD
  final String createdAt;
  final String? notes;

  const SupplierTransaction({
    this.id,
    required this.supplierId,
    this.supplierName,
    this.supplierCategory,
    required this.type,
    required this.amount,
    this.quantity,
    this.unit,
    this.unitPrice,
    this.linkedExpense = true,
    required this.date,
    required this.createdAt,
    this.notes,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'supplier_id': supplierId,
        'type': type.dbValue,
        'amount': roundMoney(amount),
        'quantity': quantity,
        'unit': (unit ?? '').trim().isEmpty ? null : unit!.trim(),
        'unit_price': unitPrice == null ? null : roundMoney(unitPrice!),
        'linked_expense': linkedExpense ? 1 : 0,
        'date': date,
        'created_at': createdAt,
        'notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
      };

  factory SupplierTransaction.fromMap(Map<String, Object?> map) =>
      SupplierTransaction(
        id: map['id'] as int?,
        supplierId: map['supplier_id'] as int,
        supplierName: map['supplier_name'] as String?,
        supplierCategory: map['supplier_category'] as String?,
        type: SupplierTxType.fromDb(map['type'] as String?),
        amount: ((map['amount'] as num?) ?? 0).toDouble(),
        quantity: (map['quantity'] as num?)?.toDouble(),
        unit: map['unit'] as String?,
        unitPrice: (map['unit_price'] as num?)?.toDouble(),
        linkedExpense: ((map['linked_expense'] as int?) ?? 1) == 1,
        date: (map['date'] as String?) ?? '',
        createdAt: (map['created_at'] as String?) ?? '',
        notes: map['notes'] as String?,
      );
}

class SupplierStatementData {
  final Supplier supplier;
  final List<SupplierTransaction> transactions;
  final double periodPurchases;
  final double periodPayments;
  final double overallBalance;

  const SupplierStatementData({
    required this.supplier,
    required this.transactions,
    required this.periodPurchases,
    required this.periodPayments,
    required this.overallBalance,
  });
}

double roundMoney(double value) => (value * 100).roundToDouble() / 100;

class WithdrawalCalc {
  final int totalLoaves;
  final double totalAmount;

  const WithdrawalCalc({
    required this.totalLoaves,
    required this.totalAmount,
  });

  static WithdrawalCalc compute({
    required EntryMode entryMode,
    required int quantity,
    required int loavesPerBundle,
    required PricingMode pricingMode,
    required double unitPrice,
  }) {
    final safeBundle = loavesPerBundle <= 0 ? 1 : loavesPerBundle;
    final safeQty = quantity < 0 ? 0 : quantity;
    final totalLoaves =
        entryMode == EntryMode.bundle ? safeQty * safeBundle : safeQty;
    final rawAmount = pricingMode == PricingMode.loaf
        ? totalLoaves * unitPrice
        : (totalLoaves / safeBundle) * unitPrice;
    return WithdrawalCalc(
      totalLoaves: totalLoaves,
      totalAmount: roundMoney(rawAmount),
    );
  }
}

class Customer {
  final int? id;
  final String name;
  final String? phone;
  final String? notes;
  final int loavesPerBundle;
  final PricingMode pricingMode;
  final double unitPrice;
  final String createdAt;

  const Customer({
    this.id,
    required this.name,
    this.phone,
    this.notes,
    this.loavesPerBundle = 5,
    this.pricingMode = PricingMode.loaf,
    this.unitPrice = 0,
    required this.createdAt,
  });

  Customer copyWith({
    int? id,
    String? name,
    String? phone,
    String? notes,
    int? loavesPerBundle,
    PricingMode? pricingMode,
    double? unitPrice,
    String? createdAt,
  }) {
    return Customer(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      notes: notes ?? this.notes,
      loavesPerBundle: loavesPerBundle ?? this.loavesPerBundle,
      pricingMode: pricingMode ?? this.pricingMode,
      unitPrice: unitPrice ?? this.unitPrice,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name.trim(),
        'phone': (phone ?? '').trim().isEmpty ? null : phone!.trim(),
        'notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
        'loaves_per_bundle': loavesPerBundle <= 0 ? 1 : loavesPerBundle,
        'pricing_mode': pricingMode.dbValue,
        'unit_price': roundMoney(unitPrice),
        'created_at': createdAt,
      };

  factory Customer.fromMap(Map<String, Object?> map) => Customer(
        id: map['id'] as int?,
        name: (map['name'] as String?) ?? '',
        phone: map['phone'] as String?,
        notes: map['notes'] as String?,
        loavesPerBundle: (map['loaves_per_bundle'] as int?) ?? 5,
        pricingMode: PricingMode.fromDb(map['pricing_mode'] as String?),
        unitPrice: ((map['unit_price'] as num?) ?? 0).toDouble(),
        createdAt: (map['created_at'] as String?) ?? '',
      );
}

class CustomerWithBalance {
  final Customer customer;
  final int totalLoaves;
  final double totalWithdrawals;
  final double totalPayments;

  const CustomerWithBalance({
    required this.customer,
    required this.totalLoaves,
    required this.totalWithdrawals,
    required this.totalPayments,
  });

  double get balance => roundMoney(totalWithdrawals - totalPayments);
  bool get hasDebt => balance > 0.005;
  bool get hasCredit => balance < -0.005;
}

class Withdrawal {
  final int? id;
  final int customerId;
  final String? customerName;
  final String date; // YYYY-MM-DD
  final String createdAt;
  final EntryMode entryMode;
  final int quantity;
  final int loavesPerBundleSnapshot;
  final int totalLoaves;
  final PricingMode pricingModeSnapshot;
  final double unitPriceSnapshot;
  final bool isPriceOverride;
  final double totalAmount;
  final String? notes;

  const Withdrawal({
    this.id,
    required this.customerId,
    this.customerName,
    required this.date,
    required this.createdAt,
    required this.entryMode,
    required this.quantity,
    required this.loavesPerBundleSnapshot,
    required this.totalLoaves,
    required this.pricingModeSnapshot,
    required this.unitPriceSnapshot,
    this.isPriceOverride = false,
    required this.totalAmount,
    this.notes,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'customer_id': customerId,
        'date': date,
        'created_at': createdAt,
        'entry_mode': entryMode.dbValue,
        'quantity': quantity,
        'loaves_per_bundle_snapshot': loavesPerBundleSnapshot,
        'total_loaves': totalLoaves,
        'pricing_mode_snapshot': pricingModeSnapshot.dbValue,
        'unit_price_snapshot': roundMoney(unitPriceSnapshot),
        'is_price_override': isPriceOverride ? 1 : 0,
        'total_amount': roundMoney(totalAmount),
        'notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
      };

  factory Withdrawal.fromMap(Map<String, Object?> map) => Withdrawal(
        id: map['id'] as int?,
        customerId: map['customer_id'] as int,
        customerName: map['customer_name'] as String?,
        date: (map['date'] as String?) ?? '',
        createdAt: (map['created_at'] as String?) ?? '',
        entryMode: EntryMode.fromDb(map['entry_mode'] as String?),
        quantity: (map['quantity'] as int?) ?? 0,
        loavesPerBundleSnapshot: (map['loaves_per_bundle_snapshot'] as int?) ?? 5,
        totalLoaves: (map['total_loaves'] as int?) ?? 0,
        pricingModeSnapshot:
            PricingMode.fromDb(map['pricing_mode_snapshot'] as String?),
        unitPriceSnapshot: ((map['unit_price_snapshot'] as num?) ?? 0).toDouble(),
        isPriceOverride: ((map['is_price_override'] as int?) ?? 0) == 1,
        totalAmount: ((map['total_amount'] as num?) ?? 0).toDouble(),
        notes: map['notes'] as String?,
      );
}

class PaymentRecord {
  final int? id;
  final int customerId;
  final String? customerName;
  final double amount;
  final String date; // YYYY-MM-DD
  final String createdAt;
  final String? notes;

  const PaymentRecord({
    this.id,
    required this.customerId,
    this.customerName,
    required this.amount,
    required this.date,
    required this.createdAt,
    this.notes,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'customer_id': customerId,
        'amount': roundMoney(amount),
        'date': date,
        'created_at': createdAt,
        'notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
      };

  factory PaymentRecord.fromMap(Map<String, Object?> map) => PaymentRecord(
        id: map['id'] as int?,
        customerId: map['customer_id'] as int,
        customerName: map['customer_name'] as String?,
        amount: ((map['amount'] as num?) ?? 0).toDouble(),
        date: (map['date'] as String?) ?? '',
        createdAt: (map['created_at'] as String?) ?? '',
        notes: map['notes'] as String?,
      );
}

class ExpenseRecord {
  final int? id;
  final String category;
  final double amount;
  final String date; // YYYY-MM-DD
  final String createdAt;
  final String? notes;
  final int? supplierId;
  final int? supplierTxId;
  final String? supplierName;

  const ExpenseRecord({
    this.id,
    required this.category,
    required this.amount,
    required this.date,
    required this.createdAt,
    this.notes,
    this.supplierId,
    this.supplierTxId,
    this.supplierName,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'category': category,
        'amount': roundMoney(amount),
        'date': date,
        'created_at': createdAt,
        'notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
        'supplier_id': supplierId,
        'supplier_tx_id': supplierTxId,
      };

  factory ExpenseRecord.fromMap(Map<String, Object?> map) => ExpenseRecord(
        id: map['id'] as int?,
        category: (map['category'] as String?) ?? 'أخرى',
        amount: ((map['amount'] as num?) ?? 0).toDouble(),
        date: (map['date'] as String?) ?? '',
        createdAt: (map['created_at'] as String?) ?? '',
        notes: map['notes'] as String?,
        supplierId: map['supplier_id'] as int?,
        supplierTxId: map['supplier_tx_id'] as int?,
        supplierName: map['supplier_name'] as String?,
      );
}

class NoteItem {
  final int? id;
  final String title;
  final String content;
  final bool isPinned;
  final String createdAt;
  final String updatedAt;

  const NoteItem({
    this.id,
    required this.title,
    required this.content,
    this.isPinned = false,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'title': title.trim(),
        'content': content.trim(),
        'is_pinned': isPinned ? 1 : 0,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory NoteItem.fromMap(Map<String, Object?> map) => NoteItem(
        id: map['id'] as int?,
        title: (map['title'] as String?) ?? '',
        content: (map['content'] as String?) ?? '',
        isPinned: ((map['is_pinned'] as int?) ?? 0) == 1,
        createdAt: (map['created_at'] as String?) ?? '',
        updatedAt: (map['updated_at'] as String?) ?? '',
      );
}

class TodayCustomerRow {
  final int customerId;
  final String customerName;
  final int totalLoaves;
  final double totalAmount;
  final int entriesCount;
  final double paidToday;

  const TodayCustomerRow({
    required this.customerId,
    required this.customerName,
    required this.totalLoaves,
    required this.totalAmount,
    required this.entriesCount,
    required this.paidToday,
  });
}

class TodayDashboardData {
  final String date;
  final int totalLoaves;
  final double totalSales;
  final double totalCollected;
  final double totalOutstandingAllTime;
  final double todayExpenses;
  final List<TodayCustomerRow> customers;

  const TodayDashboardData({
    required this.date,
    required this.totalLoaves,
    required this.totalSales,
    required this.totalCollected,
    required this.totalOutstandingAllTime,
    required this.todayExpenses,
    required this.customers,
  });
}

class StatementEntry {
  final bool isWithdrawal;
  final String date;
  final String createdAt;
  final Withdrawal? withdrawal;
  final PaymentRecord? payment;

  const StatementEntry._({
    required this.isWithdrawal,
    required this.date,
    required this.createdAt,
    this.withdrawal,
    this.payment,
  });

  factory StatementEntry.fromWithdrawal(Withdrawal w) => StatementEntry._(
        isWithdrawal: true,
        date: w.date,
        createdAt: w.createdAt,
        withdrawal: w,
      );

  factory StatementEntry.fromPayment(PaymentRecord p) => StatementEntry._(
        isWithdrawal: false,
        date: p.date,
        createdAt: p.createdAt,
        payment: p,
      );
}

class CustomerStatementData {
  final Customer customer;
  final List<StatementEntry> entries;
  final int periodLoaves;
  final double periodWithdrawals;
  final double periodPayments;
  final double overallBalance; // All-time balance

  const CustomerStatementData({
    required this.customer,
    required this.entries,
    required this.periodLoaves,
    required this.periodWithdrawals,
    required this.periodPayments,
    required this.overallBalance,
  });

  double get periodNet => roundMoney(periodWithdrawals - periodPayments);
}

class ChartPoint {
  final String label;
  final int loaves;
  final double revenue;

  const ChartPoint({
    required this.label,
    required this.loaves,
    required this.revenue,
  });
}

class PeriodReportData {
  final String fromDate;
  final String toDate;
  final int totalLoaves;
  final double totalRevenue;
  final double totalCollected;
  final double totalExpenses;
  final List<ChartPoint> chartPoints;
  final List<CustomerWithBalance> topByLoaves;
  final List<CustomerWithBalance> topDebtors;
  final Map<String, double> expensesByCategory;

  const PeriodReportData({
    required this.fromDate,
    required this.toDate,
    required this.totalLoaves,
    required this.totalRevenue,
    required this.totalCollected,
    required this.totalExpenses,
    required this.chartPoints,
    required this.topByLoaves,
    required this.topDebtors,
    required this.expensesByCategory,
  });

  double get remaining => roundMoney(totalRevenue - totalCollected);
  double get netProfit => roundMoney(totalRevenue - totalExpenses);
}

class UpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final String releaseName;
  final String releaseNotes;
  final String? downloadUrl;
  final String htmlUrl;
  final int? assetSize;
  final bool hasUpdate;

  const UpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseName,
    required this.releaseNotes,
    this.downloadUrl,
    required this.htmlUrl,
    this.assetSize,
    required this.hasUpdate,
  });
}
