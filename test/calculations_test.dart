import 'package:daftar_al_eish/models/models.dart';
import 'package:daftar_al_eish/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WithdrawalCalc', () {
    test('calculates by loaf pricing with bundle entry', () {
      final res = WithdrawalCalc.compute(
        entryMode: EntryMode.bundle,
        quantity: 6,
        loavesPerBundle: 5,
        pricingMode: PricingMode.loaf,
        unitPrice: 2.5,
      );
      expect(res.totalLoaves, 30);
      expect(res.totalAmount, 75.0);
    });

    test('calculates by bundle pricing with bundle entry', () {
      final res = WithdrawalCalc.compute(
        entryMode: EntryMode.bundle,
        quantity: 12,
        loavesPerBundle: 10,
        pricingMode: PricingMode.bundle,
        unitPrice: 24,
      );
      expect(res.totalLoaves, 120);
      expect(res.totalAmount, 288.0);
    });

    test('calculates by bundle pricing with loaf entry', () {
      final res = WithdrawalCalc.compute(
        entryMode: EntryMode.loaf,
        quantity: 15,
        loavesPerBundle: 10,
        pricingMode: PricingMode.bundle,
        unitPrice: 20,
      );
      expect(res.totalLoaves, 15);
      expect(res.totalAmount, 30.0);
    });
  });

  group('UpdateService version compare', () {
    test('detects newer semver versions', () {
      expect(UpdateService.isNewerVersion('1.1.0', '1.0.0'), isTrue);
      expect(UpdateService.isNewerVersion('v1.0.1', '1.0.0'), isTrue);
      expect(UpdateService.isNewerVersion('2.0.0', '1.9.9'), isTrue);
      expect(UpdateService.isNewerVersion('1.0.0', '1.0.0'), isFalse);
      expect(UpdateService.isNewerVersion('1.0.0', '1.0.1'), isFalse);
    });
  });
}
