import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/reader_settings.dart';

class SettingsNotifier extends Notifier<ReaderSettings> {
  @override
  ReaderSettings build() {
    return const ReaderSettings();
  }

  void resetAll() {
    state = const ReaderSettings();
  }

  void setFontFamily(String fontFamily) {
    state = state.copyWith(fontFamily: fontFamily);
  }

  void setFontSize(double fontSize) {
    state = state.copyWith(fontSize: fontSize.clamp(10.0, 48.0));
  }

  void increaseFontSize() {
    setFontSize(state.fontSize + 2.0);
  }

  void decreaseFontSize() {
    setFontSize(state.fontSize - 2.0);
  }

  void setLineHeight(double lineHeight) {
    state = state.copyWith(lineHeight: lineHeight.clamp(1.0, 3.0));
  }

  void setParagraphSpacing(double spacing) {
    state = state.copyWith(paragraphSpacing: spacing.clamp(0.0, 32.0));
  }

  void setMargins({
    double? left,
    double? right,
    double? top,
    double? bottom,
  }) {
    state = state.copyWith(
      marginLeft: left?.clamp(0.0, 80.0),
      marginRight: right?.clamp(0.0, 80.0),
      marginTop: top?.clamp(0.0, 60.0),
      marginBottom: bottom?.clamp(0.0, 60.0),
    );
  }

  void setThemeMode(ReaderThemeMode themeMode) {
    state = state.copyWith(themeMode: themeMode);
  }

  void cycleThemeMode() {
    const modes = ReaderThemeMode.values;
    final next = modes[(modes.indexOf(state.themeMode) + 1) % modes.length];
    state = state.copyWith(themeMode: next);
  }

  void setBrightness(double brightness) {
    state = state.copyWith(brightness: brightness.clamp(0.1, 1.0));
  }

  void setPageTurnMode(PageTurnMode mode) {
    state = state.copyWith(pageTurnMode: mode);
  }

  void toggleProgressBar() {
    state = state.copyWith(showProgressBar: !state.showProgressBar);
  }

  void toggleBatteryTime() {
    state = state.copyWith(showBatteryTime: !state.showBatteryTime);
  }

  void setTtsEnabled(bool enabled) {
    state = state.copyWith(enableTts: enabled);
  }

  void setAutoScrollEnabled(bool enabled) {
    state = state.copyWith(enableAutoScroll: enabled);
  }

  void setAutoScrollSpeed(double speed) {
    state = state.copyWith(autoScrollSpeed: speed.clamp(10.0, 200.0));
  }

  void loadSettings(ReaderSettings settings) {
    state = settings;
  }
}

final settingsNotifierProvider = NotifierProvider<SettingsNotifier, ReaderSettings>(
  SettingsNotifier.new,
);

/// 应用 locale Provider（默认中文）。
final localeProvider = StateProvider<Locale>((ref) {
  return const Locale('zh', 'CN');
});

/// 自动扫描开关
final autoScanEnabledProvider = StateProvider<bool>((ref) => false);