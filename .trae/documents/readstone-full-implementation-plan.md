# ReadStone 全功能完善与优化实施计划

## 一、项目现状总结

**项目成熟度约 40-50%**。基础设施（数据库12张表、文件扫描、导入、搜索、状态管理、主题系统）已完善，但核心阅读体验和大量管理功能仍为占位实现。

### 未完成功能清单

| # | 功能 | 当前状态 | 优先级 |
|---|------|---------|--------|
| 1 | EPUB 阅读器 | 示例文本占位 | P0 |
| 2 | PDF 阅读器（重排） | 占位页面 | P0 |
| 3 | TXT 阅读器 | 无独立实现 | P0 |
| 4 | 封面显示 | 加载不存在的 asset | P0 |
| 5 | 书籍导航（点击打开） | BookGrid.onTap 空操作 | P0 |
| 6 | 书籍详情页路由 | 未注册路由 | P1 |
| 7 | 阅读进度持久化 | 不保存到 DB | P1 |
| 8 | 书架排序 | 菜单项无逻辑 | P1 |
| 9 | 书签添加/管理 | 仅 SnackBar | P1 |
| 10 | 高亮/笔记 | 仅清空选择 | P1 |
| 11 | 移动到书架 | onPressed 空 | P1 |
| 12 | 添加标签 | onPressed 空 | P1 |
| 13 | 元数据编辑保存 | onPressed 空 | P2 |
| 14 | PDF 元数据解析 | 仅返回文件名 | P2 |
| 15 | MOBI 元数据解析 | 仅返回文件名 | P2 |
| 16 | 自动扫描开关 | onChanged 空 | P2 |
| 17 | 监视目录管理 | 添加/删除按钮空 | P2 |
| 18 | 书内搜索 | 仅对话框 UI | P2 |
| 19 | 收藏切换 | 无 UI 入口 | P2 |
| 20 | TTS 朗读 | Rust fallback 正弦波 | P3 |

---

## 二、技术方案决策

### 2.1 EPUB 阅读器 — 重排渲染

**方案**: 使用 `epubx` 解析 EPUB → 提取 HTML 章节 → `flutter_html` 渲染重排内容

**理由**:
- EPUB 本质是 HTML+CSS，天然支持重排
- `flutter_html` 是 Flutter 生态最成熟的 HTML 渲染库，支持自定义样式
- 无需 WebView，纯 Flutter widget，性能好、可定制性强
- 可完全控制字体/行距/边距/主题等阅读设置

**新增依赖**: `flutter_html: ^3.0.0-beta.2`

### 2.2 PDF 阅读器 — 文本提取 + 重排

**方案**: 使用 `pdfx` 或 `syncfusion_flutter_pdfviewer` 提取 PDF 文本 → 按页/章节重排渲染

**理由**:
- 用户明确要求重排功能，传统 PDF 位图渲染无法重排
- 提取文本后复用与 EPUB/TXT 相同的文本渲染组件，统一阅读体验
- `pdfx` 基于 pdfium，支持文本提取，轻量且免费
- 同时保留原始页面渲染模式（双模式切换：重排/原版）

**新增依赖**: `pdfx: ^2.6.0`

### 2.3 TXT 阅读器 — 直接文本渲染

**方案**: 读取文件内容 → 编码检测（复用 Rust 层或 Dart `charset_converter`）→ 分页渲染

**新增依赖**: `charset_converter: ^2.1.1`（编码检测）

### 2.4 封面显示

**方案**: 导入时已提取封面到 `_coverDir`，`BookCard` 改用 `Image.file(File(book.coverPath))` 加载

**无需新增依赖**

---

## 三、实施步骤（按优先级分阶段）

### 阶段 1：核心阅读流程打通（P0）

#### 1.1 添加新依赖
- **文件**: `pubspec.yaml`
- **操作**: 添加 `flutter_html`、`pdfx`、`charset_converter`
- **取消注释**: `assets` 部分，创建 `assets/default_cover.png` 占位资源

#### 1.2 创建统一阅读引擎
- **新建**: `lib/core/reader/epub_reader.dart` — EPUB 解析 + 章节提取
  - 使用 `epubx` 读取 EPUB 文件
  - 提取章节列表（标题 + HTML 内容）
  - 提取目录（TOC）
  - 提取封面图片
- **新建**: `lib/core/reader/pdf_text_extractor.dart` — PDF 文本提取
  - 使用 `pdfx` 打开 PDF
  - 按页提取文本内容
  - 提取 PDF 元数据（标题/作者/页数）
- **新建**: `lib/core/reader/txt_reader.dart` — TXT 文件读取
  - 读取文件 + 编码检测
  - 按段落分割
  - 估算页数

#### 1.3 创建统一阅读内容模型
- **新建**: `lib/models/reader_content.dart`
  ```dart
  class ReaderChapter {
    final String id;
    final String title;
    final List<ReaderParagraph> paragraphs; // 重排模式
    final String? htmlContent; // EPUB 原始 HTML
    final int pageNumber; // PDF 原始页码
  }
  class ReaderParagraph {
    final String text;
    final ParagraphStyle style; // heading/body/quote 等
  }
  class ReaderBook {
    final String bookId;
    final String title;
    final String author;
    final List<ReaderChapter> chapters;
    final int totalPages;
    final ReaderMode mode; // reflow / original
  }
  ```

#### 1.4 重写 ReaderPage
- **文件**: `lib/ui/pages/reader_page.dart`
- **操作**: 完全重写
  - 根据 BookFormat 选择对应阅读引擎加载内容
  - 重排模式：统一使用 `ListView` / `PageView` 渲染 `ReaderParagraph`
  - 应用 `ReaderSettings`（字体/字号/行距/边距/主题）
  - 真实目录数据替换 `_sampleChapters()`
  - 真实页数替换 `_totalPages = 100`
  - 翻页/滚动模式切换生效

#### 1.5 重写 PdfReaderPage → 合并到 ReaderPage
- **文件**: `lib/ui/pages/pdf_reader_page.dart`
- **操作**: PDF 阅读功能合并到 ReaderPage，通过 ReaderMode 切换
  - 重排模式：提取文本后复用统一渲染
  - 原版模式：使用 `pdfx` 渲染原始页面（保留缩放/缩略图功能）

#### 1.6 修复封面显示
- **文件**: `lib/ui/widgets/book_card.dart`
- **操作**: `_buildCover()` 方法改为：
  ```dart
  if (book.coverPath != null && File(book.coverPath!).existsSync()) {
    return Image.file(File(book.coverPath!), fit: BoxFit.cover);
  }
  return _buildFallbackCover(theme);
  ```

#### 1.7 打通书籍导航
- **文件**: `lib/ui/widgets/book_grid.dart`
- **操作**: `onTap` 回调传递 `book` 对象，根据 format 跳转到阅读器
  ```dart
  onTap: () {
    if (isSelecting) {
      ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
    } else {
      context.go('/reader/${book.id}');
    }
  }
  ```
- **文件**: `lib/app.dart`
- **操作**: 注册 `/book/:bookId` 路由到 BookDetailPage

#### 1.8 阅读进度持久化
- **文件**: `lib/state/reader_provider.dart`
- **操作**: 添加进度保存逻辑
  - 页面变化时更新 `currentPage` 和 `readingProgress` 到数据库
  - 打开书籍时从数据库恢复上次阅读位置
  - 使用 debounce 避免频繁写入

---

### 阶段 2：书库管理功能完善（P1）

#### 2.1 书籍详情页接入
- **文件**: `lib/app.dart`
- **操作**: 添加路由 `/book/:bookId`
- **文件**: `lib/ui/pages/book_detail_page.dart`
- **操作**:
  - "Continue Reading" 按钮跳转到 `ReaderPage`
  - 封面区域加载真实封面图片
  - 国际化所有硬编码英文文本

#### 2.2 书架排序
- **文件**: `lib/ui/pages/bookshelf_page.dart`
- **操作**: `onSelected` 处理排序选项
  - `sort_title`: 按标题排序
  - `sort_author`: 按作者排序
  - `sort_recent`: 按最近阅读排序
- **文件**: `lib/state/library_state.dart`
- **操作**: 添加 `sortedBooksProvider`，支持排序参数

#### 2.3 书签功能
- **文件**: `lib/ui/pages/reader_page.dart`
- **操作**:
  - `_onBookmarkTap()` 调用 `db.createBookmark()`
  - 书签列表从数据库加载
  - 点击书签跳转到对应位置
- **文件**: `lib/ui/pages/book_detail_page.dart`
- **操作**: 书签列表点击跳转到阅读器对应页

#### 2.4 高亮/笔记功能
- **文件**: `lib/ui/pages/reader_page.dart`
- **操作**:
  - `_onHighlight()` 调用 `db.createHighlight()`
  - `_onNote()` 弹出输入框，保存笔记到 highlight
  - 高亮文本在阅读器中显示背景色
- **文件**: `lib/ui/pages/book_detail_page.dart`
- **操作**: 显示高亮列表

#### 2.5 移动到书架
- **文件**: `lib/ui/pages/bookshelf_page.dart`
- **操作**: "Move to Shelf" 按钮弹出书架选择对话框
  - 列出所有书架
  - 选择后调用 `db.addBookToBookshelf()`

#### 2.6 添加标签
- **文件**: `lib/ui/pages/bookshelf_page.dart`
- **操作**: "Add Tag" 按钮弹出标签输入对话框
  - 输入标签名 → `db.createTag()` + `db.addTagToBook()`
  - 支持从已有标签选择

#### 2.7 收藏切换
- **文件**: `lib/ui/widgets/book_card.dart`
- **操作**: 长按菜单或详情页添加收藏按钮
- **文件**: `lib/ui/pages/book_detail_page.dart`
- **操作**: 添加收藏星标按钮，调用 `db.toggleFavorite()`

---

### 阶段 3：辅助功能完善（P2）

#### 3.1 元数据编辑保存
- **文件**: `lib/ui/pages/book_detail_page.dart`
- **操作**: "Save Changes" 按钮调用 `db.updateBook()`

#### 3.2 PDF 元数据解析增强
- **文件**: `lib/core/importer/importer.dart`
- **操作**: `_parsePdfMetadata()` 使用 `pdfx` 提取标题/作者/页数

#### 3.3 自动扫描开关
- **文件**: `lib/ui/pages/settings_page.dart`
- **操作**: Switch onChanged 启停 `BackgroundScanService`
- **文件**: `lib/state/settings_provider.dart`
- **操作**: 添加 `autoScanEnabled` 状态持久化

#### 3.4 监视目录管理
- **文件**: `lib/ui/pages/settings_page.dart`
- **操作**:
  - "Add" 按钮：弹出目录选择器 → `db.addWatchedDirectory()`
  - 删除按钮：`db.removeWatchedDirectory()`

#### 3.5 书内搜索
- **文件**: `lib/ui/pages/reader_page.dart`
- **操作**: 搜索对话框输入关键词 → 在当前书籍内容中搜索 → 高亮结果 → 跳转

---

### 阶段 4：优化与打磨（P3）

#### 4.1 阅读设置持久化
- **文件**: `lib/state/reader_provider.dart`
- **操作**: ReaderSettings 保存到 SharedPreferences 或数据库

#### 4.2 翻页动画
- **文件**: `lib/ui/pages/reader_page.dart`
- **操作**: `PageMode.simulation` 实现仿真翻页效果

#### 4.3 国际化补全
- **文件**: `lib/l10n/en_us.dart`
- **操作**: 补全所有英文翻译

#### 4.4 错误处理增强
- 全局：文件不存在/损坏时的优雅降级
- 阅读器：加载失败的错误页面

---

## 四、涉及文件清单

### 新建文件
| 文件 | 用途 |
|------|------|
| `lib/core/reader/epub_reader.dart` | EPUB 解析引擎 |
| `lib/core/reader/pdf_text_extractor.dart` | PDF 文本提取 |
| `lib/core/reader/txt_reader.dart` | TXT 文件读取 |
| `lib/models/reader_content.dart` | 统一阅读内容模型 |
| `assets/default_cover.png` | 默认封面占位图 |

### 修改文件
| 文件 | 修改内容 |
|------|---------|
| `pubspec.yaml` | 添加依赖、取消注释 assets |
| `lib/app.dart` | 添加书籍详情路由 |
| `lib/ui/pages/reader_page.dart` | 完全重写，接入真实内容 |
| `lib/ui/pages/pdf_reader_page.dart` | 合并到 ReaderPage 或保留为原版模式 |
| `lib/ui/pages/bookshelf_page.dart` | 排序、书架管理、标签功能 |
| `lib/ui/pages/book_detail_page.dart` | 路由接入、封面、元数据编辑、书签/高亮列表 |
| `lib/ui/pages/settings_page.dart` | 自动扫描、监视目录管理 |
| `lib/ui/widgets/book_card.dart` | 封面显示修复 |
| `lib/ui/widgets/book_grid.dart` | 点击导航到阅读器 |
| `lib/state/library_state.dart` | 排序 provider、进度保存 |
| `lib/state/reader_provider.dart` | 阅读进度持久化、设置持久化 |
| `lib/core/importer/importer.dart` | PDF 元数据解析增强 |

---

## 五、验证步骤

每个阶段完成后验证：

1. **阶段 1**: 导入 EPUB/PDF/TXT → 点击书籍 → 能看到真实内容 → 翻页/滚动正常 → 退出重进恢复进度
2. **阶段 2**: 排序切换生效 → 添加书签/高亮后能在详情页看到 → 移动到书架/添加标签成功
3. **阶段 3**: 编辑元数据保存成功 → 自动扫描开关生效 → 监视目录增删正常 → 书内搜索有结果
4. **阶段 4**: 阅读设置重启后保留 → 翻页动画流畅 → 英文界面完整

---

## 六、假设与风险

1. **假设**: `flutter_html` 能正确渲染 EPUB 中的常见 HTML/CSS，复杂排版可能需要降级处理
2. **假设**: `pdfx` 的文本提取对中文 PDF 效果可接受，扫描版 PDF（纯图片）无法提取文本
3. **风险**: EPUB 格式差异大（有的用 spine、有的用 NCX 导航），需充分测试
4. **风险**: PDF 重排后排版效果取决于文本提取质量，复杂布局（多栏/表格）可能不理想
5. **决策**: TTS/OCR 暂不实现（Rust fallback 不可用，需完整 TTS 引擎集成，工作量巨大）
