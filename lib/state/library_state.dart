import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/library_service.dart';
import '../core/database/database.dart';
import '../core/platform/platform_path.dart';
import '../core/reader/font_manager.dart';
import '../core/reader/tts_service.dart';
import '../core/search/search_engine.dart' as search_engine;
import '../core/importer/importer.dart' as importer;
import '../models/book.dart';
import '../models/reader_settings.dart';

final _logger = Logger('LibraryState');

final libraryServiceProvider = AsyncNotifierProvider<LibraryServiceNotifier, LibraryService?>(
  () => LibraryServiceNotifier(),
);

class LibraryServiceNotifier extends AsyncNotifier<LibraryService?> {
  @override
  Future<LibraryService?> build() async {
    try {
      final coverDir = await PlatformPath.getCoverCacheDir();
      final cacheDir = await PlatformPath.getAppDataDir();
      final service = await LibraryService.getInstance(
        coverDir: coverDir,
        cacheDir: cacheDir,
      );
      return service;
    } catch (e, st) {
      // 若初始化失败（例如 FFI 库缺失），保持 null 并允许 UI 优雅降级
      // ignore: avoid_print
      print('LibraryService init failed: $e\n$st');
      // 尝试不依赖 coverDir 的简化初始化
      try {
        final cacheDir = await PlatformPath.getAppDataDir();
        final service = await LibraryService.getInstance(
          coverDir: cacheDir,
          cacheDir: cacheDir,
        );
        return service;
      } catch (e2, st2) {
        // ignore: avoid_print
        print('LibraryService fallback init also failed: $e2\n$st2');
        return null;
      }
    }
  }

  Future<void> initialize(String coverDir, String cacheDir) async {
    final service = await LibraryService.getInstance(
      coverDir: coverDir,
      cacheDir: cacheDir,
    );
    state = AsyncData(service);
  }

  /// 等待服务就绪；超时则抛出 TimeoutException
  Future<LibraryService?> waitForService({Duration timeout = const Duration(seconds: 10)}) async {
    // 强制读取 future，确保 build() 真的被触发/等到
    return await future.timeout(timeout);
  }

  Future<Book?> importBook(String filePath, {String? directoryId, List<String>? tags, String? fileUri}) async {
    // 始终通过 future 取值，避免 state 处于 loading 时被绕过
    final service = await future;
    if (service == null) return null;
    final book = await service.importBook(filePath, directoryId: directoryId, tags: tags, fileUri: fileUri);
    ref.invalidate(allBooksProvider);
    ref.invalidate(recentBooksProvider);
    return book;
  }

  Future<importer.BatchImportResult> importDirectory(
    String directoryPath, {
    String? directoryId,
    int concurrency = 4,
    importer.ImportProgressCallback? onProgress,
    importer.CancelToken? cancelToken,
  }) async {
    final service = await future;
    if (service == null) {
      return const importer.BatchImportResult(total: 0, succeeded: 0, failed: 0, duplicates: 0);
    }
    final result = await service.importDirectory(
      directoryPath,
      directoryId: directoryId,
      concurrency: concurrency,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    ref.invalidate(allBooksProvider);
    ref.invalidate(recentBooksProvider);
    return result;
  }

  Future<importer.BatchImportResult> autoImport({
    String? directoryId,
    importer.ImportProgressCallback? onProgress,
    importer.CancelToken? cancelToken,
  }) async {
    final service = await future;
    if (service == null) {
      return const importer.BatchImportResult(total: 0, succeeded: 0, failed: 0, duplicates: 0);
    }
    final result = await service.autoImport(directoryId: directoryId, onProgress: onProgress, cancelToken: cancelToken);
    ref.invalidate(allBooksProvider);
    ref.invalidate(recentBooksProvider);
    return result;
  }

  Stream<importer.ImportProgress> get importProgressStream {
    final service = state.valueOrNull;
    if (service == null) return const Stream.empty();
    return service.importProgressStream;
  }
}

final dbProvider = FutureProvider<AppDatabase>((ref) async {
  try {
    return AppDatabase.getInstance();
  } catch (e, st) {
    // ignore: avoid_print
    print('Database init failed: $e\n$st');
    rethrow;
  }
});

final recentBooksProvider = FutureProvider<List<BookUiModel>>((ref) async {
  try {
    final db = await ref.watch(dbProvider.future);
    final books = await db.getRecentBooks(limit: 20);
    return books.map((b) => BookUiModel.fromTable(b)).toList();
  } catch (e) {
    return [];
  }
});

/// 兼容旧名称：reader_page 中使用。
final libraryBooksProvider = Provider<AsyncValue<List<BookUiModel>>>((ref) {
  return ref.watch(allBooksProvider);
});

final favoriteBooksProvider = FutureProvider<List<BookUiModel>>((ref) async {
  try {
    final db = await ref.watch(dbProvider.future);
    final books = await db.getFavoriteBooks();
    return books.map((b) => BookUiModel.fromTable(b)).toList();
  } catch (e) {
    return [];
  }
});

final bookByIdProvider = FutureProvider.family<BookUiModel?, String>((ref, bookId) async {
  final db = await ref.watch(dbProvider.future);
  final book = await db.getBookById(bookId);
  if (book == null) return null;
  return BookUiModel.fromTable(book);
});

final readerSettingsProvider = StateNotifierProvider<ReaderSettingsNotifier, ReaderSettings>(
  (ref) => ReaderSettingsNotifier(),
);

/// 阅读器与语音设置页共享同一个 TTS 服务实例。
/// FlutterTts 的 MethodChannel 回调在全局唯一，创建第二个实例会覆盖回调。
/// ChangeNotifierProvider 会在 Provider 释放时自动调用 dispose。
final ttsServiceProvider = ChangeNotifierProvider<TtsService>(
  (ref) => TtsService(),
);

/// 是否已通过一次性购买解锁全部功能。
/// 启动时由 main.dart 根据本地激活码覆写初始值。
final proUnlockedProvider = StateProvider<bool>((ref) => false);

class ReaderSettingsNotifier extends StateNotifier<ReaderSettings> {
  ReaderSettingsNotifier({SharedPreferences? preferences})
      : super(const ReaderSettings()) {
    if (preferences == null) {
      _loadSettings();
    } else {
      _applySettings(preferences);
    }
  }

  bool _hasLocalChanges = false;
  Future<void> _pendingSave = Future<void>.value();

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted && !_hasLocalChanges) _applySettings(prefs);
    } catch (_) {}
  }

  void _applySettings(SharedPreferences prefs) {
    try {
      final fontFamily = prefs.getString('reader_font_family') ?? 'SystemDefault';
      final fontSize = prefs.getDouble('reader_font_size') ?? 16.0;
      final lineHeight = prefs.getDouble('reader_line_height') ?? 1.6;
      final paragraphSpacing = prefs.getDouble('reader_paragraph_spacing') ?? 8.0;
      final marginTop = prefs.getDouble('reader_margin_top') ?? 16.0;
      final marginBottom = prefs.getDouble('reader_margin_bottom') ?? 16.0;
      final marginLeft = prefs.getDouble('reader_margin_left') ?? 24.0;
      final marginRight = prefs.getDouble('reader_margin_right') ?? 24.0;
      final pageModeIndex = prefs.getInt('reader_page_mode') ?? 1;
      final pageTurnModeIndex = prefs.getInt('reader_page_turn_mode') ?? 1;
      final readerThemeIndex = prefs.getInt('reader_reader_theme') ?? 0;
      final themeModeIndex = prefs.getInt('reader_theme_mode') ?? 0;
      final brightness = prefs.getDouble('reader_brightness') ?? 1.0;
      final zoomLevel = prefs.getDouble('reader_zoom_level') ?? 1.0;
      final pageZoomLevel = prefs.getDouble('reader_page_zoom_level') ?? 1.0;
      final showProgressBar = prefs.getBool('reader_show_progress_bar') ?? true;
      final showBatteryTime = prefs.getBool('reader_show_battery_time') ?? true;
      final enableTts = prefs.getBool('reader_enable_tts') ?? false;
      final enableAutoScroll = prefs.getBool('reader_enable_auto_scroll') ?? false;
      final autoScrollSpeed = prefs.getDouble('reader_auto_scroll_speed') ?? 50.0;
      final autoOcrCurrentPage = prefs.getBool('reader_auto_ocr_current_page') ?? false;
      final ttsEngine = prefs.getString('reader_tts_engine');
      final ttsVoiceName = prefs.getString('reader_tts_voice_name');
      final ttsVoiceLocale = prefs.getString('reader_tts_voice_locale');
      final ttsSpeechRate = prefs.getDouble('reader_tts_speech_rate') ?? 0.5;
      final ocrRemoveWatermark = prefs.getBool('reader_ocr_remove_watermark') ?? false;
      final smartCenter = prefs.getBool('reader_smart_center') ?? true;
      final customFontPath = prefs.getString('reader_custom_font_path');
      final customFontFamily = prefs.getString('reader_custom_font_family');

      state = ReaderSettings(
        fontFamily: fontFamily,
        fontSize: fontSize,
        lineHeight: lineHeight,
        paragraphSpacing: paragraphSpacing,
        marginTop: marginTop,
        marginBottom: marginBottom,
        marginLeft: marginLeft,
        marginRight: marginRight,
        pageMode: PageMode.values[pageModeIndex.clamp(0, PageMode.values.length - 1)],
        pageTurnMode: PageTurnMode.values[
            pageTurnModeIndex.clamp(0, PageTurnMode.values.length - 1)],
        readerTheme: ReaderTheme.values[
            readerThemeIndex.clamp(0, ReaderTheme.values.length - 1)],
        themeMode: ReaderThemeMode.values[
            themeModeIndex.clamp(0, ReaderThemeMode.values.length - 1)],
        brightness: brightness,
        zoomLevel: zoomLevel.clamp(0.5, 3.0),
        pageZoomLevel: pageZoomLevel.clamp(0.5, 5.0),
        showProgressBar: showProgressBar,
        showBatteryTime: showBatteryTime,
        enableTts: enableTts,
        enableAutoScroll: enableAutoScroll,
        autoScrollSpeed: autoScrollSpeed,
        autoOcrCurrentPage: autoOcrCurrentPage,
        ttsEngine: (ttsEngine == null || ttsEngine.isEmpty) ? null : ttsEngine,
        ttsVoiceName: (ttsVoiceName == null || ttsVoiceName.isEmpty) ? null : ttsVoiceName,
        ttsVoiceLocale: (ttsVoiceLocale == null || ttsVoiceLocale.isEmpty) ? null : ttsVoiceLocale,
        ttsSpeechRate: ttsSpeechRate.clamp(0.3, 1.0),
        ocrRemoveWatermark: ocrRemoveWatermark,
        smartCenter: smartCenter,
        customFontPath: customFontPath,
        customFontFamily: customFontFamily,
      );
    } catch (_) {}
  }

  Future<void> _saveSettings() {
    _hasLocalChanges = true;
    final settings = state;
    _pendingSave = _pendingSave.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('reader_font_family', settings.fontFamily);
        await prefs.setDouble('reader_font_size', settings.fontSize);
        await prefs.setDouble('reader_line_height', settings.lineHeight);
        await prefs.setDouble('reader_paragraph_spacing', settings.paragraphSpacing);
        await prefs.setDouble('reader_margin_top', settings.marginTop);
        await prefs.setDouble('reader_margin_bottom', settings.marginBottom);
        await prefs.setDouble('reader_margin_left', settings.marginLeft);
        await prefs.setDouble('reader_margin_right', settings.marginRight);
        await prefs.setInt('reader_page_mode', settings.pageMode.index);
        await prefs.setInt('reader_page_turn_mode', settings.pageTurnMode.index);
        await prefs.setInt('reader_reader_theme', settings.readerTheme.index);
        await prefs.setInt('reader_theme_mode', settings.themeMode.index);
        await prefs.setDouble('reader_brightness', settings.brightness);
        await prefs.setDouble('reader_zoom_level', settings.zoomLevel);
        await prefs.setDouble('reader_page_zoom_level', settings.pageZoomLevel);
        await prefs.setBool('reader_show_progress_bar', settings.showProgressBar);
        await prefs.setBool('reader_show_battery_time', settings.showBatteryTime);
        await prefs.setBool('reader_enable_tts', settings.enableTts);
        await prefs.setBool('reader_enable_auto_scroll', settings.enableAutoScroll);
        await prefs.setDouble('reader_auto_scroll_speed', settings.autoScrollSpeed);
        await prefs.setBool('reader_auto_ocr_current_page', settings.autoOcrCurrentPage);
        await prefs.setString('reader_tts_engine', settings.ttsEngine ?? '');
        await prefs.setString('reader_tts_voice_name', settings.ttsVoiceName ?? '');
        await prefs.setString('reader_tts_voice_locale', settings.ttsVoiceLocale ?? '');
        await prefs.setDouble('reader_tts_speech_rate', settings.ttsSpeechRate);
        await prefs.setBool('reader_ocr_remove_watermark', settings.ocrRemoveWatermark);
        await prefs.setBool('reader_smart_center', settings.smartCenter);
        await prefs.setString('reader_custom_font_path', settings.customFontPath ?? '');
        await prefs.setString('reader_custom_font_family', settings.customFontFamily ?? '');
      } catch (error, stackTrace) {
        _logger.warning('Failed to save reader settings', error, stackTrace);
      }
    });
    return _pendingSave;
  }

  void updateSettings(ReaderSettings settings) {
    state = settings;
    _saveSettings();
  }

  void setFontSize(double size) {
    state = state.copyWith(fontSize: size.clamp(8.0, 36.0));
    _saveSettings();
  }

  void setLineHeight(double height) {
    state = state.copyWith(lineHeight: height.clamp(1.0, 3.0));
    _saveSettings();
  }

  void setPageMode(PageMode mode) {
    state = state.copyWith(pageMode: mode);
    _saveSettings();
  }

  void setReaderTheme(ReaderTheme theme) {
    state = state.copyWith(readerTheme: theme);
    _saveSettings();
  }

  void setFontFamily(String family) {
    state = state.copyWith(fontFamily: family);
    _saveSettings();
  }

  /// 导入并设置自定义字体
  Future<void> setCustomFont(String fontFilePath) async {
    final info = await FontManager.instance.importFont(fontFilePath);
    if (info == null) return;
    state = state.copyWith(
      customFontPath: info.filePath,
      customFontFamily: info.familyName,
    );
    _saveSettings();
  }

  /// 清除自定义字体设置(不删除文件)
  void clearCustomFont() {
    state = state.copyWith(clearCustomFont: true);
    _saveSettings();
  }

  /// 删除自定义字体文件并清除设置
  Future<void> removeCustomFont(String familyName) async {
    await FontManager.instance.deleteFont(familyName);
    if (state.customFontFamily == familyName) {
      state = state.copyWith(clearCustomFont: true);
      _saveSettings();
    }
  }

  void setZoomLevel(double level) {
    state = state.copyWith(zoomLevel: level.clamp(0.5, 3.0));
    _saveSettings();
  }

  /// 手势缩放过程中的实时更新：只改内存状态，不逐帧写偏好。
  void setZoomLevelLive(double level) {
    state = state.copyWith(zoomLevel: level.clamp(0.5, 3.0));
  }

  void setPageZoomLevel(double level) {
    state = state.copyWith(pageZoomLevel: level.clamp(0.5, 5.0));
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

  /// 设置朗读引擎；引擎变化后原音色不再有效，一并清除。
  void setTtsEngine(String? engine) {
    if (engine == null || engine.isEmpty) {
      state = state.copyWith(clearTtsEngine: true, clearTtsVoice: true);
    } else {
      state = state.copyWith(ttsEngine: engine, clearTtsVoice: true);
    }
    _saveSettings();
  }

  /// 设置朗读音色；传入空名称表示使用该引擎的默认音色。
  void setTtsVoice(String? name, String? locale) {
    if (name == null || name.isEmpty) {
      state = state.copyWith(clearTtsVoice: true);
    } else {
      state = state.copyWith(ttsVoiceName: name, ttsVoiceLocale: locale);
    }
    _saveSettings();
  }

  void setTtsSpeechRate(double rate) {
    state = state.copyWith(ttsSpeechRate: rate.clamp(0.3, 1.0));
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

  void setAutoOcrCurrentPage(bool enabled) {
    state = state.copyWith(autoOcrCurrentPage: enabled);
    _saveSettings();
  }

  void setOcrRemoveWatermark(bool enabled) {
    state = state.copyWith(ocrRemoveWatermark: enabled);
    _saveSettings();
  }

  void toggleSmartCenter() {
    state = state.copyWith(smartCenter: !state.smartCenter);
    _saveSettings();
  }

  /// 手动保存当前设置到 SharedPreferences
  Future<void> saveSettings() => _saveSettings();

  /// 从 SharedPreferences 重新加载设置
  Future<void> reloadSettings() => _loadSettings();
}

final selectedBooksProvider = StateNotifierProvider<SelectedBooksNotifier, Set<String>>(
  (ref) => SelectedBooksNotifier(),
);

/// 书架目录多选状态（与书籍多选相互独立）。
final selectedDirectoriesProvider = StateProvider<Set<String>>((ref) => {});

class SelectedBooksNotifier extends StateNotifier<Set<String>> {
  SelectedBooksNotifier() : super({});

  bool get isSelecting => state.isNotEmpty;

  void toggleSelection(String bookId) {
    if (state.contains(bookId)) {
      state = {...state}..remove(bookId);
    } else {
      state = {...state, bookId};
    }
  }

  void selectAll(List<String> bookIds) {
    state = bookIds.toSet();
  }

  void clearSelection() {
    state = {};
  }

  /// 从选择集合中移除指定书籍（不触发 toggle 加入）
  void removeFromSelection(String bookId) {
    if (state.contains(bookId)) {
      state = {...state}..remove(bookId);
    }
  }
}

final bookmarksProvider = FutureProvider.family<List<Bookmark>, String>((ref, bookId) async {
  final service = ref.watch(libraryServiceProvider).valueOrNull;
  if (service == null) return [];
  return service.getBookmarks(bookId);
});

final highlightsProvider = FutureProvider.family<List<Highlight>, String>((ref, bookId) async {
  final service = ref.watch(libraryServiceProvider).valueOrNull;
  if (service == null) return [];
  return service.getHighlights(bookId);
});

final searchResultsProvider = StateNotifierProvider.autoDispose<SearchNotifier,
    AsyncValue<List<search_engine.SearchResult>>>((ref) {
  return SearchNotifier((query) async {
    final service = await ref.read(libraryServiceProvider.future);
    return service == null ? [] : await service.search(query);
  });
});

class SearchNotifier
    extends StateNotifier<AsyncValue<List<search_engine.SearchResult>>> {
  final Future<List<search_engine.SearchResult>> Function(String) _search;
  Timer? _debounceTimer;
  int _requestId = 0;

  SearchNotifier(this._search) : super(const AsyncData([]));

  void search(String query) {
    final requestId = ++_requestId;
    _debounceTimer?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      state = const AsyncData([]);
      return;
    }
    _debounceTimer = Timer(
      const Duration(milliseconds: 300),
      () => _performSearch(trimmed, requestId),
    );
    state = const AsyncLoading();
  }

  Future<void> _performSearch(String query, int requestId) async {
    try {
      final results = await _search(query);
      if (mounted && requestId == _requestId) state = AsyncData(results);
    } catch (e, st) {
      if (mounted && requestId == _requestId) state = AsyncError(e, st);
    }
  }

  @override
  void dispose() {
    ++_requestId;
    _debounceTimer?.cancel();
    super.dispose();
  }
}

// 设置相关 provider 已移至 settings_state.dart，通过 export 导出

final watchedDirectoriesProvider = FutureProvider<List<WatchedDirectory>>((ref) async {
  final service = ref.watch(libraryServiceProvider).valueOrNull;
  if (service == null) return [];
  return service.getWatchedDirectories();
});

// ============================================================
// 目录浏览（统一文件管理器风格）
// ============================================================

/// 当前浏览的目录 ID（null = 根目录级别，显示根目录列表 + 未分类书籍）
final browsingDirectoryProvider = StateProvider<String?>((ref) => null);

/// 根目录列表
final rootDirectoriesProvider = StreamProvider<List<Directory>>((ref) async* {
  try {
    final db = await ref.watch(dbProvider.future);
    yield* db.watchRootDirectories();
  } catch (e) {
    yield [];
  }
});

/// 子目录列表（实时流：任何变动自动刷新）
final childDirectoriesProvider = StreamProvider.family<List<Directory>, String>((ref, parentId) async* {
  try {
    final db = await ref.watch(dbProvider.future);
    yield* db.watchChildDirectories(parentId);
  } catch (e) {
    yield [];
  }
});

/// 根据 ID 获取单个目录（实时流）
final directoryByIdProvider = StreamProvider.family<Directory?, String>((ref, id) async* {
  try {
    final db = await ref.watch(dbProvider.future);
    yield* db.watchDirectoryById(id);
  } catch (e) {
    yield null;
  }
});

/// 目录下的所有书籍（实时流：单条 SQL JOIN，消除 N+1 查询）
final directoryBooksProvider = StreamProvider.family<List<BookUiModel>, String>((ref, directoryId) async* {
  try {
    final db = await ref.watch(dbProvider.future);
    await for (final books in db.watchBooksInDirectory(directoryId)) {
      yield books.map((b) => BookUiModel.fromTable(b)).toList();
    }
  } catch (e) {
    yield [];
  }
});

/// 播放列表概览（实时流：列表 + 条目数）
final playlistsProvider = StreamProvider<List<PlaylistSummary>>((ref) async* {
  try {
    final db = await ref.watch(dbProvider.future);
    yield* db.watchPlaylists();
  } catch (e) {
    yield [];
  }
});

/// 单个播放列表（实时流）
final playlistByIdProvider = StreamProvider.family<Playlist?, String>((ref, id) async* {
  try {
    final db = await ref.watch(dbProvider.future);
    yield* db.watchPlaylistById(id);
  } catch (e) {
    yield null;
  }
});

/// 播放列表条目（实时流：按 sortOrder 排序）
final playlistItemsProvider =
    StreamProvider.family<List<BookUiModel>, String>((ref, playlistId) async* {
  try {
    final db = await ref.watch(dbProvider.future);
    await for (final books in db.watchPlaylistItems(playlistId)) {
      yield books.map((b) => BookUiModel.fromTable(b)).toList();
    }
  } catch (e) {
    yield [];
  }
});

/// 所有书籍列表（实时流）
final allBooksProvider = StreamProvider<List<BookUiModel>>((ref) async* {
  try {
    final db = await ref.watch(dbProvider.future);
    await for (final books in db.watchAllBooks()) {
      yield books.map((b) => BookUiModel.fromTable(b)).toList();
    }
  } catch (e) {
    yield [];
  }
});

/// 所有已分类的书籍 ID（实时流：任何书籍/书架变动都会触发更新）
final classifiedBookIdsProvider = StreamProvider<Set<String>>((ref) async* {
  try {
    final db = await ref.watch(dbProvider.future);
    yield* db.watchClassifiedBookIds();
  } catch (e) {
    yield <String>{};
  }
});

/// 未分类的书籍（实时流：所有书籍 - 已分类书籍）
final unclassifiedBooksProvider = StreamProvider<List<BookUiModel>>((ref) async* {
  try {
    final db = await ref.watch(dbProvider.future);
    await for (final books in db.watchUnclassifiedBooks()) {
      yield books.map((b) => BookUiModel.fromTable(b)).toList();
    }
  } catch (e) {
    yield [];
  }
});

// 兼容 SharedPreferences 的异步实例获取
class SharedPreferencesAsync {
  SharedPreferencesAsync._();
  static SharedPreferencesAsync? _instance;
  static SharedPreferencesAsync get instance {
    _instance ??= SharedPreferencesAsync._();
    return _instance!;
  }
  Future<List<String>?> getStringList(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(key);
  }
  Future<bool> setStringList(String key, List<String> value) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.setStringList(key, value);
  }
}