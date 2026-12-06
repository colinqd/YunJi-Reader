import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

// 公开以供 drift 生成的 .g.dart 使用（_uuid 私有符号不可见）
const uuid = Uuid();

enum BookFormat {
  epub(0),
  pdf(1),
  mobi(2),
  azw3(3),
  txt(4),
  fb2(5),
  djvu(6),
  comic(7),
  docx(8),
  markdown(9),
  html(10),
  image(11),
  audio(12),
  unknown(99);

  const BookFormat(this.value);
  final int value;
}

enum ImportStatus {
  pending(0),
  parsing(1),
  completed(2),
  failed(3),
  duplicate(4);

  const ImportStatus(this.value);
  final int value;
}

class Books extends Table {
  TextColumn get id => text().withLength(min: 36, max: 36).clientDefault(() => uuid.v4())();

  TextColumn get title => text().withLength(min: 1, max: 500)();
  TextColumn get author => text().withLength(max: 500).nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get publisher => text().withLength(max: 500).nullable()();
  TextColumn get isbn => text().withLength(max: 20).nullable()();
  TextColumn get language => text().withLength(max: 10).withDefault(const Constant('zh'))();

  IntColumn get format => intEnum<BookFormat>()();
  TextColumn get filePath => text().withLength(max: 2000)();
  IntColumn get fileSize => integer()();
  TextColumn get fileHash => text().withLength(min: 64, max: 64)();

  TextColumn get coverPath => text().withLength(max: 2000).nullable()();
  IntColumn get pageCount => integer().nullable()();
  IntColumn get currentPage => integer().withDefault(const Constant(0))();

  RealColumn get readingProgress => real().withDefault(const Constant(0.0))();
  DateTimeColumn get lastReadAt => dateTime().nullable()();
  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get modifiedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get publishedAt => dateTime().nullable()();

  IntColumn get rating => integer().withDefault(const Constant(0))();
  IntColumn get readCount => integer().withDefault(const Constant(0))();
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();

  IntColumn get importStatus => intEnum<ImportStatus>().withDefault(const Constant(0))();
  TextColumn get importSessionId => text().withLength(min: 36, max: 36).nullable()();
  BoolColumn get isIndexed => boolean().withDefault(const Constant(false))();

  TextColumn get fileUri => text().withLength(max: 2000).nullable()();

  /// TXT 文件编码（用户手动指定时存储，null 表示走自动检测）
  TextColumn get txtEncoding => text().withLength(max: 32).nullable()();

  /// 音频播放位置（毫秒），用于断点续播
  IntColumn get audioPositionMs => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
        'UNIQUE(file_hash)',
      ];
}

/// 用户自定义播放列表（语音书 / 音乐）
class Playlists extends Table {
  TextColumn get id => text().withLength(min: 36, max: 36).clientDefault(() => uuid.v4())();
  TextColumn get name => text().withLength(min: 1, max: 200)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// 播放列表-书籍关联表，sortOrder 决定播放顺序
class PlaylistItems extends Table {
  TextColumn get playlistId => text().withLength(min: 36, max: 36)();
  TextColumn get bookId => text().withLength(min: 36, max: 36)();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {playlistId, bookId};

  @override
  List<String> get customConstraints => [
        'FOREIGN KEY(playlist_id) REFERENCES playlists(id) ON DELETE CASCADE',
        'FOREIGN KEY(book_id) REFERENCES books(id) ON DELETE CASCADE',
      ];
}

class Directories extends Table {
  TextColumn get id => text().withLength(min: 36, max: 36).clientDefault(() => uuid.v4())();
  TextColumn get name => text().withLength(min: 1, max: 200)();
  TextColumn get parentId => text().withLength(min: 36, max: 36).nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get description => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// 目录-书籍关联表（替代旧的 Bookshelves + BookshelfBooks 两层结构）
/// 书籍直接关联到目录，无需经过 bookshelf 中间层
class DirectoryBooks extends Table {
  TextColumn get directoryId => text().withLength(min: 36, max: 36)();
  TextColumn get bookId => text().withLength(min: 36, max: 36)();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {directoryId, bookId};

  @override
  List<String> get customConstraints => [
        'FOREIGN KEY(directory_id) REFERENCES directories(id) ON DELETE CASCADE',
        'FOREIGN KEY(book_id) REFERENCES books(id) ON DELETE CASCADE',
      ];
}

class Tags extends Table {
  TextColumn get id => text().withLength(min: 36, max: 36).clientDefault(() => uuid.v4())();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
        'UNIQUE(name)',
      ];
}

class BookTags extends Table {
  TextColumn get bookId => text().withLength(min: 36, max: 36)();
  TextColumn get tagId => text().withLength(min: 36, max: 36)();
  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {bookId, tagId};

  @override
  List<String> get customConstraints => [
        'FOREIGN KEY(book_id) REFERENCES books(id) ON DELETE CASCADE',
        'FOREIGN KEY(tag_id) REFERENCES tags(id) ON DELETE CASCADE',
      ];
}

class Bookmarks extends Table {
  TextColumn get id => text().withLength(min: 36, max: 36).clientDefault(() => uuid.v4())();
  TextColumn get bookId => text().withLength(min: 36, max: 36)();
  TextColumn get chapterTitle => text().withLength(max: 500).nullable()();
  IntColumn get pageNumber => integer().nullable()();
  RealColumn get position => real()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
        'FOREIGN KEY(book_id) REFERENCES books(id) ON DELETE CASCADE',
      ];
}

class Highlights extends Table {
  TextColumn get id => text().withLength(min: 36, max: 36).clientDefault(() => uuid.v4())();
  TextColumn get bookId => text().withLength(min: 36, max: 36)();
  TextColumn get chapterTitle => text().withLength(max: 500).nullable()();
  IntColumn get pageNumber => integer().nullable()();
  RealColumn get startPosition => real()();
  RealColumn get endPosition => real()();
  TextColumn get textContent => text()();
  TextColumn get note => text().nullable()();
  TextColumn get color => text().withLength(max: 9).withDefault(const Constant('#FFEB3B'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
        'FOREIGN KEY(book_id) REFERENCES books(id) ON DELETE CASCADE',
      ];
}

class ReadingSessions extends Table {
  TextColumn get id => text().withLength(min: 36, max: 36).clientDefault(() => uuid.v4())();
  TextColumn get bookId => text().withLength(min: 36, max: 36)();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime().nullable()();
  IntColumn get durationSeconds => integer().withDefault(const Constant(0))();
  IntColumn get pagesRead => integer().withDefault(const Constant(0))();
  IntColumn get startPage => integer().nullable()();
  IntColumn get endPage => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
        'FOREIGN KEY(book_id) REFERENCES books(id) ON DELETE CASCADE',
      ];
}

class ScanHistory extends Table {
  TextColumn get id => text().withLength(min: 36, max: 36).clientDefault(() => uuid.v4())();
  TextColumn get scanType => text().withLength(max: 20)();
  TextColumn get scanPath => text().withLength(max: 2000).nullable()();
  IntColumn get filesFound => integer().withDefault(const Constant(0))();
  IntColumn get filesImported => integer().withDefault(const Constant(0))();
  IntColumn get filesSkipped => integer().withDefault(const Constant(0))();
  IntColumn get filesFailed => integer().withDefault(const Constant(0))();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  TextColumn get status => text().withLength(max: 20).withDefault(const Constant('running'))();
  TextColumn get errorMessage => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class ImportSessions extends Table {
  TextColumn get id => text().withLength(min: 36, max: 36).clientDefault(() => uuid.v4())();
  TextColumn get importType => text().withLength(max: 20)();
  TextColumn get sourcePath => text().withLength(max: 2000).nullable()();
  IntColumn get totalFiles => integer().withDefault(const Constant(0))();
  IntColumn get processedFiles => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get completedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class SearchCache extends Table {
  TextColumn get id => text().withLength(min: 36, max: 36).clientDefault(() => uuid.v4())();
  TextColumn get query => text()();
  TextColumn get resultJson => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get expiresAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class WatchedDirectories extends Table {
  TextColumn get id => text().withLength(min: 36, max: 36).clientDefault(() => uuid.v4())();
  TextColumn get path => text().withLength(max: 2000)();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  BoolColumn get includeSubdirectories => boolean().withDefault(const Constant(true))();
  IntColumn get maxDepth => integer().withDefault(const Constant(5))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
        'UNIQUE(path)',
      ];
}
