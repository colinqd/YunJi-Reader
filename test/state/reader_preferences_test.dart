import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yunji/models/reader_settings.dart';
import 'package:yunji/state/library_state.dart';
import 'package:yunji/state/reading_stats_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('已读取的偏好立即可用，快速写入以最后一次为准', () async {
    SharedPreferences.setMockInitialValues({'reader_brightness': 0.75});
    final prefs = await SharedPreferences.getInstance();
    final notifier = ReaderSettingsNotifier(preferences: prefs);
    addTearDown(notifier.dispose);
    expect(notifier.state.brightness, 0.75);
    notifier.updateSettings(notifier.state.copyWith(brightness: 0.55));
    notifier.setFontSize(22);
    notifier.updateSettings(notifier.state.copyWith(brightness: 0.65));
    await notifier.saveSettings();
    expect(prefs.getDouble('reader_brightness'), 0.65);
    expect(prefs.getDouble('reader_font_size'), 22);
  });

  test('没有显式清除时保留自定义 CSS', () {
    const settings = ReaderSettings(customCss: 'p { color: blue; }');
    expect(settings.copyWith(fontSize: 20).customCss, settings.customCss);
    expect(settings.copyWith(clearCustomCss: true).customCss, isNull);
  });

  test('分钟与页数同时启用时，两个目标都达成才算完成', () {
    const pending = DailyGoalProgress(
      todayMinutes: 40,
      goalMinutes: 30,
      todayPages: 3,
      goalPages: 6,
    );
    expect(pending.ratio, 0.5);
    expect(pending.isAchieved, isFalse);
    expect(
      const DailyGoalProgress(goalMinutes: 0, todayPages: 6, goalPages: 6)
          .isAchieved,
      isTrue,
    );
    expect(const DailyGoalProgress(goalMinutes: 0).isAchieved, isFalse);
  });
}
