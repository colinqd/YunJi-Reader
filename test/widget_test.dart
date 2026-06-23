// 基础 widget 冒烟测试。
// 仅做启动 + 渲染检查，验证应用入口可正常构建。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:yunji/app.dart';

void main() {
  testWidgets('App boots without throwing', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: App(router: buildRouter()),
      ),
    );
    // 给异步初始化一帧时间
    await tester.pump(const Duration(milliseconds: 200));
    // 验证至少渲染出一棵 widget 树（无异常）
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
