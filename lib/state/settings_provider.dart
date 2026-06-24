import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/reader_settings.dart';

class SettingsNotifier extends Notifier<ReaderSettings> {
  static const _keyPrefix = 'reader_';

  @override
  ReaderSettings build() {
    _loadSettings();
    return const ReaderSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final fontFamily = prefs.getString('${_keyPrefix}font_family') ?? 'SystemDefault';
      final fontSize = prefs.getDouble('${_keyPrefix}font_size') ?? 16.0;
      final lineHeight = prefs.getDouble('${_keyPrefix}line_height') ?? 1.6;
      final paragraphSpacing = prefs.getDouble('${_keyPrefix}paragraph_spacing') ?? 8.0;
      final marginLeft = prefs.getDouble('${_keyPrefix}margin_left') ?? 24.0;
      final marginRight = prefs.getDouble('${_keyPrefix}margin_right') ?? 24.0;
      final marginTop = prefs.getDouble('${_keyPrefix}margin_top') ?? 16.0;
      final marginBottom = prefs.getDouble('${_keyPrefix}margin_bottom') ?? 16.0;
      final brightness = prefs.getDouble('${_keyPrefix}brightness') ?? 1.0;
      final zoomLevel = prefs.getDouble('${_keyPrefix}zoom_level') ?? 1.0;
      final showProgressBar = prefs.getBool('${_keyPrefix}show_progress_bar') ?? true;
      final showBatteryTime = prefs.getBool('${_keyPrefix}show_battery_time') ?? true;
      final enableTts = prefs.getBool('${_keyPrefix}enable_tts') ?? false;
      final enableAutoScroll = prefs.getBool('${_keyPrefix}enable_auto_scroll') ?? false;
      final autoScrollSpeed = prefs.getDouble('${_keyPrefix}auto_scroll_speed') ?? 50.0;
      final pageModeIndex = prefs.getInt('${_keyPrefix}page_mode') ?? 1;
      final pageTurnModeIndex = prefs.getInt('${_keyPrefix}page_turn_mode') ?? 1;
      final readerThemeIndex = prefs.getInt('${_keyPrefix}reader_theme') ?? 0;
      final themeModeIndex = prefs.getInt('${_keyPrefix}theme_mode') ?? 0;

      state = ReaderSettings(
        fontFamily: fontFamily,
        fontSize: fontSize,
        lineHeight: lineHeight,
        paragraphSpacing: paragraphSpacing,
        marginLeft: marginLeft,
        marginRight: marginRight,
        marginTop: marginTop,
        marginBottom: marginBottom,
        pageMode: PageMode.values[pageModeIndex.clamp(0, PageMode.values.length - 1)],
        pageTurnMode: PageTurnMode.values[pageTurnModeIndex.clamp(0, PageTurnMode.values.length - 1)],
        readerTheme: ReaderTheme.values[readerThemeIndex.clamp(0, ReaderTheme.values.length - 1)],
        themeMode: ReaderThemeMode.values[themeModeIndex.clamp(0, ReaderThemeMode.values.length - 1)],
        brightness: brightness,
        zoomLevel: zoomLevel.clamp(0.5, 3.0),
        showProgressBar: showProgressBar,
        showBatteryTime: showBatteryTime,
        enableTts: enableTts,
        enableAutoScroll: enableAutoScroll,
        autoScrollSpeed: autoScrollSpeed,
      );
    } catch (_) {}
  }

  Future<void> _saveSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('${_keyPrefix}font_family', state.fontFamily);
      await prefs.setDouble('${_keyPrefix}font_size', state.fontSize);
      await prefs.setDouble('${_keyPrefix}line_height', state.lineHeight);
      await prefs.setDouble('${_keyPrefix}paragraph_spacing', state.paragraphSpacing);
      await prefs.setDouble('${_keyPrefix}margin_left', state.marginLeft);
      await prefs.setDouble('${_keyPrefix}margin_right', state.marginRight);
      await prefs.setDouble('${_keyPrefix}margin_top', state.marginTop);
      await prefs.setDouble('${_keyPrefix}margin_bottom', state.marginBottom);
      await prefs.setDouble('${_keyPrefix}brightness', state.brightness);
      await prefs.setDouble('${_keyPrefix}zoom_level', state.zoomLevel);
      await prefs.setBool('${_keyPrefix}show_progress_bar', state.showProgressBar);
      await prefs.setBool('${_keyPrefix}show_battery_time', state.showBatteryTime);
      await prefs.setBool('${_keyPrefix}enable_tts', state.enableTts);
      await prefs.setBool('${_keyPrefix}enable_auto_scroll', state.enableAutoScroll);
      await prefs.setDouble('${_keyPrefix}auto_scroll_speed', state.autoScrollSpeed);
      await prefs.setInt('${_keyPrefix}page_mode', state.pageMode.index);
      await prefs.setInt('${_keyPrefix}page_turn_mode', state.pageTurnMode.index);
      await prefs.setInt('${_keyPrefix}reader_theme', state.readerTheme.index);
      await prefs.setInt('${_keyPrefix}theme_mode', state.themeMode.index);
    } catch (_) {}
  }

  void resetAll() {
    state = const ReaderSettings();
    _saveSettings();
  }

  void setFontFamily(String fontFamily) {
    state = state.copyWith(fontFamily: fontFamily);
    _saveSettings();
  }

  void setFontSize(double fontSize) {
    state = state.copyWith(fontSize: fontSize.clamp(10.0, 48.0));
    _saveSettings();
  }

  void increaseFontSize() {
    setFontSize(state.fontSize + 2.0);
  }

  void decreaseFontSize() {
    setFontSize(state.fontSize - 2.0);
  }

  void setLineHeight(double lineHeight) {
    state = state.copyWith(lineHeight: lineHeight.clamp(1.0, 3.0));
    _saveSettings();
  }

  void setParagraphSpacing(double spacing) {
    state = state.copyWith(paragraphSpacing: spacing.clamp(0.0, 32.0));
    _saveSettings();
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
    _saveSettings();
  }

  void setThemeMode(ReaderThemeMode themeMode) {
    state = state.copyWith(themeMode: themeMode);
    _saveSettings();
  }

  void cycleThemeMode() {
    const modes = ReaderThemeMode.values;
    final next = modes[(modes.indexOf(state.themeMode) + 1) % modes.length];
    state = state.copyWith(themeMode: next);
    _saveSettings();
  }

  void setBrightness(double brightness) {
    state = state.copyWith(brightness: brightness.clamp(0.1, 1.0));
    _saveSettings();
  }

  void setPageTurnMode(PageTurnMode mode) {
    state = state.copyWith(pageTurnMode: mode);
    _saveSettings();
  }

  void toggleProgressBar() {
    state = state.copyWith(showProgressBar: !state.showProgressBar);
    _saveSettings();
  }

  void toggleBatteryTime() {
    state = state.copyWith(showBatteryTime: !state.showBatteryTime);
    _saveSettings();
  }

  void setTtsEnabled(bool enabled) {
    state = state.copyWith(enableTts: enabled);
    _saveSettings();
  }

  void setAutoScrollEnabled(bool enabled) {
    state = state.copyWith(enableAutoScroll: enabled);
    _saveSettings();
  }

  void setAutoScrollSpeed(double speed) {
    state = state.copyWith(autoScrollSpeed: speed.clamp(10.0, 200.0));
    _saveSettings();
  }

  void loadSettings(ReaderSettings settings) {
    state = settings;
    _saveSettings();
  }
}

final settingsNotifierProvider = NotifierProvider<SettingsNotifier, ReaderSettings>(
  SettingsNotifier.new,
);

/// 应用 locale Provider（默认中文，持久化到 SharedPreferences）
final localeProvider =
    StateNotifierProvider<LocaleNotifier, Locale>(
  (ref) => LocaleNotifier(),
);

class LocaleNotifier extends StateNotifier<Locale> {
  static const _key = 'app_locale';

  LocaleNotifier() : super(const Locale('zh', 'CN')) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_key);
    if (code == null || code.isEmpty) return;
    final parts = code.split('_');
    if (parts.length == 1) {
      state = Locale(parts[0]);
    } else if (parts.length >= 2) {
      state = Locale(parts[0], parts[1]);
    }
  }

  Future<void> set(Locale locale) async {
    state = locale;
    final prefs = await SharedPreferences.getInstance();
    final code = locale.countryCode == null || locale.countryCode!.isEmpty
        ? locale.languageCode
        : '${locale.languageCode}_${locale.countryCode}';
    await prefs.setString(_key, code);
  }
}

/// 自动扫描开关（持久化到 SharedPreferences）
final autoScanEnabledProvider =
    StateNotifierProvider<AutoScanNotifier, bool>(
  (ref) => AutoScanNotifier(),
);

class AutoScanNotifier extends StateNotifier<bool> {
  static const _key = 'auto_scan_enabled';

  AutoScanNotifier() : super(false) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getBool(_key) ?? false;
  }

  Future<void> set(bool value) async {
    state = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
  }
}