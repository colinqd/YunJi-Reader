import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../models/book.dart';
import '../database/database.dart';

/// 批量删除书籍的结果统计。
final class BookDeleteResult {
  final int deletedRecords;
  final int deletedFiles;
  final int failedFiles;

  const BookDeleteResult({
    required this.deletedRecords,
    required this.deletedFiles,
    required this.failedFiles,
  });

  /// 便于界面直接展示的摘要文案。
  String get summary {
    final buffer = StringBuffer('已删除 $deletedRecords 本书');
    if (deletedFiles > 0) {
      buffer.write('，同时删除 $deletedFiles 个本地文件');
    }
    if (failedFiles > 0) {
      buffer.write('，$failedFiles 个文件删除失败');
    }
    return buffer.toString();
  }
}

/// 永久删除书籍记录，可选同时删除本地文件。
///
/// - 数据库删除会级联清理播放列表条目、书签等关联。
/// - 本地文件按路径去重后删除，文件不存在或删除失败不会中断流程。
Future<BookDeleteResult> deleteBooksPermanently(
  AppDatabase db,
  Iterable<BookUiModel> books, {
  bool deleteLocalFiles = false,
}) async {
  final bookList = books.toList();
  var deletedRecords = 0;

  for (final book in bookList) {
    try {
      if (await db.deleteBook(book.id) > 0) {
        deletedRecords++;
      }
    } catch (e) {
      debugPrint('删除书籍记录失败: ${book.id} $e');
    }
  }

  var deletedFiles = 0;
  var failedFiles = 0;
  if (deleteLocalFiles) {
    final paths = <String>{};
    for (final book in bookList) {
      final path = book.filePath.trim();
      if (path.isNotEmpty && !path.startsWith('content://')) {
        paths.add(path);
      }
    }
    for (final path in paths) {
      try {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
          deletedFiles++;
        }
      } catch (e) {
        failedFiles++;
        debugPrint('删除本地文件失败: $path $e');
      }
    }
  }

  return BookDeleteResult(
    deletedRecords: deletedRecords,
    deletedFiles: deletedFiles,
    failedFiles: failedFiles,
  );
}
