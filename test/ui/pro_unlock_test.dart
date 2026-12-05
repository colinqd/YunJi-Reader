import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yunji/core/license/license_service.dart';
import 'package:yunji/state/library_state.dart';
import 'package:yunji/ui/widgets/pro_unlock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget buildApp(void Function(BuildContext, WidgetRef) onTap) {
    return ProviderScope(
      child: MaterialApp(
        home: Consumer(
          builder: (context, ref, child) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => onTap(context, ref),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('取消激活码输入不会抛出异常', (tester) async {
    await tester.pumpWidget(buildApp((context, ref) => activatePro(context, ref)));

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.text('输入激活码'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('输入激活码'), findsNothing);
  });

  testWidgets('有效激活码可以解锁', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final code = 'YJ1-ABCD2345EFGH-${LicenseService.sign('ABCD2345EFGH')}';
    late WidgetRef capturedRef;
    await tester.pumpWidget(buildApp((context, ref) {
      capturedRef = ref;
      activatePro(context, ref);
    }));

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), code);
    await tester.tap(find.text('激活'));
    await tester.pumpAndSettle();

    expect(capturedRef.read(proUnlockedProvider), isTrue);
  });
}
