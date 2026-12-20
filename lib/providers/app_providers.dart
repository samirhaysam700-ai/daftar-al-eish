import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/database_helper.dart';
import '../models/models.dart';
import '../utils/formatters.dart';

class AppSettings {
  final String bakeryName;
  final String currency;
  final ThemeMode themeMode;
  final String pinHash;
  final bool biometricEnabled;
  final bool autoCheckUpdates;

  const AppSettings({
    this.bakeryName = 'دفتر العيش',
    this.currency = 'جنيه',
    this.themeMode = ThemeMode.system,
    this.pinHash = '',
    this.biometricEnabled = false,
    this.autoCheckUpdates = true,
  });

  bool get hasPin => pinHash.isNotEmpty;
  bool get lockEnabled => hasPin || biometricEnabled;

  AppSettings copyWith({
    String? bakeryName,
    String? currency,
    ThemeMode? themeMode,
    String? pinHash,
    bool? biometricEnabled,
    bool? autoCheckUpdates,
  }) {
    return AppSettings(
      bakeryName: bakeryName ?? this.bakeryName,
      currency: currency ?? this.currency,
      themeMode: themeMode ?? this.themeMode,
      pinHash: pinHash ?? this.pinHash,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
    );
  }
}

String hashPin(String pin) =>
    sha256.convert(utf8.encode('daftar_al_eish::$pin')).toString();

class SettingsNotifier extends Notifier<AppSettings> {
  static const _kBakeryName = 'bakery_name';
  static const _kCurrency = 'currency';
  static const _kThemeMode = 'theme_mode';
  static const _kPinHash = 'pin_hash';
  static const _kBiometric = 'biometric_enabled';
  static const _kAutoCheckUpdates = 'auto_check_updates';

  @override
  AppSettings build() {
    _load();
    return const AppSettings();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final themeStr = prefs.getString(_kThemeMode) ?? 'system';
    final theme = switch (themeStr) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    state = AppSettings(
      bakeryName: prefs.getString(_kBakeryName) ?? 'دفتر العيش',
      currency: prefs.getString(_kCurrency) ?? 'جنيه',
      themeMode: theme,
      pinHash: prefs.getString(_kPinHash) ?? '',
      biometricEnabled: prefs.getBool(_kBiometric) ?? false,
      autoCheckUpdates: prefs.getBool(_kAutoCheckUpdates) ?? true,
    );
  }

  Future<void> setBakeryName(String name) async {
    final trimmed = name.trim().isEmpty ? 'دفتر العيش' : name.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBakeryName, trimmed);
    state = state.copyWith(bakeryName: trimmed);
  }

  Future<void> setCurrency(String currency) async {
    final trimmed = currency.trim().isEmpty ? 'جنيه' : currency.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCurrency, trimmed);
    state = state.copyWith(currency: trimmed);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    final str = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString(_kThemeMode, str);
    state = state.copyWith(themeMode: mode);
  }

  Future<void> setPin(String? pin) async {
    final prefs = await SharedPreferences.getInstance();
    final h = (pin == null || pin.isEmpty) ? '' : hashPin(pin);
    await prefs.setString(_kPinHash, h);
    state = state.copyWith(pinHash: h);
    if (h.isEmpty && state.biometricEnabled) {
      await setBiometricEnabled(false);
    }
  }

  bool verifyPin(String pin) => state.pinHash == hashPin(pin);

  Future<void> setBiometricEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kBiometric, enabled);
    state = state.copyWith(biometricEnabled: enabled);
  }

  Future<void> setAutoCheckUpdates(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoCheckUpdates, enabled);
    state = state.copyWith(autoCheckUpdates: enabled);
  }
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

class DataVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final dataVersionProvider =
    NotifierProvider<DataVersionNotifier, int>(DataVersionNotifier.new);

final dbProvider = Provider<DatabaseHelper>((ref) => DatabaseHelper.instance);

final customersProvider = FutureProvider<List<CustomerWithBalance>>((ref) {
  ref.watch(dataVersionProvider);
  return ref.read(dbProvider).getCustomersWithBalances();
});

final todayDashboardProvider = FutureProvider<TodayDashboardData>((ref) {
  ref.watch(dataVersionProvider);
  return ref.read(dbProvider).getTodayDashboard(AppFormat.todayStr());
});

final expensesProvider =
    FutureProvider.family<List<ExpenseRecord>, String>((ref, category) {
  ref.watch(dataVersionProvider);
  return ref.read(dbProvider).getAllExpenses(category: category);
});

final expensesSummaryProvider =
    FutureProvider<({double today, double month})>((ref) async {
  ref.watch(dataVersionProvider);
  final db = ref.read(dbProvider);
  final todayStr = AppFormat.todayStr();
  final month = AppFormat.monthRange();
  final today = await db.getExpensesSum(todayStr, todayStr);
  final monthSum = await db.getExpensesSum(month.from, month.to);
  return (today: today, month: monthSum);
});

final notesProvider =
    FutureProvider.family<List<NoteItem>, String>((ref, query) {
  ref.watch(dataVersionProvider);
  return ref.read(dbProvider).getNotes(query: query);
});

final reportProvider =
    FutureProvider.family<PeriodReportData, String>((ref, periodType) {
  ref.watch(dataVersionProvider);
  return ref.read(dbProvider).getPeriodReport(periodType);
});

class StatementQuery {
  final int customerId;
  final String? fromDate;
  final String? toDate;

  const StatementQuery({
    required this.customerId,
    this.fromDate,
    this.toDate,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StatementQuery &&
          runtimeType == other.runtimeType &&
          customerId == other.customerId &&
          fromDate == other.fromDate &&
          toDate == other.toDate;

  @override
  int get hashCode => Object.hash(customerId, fromDate, toDate);
}

final customerStatementProvider =
    FutureProvider.family<CustomerStatementData?, StatementQuery>((ref, q) {
  ref.watch(dataVersionProvider);
  return ref.read(dbProvider).getCustomerStatement(
        q.customerId,
        fromDate: q.fromDate,
        toDate: q.toDate,
      );
});

final suppliersProvider =
    FutureProvider.family<List<SupplierWithBalance>, String>((ref, category) {
  ref.watch(dataVersionProvider);
  return ref.read(dbProvider).getSuppliersWithBalances(category: category);
});

final totalSuppliersOwedProvider = FutureProvider<double>((ref) {
  ref.watch(dataVersionProvider);
  return ref.read(dbProvider).getTotalSuppliersOwed();
});

class SupplierStatementQuery {
  final int supplierId;
  final String? fromDate;
  final String? toDate;

  const SupplierStatementQuery({
    required this.supplierId,
    this.fromDate,
    this.toDate,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SupplierStatementQuery &&
          runtimeType == other.runtimeType &&
          supplierId == other.supplierId &&
          fromDate == other.fromDate &&
          toDate == other.toDate;

  @override
  int get hashCode => Object.hash(supplierId, fromDate, toDate);
}

final supplierStatementProvider =
    FutureProvider.family<SupplierStatementData?, SupplierStatementQuery>(
        (ref, q) {
  ref.watch(dataVersionProvider);
  return ref.read(dbProvider).getSupplierStatement(
        q.supplierId,
        fromDate: q.fromDate,
        toDate: q.toDate,
      );
});
