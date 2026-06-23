# 增加图片和音频文件格式支持

## 概述

在现有电子书阅读器基础上，新增对图片格式（jpg, png, gif, bmp, webp）和音频格式（mp3, wav, ogg, flac, aac, m4a）的支持，包括导入、书架展示、封面生成和阅读/播放功能。

## 当前状态分析

### 现有格式支持架构

| 层级 | 文件 | 作用 |
|------|------|------|
| 扩展名白名单 | `lib/core/platform/platform_path.dart` -> `supportedExtensions` | 定义所有支持的扩展名 |
| 数据库枚举 | `lib/core/database/tables.dart` -> `BookFormat` | Drift 数据库层的格式枚举 |
| UI 模型枚举 | `lib/models/book.dart` -> `BookFormat` | UI 层的格式枚举，含 `displayName` 和 `fromValue` |
| 导入映射 | `lib/core/importer/importer.dart` -> `_extToFormat()` | 扩展名 -> 格式枚举的映射 |
| 文件扫描 | `lib/core/scanner/file_scanner.dart` | 使用 `supportedExtensions` 过滤文件 |
| 阅读器页面 | `lib/ui/pages/reader_page.dart` -> `_loadBookContent()` | 根据格式选择解析引擎并渲染 |
| 书架卡片 | `lib/ui/widgets/book_card.dart` -> `_formatIcon` | 根据格式显示对应图标 |
| 阅读器引擎 | `lib/core/reader/` 目录 | 各格式的解析引擎实现 |

### 关键依赖

- `image: ^3.3.0` - 已安装，可用于图片处理和封面生成
- `pdfx: ^2.6.0` - 已安装，目前仅用于 PDF
- Flutter 内置的 `Image` widget 可用于图片展示
- 音频播放需要新增依赖 `just_audio` 或 `audioplayers`

## 变更计划

### 1. 新增依赖 — `pubspec.yaml`

添加音频播放库：

```yaml
# 音频播放
just_audio: ^0.9.36
```

> **选择理由**：`just_audio` 是 Flutter 社区最成熟、维护最活跃的音频播放库，支持 Android/iOS/Windows/macOS/Linux 全平台，支持 mp3/wav/ogg/flac/aac 等格式开箱即用。

### 2. 扩展名白名单 — `lib/core/platform/platform_path.dart`

在 `supportedExtensions` 中新增图片和音频扩展名：

```dart
static const Set<String> supportedExtensions = {
  // 现有电子书格式
  'epub', 'pdf', 'mobi', 'azw3', 'azw', 'txt', 'fb2',
  'djvu', 'cbr', 'cbz', 'cb7', 'cbt',
  'docx', 'md', 'markdown', 'html', 'htm', 'xhtml',
  // 图片格式
  'jpg', 'jpeg', 'png', 'gif', 'bmp', 'webp',
  // 音频格式
  'mp3', 'wav', 'ogg', 'flac', 'aac', 'm4a',
};
```

### 3. 数据库格式枚举 — `lib/core/database/tables.dart`

在 `BookFormat` 枚举中新增两个值：

```dart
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
  image(11),   // 新增：图片
  audio(12),   // 新增：音频
  unknown(99);
```

> **注意**：新增的枚举值使用递增的 int value（11、12），不影响现有数据。

### 4. UI 模型枚举 — `lib/models/book.dart`

#### 4.1 枚举值新增

```dart
enum BookFormat {
  // ... 现有值 ...
  image,     // 新增
  audio,     // 新增
  unknown;
```

#### 4.2 `fromValue` 方法新增 case

```dart
case 11: return BookFormat.image;
case 12: return BookFormat.audio;
```

#### 4.3 `displayName` getter 新增

```dart
case BookFormat.image: return 'Image';
case BookFormat.audio: return 'Audio';
```

### 5. 导入映射 — `lib/core/importer/importer.dart`

#### 5.1 `_extToFormat` 方法新增映射

```dart
case 'jpg':
case 'jpeg':
case 'png':
case 'gif':
case 'bmp':
case 'webp':
  return tables.BookFormat.image;
case 'mp3':
case 'wav':
case 'ogg':
case 'flac':
case 'aac':
case 'm4a':
  return tables.BookFormat.audio;
```

#### 5.2 `_parseMetadata` 方法新增 case

```dart
case 'jpg':
case 'jpeg':
case 'png':
case 'gif':
case 'bmp':
case 'webp':
  return _parseImageMetadata(filePath);
case 'mp3':
case 'wav':
case 'ogg':
case 'flac':
case 'aac':
case 'm4a':
  return _parseAudioMetadata(filePath);
```

#### 5.3 新增元数据解析方法

**图片元数据解析** (`_parseImageMetadata`):
- 从文件名提取标题
- 读取图片尺寸（宽 x 高）存入 description
- 使用 `image` 包读取 EXIF 信息

**音频元数据解析** (`_parseAudioMetadata`):
- 从文件名提取标题
- 使用 `just_audio` 读取音频时长
- 将时长信息存入 description

#### 5.4 封面生成

- 图片格式：直接使用图片文件本身作为封面（缩略图）
- 音频格式：生成默认封面（与现有逻辑一致）

### 6. 阅读器页面 — `lib/ui/pages/reader_page.dart`

在 `_loadBookContent()` 的 switch 语句中新增：

```dart
case BookFormat.image:
  // 图片直接设置 mode=original，无需解析
  readerBook = ReaderBook(
    bookId: book.id,
    title: book.title,
    author: book.author,
    format: BookFormat.image,
    chapters: [],
    toc: [],
    totalPages: 1,
    mode: ReaderMode.original,
    filePath: readPath,
  );
case BookFormat.audio:
  // 音频无需解析文本
  readerBook = ReaderBook(
    bookId: book.id,
    title: book.title,
    author: book.author,
    format: BookFormat.audio,
    chapters: [],
    toc: [],
    totalPages: 0,
    mode: ReaderMode.original,
    filePath: readPath,
  );
```

#### 6.1 新增图片阅读器 widget

在 `reader_page.dart` 中新增 `_ImageReaderView` 组件：
- 使用 `InteractiveViewer` + `Image.file` 展示图片
- 支持双指缩放和拖拽
- 支持左右滑动切换图片（如果有多张）

#### 6.2 新增音频播放器 widget

在 `reader_page.dart` 中新增 `_AudioPlayerView` 组件：
- 使用 `just_audio` 的 `AudioPlayer` 播放音频
- 显示播放/暂停、进度条、当前时间/总时长
- 显示文件名和格式信息

### 7. 书架卡片图标 — `lib/ui/widgets/book_card.dart`

在 `_formatIcon` getter 中新增：

```dart
case BookFormat.image:
  return Icons.image;
case BookFormat.audio:
  return Icons.music_note;
```

### 8. 新增阅读器引擎

#### 8.1 图片阅读器 — `lib/core/reader/image_reader.dart`

```dart
// 提供图片文件的元数据读取和尺寸提取
// 导出方法：获取图片尺寸、生成缩略图
```

#### 8.2 音频播放器引擎 — `lib/core/reader/audio_player.dart`

```dart
// 提供音频文件的元数据读取和时长提取
// 导出方法：获取音频时长、获取音频格式信息
```

## 涉及的修改文件清单

| # | 文件 | 修改类型 | 说明 |
|---|------|----------|------|
| 1 | `pubspec.yaml` | 修改 | 新增 `just_audio` 依赖 |
| 2 | `lib/core/platform/platform_path.dart` | 修改 | 新增图片/音频扩展名 |
| 3 | `lib/core/database/tables.dart` | 修改 | 新增 `image(11)` 和 `audio(12)` 枚举值 |
| 4 | `lib/models/book.dart` | 修改 | 新增枚举值、`fromValue`、`displayName` |
| 5 | `lib/core/importer/importer.dart` | 修改 | 新增格式映射、元数据解析、封面生成 |
| 6 | `lib/ui/pages/reader_page.dart` | 修改 | 新增图片/音频的渲染分支和组件 |
| 7 | `lib/ui/widgets/book_card.dart` | 修改 | 新增图片/音频格式图标 |
| 8 | `lib/core/reader/image_reader.dart` | 新建 | 图片元数据读取引擎 |
| 9 | `lib/core/reader/audio_player.dart` | 新建 | 音频元数据读取引擎 |

## 假设与决策

1. **图片格式**：支持 jpg, jpeg, png, gif, bmp, webp。不包含 heic（需额外解码库）和 svg（矢量格式，渲染逻辑不同）。
2. **音频格式**：支持 mp3, wav, ogg, flac, aac, m4a。`just_audio` 已覆盖这些格式。
3. **图片阅读器**：使用 `Image.file` 原生渲染，支持 InteractiveViewer 缩放，不做复杂的图片编辑功能。
4. **音频播放器**：使用 `just_audio` 库，提供基本的播放/暂停/进度控制，不包含播放列表等高级功能。
5. **数据库迁移**：`BookFormat` 枚举值新增不会破坏现有数据，无需数据库迁移。
6. **多图片文件**：每个图片文件视为独立的一本书，不支持图片集/相册模式。
7. **封面策略**：图片文件用自身缩略图作为封面，音频文件生成默认封面。

## 验证步骤

1. 编译验证：`flutter pub get && flutter build apk --debug`
2. 功能验证：
   - 导入 jpg/png 图片，确认书架显示正确
   - 导入 mp3 音频，确认书架显示正确
   - 点击图片书籍，确认图片阅读器正常显示和缩放
   - 点击音频书籍，确认音频播放器正常播放
   - 确认封面图标正确显示（图片用 Icons.image，音频用 Icons.music_note）
3. 回归验证：
   - 确认现有电子书导入、阅读功能不受影响
   - 确认书架显示、搜索功能正常