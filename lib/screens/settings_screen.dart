import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../providers/app_providers.dart';
import '../services/export_service.dart';
import '../services/update_service.dart';
import '../utils/theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/update_dialog.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String _versionLabel = '...';
  bool _checkingUpdate = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    UpdateService.getCurrentVersionFull().then((v) {
      if (mounted) setState(() => _versionLabel = v);
    });
  }

  Future<void> _editTextSetting({
    required String title,
    required String label,
    required String current,
    required Future<void> Function(String) onSave,
  }) async {
    final ctrl = TextEditingController(text: current);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(88, 42)),
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (res != null) await onSave(res);
  }

  Future<void> _setPinDialog() async {
    final pinCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? err;

    final savedPin = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('تعيين رمز PIN (4 أرقام)',
              style: TextStyle(fontWeight: FontWeight.w700)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                decoration: const InputDecoration(labelText: 'الرمز الجديد'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: confirmCtrl,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                decoration: const InputDecoration(labelText: 'تأكيد الرمز'),
              ),
              if (err != null) ...[
                const SizedBox(height: 6),
                Text(
                  err!,
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(88, 42)),
              onPressed: () {
                final a = pinCtrl.text.trim();
                final b = confirmCtrl.text.trim();
                if (a.length != 4 || int.tryParse(a) == null) {
                  setDlg(() => err = 'يجب إدخال 4 أرقام');
                  return;
                }
                if (a != b) {
                  setDlg(() => err = 'الرمزان غير متطابقين');
                  return;
                }
                Navigator.pop(ctx, a);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (savedPin != null) {
      await ref.read(settingsProvider.notifier).setPin(savedPin);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تفعيل قفل التطبيق برمز PIN')),
        );
      }
    }
  }

  Future<void> _toggleBiometric(bool enable) async {
    final settings = ref.read(settingsProvider);
    if (enable && !settings.hasPin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('فعّل رمز PIN أولاً كبديل احتياطي للبصمة'),
        ),
      );
      return;
    }
    if (enable) {
      final auth = LocalAuthentication();
      final supported = await auth.isDeviceSupported();
      final canCheck = await auth.canCheckBiometrics;
      if (!supported && !canCheck) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('الجهاز لا يدعم البصمة')),
          );
        }
        return;
      }
    }
    await ref.read(settingsProvider.notifier).setBiometricEnabled(enable);
  }

  Future<void> _runBusy(Future<void> Function() task, String? successMsg) async {
    setState(() => _busy = true);
    try {
      await task();
      if (successMsg != null && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(successMsg)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('حدث خطأ: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkUpdates() async {
    setState(() => _checkingUpdate = true);
    try {
      final info = await UpdateService.checkForUpdate();
      if (!mounted) return;
      if (info.hasUpdate) {
        await showUpdateDialog(context, info);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'أنت على أحدث إصدار (${info.currentVersion})',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر التحقق من التحديثات: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              _SectionTitle('عام والمظهر'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.store_rounded),
                      title: const Text('اسم المشروع / الدفتر'),
                      subtitle: Text(settings.bakeryName),
                      trailing: const Icon(Icons.edit_rounded, size: 19),
                      onTap: () => _editTextSetting(
                        title: 'اسم المشروع',
                        label: 'مثال: مخبز البركة',
                        current: settings.bakeryName,
                        onSave: notifier.setBakeryName,
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.currency_pound_rounded),
                      title: const Text('عملة العرض'),
                      subtitle: Text(settings.currency),
                      trailing: const Icon(Icons.edit_rounded, size: 19),
                      onTap: () => _editTextSetting(
                        title: 'عملة العرض',
                        label: 'مثال: جنيه / ج.م / ر.س',
                        current: settings.currency,
                        onSave: notifier.setCurrency,
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'المظهر (الوضع الليلي)',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 10),
                          SegmentedButton<ThemeMode>(
                            segments: const [
                              ButtonSegment(
                                value: ThemeMode.system,
                                label: Text('تلقائي'),
                              ),
                              ButtonSegment(
                                value: ThemeMode.light,
                                label: Text('فاتح'),
                              ),
                              ButtonSegment(
                                value: ThemeMode.dark,
                                label: Text('داكن'),
                              ),
                            ],
                            selected: {settings.themeMode},
                            onSelectionChanged: (s) =>
                                notifier.setThemeMode(s.first),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              _SectionTitle('الأمان وقفل التطبيق'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.pin_rounded),
                      title: Text(
                        settings.hasPin
                            ? 'قفل برمز PIN (مفعّل)'
                            : 'قفل برمز PIN',
                      ),
                      subtitle: const Text('حماية دفتر الحسابات برقم سري'),
                      trailing: settings.hasPin
                          ? TextButton(
                              onPressed: () async {
                                final ok = await showConfirmDialog(
                                  context,
                                  title: 'إلغاء القفل',
                                  message: 'هل تريد إلغاء قفل التطبيق برمز PIN؟',
                                  confirmLabel: 'إلغاء القفل',
                                  destructive: true,
                                );
                                if (ok) await notifier.setPin(null);
                              },
                              child: const Text('إيقاف'),
                            )
                          : const Icon(Icons.chevron_left_rounded),
                      onTap: _setPinDialog,
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.fingerprint_rounded),
                      title: const Text('الفتح بالبصمة'),
                      subtitle: const Text('استخدم بصمة الجهاز بدلاً من كتابة PIN'),
                      value: settings.biometricEnabled,
                      onChanged: _toggleBiometric,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              _SectionTitle('النسخ الاحتياطي وتصدير البيانات'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.backup_rounded),
                      title: const Text('تصدير نسخة احتياطية (SQLite)'),
                      subtitle: const Text('احفظ ملف قاعدة البيانات في مكان آمن'),
                      onTap: () => _runBusy(
                        ExportService.exportDatabaseBackup,
                        null,
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.restore_rounded),
                      title: const Text('استرجاع نسخة احتياطية'),
                      subtitle: const Text('استبدال البيانات الحالية بملف .db محفوظ'),
                      onTap: () async {
                        final ok = await showConfirmDialog(
                          context,
                          title: 'استرجاع نسخة احتياطية',
                          message:
                              'سيتم استبدال البيانات الحالية بالنسخة التي ستختارها. هل تريد المتابعة؟',
                          confirmLabel: 'اختر الملف',
                        );
                        if (!ok) return;
                        await _runBusy(() async {
                          final restored =
                              await ExportService.restoreDatabaseBackup();
                          if (restored) {
                            ref.read(dataVersionProvider.notifier).bump();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('تم استرجاع البيانات بنجاح'),
                                ),
                              );
                            }
                          }
                        }, null);
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.table_chart_rounded),
                      title: const Text('تصدير Excel / CSV'),
                      subtitle: const Text(
                        'تصدير العملاء والسحب والدفعات والمصاريف',
                      ),
                      onTap: () => _runBusy(ExportService.exportAllToCsv, null),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              _SectionTitle('تحديث التطبيق (GitHub)'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.system_update_rounded),
                      title: const Text('التحقق من وجود تحديثات'),
                      subtitle: Text('الإصدار الحالي: $_versionLabel'),
                      trailing: _checkingUpdate
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.2),
                            )
                          : const Icon(Icons.refresh_rounded),
                      onTap: _checkingUpdate ? null : _checkUpdates,
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.cloud_done_outlined),
                      title: const Text('فحص تلقائي للتحديثات'),
                      subtitle:
                          const Text('يفحص عند فتح التطبيق فقط عند وجود إنترنت'),
                      value: settings.autoCheckUpdates,
                      onChanged: notifier.setAutoCheckUpdates,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              _SectionTitle('بيانات التجربة وإعادة الضبط'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.auto_awesome_rounded),
                      title: const Text('إضافة بيانات تجريبية'),
                      subtitle:
                          const Text('عملاء وعمليات ومصاريف وملاحظات للتجربة'),
                      onTap: () async {
                        await _runBusy(() async {
                          await ref.read(dbProvider).seedSampleData();
                          ref.read(dataVersionProvider.notifier).bump();
                        }, 'تم إضافة البيانات التجريبية');
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(Icons.delete_forever_rounded,
                          color: AppColors.debtColor(context)),
                      title: Text(
                        'مسح جميع البيانات',
                        style: TextStyle(color: AppColors.debtColor(context)),
                      ),
                      subtitle: const Text('حذف كل العملاء والعمليات والمصاريف'),
                      onTap: () async {
                        final ok = await showConfirmDialog(
                          context,
                          title: 'مسح جميع البيانات',
                          message:
                              'تحذير: سيتم مسح كل البيانات نهائياً ولا يمكن التراجع إلا من نسخة احتياطية.',
                          confirmLabel: 'مسح الكل',
                          destructive: true,
                        );
                        if (!ok) return;
                        await _runBusy(() async {
                          await ref.read(dbProvider).clearAllData();
                          ref.read(dataVersionProvider.notifier).bump();
                        }, 'تم مسح جميع البيانات');
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: Text(
                  'دفتر العيش • يعمل أوفلاين بالكامل',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ),
          if (_busy)
            Container(
              color: Colors.black26,
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w800,
          fontSize: 13,
        ),
      ),
    );
  }
}
