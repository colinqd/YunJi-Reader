# 书架布局优化 & 目录导入修复方案

## 一、问题分析

### 1.1 目录导入死机问题

**根因：** 批量导入在主 Isolate 中执行大量同步耗时操作，阻塞 UI 线程。

分析 `lib/core/importer/importer.dart` 中 `importBatch()` 方法（L266-363）：

```
预哈希阶段（L287-299）：对所有文件逐个 computeFileHash，完全顺序执行，无 yield
    ↓
分批导入阶段（L304-354）：每批 concurrent=4，内部调用 importSingleFile
    ↓
importSingleFile 内部（L119-260）：
  - SHA256 哈希计算（流式OK）
  - EPUB 解析：readAsBytes() 将整个文件读入内存
  - 封面生成：逐像素 600×800=480,000 次 setPixelRgba 调用
  - 封面编码：encodeJpg 耗时
  - 数据库写入
  - 搜索索引更新
```

整个流程中唯一让出主线程的地方是 `Future.wait(futures)` 的并发等待，但单个 `importSingleFile` 调用内的 CPU 密集操作（封面生成、EPUB 解析）完全阻塞主 Isolate。

### 1.2 书架布局问题

**现状：**
- 固定 3 列网格（`bookGridCrossAxisCountProvider` 默认 3）
- 封面宽高比 `itemWidth / (itemWidth * 1.55)` ≈ 0.645，过于窄长
- 卡片分 `flex:5` 封面 + `flex:3` 信息，信息区占比较大
- 仅显示书名、作者、3px 进度条
- 无自适应布局、无密度选择、无分组视图

**行业对比：**

| 特性 | 微信读书 | Legado | Apple Books | 当前项目 |
|------|---------|--------|-------------|---------|
| 列数自适应 | 固定2-3列 | 1-9列可调 | 自适应 | 固定3列 |
| 布局模式 | 网格+列表 | 5种模式 | 网格+列表 | 网格+列表 |
| 封面比例 | ~2:3 | 可配置 | ~2:3 | ~9:14 (过窄) |
| 信息密度 | 书名+进度 | 可配置多行 | 书名+作者 | 书名+作者+进度 |
| 分组/分类 | 书单/分组 | 书架分组 | 收藏集 | 筛选标签 |
| 排序方式 | 最近/手动 | 多种 | 最近/书名/作者/手动 | 书名/作者/最近 |
| 横竖屏适配 | 自适应 | 独立配置 | 自适应 | 无 |

---

## 二、优化方案

### 2.1 修复目录导入死机（方案 A：轻量修复，推荐）

**思路：** 不引入 Isolate 复杂度，通过在关键耗时点插入 `await Future.delayed(Duration.zero)` 让出主线程，并增加每批之间的 yield 间隔。

**修改文件：** `lib/core/importer/importer.dart`

**改动点：**

1. **预哈希阶段增加 yield（L287-299）：** 每处理完一个文件的哈希后 `await Future.delayed(Duration.zero)`，让 UI 有机会更新进度。

2. **每批之间增加 yield（L332后）：** 在 `Future.wait(futures)` 完成后，增加 `await Future.delayed(const Duration(milliseconds: 50))`，确保 UI 线程有时间渲染进度条。

3. **封面生成优化（L621-689 `_generateDefaultCover`）：** 将 600×800 改为 300×400 缩略图，导入时不需要全分辨率封面；减少逐像素绘制，使用 `img.fill()` 先填充背景色。

4. **增加取消机制：** 在 `importBatch` 和 `importSingleFile` 中支持取消令牌，用户可通过进度对话框取消导入。

**修改文件：** `lib/ui/widgets/import_dialog.dart`

5. **进度对话框改为真正可取消：** 当前"后台运行"按钮只是关闭对话框，导入仍在后台继续。改为"取消"按钮，发送取消信号终止导入。

### 2.2 书架布局全面重构

参照微信读书、Legado、Apple Books 的最佳实践，重构书架为多密度、自适应布局。

#### 2.2.1 布局密度模式

新增三种密度模式，用户可在设置中切换（默认：舒适模式）：

| 模式 | 列数(手机) | 封面比例 | 信息展示 | 适用场景 |
|------|----------|---------|---------|---------|
| 紧凑 | 4-5列 | 1:1.5 | 仅书名(1行) | 大量书籍快速浏览 |
| 舒适 | 3列 | 2:3 | 封面+书名+作者+进度 | 日常使用（默认） |
| 封面 | 3列 | 2:3 | 仅封面 | 视觉浏览，类 Apple Books |

**新增文件：** `lib/ui/widgets/bookshelf_settings.dart` — 书架设置底部弹窗

#### 2.2.2 响应式自适应列数

**修改文件：** `lib/ui/widgets/book_grid.dart`

使用 `LayoutBuilder` 根据实际可用宽度动态计算列数：

```
< 360px  → 2列
360-600  → 3列（舒适）/ 4列（紧凑）
600-840  → 4列（舒适）/ 5列（紧凑）
840-1200 → 5列（舒适）/ 6列（紧凑）
> 1200   → 6列（舒适）/ 8列（紧凑）
```

横屏时自动增加1-2列。

#### 2.2.3 卡片重构

**修改文件：** `lib/ui/widgets/book_card.dart`

参照微信读书的卡片设计：

- 圆角：12px → 16px（更柔和）
- 封面比例：固定 2:3（宽度:高度），`object-fit: cover`
- 阴影：`elevation: 2`，选中时 `elevation: 4`
- 信息区：精简为封面下方 2 行（书名 bold 14px + 作者 12px），进度条集成到封面底部 overlay
- 未读角标：封面右上角蓝色圆点
- 格式标签：封面右下角半透明标签（EPUB/PDF/TXT）

#### 2.2.4 新增功能：快速滚动条

**修改文件：** `lib/ui/widgets/book_grid.dart`

当书籍超过 30 本时，右侧显示快速滚动指示器（首字母索引），类似微信读书。

#### 2.2.5 新增功能：书架分组视图

**修改文件：** `lib/ui/pages/bookshelf_page.dart`

在顶部筛选栏增加"分组"选项，支持按以下维度分组显示：
- 按格式分组（EPUB / PDF / TXT / ...）
- 按导入时间分组（今天 / 本周 / 更早）
- 按书架分组（需要书架功能支持）

每组显示为带标题的 Section。

#### 2.2.6 排序增强

**修改文件：** `lib/ui/pages/bookshelf_page.dart`

增加排序选项：按书名、作者、添加时间、上次阅读时间、阅读进度（正序/倒序）。

---

## 三、详细实施计划

### Phase 1：修复导入死机（优先级：高）

**文件：** `lib/core/importer/importer.dart`

1. 在 `importBatch` 的预哈希循环中（L288），每处理完一个文件后插入：
   ```dart
   await Future.delayed(Duration.zero);
   ```

2. 在 `importBatch` 的每批处理完成后（L332后），插入：
   ```dart
   await Future.delayed(const Duration(milliseconds: 30));
   ```

3. 在 `_generateDefaultCover` 中（L621-689）：
   - 将封面尺寸从 600×800 降至 300×400
   - 使用 `img.fill()` 替代逐像素绘制
   - 将 `BitmapFont` 文字大小按比例缩小

4. 在 `importBatch` 方法签名中增加可选的 `CancelToken` 参数，在循环中检查取消状态。

**文件：** `lib/ui/widgets/import_dialog.dart`

5. 将"后台运行"按钮改为"取消导入"，点击后发送取消信号并关闭对话框。

6. 在 `_importDirectory` 中增加异常处理，确保 SAF 路径导入失败时有明确的错误提示。

### Phase 2：书架布局重构（优先级：高）

**文件：** `lib/state/library_state.dart`

7. 新增 `bookshelfDensityProvider`（StateProvider<BookshelfDensity>），枚举值：`compact`, `comfortable`, `coverOnly`。

**文件：** `lib/ui/widgets/book_grid.dart`

8. 重构 `BookGrid`：
   - 移除固定的 `bookGridCrossAxisCountProvider`
   - 使用 `LayoutBuilder` 动态计算列数
   - 根据密度模式调整列数和卡片比例
   - 新增 `_buildGroupedSection` 方法支持分组显示
   - 新增右侧快速滚动条（当书籍 > 30 时显示）

**文件：** `lib/ui/widgets/book_card.dart`

9. 重构 `BookCard`：
   - 封面比例固定 2:3
   - 圆角 16px
   - 简化信息区（封面下方 2 行文本）
   - 进度条移至封面底部 overlay
   - 新增格式标签（封面右下角）
   - 新增未读角标（封面右上角，当 `readingProgress == 0` 时）
   - 新增 `_buildCoverOnlyCard` 用于封面模式

**文件：** `lib/ui/pages/bookshelf_page.dart`

10. 在 AppBar 的 `more_vert` 菜单中增加"布局密度"选项，弹出 `BookshelfSettingsSheet`。
11. 排序支持正序/倒序切换。
12. 筛选栏增加"分组"选项。

**新增文件：** `lib/ui/widgets/bookshelf_settings.dart`

13. 书架设置底部弹窗，包含：
    - 密度模式选择（紧凑/舒适/封面）
    - 排序方式选择
    - 分组方式选择

### Phase 3：横竖屏适配 & 细节优化（优先级：中）

**文件：** `lib/ui/widgets/book_grid.dart`

14. 监听 `MediaQuery.orientation`，横屏时自动增加列数。

**文件：** `lib/ui/widgets/book_card.dart`

15. 列表模式（非网格）优化：增大封面缩略图，增加更多信息行（页数、格式、上次阅读时间）。

---

## 四、不做的优化

- 不引入 Isolate 进行封面生成（复杂度高，收益有限，封面缩略图优化后已足够）
- 不实现 3D 书架效果（与当前扁平化 Material Design 风格不一致）
- 不引入外部依赖包（如 `breakpoint`、`screenwise`），使用原生 `LayoutBuilder` 即可满足需求

---

## 五、验证方式

1. **导入测试：** 选择包含 50+ 本电子书的目录，观察导入过程中 UI 是否响应、进度条是否平滑更新。
2. **布局测试：** 在 3 种密度模式间切换，验证列数、卡片比例、信息展示是否正确。
3. **响应式测试：** 在手机竖屏、手机横屏、平板横屏下验证列数自适应。
4. **回归测试：** 列表视图切换、长按多选、批量操作等功能不受影响。