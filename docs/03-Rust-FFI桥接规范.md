# 03 - Rust FFI 桥接规范

> **关联文档**: [01-系统架构](./01-系统架构.md) | [02-核心引擎设计](./02-核心引擎设计.md)
> **文档版本**: v0.1.0-draft
> **最后更新**: 2026-05-15

---

## 1. FFI 总体设计原则

### 1.1 核心原则

```
+------------------------------------------------------------------+
|                    FFI 设计四原则                                  |
+------------------------------------------------------------------+
|                                                                   |
|  [1] 类型安全优先                                                  |
|      Dart 与 Rust 之间传递的所有数据类型，必须通过                 |
|      flutter_rust_bridge 自动生成的类型映射保证安全。              |
|      禁止使用裸指针和手动序列化。                                  |
|                                                                   |
|  [2] 谁分配谁释放                                                  |
|      Rust 侧分配的内存由 Rust 侧释放，                              |
|      Dart 侧分配的内存由 Dart GC 管理。                            |
|      跨边界传递的数据采用所有权转移模式。                          |
|                                                                   |
|  [3] 异步优先                                                      |
|      所有可能耗时 > 16ms 的操作必须使用异步接口。                   |
|      同步接口仅限于瞬时操作（getter、简单计算）。                   |
|                                                                   |
|  [4] 错误显式传播                                                  |
|      所有 Rust 函数返回 Result<T, Error>，                          |
|      Dart 侧以 try-catch 捕获。                                    |
|      禁止使用 panic! / unwrap() 跨 FFI 边界。                      |
|                                                                   |
+------------------------------------------------------------------+
```

### 1.2 flutter_rust_bridge 集成

ReadStone 使用 **flutter_rust_bridge v2** 作为 Dart ↔ Rust 之间的 FFI 桥梁。

```
+------------------------------------------------------------------+
|              flutter_rust_bridge 工作流程                          |
+------------------------------------------------------------------+
|                                                                   |
|  Rust API Rust 代码                   Dart                          |
|  (src/api/)                           (lib/src/rust/)               |
|       |                                    ^                       |
|       | (1) 扫描 #[frb] 注解               |                       |
|       v                                    |                       |
|  +------------+    codegen    +-----------+ |                       |
|  | frb_codegen| ----------->  | *.frb.dart | |                     |
|  +------------+               +-----------+ |                       |
|       |                            |        |                       |
|       | (2) 生成 C FFI 绑定         | (5) Dart FFI 调用              |
|       v                            v        |                       |
|  +------------+               +-----------+ |                       |
|  | c_output.h |               | bridge    | |                       |
|  +------------+               | _generated|-+                       |
|       |                       | .dart     |                         |
|       | (3) cargo build       +-----------+                         |
|       v                                                            |
|  +------------+                                                    |
|  | *.so       |  (Android)                                        |
|  | *.dll      |  (Windows)                                        |
|  +------------+                                                    |
|       |                                                            |
|       | (4) Dart 侧 loadLibrary                                    |
|       v                                                            |
|  Flutter App 可调用 Rust API                                       |
|                                                                   |
+------------------------------------------------------------------+
```

---

## 2. Rust → Dart FFI 接口设计规范

### 2.1 API 文件组织

```
rust/
└── core/
    └── src/
        ├── api/                      # FFI 暴露给 Dart 的 API 层
        │   ├── mod.rs
        │   ├── bookshelf.rs          # 书架管理 API
        │   ├── reader.rs             # 阅读器 API
        │   ├── search.rs             # 搜索 API
        │   ├── ocr.rs                # OCR API
        │   ├── tts.rs                # TTS API
        │   ├── settings.rs           # 设置 API
        │   └── diagnostics.rs        # 诊断/调试 API
        ├── document/                 # 文档解析引擎
        ├── pdf/                      # PDF 渲染引擎
        ├── ocr/                      # OCR 引擎
        ├── tts/                      # TTS 引擎
        ├── search/                   # 全文搜索
        ├── db/                       # 数据库层
        └── lib.rs                    # Crate 入口
```

### 2.2 命名规范

| 类别 | Rust 侧 | Dart 侧 |
|------|---------|---------|
| 文件名 | `snake_case.rs` | `snake_case.dart` |
| 函数名 | `snake_case` | `camelCase` |
| 结构体 | `PascalCase` | `PascalCase` |
| 枚举 | `PascalCase` | `PascalCase` |
| 枚举成员 | `PascalCase` | `camelCase` |
| 常量 | `SCREAMING_SNAKE_CASE` | `camelCase` |

> flutter_rust_bridge 会自动将 Rust 的 `snake_case` 转换为 Dart 的 `camelCase`。

### 2.3 API 函数签名规范

```rust
// rust/core/src/api/bookshelf.rs

use flutter_rust_bridge::frb;

/// 书籍信息 DTO
#[frb]
pub struct BookInfoDto {
    pub id: i64,
    pub title: String,
    pub author: Option<String>,
    pub format: String,
    pub file_path: String,
    pub file_size: i64,
    pub page_count: i32,
    pub cover_path: Option<String>,
    pub progress_percent: f64,
    pub last_read_page: i32,
    pub imported_at: i64,        // Unix timestamp milliseconds
    pub last_read_at: Option<i64>,
    pub tags: Vec<String>,
}

/// 获取所有书籍
#[frb]
pub async fn get_all_books() -> Result<Vec<BookInfoDto>, ReadStoneError> {
    // 异步操作：数据库查询
    bookshelf::get_all_books().await
}

/// 导入书籍（支持进度回调）
#[frb]
pub async fn import_book(
    file_path: String,
    #[frb(sync)] progress_callback: impl Fn(f64) + Send + 'static,
) -> Result<BookInfoDto, ReadStoneError> {
    // 异步操作：文件解析 + 数据库写入
    bookshelf::import_book(&file_path, progress_callback).await
}

/// 删除书籍
#[frb]
pub async fn delete_book(book_id: i64) -> Result<(), ReadStoneError> {
    bookshelf::delete_book(book_id).await
}

/// 更新阅读进度（同步操作，轻量级）
#[frb]
pub fn update_reading_progress(
    book_id: i64,
    page: i32,
    total_pages: i32,
) -> Result<(), ReadStoneError> {
    // 同步操作：简单的数据库 UPDATE
    bookshelf::update_progress_sync(book_id, page, total_pages)
}
```

### 2.4 Stream 流式 API

对于需要持续推送数据到 Dart 侧的场景，使用 `StreamSink`：

```rust
// rust/core/src/api/tts.rs

use flutter_rust_bridge::frb;

/// 开始朗读，通过 Stream 推送合成进度和音频数据
#[frb]
pub async fn start_tts(
    book_id: i64,
    start_page: i32,
    voice_id: String,
    speed: f32,
    sink: StreamSink<TtsEventDto>,
) -> Result<(), ReadStoneError> {
    let engine = tts::get_engine(voice_id, speed).await?;
    let text = reader::get_pages_text(book_id, start_page).await?;

    let sentences = tts::split_sentences(&text);
    let total = sentences.len();

    for (i, sentence) in sentences.iter().enumerate() {
        // 发送进度事件
        sink.add(TtsEventDto {
            event_type: "synthesizing".to_string(),
            progress: i as f64 / total as f64,
            sentence_index: i as i32,
            audio_data: None,
        })?;

        let audio = engine.synthesize(sentence).await?;

        // 发送音频数据
        sink.add(TtsEventDto {
            event_type: "audio_chunk".to_string(),
            progress: i as f64 / total as f64,
            sentence_index: i as i32,
            audio_data: Some(audio),
        })?;
    }

    // 完成事件
    sink.add(TtsEventDto {
        event_type: "finished".to_string(),
        progress: 1.0,
        sentence_index: total as i32,
        audio_data: None,
    })?;

    Ok(())
}

#[frb]
pub struct TtsEventDto {
    pub event_type: String,
    pub progress: f64,
    pub sentence_index: i32,
    pub audio_data: Option<Vec<i16>>,
}
```

```dart
// Dart 侧消费 Stream

void startReading(int bookId, int startPage) async {
  final stream = RustLib.instance.api.startTts(
    bookId: bookId,
    startPage: startPage,
    voiceId: 'zh-CN-default',
    speed: 1.0,
  );

  await for (final event in stream) {
    switch (event.eventType) {
      case 'synthesizing':
        updateProgress(event.progress);
        break;
      case 'audio_chunk':
        audioPlayer.play(event.audioData!);
        break;
      case 'finished':
        onReadingFinished();
        break;
    }
  }
}
```

### 2.5 同步 vs 异步选择指南

```
操作耗时评估:

  < 1ms   → sync  (获取配置值、简单计算)
  1-16ms  → sync  (内存缓存查询、简单 hash)
  > 16ms  → async (文件 I/O、数据库查询、网络、OCR、TTS)

  示例:
  - get_config(key)          → sync    (< 1ms, 内存读取)
  - calculate_hash(text)     → sync    (~0.5ms)
  - get_book_info(id)        → async   (~5ms, SQLite 查询)
  - parse_document(path)     → async   (~100ms - 5s)
  - ocr_image(pixels)        → async   (~500ms - 5s)
  - tts_synthesize(text)     → async   (~200ms - 2s)
  - search_books(query)      → async   (~10ms - 500ms)
```

---

## 3. 数据类型映射表

### 3.1 基本类型映射

```
+---------------------------+---------------------------+---------------------+
|  Rust Type                |  Dart Type                |  备注                |
+---------------------------+---------------------------+---------------------+
|  i8                       |  int                      |                      |
|  i16                      |  int                      |                      |
|  i32                      |  int                      |                      |
|  i64                      |  int                      |  Dart int 是 64 位   |
|  u8                       |  int                      |                      |
|  u16                      |  int                      |                      |
|  u32                      |  int                      |                      |
|  u64                      |  BigInt (或 int)          |  可能溢出需注意       |
|  f32                      |  double                   |                      |
|  f64                      |  double                   |                      |
|  bool                     |  bool                     |                      |
|  String                   |  String                   |                      |
|  Vec<u8>                  |  Uint8List                |  零拷贝优化          |
|  Vec<i16>                 |  Int16List (zoned)        |                      |
+---------------------------+---------------------------+---------------------+
```

### 3.2 复合类型映射

```
+--------------------------------------------+----------------------------------+
|  Rust Type                                 |  Dart Type                       |
+--------------------------------------------+----------------------------------+
|  Option<T>                                 |  T? (nullable)                   |
|  Vec<T>                                    |  List<T>                         |
|  HashMap<K, V>                             |  Map<K, V>                       |
|  HashSet<T>                                |  Set<T>                          |
|  Box<dyn Trait>                            |  不支持，改用 enum 分发          |
|  Arc<T>                                    |  自动管理，Dart 侧无感知          |
+--------------------------------------------+----------------------------------+
```

### 3.3 结构体映射

```rust
// Rust
#[frb]
pub struct RenderConfigDto {
    pub viewport_width: i32,
    pub viewport_height: i32,
    pub font_size: f64,
    pub line_spacing: f64,
    pub margin_left: f64,
    pub margin_right: f64,
    pub margin_top: f64,
    pub margin_bottom: f64,
    pub background_color: i32,
    pub text_color: i32,
    pub font_family: String,
}
```

```dart
// Dart（auto-generated by FRB）
class RenderConfigDto {
  final int viewportWidth;
  final int viewportHeight;
  final double fontSize;
  final double lineSpacing;
  final double marginLeft;
  final double marginRight;
  final double marginTop;
  final double marginBottom;
  final int backgroundColor;
  final int textColor;
  final String fontFamily;

  RenderConfigDto({
    required this.viewportWidth,
    required this.viewportHeight,
    required this.fontSize,
    required this.lineSpacing,
    required this.marginLeft,
    required this.marginRight,
    required this.marginTop,
    required this.marginBottom,
    required this.backgroundColor,
    required this.textColor,
    required this.fontFamily,
  });
}
```

### 3.4 枚举映射

```rust
// Rust: 复杂枚举（带数据）
#[frb]
pub enum ReaderAction {
    NextPage,
    PreviousPage,
    JumpToPage(i32),
    ToggleBookmark,
    OpenToc,
}
```

```dart
// Dart（auto-generated）
sealed class ReaderAction with _$ReaderAction {
  const factory ReaderAction.nextPage() = ReaderAction_NextPage;
  const factory ReaderAction.previousPage() = ReaderAction_PreviousPage;
  const factory ReaderAction.jumpToPage(int page) = ReaderAction_JumpToPage;
  const factory ReaderAction.toggleBookmark() = ReaderAction_ToggleBookmark;
  const factory ReaderAction.openToc() = ReaderAction_OpenToc;
}
```

### 3.5 不支持直接映射的类型

| Rust 类型 | 替代方案 |
|-----------|---------|
| `&str` | 使用 `String`（所有权转移） |
| `&[u8]` | 使用 `Vec<u8>`（所有权转移） |
| 裸指针 `*const T` / `*mut T` | 禁止使用，封装为 Safe Rust 结构体 |
| `Box<dyn Trait>` | 使用 `enum` 模拟多态 |
| `PhantomData<T>` | Dart 无等效，使用运行时检查 |
| 生命周期标注 | 所有跨 FFI 结构体必须为 `'static` |
| 泛型结构体 | 需要具体类型特化，或使用 `#[frb(non_opaque)]` |

---

## 4. 内存管理约定

### 4.1 核心规则：谁分配谁释放

```
+------------------------------------------------------------------+
|                      内存所有权模型                               |
+------------------------------------------------------------------+
|                                                                   |
|  +-------------------+        所有权转移       +----------------+ |
|  |    Rust 分配      | ----------------------> |  Dart GC        | |
|  |    (堆内存)       |  (Vec<u8>, String 等)   |  (自动回收)     | |
|  +-------------------+                         +----------------+ |
|                                                                   |
|  +-------------------+        所有权转移       +----------------+ |
|  |    Dart 分配      | ----------------------> |  Rust 负责释放  | |
|  |    (GC 堆)        |  (Uint8List, String)    |  (Drop trait)   | |
|  +-------------------+                         +----------------+ |
|                                                                   |
|  flutter_rust_bridge 自动处理所有权转移:                           |
|    - Rust String → Dart String: Rust 侧释放                       |
|    - Dart String → Rust String: Dart GC 释放原对象, Rust 释放副本  |
|    - Rust Vec<u8> → Dart Uint8List: 零拷贝共享或所有权转移        |
|                                                                   |
+------------------------------------------------------------------+
```

### 4.2 大数据传输优化

```rust
// rust/core/src/api/pdf_render.rs

/// 渲染 PDF 页面（大缓冲区场景）
/// 使用 #[frb(dart_async)] 确保异步处理
#[frb]
pub async fn render_pdf_page(
    book_id: i64,
    page_number: i32,
    scale: f64,
) -> Result<Vec<u8>, ReadStoneError> {
    // pixels: Vec<u8>, 可能达到数十 MB
    let page = pdf::get_engine(book_id).await?
        .render_page(page_number as usize, scale as f32)?;

    // flutter_rust_bridge 会将 Vec<u8> 零拷贝映射为 Dart 的 Uint8List
    // Android 端使用 Dart FFI 的 allocate + copy
    // Windows 端可能使用 Dart FFI 的 zero-copy
    Ok(page.pixels)
}
```

```dart
// Dart 侧：直接消费 Uint8List，无需额外拷贝
final pixels = await RustLib.instance.api.renderPdfPage(
  bookId: bookId,
  pageNumber: page,
  scale: 2.0,
);

// 直接传给 CustomPainter 或 ui.decodeImageFromPixels
final completer = Completer<ui.Image>();
ui.decodeImageFromPixels(
  pixels,
  width,
  height,
  ui.PixelFormat.rgba8888,
  (image) => completer.complete(image),
);
final image = await completer.future;
```

### 4.3 资源生命周期管理

```rust
// rust/core/src/api/lifecycle.rs

/// 资源句柄模式：Rust 侧管理长生命周期资源
/// Dart 侧持有 Handle ID，通过 ID 访问资源

use std::collections::HashMap;
use std::sync::{Arc, Mutex};
use once_cell::sync::Lazy;

static DOCUMENT_HANDLES: Lazy<Mutex<HashMap<i64, Arc<dyn Document>>>> =
    Lazy::new(|| Mutex::new(HashMap::new()));

static NEXT_HANDLE_ID: Lazy<Mutex<i64>> = Lazy::new(|| Mutex::new(1));

/// 打开文档，返回句柄 ID
#[frb]
pub async fn open_document(file_path: String) -> Result<i64, ReadStoneError> {
    let doc = document::open(&file_path).await?;
    let id = {
        let mut next = NEXT_HANDLE_ID.lock().unwrap();
        let id = *next;
        *next += 1;
        id
    };
    DOCUMENT_HANDLES.lock().unwrap().insert(id, Arc::new(doc));
    Ok(id)
}

/// 通过句柄 ID 渲染页面
#[frb]
pub async fn render_document_page(
    handle_id: i64,
    page_number: i32,
    config: RenderConfigDto,
) -> Result<Vec<u8>, ReadStoneError> {
    let handles = DOCUMENT_HANDLES.lock().unwrap();
    let doc = handles.get(&handle_id)
        .ok_or(ReadStoneError::InvalidHandle)?;
    let page = doc.render_page(page_number as usize, &config.into())?;
    Ok(page.pixels)
}

/// 关闭文档，释放资源
#[frb]
pub async fn close_document(handle_id: i64) -> Result<(), ReadStoneError> {
    let mut handles = DOCUMENT_HANDLES.lock().unwrap();
    handles.remove(&handle_id);
    Ok(())
}
```

### 4.4 内存泄漏防范

```rust
// 防范措施清单:
//
// [1] 所有外部资源（文件句柄、线程、网络连接）必须实现 Drop trait
// [2] Dart 侧页面 dispose() 时释放对应的 Rust 资源句柄
// [3] 全局 HashMap 使用 Weak 引用, 资源无引用时自动释放
// [4] 定期触发 LRU 淘汰
// [5] Android 端响应 onTrimMemory 回调以释放缓存

#[frb]
pub fn trim_memory(level: i32) {
    match level {
        5 | 10 | 15 => {
            // TRIM_MEMORY_RUNNING_LOW / MODERATE / CRITICAL
            pdf::trim_render_cache();
            document::trim_parse_cache();
            ocr::trim_model_cache();
        }
        _ => {}
    }
}
```

---

## 5. 错误码约定

### 5.1 统一错误类型

```rust
// rust/core/src/error.rs

use flutter_rust_bridge::frb;
use thiserror::Error;

#[frb]
#[derive(Debug, Error)]
pub enum ReadStoneError {
    // ---- 通用错误 ----
    #[error("I/O 错误: {0}")]
    Io(String),

    #[error("无效的句柄 ID")]
    InvalidHandle,

    #[error("操作被取消")]
    Cancelled,

    // ---- 文档错误 (1xxx) ----
    #[error("不支持的文档格式: {0}")]
    UnsupportedFormat(String),

    #[error("文档解析失败: {0}")]
    ParseFailed(String),

    #[error("文档损坏或格式无效: {0}")]
    CorruptedFile(String),

    #[error("需要密码")]
    PasswordRequired,

    #[error("密码不正确")]
    IncorrectPassword,

    // ---- 渲染错误 (2xxx) ----
    #[error("页码越界: 请求 {requested}, 总共 {total}")]
    PageOutOfRange { requested: i32, total: i32 },

    #[error("页面渲染失败: {0}")]
    RenderFailed(String),

    #[error("未找到字体: {0}")]
    FontNotFound(String),

    // ---- OCR 错误 (3xxx) ----
    #[error("OCR 模型未找到: {0}")]
    OcrModelNotFound(String),

    #[error("OCR 识别失败: {0}")]
    OcrRecognitionFailed(String),

    #[error("OCR 引擎未初始化")]
    OcrNotInitialized,

    // ---- TTS 错误 (4xxx) ----
    #[error("TTS 音色未找到: {0}")]
    TtsVoiceNotFound(String),

    #[error("TTS 合成失败: {0}")]
    TtsSynthesisFailed(String),

    #[error("TTS 引擎未就绪")]
    TtsNotReady,

    // ---- 搜索错误 (5xxx) ----
    #[error("搜索索引未就绪")]
    IndexNotReady,

    #[error("搜索查询语法错误: {0}")]
    QuerySyntaxError(String),

    #[error("搜索索引构建失败: {0}")]
    IndexBuildFailed(String),

    // ---- 数据库错误 (6xxx) ----
    #[error("数据库错误: {0}")]
    Database(String),

    #[error("记录未找到")]
    RecordNotFound,

    #[error("数据库迁移失败: {0}")]
    MigrationFailed(String),

    // ---- 文件系统错误 (7xxx) ----
    #[error("文件未找到: {0}")]
    FileNotFound(String),

    #[error("权限不足: {0}")]
    PermissionDenied(String),

    #[error("存储空间不足")]
    StorageFull,
}
```

### 5.2 Dart 侧错误处理

```dart
// dart/ui/lib/utils/error_handler.dart

import 'package:flutter/material.dart';

class ErrorHandler {
  /// 将 Rust 异常转为用户可读的错误消息
  static String toUserMessage(Object error) {
    if (error is ReadStoneError) {
      return error.when(
        io: (msg) => '文件操作失败: $msg',
        invalidHandle: () => '内部错误，请重启应用',
        cancelled: () => '操作已取消',
        unsupportedFormat: (fmt) => '不支持的格式: $fmt',
        parseFailed: (msg) => '文件解析失败: $msg',
        corruptedFile: (msg) => '文件可能已损坏: $msg',
        passwordRequired: () => '此文档需要密码',
        incorrectPassword: () => '密码不正确',
        pageOutOfRange: (req, total) => '页码 $req 不存在 (共 $total 页)',
        renderFailed: (msg) => '渲染失败: $msg',
        fontNotFound: (font) => '字体 "$font" 未找到',
        ocrModelNotFound: (path) => 'OCR 模型未安装',
        ocrRecognitionFailed: (msg) => '文字识别失败: $msg',
        ocrNotInitialized: () => 'OCR 引擎未就绪',
        ttsVoiceNotFound: (voice) => '语音 "$voice" 不可用',
        ttsSynthesisFailed: (msg) => '语音合成失败: $msg',
        ttsNotReady: () => '朗读引擎未就绪',
        indexNotReady: () => '搜索索引构建中，请稍候',
        querySyntaxError: (msg) => '搜索语法错误: $msg',
        indexBuildFailed: (msg) => '索引构建失败: $msg',
        database: (msg) => '数据库错误: $msg',
        recordNotFound: () => '记录不存在',
        migrationFailed: (msg) => '数据迁移失败: $msg',
        fileNotFound: (path) => '文件不存在: $path',
        permissionDenied: (msg) => '权限不足: $msg',
        storageFull: () => '存储空间不足，请清理后重试',
      );
    }
    return '未知错误: $error';
  }

  /// 显示错误对话框
  static void showError(BuildContext context, Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(toUserMessage(error)),
        action: SnackBarAction(
          label: '确定',
          onPressed: () {},
        ),
      ),
    );
  }
}
```

---

## 6. 跨平台编译指南

### 6.1 环境要求

```
+------------------------------------------------------------------+
|                    构建环境要求                                    |
+------------------------------------------------------------------+
|                                                                   |
|  通用工具:                                                        |
|    - Rust toolchain (stable) via rustup                           |
|    - Flutter SDK 3.24+                                            |
|    - Android Studio / VS Code                                     |
|                                                                   |
|  Android:                                                         |
|    - Android NDK r26+ (必须)                                      |
|    - API Level 26+ SDK                                            |
|    - cargo-ndk (cargo install cargo-ndk)                          |
|    - Android SDK Build-Tools, Platform-Tools, CMake               |
|                                                                   |
|  Windows:                                                         |
|    - Microsoft Visual Studio 2022 (Build Tools)                   |
|    - Windows 10 SDK                                               |
|    - MSVC toolchain (cl.exe)                                      |
|                                                                   |
+------------------------------------------------------------------+
```

### 6.2 项目 Cargo 配置

```toml
# rust/core/Cargo.toml
[package]
name = "readstone_core"
version = "0.1.0"
edition = "2021"

[lib]
crate-type = ["cdylib", "staticlib", "lib"]

[features]
default = []
android = ["dep:jni"]
windows = []

[dependencies]
flutter_rust_bridge = "2"
tokio = { version = "1", features = ["full"] }
serde = { version = "1", features = ["derive"] }
serde_json = "1"
thiserror = "1"
tracing = "0.1"
tracing-subscriber = "0.3"
tracing-appender = "0.2"
log = "0.4"
once_cell = "1"
lru = "0.12"

# 文档解析
zip = "0.6"
quick-xml = "0.36"
serde_yaml = "0.9"
chardetng = "0.1"
pulldown-cmark = "0.11"
scraper = "0.20"
kuchiki = "0.8"

# PDF
# mupdf-sys = { version = "0.1", features = ["static"] }

# OCR
# ort = { version = "2", features = ["load-dynamic"] }
# tesseract = "0.16"
image = "0.25"

# TTS
# piper-rs = "0.2"
rodio = "0.19"

# 全文搜索
# tantivy = "0.22"
jieba-rs = "0.7"

# 数据库
rusqlite = { version = "0.31", features = ["bundled", "vtab"] }

# 平台适配
[target.'cfg(target_os = "android")'.dependencies]
jni = { version = "0.21", optional = true }

[profile.release]
lto = true         # 链接时优化
codegen-units = 1  # 更好的优化
opt-level = "s"    # 优化体积（移动端）; 桌面端用 opt-level = 3
strip = true       # 去除调试符号
```

### 6.3 Android 编译流程

```bash
#!/bin/bash
# scripts/build_android.sh

set -e

RUST_DIR="rust/core"
ANDROID_TARGET="aarch64-linux-android"
NDK_VERSION="26.3.11579264"
API_LEVEL=26
OUTPUT_DIR="android/app/src/main/jniLibs/arm64-v8a"

# 1. 添加 Android target
rustup target add $ANDROID_TARGET

# 2. 安装 cargo-ndk
cargo install cargo-ndk --version 3.5.4

# 3. 设置 Android NDK 环境变量
export ANDROID_NDK_HOME="$ANDROID_SDK_ROOT/ndk/$NDK_VERSION"

# 4. 编译 Rust 库
cd $RUST_DIR
cargo ndk \
    --target $ANDROID_TARGET \
    --platform $API_LEVEL \
    --output-dir ../../$OUTPUT_DIR \
    build --release

echo "Build complete: $OUTPUT_DIR/libreadstone_core.so"
```

### 6.4 Windows 编译流程

```powershell
# scripts/build_windows.ps1

$ErrorActionPreference = "Stop"

$RustDir = "rust/core"
$WindowsTarget = "x86_64-pc-windows-msvc"
$OutputDir = "windows/flutter/ephemeral/.plugin_symlinks/readstone_core/windows"

# 1. 添加 Windows target (默认已安装)
rustup target add $WindowsTarget

# 2. 编译 Rust 库
Push-Location $RustDir
cargo build --target $WindowsTarget --release
Pop-Location

# 3. 复制产物
$DllPath = "$RustDir/target/$WindowsTarget/release/readstone_core.dll"
Copy-Item $DllPath $OutputDir -Force

Write-Host "Build complete: $OutputDir/readstone_core.dll"
```

### 6.5 编译优化技巧

| 优化项 | 配置 | 效果 |
|-------|------|------|
| **LTO** | `lto = true` | 跨 Crate 内联优化，体积减少 10-20% |
| **单一 codegen unit** | `codegen-units = 1` | 更好的内联，性能提升 5-10% |
| **体积优化** | `opt-level = "s"` | Android 建议，减少 .so 体积 |
| **性能优化** | `opt-level = 3` | Windows 建议，更好的桌面体验 |
| **去除符号** | `strip = true` | 体积减少 30-50% |
| **Jemalloc 替换** | 使用 `mimalloc` | Android 内存分配效率提升 |
| **Panic 策略** | `panic = "abort"` | 体积更小，适合 release |

### 6.6 CI/CD 编译配置

```yaml
# .github/workflows/build.yml
name: Build All Platforms

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main]

jobs:
  build-android:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions-rs/toolchain@v1
        with:
          toolchain: stable
          target: aarch64-linux-android
      - uses: subosito/flutter-action@v2
        with:
          flutter-version: '3.24'
      - name: Build Rust for Android
        run: bash scripts/build_android.sh
      - name: Build Flutter APK
        run: flutter build apk --release --target-platform android-arm64

  build-windows:
    runs-on: windows-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions-rs/toolchain@v1
        with:
          toolchain: stable
          target: x86_64-pc-windows-msvc
      - uses: subosito/flutter-action@v2
        with:
          flutter-version: '3.24'
      - name: Build Rust for Windows
        run: powershell scripts/build_windows.ps1
      - name: Build Flutter Windows
        run: flutter build windows --release
```

---

## 7. FFI 安全规范

### 7.1 禁止事项

```
+------------------------------------------------------------------+
|                        FFI 禁止事项                                |
+------------------------------------------------------------------+
|                                                                   |
|  [1] 禁止在 Rust 中直接 panic!() 到 FFI 边界                      |
|      ─ 使用 Result<T, Error> 代替 unwrap()                         |
|      ─ 对可能失败的 FFI 调用使用 catch_unwind 包装                  |
|                                                                   |
|  [2] 禁止传递裸指针到 Dart 侧                                       |
|      ─ 使用 Vec<u8> 代替 *const u8                                  |
|      ─ 使用不透明句柄代替 *mut T                                    |
|                                                                   |
|  [3] 禁止跨 FFI 共享可变引用                                        |
|      ─ 使用 Arc<Mutex<T>> 或 Arc<RwLock<T>>                        |
|      ─ 所有权转移优先于借用                                        |
|                                                                   |
|  [4] 禁止在 FFI 边界使用未标注生命周期的引用                         |
|      ─ 所有跨 FFI 的数据必须为 'static                             |
|                                                                   |
|  [5] 禁止 String 中包含 null 字节                                   |
|      ─ Rust String 天然保证                                        |
|      ─ 接收外部输入时使用 CString 校验                              |
|                                                                   |
+------------------------------------------------------------------+
```

### 7.2 Safe FFI Wrapper 模板

```rust
// rust/core/src/ffi/safe_wrapper.rs

use std::panic::{catch_unwind, AssertUnwindSafe};

/// 安全的 FFI 调用包装器
/// 捕获 Rust panic，阻止其传播到 Dart 侧
pub fn safe_ffi_call<F, T>(f: F) -> Result<T, ReadStoneError>
where
    F: FnOnce() -> Result<T, ReadStoneError> + std::panic::UnwindSafe,
{
    match catch_unwind(AssertUnwindSafe(f)) {
        Ok(result) => result,
        Err(panic_info) => {
            let msg = if let Some(s) = panic_info.downcast_ref::<&str>() {
                s.to_string()
            } else if let Some(s) = panic_info.downcast_ref::<String>() {
                s.clone()
            } else {
                "Unknown panic".to_string()
            };
            tracing::error!("Rust panic caught at FFI boundary: {}", msg);
            Err(ReadStoneError::Io(format!("内部错误: {}", msg)))
        }
    }
}

// 使用示例:
#[frb]
pub async fn some_api_call(input: String) -> Result<String, ReadStoneError> {
    safe_ffi_call(|| {
        // 业务逻辑
        Ok(process(input)?)
    })
}
```

---

## 8. 调试与诊断

### 8.1 调试模式编译

```bash
# 启用调试符号和日志
cargo build --target aarch64-linux-android  # debug 模式，包含符号
# 或
cargo build --release --features "debug-logs"  # release 但保留日志
```

### 8.2 诊断 API

```rust
// rust/core/src/api/diagnostics.rs

#[frb]
pub struct DiagnosticsReport {
    pub rust_version: String,
    pub target_os: String,
    pub memory_usage_mb: f64,
    pub open_documents: i32,
    pub search_index_size_mb: f64,
    pub ocr_model_loaded: bool,
    pub tts_voices_available: i32,
    pub database_size_mb: f64,
    pub cache_size_mb: f64,
}

#[frb]
pub fn get_diagnostics() -> DiagnosticsReport {
    DiagnosticsReport {
        rust_version: env!("CARGO_PKG_VERSION").to_string(),
        target_os: std::env::consts::OS.to_string(),
        memory_usage_mb: get_current_memory_mb(),
        open_documents: document::open_count(),
        search_index_size_mb: search::index_size_mb(),
        ocr_model_loaded: ocr::is_loaded(),
        tts_voices_available: tts::available_count(),
        database_size_mb: db::database_size_mb(),
        cache_size_mb: cache::total_size_mb(),
    }
}
```

---

**下一篇**: [04-数据库与数据流](./04-数据库与数据流.md)