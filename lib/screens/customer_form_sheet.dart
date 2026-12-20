import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/app_providers.dart';
import '../services/whatsapp_service.dart';

Future<Customer?> showCustomerFormSheet(
  BuildContext context, {
  Customer? existing,
}) {
  return showModalBottomSheet<Customer>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _CustomerFormSheet(existing: existing),
  );
}

class _CustomerFormSheet extends ConsumerStatefulWidget {
  final Customer? existing;

  const _CustomerFormSheet({this.existing});

  @override
  ConsumerState<_CustomerFormSheet> createState() => _CustomerFormSheetState();
}

class _CustomerFormSheetState extends ConsumerState<_CustomerFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _perBundleCtrl;
  late final TextEditingController _priceCtrl;
  late PricingMode _pricingMode;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final c = widget.existing;
    _nameCtrl = TextEditingController(text: c?.name ?? '');
    _phoneCtrl = TextEditingController(text: c?.phone ?? '');
    _notesCtrl = TextEditingController(text: c?.notes ?? '');
    _perBundleCtrl =
        TextEditingController(text: (c?.loavesPerBundle ?? 5).toString());
    _priceCtrl = TextEditingController(
      text: c != null && c.unitPrice > 0 ? c.unitPrice.toString() : '',
    );
    _pricingMode = c?.pricingMode ?? PricingMode.loaf;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _notesCtrl.dispose();
    _perBundleCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickContact() async {
    try {
      final picked = await WhatsAppService.pickContact();
      if (picked == null || !mounted) return;
      setState(() {
        if (picked.phone.isNotEmpty) {
          _phoneCtrl.text = picked.phone;
        }
        if (picked.name.isNotEmpty) {
          _nameCtrl.text = picked.name;
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر فتح جهات الاتصال: $e')),
        );
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final perBundle = int.tryParse(_perBundleCtrl.text.trim()) ?? 5;
    final price = double.tryParse(_priceCtrl.text.trim().replaceAll(',', '.')) ?? 0;

    final customer = Customer(
      id: widget.existing?.id,
      name: _nameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      notes: _notesCtrl.text.trim(),
      loavesPerBundle: perBundle <= 0 ? 1 : perBundle,
      pricingMode: _pricingMode,
      unitPrice: price,
      createdAt: widget.existing?.createdAt ?? DateTime.now().toIso8601String(),
    );

    final db = ref.read(dbProvider);
    Customer saved;
    if (widget.existing == null) {
      final newId = await db.insertCustomer(customer);
      saved = customer.copyWith(id: newId);
    } else {
      await db.updateCustomer(customer);
      saved = customer;
    }

    ref.read(dataVersionProvider.notifier).bump();
    if (mounted) Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(settingsProvider).currency;
    final isEdit = widget.existing != null;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isEdit ? 'تعديل بيانات العميل' : 'إضافة عميل جديد',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameCtrl,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'اسم العميل *',
                  prefixIcon: Icon(Icons.person_rounded),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'من فضلك أدخل اسم العميل' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'رقم التليفون / واتساب (اختياري)',
                  hintText: '01xxxxxxxxx',
                  prefixIcon: const Icon(Icons.phone_rounded),
                  suffixIcon: IconButton(
                    tooltip: 'اختيار من جهات الاتصال',
                    icon: const Icon(Icons.contacts_rounded),
                    onPressed: _pickContact,
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _pickContact,
                  icon: const Icon(Icons.contact_phone_rounded, size: 18),
                  label: const Text(
                    'اختيار من أرقام الهاتف (يملأ الاسم والرقم تلقائياً)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'إعدادات التسعير الخاصة بالعميل',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              SegmentedButton<PricingMode>(
                segments: const [
                  ButtonSegment(
                    value: PricingMode.loaf,
                    label: Text('سعر الرغيف'),
                    icon: Icon(Icons.bakery_dining_rounded),
                  ),
                  ButtonSegment(
                    value: PricingMode.bundle,
                    label: Text('سعر الربطة'),
                    icon: Icon(Icons.inventory_2_rounded),
                  ),
                ],
                selected: {_pricingMode},
                onSelectionChanged: (sel) {
                  setState(() => _pricingMode = sel.first);
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _perBundleCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'أرغفة في الربطة',
                        prefixIcon: Icon(Icons.layers_rounded),
                      ),
                      validator: (v) {
                        final n = int.tryParse((v ?? '').trim());
                        if (n == null || n <= 0) return 'رقم صحيح';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _priceCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: _pricingMode == PricingMode.loaf
                            ? 'سعر الرغيف ($currency)'
                            : 'سعر الربطة ($currency)',
                        prefixIcon: const Icon(Icons.payments_rounded),
                      ),
                      validator: (v) {
                        final n = double.tryParse(
                            (v ?? '').trim().replaceAll(',', '.'));
                        if (n == null || n < 0) return 'أدخل سعراً صحيحاً';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              if (isEdit) ...[
                const SizedBox(height: 8),
                Text(
                  'ملاحظة: تغيير السعر لا يؤثر على العمليات المسجلة مسبقاً.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'ملاحظات (اختياري)',
                  prefixIcon: Icon(Icons.note_alt_rounded),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.check_rounded),
                label: Text(isEdit ? 'حفظ التعديلات' : 'إضافة العميل'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
