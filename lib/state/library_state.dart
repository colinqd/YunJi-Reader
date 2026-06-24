import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/library_service.dart';
import '../core/database/database.dart';
import '../core/platform/platform_path.dart';
import '../core/search/search_engine.dart' as search_engine;
import '../core/importer/importer.dart' as importer;
import '../models/book.dart';
import '../models/reader_settings.dart';
import 'settings_state.dart'; // 导入持久化设置 provider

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

  Future<Book?> importBook(String filePath, {String? bookshelfId, List<String>? tags}) async {
    // 始终通过 future 取值，避免 state 处于 loading 时被绕过
    final service = await future;
    if (service == null) return null;
    final book = await service.importBook(filePath, bookshelfId: bookshelfId, tags: tags);
    ref.invalidate(allBooksProvider);
    ref.invalidate(recentBooksProvider);
    return book;
  }

  Future<importer.BatchImportResult> importDirectory(
    String directoryPath, {
    String? bookshelfId,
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
      bookshelfId: bookshelfId,
      concurrency: concurrency,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    ref.invalidate(allBooksProvider);
    ref.invalidate(recentBooksProvider);
    return result;
  }

  Future<importer.BatchImportResult> autoImport({
    String? bookshelfId,
    importer.ImportProgressCallback? onProgress,
    importer.CancelToken? cancelToken,
  }) async {
    final service = await future;
    if (service == null) {
      return const importer.BatchImportResult(total: 0, succeeded: 0, failed: 0, duplicates: 0);
    }
    final result = await service.autoImport(bookshelfId: bookshelfId, onProgress: onProgress, cancelToken: cancelToken);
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

class ReaderSettingsNotifier extends StateNotifier<ReaderSettings> {
  ReaderSettingsNotifier() : super(const ReaderSettings()) {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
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
      final showProgressBar = prefs.getBool('reader_show_progress_bar') ?? true;
      final showBatteryTime = prefs.getBool('reader_show_battery_time') ?? true;
      final enableTts = prefs.getBool('reader_enable_tts') ?? false;
      final enableAutoScroll = prefs.getBool('reader_enable_auto_scroll') ?? false;
      final autoScrollSpeed = prefs.getDouble('reader_auto_scroll_speed') ?? 50.0;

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
      await prefs.setString('reader_font_family', state.fontFamily);
      await prefs.setDouble('reader_font_size', state.fontSize);
      await prefs.setDouble('reader_line_height', state.lineHeight);
      await prefs.setDouble('reader_paragraph_spacing', state.paragraphSpacing);
      await prefs.setDouble('reader_margin_top', state.marginTop);
      await prefs.setDouble('reader_margin_bottom', state.marginBottom);
      await prefs.setDouble('reader_margin_left', state.marginLeft);
      await prefs.setDouble('reader_margin_right', state.marginRight);
      await prefs.setInt('reader_page_mode', state.pageMode.index);
      await prefs.setInt('reader_page_turn_mode', state.pageTurnMode.index);
      await prefs.setInt('reader_reader_theme', state.readerTheme.index);
      await prefs.setInt('reader_theme_mode', state.themeMode.index);
      await prefs.setDouble('reader_brightness', state.brightness);
      await prefs.setDouble('reader_zoom_level', state.zoomLevel);
      await prefs.setBool('reader_show_progress_bar', state.showProgressBar);
      await prefs.setBool('reader_show_battery_time', state.showBatteryTime);
      await prefs.setBool('reader_enable_tts', state.enableTts);
      await prefs.setBool('reader_enable_auto_scroll', state.enableAutoScroll);
      await prefs.setDouble('reader_auto_scroll_speed', state.autoScrollSpeed);
    } catch (_) {}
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

  void setZoomLevel(double level) {
    state = state.copyWith(zoomLevel: level.clamp(0.5, 3.0));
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

  /// 手动保存当前设置到 SharedPreferences
  Future<void> saveSettings() => _saveSettings();

  /// 从 SharedPreferences 重新加载设置
  Future<void> reloadSettings() => _loadSettings();
}

final selectedBooksProvider = StateNotifierProvider<SelectedBooksNotifier, Set<String>>(
  (ref) => SelectedBooksNotifier(),
);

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
}

final bookshelfProvider = FutureProvider<List<Bookshelve>>((ref) async {
  final service = ref.watch(libraryServiceProvider).valueOrNull;
  if (service == null) return [];
  return service.getBookshelves();
});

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

final searchResultsProvider = StateNotifierProvider<SearchNotifier, AsyncValue<List<search_engine.SearchResult>>>(
  (ref) => SearchNotifier(ref),
);

class SearchNotifier extends StateNotifier<AsyncValue<List<search_engine.SearchResult>>> {
  final Ref _ref;
  Timer? _debounceTimer;

  SearchNotifier(this._ref) : super(const AsyncData([]));

  void search(String query) {
    _debounceTimer?.cancel();
    if (query.trim().isEmpty) {
      state = const AsyncData([]);
      return;
    }
    _debounceTimer = Timer(const Duration(milliseconds: 300), () => _performSearch(query));
  }

  Future<void> _performSearch(String query) async {
    state = const AsyncLoading();
    try {
      final service = _ref.read(libraryServiceProvider).valueOrNull;
      if (service == null) {
        state = const AsyncData([]);
        return;
      }
      final results = await service.search(query);
      state = AsyncData(results);
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  @override
  void dispose() {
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
// 书架分类
// ============================================================

final currentBookshelfIdProvider = StateProvider<String?>((ref) => null);

final bookshelfBooksProvider = FutureProvider.family<List<BookUiModel>, String?>((ref, bookshelfId) async {
  try {
    final db = await ref.watch(dbProvider.future);
    if (bookshelfId == null) {
      final books = await db.getAllBooks();
      return books.map((b) => BookUiModel.fromTable(b)).toList();
    }
    final books = await db.getBooksInBookshelf(bookshelfId);
    return books.map((b) => BookUiModel.fromTable(b)).toList();
  } catch (e) {
    return [];
  }
});

final bookshelfListProvider = FutureProvider<List<Bookshelve>>((ref) async {
  final service = ref.watch(libraryServiceProvider).valueOrNull;
  if (service == null) return [];
  final shelves = await service.getBookshelves();
  if (shelves.isEmpty) {
    final shelf = await service.createBookshelf('默认');
    return [shelf];
  }
  return shelves;
});

// ============================================================
// 目录层级浏览状态
// ============================================================

/// 当前浏览的目录ID（null = 根层级）
final currentDirectoryIdProvider = StateProvider<String?>((ref) => null);

/// 目录面包屑导航栈：从根到当前目录的路径
final directoryBreadcrumbProvider = StateProvider<List<BreadcrumbItem>>((ref) => []);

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

/// 目录下的书架列表（实时流）
final directoryBookshelvesProvider = StreamProvider.family<List<Bookshelve>, String>((ref, directoryId) async* {
  try {
    final db = await ref.watch(dbProvider.future);
    yield* db.watchBookshelvesByDirectory(directoryId);
  } catch (e) {
    yield [];
  }
});

/// 书架中的书籍数量
final bookshelfBookCountProvider = FutureProvider.family<int, String>((ref, shelfId) async {
  try {
    final db = await ref.watch(dbProvider.future);
    final books = await db.getBooksInBookshelf(shelfId);
    return books.length;
  } catch (_) {
    return 0;
  }
});

/// 目录下的所有书籍（实时流：通过 directory→bookshelves→books 链路获取）
final directoryBooksProvider = StreamProvider.family<List<BookUiModel>, String>((ref, directoryId) async* {
  try {
    final db = await ref.watch(dbProvider.future);
    final shelvesStream = db.watchBookshelvesByDirectory(directoryId);
    await for (final shelves in shelvesStream) {
      final allBooks = <BookUiModel>[];
      for (final shelf in shelves) {
        final books = await db.getBooksInBookshelf(shelf.id);
        allBooks.addAll(books.map((b) => BookUiModel.fromTable(b)));
      }
      yield allBooks;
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
    // 初次计算
    final allDirs = await _collectAllDirectories(db);
    final initial = <String>{};
    for (final dir in allDirs) {
      final shelves = await db.getBookshelvesByDirectory(dir.id);
      for (final shelf in shelves) {
        final books = await db.getBooksInBookshelf(shelf.id);
        initial.addAll(books.map((b) => b.id));
      }
    }
    yield initial;
    // 监听所有书籍变化，触发重新计算
    await for (final _ in db.watchAllBooks()) {
      final allDirs2 = await _collectAllDirectories(db);
      final newIds = <String>{};
      for (final dir in allDirs2) {
        final shelves = await db.getBookshelvesByDirectory(dir.id);
        for (final shelf in shelves) {
          final books = await db.getBooksInBookshelf(shelf.id);
          newIds.addAll(books.map((b) => b.id));
        }
      }
      yield newIds;
    }
  } catch (e) {
    yield <String>{};
  }
});

/// 未分类的书籍（实时流：所有书籍 - 已分类书籍）
final unclassifiedBooksProvider = StreamProvider<List<BookUiModel>>((ref) async* {
  try {
    final db = await ref.watch(dbProvider.future);
    await for (final books in db.watchAllBooks()) {
      // 重新计算已分类 ID
      final allDirs = await _collectAllDirectories(db);
      final classifiedIds = <String>{};
      for (final dir in allDirs) {
        final shelves = await db.getBookshelvesByDirectory(dir.id);
        for (final shelf in shelves) {
          final shelfBooks = await db.getBooksInBookshelf(shelf.id);
          classifiedIds.addAll(shelfBooks.map((b) => b.id));
        }
      }
      yield books
          .where((b) => !classifiedIds.contains(b.id))
          .map((b) => BookUiModel.fromTable(b))
          .toList();
    }
  } catch (e) {
    yield [];
  }
});

/// 递归收集所有目录
Future<List<Directory>> _collectAllDirectories(AppDatabase db) async {
  final roots = await db.getRootDirectories();
  final all = <Directory>[...roots];
  await _collectSubDirs(db, all, roots);
  return all;
}

Future<void> _collectSubDirs(AppDatabase db, List<Directory> collected, List<Directory> parents) async {
  for (final parent in parents) {
    final children = await db.getChildDirectories(parent.id);
    collected.addAll(children);
    if (children.isNotEmpty) {
      await _collectSubDirs(db, collected, children);
    }
  }
}

/// 未分类书籍（不在任何目录下的书籍） - 已在上面定义为 StreamProvider
// （已移到上方，实时流版本）

class BreadcrumbItem {
  final String id;
  final String name;
  const BreadcrumbItem({required this.id, required this.name});
}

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