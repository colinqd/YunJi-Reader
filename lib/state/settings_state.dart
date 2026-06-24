import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ============================================================
// 书架布局模式
// ============================================================

/// 页面布局模式：true = 网格视图, false = 列表视图
final pageLayoutModeProvider = StateNotifierProvider<LayoutModeNotifier, bool>(
  (ref) => LayoutModeNotifier(),
);

class LayoutModeNotifier extends StateNotifier<bool> {
  static const _key = 'bookshelf_layout_mode';

  LayoutModeNotifier() : super(false) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = prefs.getBool(_key) ?? false;
    } catch (_) {}
  }

  Future<void> toggle() async {
    state = !state;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, state);
    } catch (_) {}
  }

  Future<void> set(bool value) async {
    state = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (_) {}
  }
}

// ============================================================
// 书架布局密度模式
// ============================================================

enum BookshelfDensity { compact, comfortable, coverOnly, adaptive }

final bookshelfDensityProvider = StateNotifierProvider<DensityNotifier, BookshelfDensity>(
  (ref) => DensityNotifier(),
);

class DensityNotifier extends StateNotifier<BookshelfDensity> {
  static const _key = 'bookshelf_density';

  DensityNotifier() : super(BookshelfDensity.comfortable) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final index = prefs.getInt(_key) ?? 1; // 默认 comfortable
      state = BookshelfDensity.values[index.clamp(0, BookshelfDensity.values.length - 1)];
    } catch (_) {}
  }

  Future<void> set(BookshelfDensity value) async {
    state = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_key, value.index);
    } catch (_) {}
  }
}

// ============================================================
// 书架分组模式
// ============================================================

enum BookshelfGroupMode { none, byFormat, byImportTime }

final bookshelfGroupProvider = StateNotifierProvider<GroupModeNotifier, BookshelfGroupMode>(
  (ref) => GroupModeNotifier(),
);

class GroupModeNotifier extends StateNotifier<BookshelfGroupMode> {
  static const _key = 'bookshelf_group_mode';

  GroupModeNotifier() : super(BookshelfGroupMode.none) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final index = prefs.getInt(_key) ?? 0;
      state = BookshelfGroupMode.values[index.clamp(0, BookshelfGroupMode.values.length - 1)];
    } catch (_) {}
  }

  Future<void> set(BookshelfGroupMode value) async {
    state = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_key, value.index);
    } catch (_) {}
  }
}

// ============================================================
// 书架排序顺序
// ============================================================

/// 排序顺序：false = 升序, true = 降序
final bookshelfSortOrderProvider = StateNotifierProvider<SortOrderNotifier, bool>(
  (ref) => SortOrderNotifier(),
);

class SortOrderNotifier extends StateNotifier<bool> {
  static const _key = 'bookshelf_sort_desc';

  SortOrderNotifier() : super(false) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = prefs.getBool(_key) ?? false;
    } catch (_) {}
  }

  Future<void> toggle() async {
    state = !state;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, state);
    } catch (_) {}
  }

  Future<void> set(bool value) async {
    state = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (_) {}
  }
}

// ============================================================
// 目录展开状态持久化
// ============================================================

/// 根目录展开状态
final rootDirectoryExpandedProvider = StateNotifierProvider<ExpandedDirsNotifier, Set<String>>(
  (ref) => ExpandedDirsNotifier('root_expanded_dirs'),
);

/// 通用目录展开状态（用于目录树）
final directoryExpandedStateProvider = StateNotifierProvider<ExpandedDirsNotifier, Set<String>>(
  (ref) => ExpandedDirsNotifier('directory_expanded_state'),
);

class ExpandedDirsNotifier extends StateNotifier<Set<String>> {
  final String _prefsKey;

  ExpandedDirsNotifier(this._prefsKey) : super({}) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_prefsKey) ?? [];
    state = list.toSet();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefsKey, state.toList());
  }

  void toggle(String dirId) {
    if (state.contains(dirId)) {
      state = state.difference({dirId});
    } else {
      state = state.union({dirId});
    }
    _save();
  }

  void expand(String dirId) {
    if (!state.contains(dirId)) {
      state = state.union({dirId});
      _save();
    }
  }

  void collapse(String dirId) {
    if (state.contains(dirId)) {
      state = state.difference({dirId});
      _save();
    }
  }
}