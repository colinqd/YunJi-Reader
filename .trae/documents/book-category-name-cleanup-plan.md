# 计划：修正书籍与分类名称的默认组合

## Summary（变更摘要）

当前书籍和分类（书架、目录）名称的生成逻辑存在"组合"问题：

- **书籍标题**对 EPUB 文件**优先取 EPUB 内部元数据**（`epub.Title`），文件名仅作为回退；但 `_sanitizeTitle` 过度清洗（按 `:`/`-`/`;` 截断副标题），导致主+副书名被切断，丢失副标题信息。
- **书架名**和**目录/分类名**都默认使用**存储目录名**（`p.basename(dirPath)`），把存储目录结构泄露到了 UI 上。

**核心原则**：
1. **书籍名字优先取文件内的主+副书名**（EPUB 元数据 Title，保留副标题），文件名仅作为回退
2. **严禁使用存储目录名或分类名作为书名的一部分**
3. **分类名不再以存储目录名作为默认值**，改由用户输入

---

## Current State Analysis（当前状态分析）

### 1. 书籍标题生成（`lib/core/importer/importer.dart`）

| 调用位置 | 当前实现 | 问题 |
|---|---|---|
| L690 `_processEpub`（EPUB 主流程） | `_sanitizeTitle(epub.Title) ?? _fileNameToTitle(filePath)` | 优先级正确；但 `_sanitizeTitle` 切断了副标题 |
| L779 `_parseEpubMetadata`（后备流程） | `_sanitizeTitle(epub.Title) ?? _fileNameToTitle(filePath)` | 同上 |
| L840 / L851 / L864 / L880 / L896 / L920 / L940 | `title ?? _fileNameToTitle(filePath)` 或 `_fileNameToTitle(filePath)` | PDF/TXT/MOBI 等回退使用文件名（OK） |

### 2. `_sanitizeTitle` 过度清洗（`importer.dart:1094`）

当前实现按以下分隔符截断：
- `-` `–` `—` `－` `_` （破折号、连字符）
- `:` `：` （中英文冒号）
- `;` `；` （分号）
- `第X部/卷` `vol.X`

**问题**：EPUB 内常见的"主书名：副书名"格式（如《三体：地球往事》《Harry Potter: Philosopher's Stone》）会被截断成只剩主书名，丢失副书名信息。

### 3. 分类（目录）名称生成（`lib/ui/widgets/import_dialog.dart`）

| 调用位置 | 当前实现 | 问题 |
|---|---|---|
| L366 `_extractDirectoryName(dirPath)` | 取 `p.basename(dirPath)` 作为 `defaultCategoryName` | 自动用存储目录名作为分类默认名 |
| L369-371 `_showCategoryNameDialog(defaultName: defaultCategoryName)` | 把目录名作为对话框的初始值 | 用户体验差，每次都要先删 |
| L400 `_findOrCreateBookshelf(svc, confirmedName, rootDirId)` | 用"分类名"作为书架名 | 书架名跟随分类名（OK） |
| L513/515/619/621 | `createDirectory(dirName, parentId: parentDirId)` + `_findOrCreateBookshelf(svc, dirName, ...)` | **子目录的书架/分类名直接用文件目录名**（问题点） |

### 4. 路径中文件 → 落入子目录的书架时

`import_dialog.dart:507` `final dirName = parts.last;` 直接取路径最后一段作为子目录名 → 这也是"存储目录名"渗入。

---

## Proposed Changes（变更方案）

### 变更 1：保留主+副书名（核心修复）

**文件**：`lib/core/importer/importer.dart`

**重写 `_sanitizeTitle`（L1094）**：保留主+副书名，仅清理以下内容：
- 书名号 `《》〈〉【】\[\]\(\)`
- 前后空白
- 控制字符

**不再截断**：
- `:` `：` 之后的内容（**保留副书名**）
- `-` `—` 之后的内容（**保留副书名**）
- `;` `；` 之后的内容

**仍然清理**（这些是污染信息，不是书名的一部分）：
- `[作者：xxx]` / `by xxx` / `【完】` / `[校对]` 等元数据标记
- `v1.0` / `修订版` / `典藏版` 等版本号
- URL / 日期 / 编号

**新的 `_sanitizeTitle` 实现**（伪代码）：

```dart
String? _sanitizeTitle(String? value) {
  if (value == null) return null;
  var cleaned = value.trim();
  if (cleaned.isEmpty) return null;

  // 1. 移除配对的元数据标记（与 _fileNameToTitle 步骤 2、3 保持一致）
  cleaned = cleaned.replaceAll(RegExp(r'\[[^\]]*\]'), ' ');  // [完][校对]
  cleaned = cleaned.replaceAll(RegExp(r'【[^】]*】'), ' ');     // 【完】【精校】
  cleaned = cleaned.replaceAll(RegExp(r'作者\s*[:：]\s*[^\s]+'), ' ');
  cleaned = cleaned.replaceAll(RegExp(r'\bby\s+[^\s]+', caseSensitive: false), ' ');
  cleaned = cleaned.replaceAll(RegExp(r'(修订版|增订版|典藏版|纪念版|完整版|'
      r'未删减版|未删节版|精华版|普及版|珍藏版|精装版|平装版|'
      r'影印版|扫描版|高清版|超清版|简体版|繁体版|原版|官方版|'
      r'正式版|试用版|v[0-9]+(?:\.[0-9]+)*|ver(?:sion)?\.?\s*[0-9]+|'
      r'beta|alpha|rc\s*[0-9]*|final)', caseSensitive: false), ' ');

  // 2. 移除书名号和括号（保留内部主+副文本）
  cleaned = cleaned.replaceAll(RegExp(r'[《》〈〉\[\]\(\)]'), '');

  // 3. 移除 URL
  cleaned = cleaned.replaceAll(RegExp(r'www\.[^\s]+|https?://[^\s]+', caseSensitive: false), ' ');

  // 4. 移除日期
  cleaned = cleaned.replaceAll(RegExp(r'\b(19|20)\d{2}[-_]?\d{1,2}[-_]?\d{1,2}\b'), ' ');

  // 5. 空白规整
  cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();

  return cleaned.isNotEmpty ? cleaned : value.trim();
}
```

**L690 / L779 调用**不变（保留现有优先级 `epub.Title → filename`）。

### 变更 2：分类名不再以存储目录名作为默认值

**文件**：`lib/ui/widgets/import_dialog.dart`

#### 2.1 主入口（L366）

将：
```dart
final defaultCategoryName = _extractDirectoryName(dirPath);
```
改为：
```dart
// 默认分类名留空，由用户输入；不再使用存储目录名
const defaultCategoryName = '';
```

#### 2.2 子目录自动创建（L513-516 和 L619-622）

子目录的书架/分类名直接用文件目录名 → 这部分**保留**（因为子目录的命名在文件系统层是有意义的，用户期望"目录=分类"），但**仅用于子目录层级**。根目录名由用户在对话框中输入。

> **决策**：仅根目录的"默认名"改为空，子目录（`dirName`）继续取路径段——这符合"导入目录结构"的用户预期。

#### 2.3 分类名对话框（L697-...）

当 `defaultName` 为空时：
- TextField 显示为空，placeholder 提示"请输入分类名称"
- onSubmitted / 点击确定时，若仍为空，回退到"新分类"而不是目录名

#### 2.4 文案更新（L738-744）

将：
```dart
'默认使用目录名称作为分类名，您可以修改',
```
改为：
```dart
'请输入分类名称（不再自动使用存储目录名）',
```

---

## Assumptions & Decisions（假设与决策）

| 决策点 | 选择 | 理由 |
|---|---|---|
| EPUB 书名来源 | **文件内主+副书名（EPUB Title 优先）** | 用户新指令明确：保留主+副书名 |
| 副标题分隔符 `:` `-` | **保留** | 用户要求"主+副"都保留 |
| 元数据标记 `[完]` `【校对】` 等 | **移除** | 这些不是书名本身 |
| 版本信息 `v1.0` `典藏版` | **移除** | 不是书名 |
| 书名号 `《》` | **移除** | 中文里是装饰符号 |
| 分类默认名 | **空** | 用户明确要求"避免使用存储目录名" |
| 分类空输入回退 | **"新分类"** | 比"目录名"更合理 |
| 书架名 | **跟随分类名** | 与用户预期一致 |
| 子目录的书架/分类名 | **继续取路径段** | 子目录就是文件目录的映射，保留 |
| 现有已导入数据 | **不动** | 数据库迁移风险，保持向后兼容 |
| 文件名清理 `_fileNameToTitle` | **保留** | 文件名作为后备时仍需要清理 |

---

## Verification（验证步骤）

### 自动化测试（新增 `test/importer_title_test.dart`）

```dart
test('EPUB 内部 Title 保留主+副书名', () {
  expect(sanitizeTitle('三体：地球往事'), '三体：地球往事');
  expect(sanitizeTitle('三体 - 地球往事'), '三体 - 地球往事');
  expect(sanitizeTitle('Harry Potter: Philosopher\'s Stone'),
         'Harry Potter: Philosopher\'s Stone');
});

test('EPUB Title 清理元数据标记', () {
  expect(sanitizeTitle('三体 [完] [校对]'), '三体');
  expect(sanitizeTitle('三体【精校版】'), '三体');
  expect(sanitizeTitle('三体：地球往事 v1.0 典藏版'),
         '三体：地球往事');
});

test('空值回退到文件名', () {
  expect(fileNameToTitle('斗破苍穹_第3卷_典藏版.txt'), '斗破苍穹');
});
```

### 手动测试（手机）

1. 准备一个 EPUB，文件名 = `三体.epub`，EPUB 内部 Title = `三体：地球往事`
2. 导入
3. 书架中显示书名 = `三体：地球往事` ✅（保留副书名）
4. 验证作者 = `刘慈欣`

5. 准备一个存储目录，路径 = `/Books/玄幻小说/`
6. 点击"导入目录"
7. 分类名对话框输入框为空 ✅（不预填存储目录名）
8. 输入"玄幻小说"
9. 创建的分类 = "玄幻小说"，**不再绑定到存储目录名**

10. 重复导入：分类对话框依然显示空 ✅
11. 输入空 + 点确定 → 创建"新分类" ✅

---

## Files Changed（变更文件清单）

| 文件 | 变更类型 | 变更内容 |
|---|---|---|
| `lib/core/importer/importer.dart` | 修改 | 重写 `_sanitizeTitle`：保留主+副书名、清理元数据标记/版本号/书名号 |
| `lib/ui/widgets/import_dialog.dart` | 修改 | L366 默认名改空、L738 文案更新、空输入回退到"新分类" |
| `test/importer_title_test.dart` | 新增 | 副书名保留 + 元数据清理 + 文件名回退的单元测试 |

---

## 不变更的部分

- 数据库结构
- 已存在数据的展示
- 子目录的命名（继续用路径段）
- 书架命名（继续跟随分类名）
- 阅读器页面、搜索索引
- 重命名 UI 流程
