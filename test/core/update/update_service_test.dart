import 'package:flutter_test/flutter_test.dart';
import 'package:yunji/core/update/update_service.dart';

void main() {
  test('版本号按数字段比较', () {
    expect(UpdateService.isNewer('1.1.0', '1.0.0'), isTrue);
    expect(UpdateService.isNewer('1.0.0', '1.0.0'), isFalse);
    expect(UpdateService.isNewer('1.0', '1.0.0'), isFalse);
    expect(UpdateService.isNewer('1.0.1', '1.0'), isTrue);
    expect(UpdateService.isNewer('2.0.0', '1.9.9'), isTrue);
    expect(UpdateService.isNewer('v1.2.3', '1.2.2'), isTrue);
  });
}
