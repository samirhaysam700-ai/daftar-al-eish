import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../db/database_helper.dart';
import '../models/models.dart';
import '../utils/formatters.dart';

class ExportService {
  ExportService._();

  // ==================== TEXT STATEMENT ====================

  static String buildStatementText(
    CustomerStatementData statement, {
    required String bakeryName,
    required String currency,
    required String periodLabel,
  }) {
    final c = statement.customer;
    final sb = StringBuffer();
    sb.writeln('📒 $bakeryName — كشف حساب عميل');
    sb.writeln('━━━━━━━━━━━━━━');
    sb.writeln('👤 العميل: ${c.name}');
    if ((c.phone ?? '').isNotEmpty) {
      sb.writeln('📞 الهاتف: ${c.phone}');
    }
    sb.writeln('📅 الفترة: $periodLabel');
    sb.writeln(
      '💰 التسعير: ${AppFormat.money(c.unitPrice, currency)} ${c.pricingMode.labelAr} (${c.loavesPerBundle} رغيف/ربطة)',
    );
    sb.writeln('━━━━━━━━━━━━━━');

    if (statement.entries.isEmpty) {
      sb.writeln('لا توجد عمليات في هذه الفترة.');
    } else {
      for (final e in statement.entries) {
        if (e.isWithdrawal) {
          final w = e.withdrawal!;
          final unit = w.entryMode == EntryMode.bundle ? 'ربطة' : 'رغيف';
          final overrideTag = w.isPriceOverride ? ' [سعر خاص]' : '';
          sb.writeln(
            '🍞 ${AppFormat.shortDate(w.date)} | سحب ${w.quantity} $unit (${w.totalLoaves} رغيف) = ${AppFormat.money(w.totalAmount, currency)}$overrideTag',
          );
          if ((w.notes ?? '').isNotEmpty) {
            sb.writeln('   ↳ ${w.notes}');
          }
        } else {
          final pay = e.payment!;
          sb.writeln(
            '💵 ${AppFormat.shortDate(pay.date)} | دفعة مسددة = ${AppFormat.money(pay.amount, currency)}',
          );
          if ((pay.notes ?? '').isNotEmpty) {
            sb.writeln('   ↳ ${pay.notes}');
          }
        }
      }
    }

    sb.writeln('━━━━━━━━━━━━━━');
    sb.writeln('إجمالي أرغفة الفترة: ${AppFormat.number(statement.periodLoaves)} رغيف');
    sb.writeln('إجمالي السحب: ${AppFormat.money(statement.periodWithdrawals, currency)}');
    sb.writeln('إجمالي الدفعات: ${AppFormat.money(statement.periodPayments, currency)}');
    sb.writeln('📌 الرصيد الإجمالي الحالي: ${AppFormat.balanceText(statement.overallBalance, currency)}');
    return sb.toString();
  }

  static Future<void> shareStatementText(
    CustomerStatementData statement, {
    required String bakeryName,
    required String currency,
    required String periodLabel,
  }) async {
    final text = buildStatementText(
      statement,
      bakeryName: bakeryName,
      currency: currency,
      periodLabel: periodLabel,
    );
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        title: 'كشف حساب ${statement.customer.name}',
      ),
    );
  }

  // ==================== IMAGE STATEMENT ====================

  static Future<File> captureWidgetToPngFile(
    GlobalKey boundaryKey, {
    required String fileName,
  }) async {
    final boundary =
        boundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) {
      throw Exception('تعذّر تجهيز صورة الإيصال');
    }
    final image = await boundary.toImage(pixelRatio: 2.5);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      throw Exception('تعذّر تحويل الصورة');
    }
    final bytes = byteData.buffer.asUint8List();
    final cacheDir = await getApplicationCacheDirectory();
    final receiptsDir = Directory(p.join(cacheDir.path, 'receipts'));
    if (!await receiptsDir.exists()) {
      await receiptsDir.create(recursive: true);
    }
    final file = File(p.join(receiptsDir.path, '$fileName.png'));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  static Future<void> shareWidgetAsImage(
    GlobalKey boundaryKey, {
    required String fileName,
    required String title,
  }) async {
    final file = await captureWidgetToPngFile(boundaryKey, fileName: fileName);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        title: title,
      ),
    );
  }

  // ==================== PDF STATEMENT ====================

  static Future<void> shareStatementPdf(
    CustomerStatementData statement, {
    required String bakeryName,
    required String currency,
    required String periodLabel,
  }) async {
    final regData = await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
    final boldData = await rootBundle.load('assets/fonts/Cairo-Bold.ttf');
    final regularFont = pw.Font.ttf(regData);
    final boldFont = pw.Font.ttf(boldData);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: regularFont,
        bold: boldFont,
      ),
    );

    final c = statement.customer;
    final brown = PdfColor.fromHex('#5D4037');
    final goldBg = PdfColor.fromHex('#F6E6C4');
    final borderCol = PdfColor.fromHex('#D9C9B2');
    final debtCol = PdfColor.fromHex('#C62828');
    final paidCol = PdfColor.fromHex('#2E7D32');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: brown,
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      bakeryName,
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'كشف حساب عميل',
                      style: pw.TextStyle(
                        color: goldBg,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                pw.Text(
                  AppFormat.shortDate(AppFormat.todayStr()),
                  style: const pw.TextStyle(color: PdfColors.white, fontSize: 11),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#FBF7F0'),
              border: pw.Border.all(color: borderCol),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'العميل: ${c.name}',
                      style: pw.TextStyle(
                        fontSize: 14,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    if ((c.phone ?? '').isNotEmpty)
                      pw.Text('الهاتف: ${c.phone}', style: const pw.TextStyle(fontSize: 11)),
                    pw.Text('الفترة: $periodLabel', style: const pw.TextStyle(fontSize: 11)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'الرصيد الإجمالي الحالي',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    pw.Text(
                      AppFormat.balanceText(statement.overallBalance, currency),
                      style: pw.TextStyle(
                        fontSize: 14,
                        fontWeight: pw.FontWeight.bold,
                        color: statement.overallBalance > 0.005 ? debtCol : paidCol,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Row(
            children: [
              _pdfStatBox('أرغفة الفترة', AppFormat.number(statement.periodLoaves), goldBg, borderCol),
              pw.SizedBox(width: 8),
              _pdfStatBox('إجمالي السحب', AppFormat.money(statement.periodWithdrawals, currency), goldBg, borderCol),
              pw.SizedBox(width: 8),
              _pdfStatBox('إجمالي الدفعات', AppFormat.money(statement.periodPayments, currency), goldBg, borderCol),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headers: ['ملاحظات', 'المبلغ', 'التفاصيل', 'النوع', 'التاريخ'],
            headerStyle: pw.TextStyle(
              color: PdfColors.white,
              fontWeight: pw.FontWeight.bold,
              fontSize: 10,
            ),
            headerDecoration: pw.BoxDecoration(color: brown),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellAlignment: pw.Alignment.center,
            border: pw.TableBorder.all(color: borderCol, width: 0.6),
            oddRowDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#FAF5EC')),
            data: statement.entries.map((e) {
              if (e.isWithdrawal) {
                final w = e.withdrawal!;
                final unit = w.entryMode == EntryMode.bundle ? 'ربطة' : 'رغيف';
                return [
                  (w.notes ?? (w.isPriceOverride ? 'سعر خاص' : '-')),
                  AppFormat.money(w.totalAmount, currency),
                  '${w.quantity} $unit (${w.totalLoaves} رغيف)',
                  'سحب',
                  AppFormat.shortDate(w.date),
                ];
              } else {
                final pay = e.payment!;
                return [
                  pay.notes ?? '-',
                  AppFormat.money(pay.amount, currency),
                  'دفعة نقدية',
                  'دفعة',
                  AppFormat.shortDate(pay.date),
                ];
              }
            }).toList(),
          ),
          pw.SizedBox(height: 16),
          pw.Center(
            child: pw.Text(
              'تم إنشاء هذا الكشف بواسطة تطبيق $bakeryName',
              style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    final dir = await getTemporaryDirectory();
    final safeName = c.name.replaceAll(RegExp(r'[^\w\u0600-\u06FF]+'), '_');
    final file = File(p.join(dir.path, 'statement_$safeName.pdf'));
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        title: 'كشف حساب ${c.name}',
      ),
    );
  }

  static pw.Widget _pdfStatBox(
    String label,
    String value,
    PdfColor bg,
    PdfColor border,
  ) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: pw.BoxDecoration(
          color: bg,
          border: pw.Border.all(color: border),
          borderRadius: pw.BorderRadius.circular(8),
        ),
        child: pw.Column(
          children: [
            pw.Text(label, style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 2),
            pw.Text(
              value,
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== DATABASE BACKUP & RESTORE ====================

  static Future<void> exportDatabaseBackup() async {
    final dbPath = await DatabaseHelper.instance.getDatabasePath();
    final src = File(dbPath);
    if (!await src.exists()) {
      throw Exception('لا توجد قاعدة بيانات لتصديرها بعد');
    }
    final dir = await getTemporaryDirectory();
    final stamp = AppFormat.todayStr();
    final backupPath = p.join(dir.path, 'daftar_al_eish_backup_$stamp.db');
    await src.copy(backupPath);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(backupPath)],
        title: 'نسخة احتياطية - دفتر العيش ($stamp)',
      ),
    );
  }

  static Future<bool> restoreDatabaseBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      dialogTitle: 'اختر ملف النسخة الاحتياطية (.db)',
    );
    if (result == null || result.files.isEmpty) return false;
    final path = result.files.single.path;
    if (path == null || path.isEmpty) return false;
    await DatabaseHelper.instance.replaceDatabaseFromFile(path);
    return true;
  }

  // ==================== CSV (EXCEL COMPATIBLE) EXPORT ====================

  static String _csvEscape(Object? value) {
    final s = (value ?? '').toString();
    if (s.contains(',') || s.contains('"') || s.contains('\n')) {
      return '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }

  static Future<void> exportAllToCsv() async {
    final db = DatabaseHelper.instance;
    final customers = await db.getCustomersWithBalances();
    final withdrawals = await db.getAllWithdrawals();
    final payments = await db.getAllPayments();
    final expenses = await db.getAllExpenses();

    final dir = await getTemporaryDirectory();
    final stamp = AppFormat.todayStr();

    final sb = StringBuffer();
    // UTF-8 BOM so Microsoft Excel displays Arabic properly
    sb.write('\uFEFF');

    sb.writeln('=== العملاء والأرصدة ===');
    sb.writeln('الاسم,الهاتف,أرغفة/ربطة,طريقة التسعير,السعر,إجمالي الأرغفة,إجمالي السحب,إجمالي الدفعات,الرصيد,ملاحظات');
    for (final c in customers) {
      sb.writeln([
        c.customer.name,
        c.customer.phone ?? '',
        c.customer.loavesPerBundle,
        c.customer.pricingMode.labelAr,
        c.customer.unitPrice,
        c.totalLoaves,
        c.totalWithdrawals,
        c.totalPayments,
        c.balance,
        c.customer.notes ?? '',
      ].map(_csvEscape).join(','));
    }

    sb.writeln('');
    sb.writeln('=== عمليات السحب ===');
    sb.writeln('التاريخ,العميل,الطريقة,الكمية,إجمالي الأرغفة,طريقة التسعير,السعر المطبق,استثناء سعر,الإجمالي,ملاحظات');
    for (final w in withdrawals) {
      sb.writeln([
        w.date,
        w.customerName ?? '',
        w.entryMode.labelAr,
        w.quantity,
        w.totalLoaves,
        w.pricingModeSnapshot.labelAr,
        w.unitPriceSnapshot,
        w.isPriceOverride ? 'نعم' : 'لا',
        w.totalAmount,
        w.notes ?? '',
      ].map(_csvEscape).join(','));
    }

    sb.writeln('');
    sb.writeln('=== الدفعات ===');
    sb.writeln('التاريخ,العميل,المبلغ,ملاحظات');
    for (final pay in payments) {
      sb.writeln([
        pay.date,
        pay.customerName ?? '',
        pay.amount,
        pay.notes ?? '',
      ].map(_csvEscape).join(','));
    }

    sb.writeln('');
    sb.writeln('=== المصاريف ===');
    sb.writeln('التاريخ,التصنيف,المبلغ,ملاحظات');
    for (final exp in expenses) {
      sb.writeln([
        exp.date,
        exp.category,
        exp.amount,
        exp.notes ?? '',
      ].map(_csvEscape).join(','));
    }

    final suppliers = await db.getSuppliersWithBalances();
    final supplierTxs = await db.getAllSupplierTransactions();

    sb.writeln('');
    sb.writeln('=== حسابات الموردين والمناديب ===');
    sb.writeln('الاسم,التصنيف,الهاتف,إجمالي الحسابات/التوريد,إجمالي المدفوع,المتبقي له عندنا,ملاحظات');
    for (final s in suppliers) {
      sb.writeln([
        s.supplier.name,
        s.supplier.category,
        s.supplier.phone ?? '',
        s.totalPurchases,
        s.totalPayments,
        s.balance,
        s.supplier.notes ?? '',
      ].map(_csvEscape).join(','));
    }

    sb.writeln('');
    sb.writeln('=== حركات الموردين والمناديب ===');
    sb.writeln('التاريخ,المورد/المندوب,التصنيف,النوع,الكمية,الوحدة,سعر الوحدة,المبلغ,مسجل كمصروف,ملاحظات');
    for (final t in supplierTxs) {
      sb.writeln([
        t.date,
        t.supplierName ?? '',
        t.supplierCategory ?? '',
        t.type.labelAr,
        t.quantity ?? '',
        t.unit ?? '',
        t.unitPrice ?? '',
        t.amount,
        t.type == SupplierTxType.purchase
            ? (t.linkedExpense ? 'نعم' : 'لا')
            : '-',
        t.notes ?? '',
      ].map(_csvEscape).join(','));
    }

    final file = File(p.join(dir.path, 'daftar_al_eish_$stamp.csv'));
    await file.writeAsString(sb.toString(), flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        title: 'تصدير بيانات دفتر العيش (Excel CSV)',
      ),
    );
  }

  // ==================== SUPPLIER STATEMENT (TEXT & PDF) ====================

  static String buildSupplierStatementText(
    SupplierStatementData st, {
    required String bakeryName,
    required String currency,
    required String periodLabel,
  }) {
    final s = st.supplier;
    final sb = StringBuffer();
    sb.writeln('📒 $bakeryName — كشف حساب مورد / مندوب');
    sb.writeln('━━━━━━━━━━━━━━');
    sb.writeln('🏷️ الحساب: ${s.name} (${s.category})');
    if ((s.phone ?? '').isNotEmpty) {
      sb.writeln('📞 الهاتف: ${s.phone}');
    }
    sb.writeln('📅 الفترة: $periodLabel');
    sb.writeln('━━━━━━━━━━━━━━');

    if (st.transactions.isEmpty) {
      sb.writeln('لا توجد حركات في هذه الفترة.');
    } else {
      for (final t in st.transactions) {
        if (t.type == SupplierTxType.purchase) {
          final qtyPart = (t.quantity != null && t.quantity! > 0)
              ? ' (${t.quantity! % 1 == 0 ? t.quantity!.toInt() : t.quantity} ${t.unit ?? ''})'
              : '';
          sb.writeln(
            '📦 ${AppFormat.shortDate(t.date)} | توريد/حساب$qtyPart = ${AppFormat.money(t.amount, currency)}',
          );
        } else {
          sb.writeln(
            '💵 ${AppFormat.shortDate(t.date)} | دفعة مسددة = ${AppFormat.money(t.amount, currency)}',
          );
        }
        if ((t.notes ?? '').isNotEmpty) {
          sb.writeln('   ↳ ${t.notes}');
        }
      }
    }

    sb.writeln('━━━━━━━━━━━━━━');
    sb.writeln('إجمالي التوريد/الحسابات بالفترة: ${AppFormat.money(st.periodPurchases, currency)}');
    sb.writeln('إجمالي المدفوع بالفترة: ${AppFormat.money(st.periodPayments, currency)}');
    sb.writeln('📌 الرصيد الحالي: ${AppFormat.supplierBalanceText(st.overallBalance, currency)}');
    return sb.toString();
  }

  static Future<void> shareSupplierStatementText(
    SupplierStatementData st, {
    required String bakeryName,
    required String currency,
    required String periodLabel,
  }) async {
    final text = buildSupplierStatementText(
      st,
      bakeryName: bakeryName,
      currency: currency,
      periodLabel: periodLabel,
    );
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        title: 'كشف حساب ${st.supplier.name}',
      ),
    );
  }

  static Future<void> shareSupplierStatementPdf(
    SupplierStatementData st, {
    required String bakeryName,
    required String currency,
    required String periodLabel,
  }) async {
    final regData = await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
    final boldData = await rootBundle.load('assets/fonts/Cairo-Bold.ttf');
    final regularFont = pw.Font.ttf(regData);
    final boldFont = pw.Font.ttf(boldData);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont),
    );

    final s = st.supplier;
    final brown = PdfColor.fromHex('#5D4037');
    final goldBg = PdfColor.fromHex('#F6E6C4');
    final borderCol = PdfColor.fromHex('#D9C9B2');
    final debtCol = PdfColor.fromHex('#C62828');
    final paidCol = PdfColor.fromHex('#2E7D32');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: brown,
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      bakeryName,
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'كشف حساب مورد / مندوب (${s.category})',
                      style: pw.TextStyle(color: goldBg, fontSize: 12),
                    ),
                  ],
                ),
                pw.Text(
                  AppFormat.shortDate(AppFormat.todayStr()),
                  style: const pw.TextStyle(color: PdfColors.white, fontSize: 11),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#FBF7F0'),
              border: pw.Border.all(color: borderCol),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      s.name,
                      style: pw.TextStyle(
                        fontSize: 14,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    if ((s.phone ?? '').isNotEmpty)
                      pw.Text('الهاتف: ${s.phone}', style: const pw.TextStyle(fontSize: 11)),
                    pw.Text('الفترة: $periodLabel', style: const pw.TextStyle(fontSize: 11)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('الرصيد الحالي', style: const pw.TextStyle(fontSize: 10)),
                    pw.Text(
                      AppFormat.supplierBalanceText(st.overallBalance, currency),
                      style: pw.TextStyle(
                        fontSize: 14,
                        fontWeight: pw.FontWeight.bold,
                        color: st.overallBalance > 0.005 ? debtCol : paidCol,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Row(
            children: [
              _pdfStatBox('إجمالي التوريد', AppFormat.money(st.periodPurchases, currency), goldBg, borderCol),
              pw.SizedBox(width: 8),
              _pdfStatBox('إجمالي المدفوع', AppFormat.money(st.periodPayments, currency), goldBg, borderCol),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headers: ['ملاحظات', 'المبلغ', 'التفاصيل', 'النوع', 'التاريخ'],
            headerStyle: pw.TextStyle(
              color: PdfColors.white,
              fontWeight: pw.FontWeight.bold,
              fontSize: 10,
            ),
            headerDecoration: pw.BoxDecoration(color: brown),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellAlignment: pw.Alignment.center,
            border: pw.TableBorder.all(color: borderCol, width: 0.6),
            oddRowDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#FAF5EC')),
            data: st.transactions.map((t) {
              final details = (t.quantity != null && t.quantity! > 0)
                  ? '${t.quantity! % 1 == 0 ? t.quantity!.toInt() : t.quantity} ${t.unit ?? ''}'.trim()
                  : (t.type == SupplierTxType.payment ? 'دفعة نقدية' : '-');
              return [
                t.notes ?? '-',
                AppFormat.money(t.amount, currency),
                details,
                t.type.labelAr,
                AppFormat.shortDate(t.date),
              ];
            }).toList(),
          ),
          pw.SizedBox(height: 16),
          pw.Center(
            child: pw.Text(
              'تم إنشاء هذا الكشف بواسطة تطبيق $bakeryName',
              style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    final dir = await getTemporaryDirectory();
    final safeName = s.name.replaceAll(RegExp(r'[^\w\u0600-\u06FF]+'), '_');
    final file = File(p.join(dir.path, 'supplier_$safeName.pdf'));
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        title: 'كشف حساب ${s.name}',
      ),
    );
  }
}
