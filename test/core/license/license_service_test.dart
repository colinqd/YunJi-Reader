import 'package:flutter_test/flutter_test.dart';
import 'package:yunji/core/license/license_service.dart';

void main() {
  test('合法签名可以通过校验', () {
    final code = 'YJ1-ABCD2345EFGH-${LicenseService.sign('ABCD2345EFGH')}';
    expect(LicenseService.isValid(code), isTrue);
    expect(LicenseService.isValid('  ${code.toLowerCase()} '), isTrue);
  });

  test('篡改载荷或签名会被拒绝', () {
    final signature = LicenseService.sign('ABCD2345EFGH');
    expect(LicenseService.isValid('YJ1-ABCD2345EFGX-$signature'), isFalse);
    expect(
      LicenseService.isValid('YJ1-ABCD2345EFGH-${signature.substring(1)}0'),
      isFalse,
    );
    expect(LicenseService.isValid('YUNJI-PRO-2026'), isFalse);
  });
}
