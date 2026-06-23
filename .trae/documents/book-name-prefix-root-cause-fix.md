# 书名"primary+目录+..."前缀问题根因分析与修复计划

## 1. 根因

**核心问题在 Kotlin 层 `cacheSafFile` 函数（MainActivity.kt 第207行）：**

```kotlin
val name = uri.lastPathSegment ?: "unknown"
```

SAF `content://` URI 的 `lastPathSegment` 返回的是 **document ID**，而非纯文件名。格式通常为：

```
primary:Books/玄幻/三体.epub
```

后续处理：
1. `safeName = name.replace(Regex("[^\\w\\-. ]"), "_")` → `primary_Books_玄幻_三体.epub`
2. 缓存路径变为 `/data/.../saf_cache/primary_Books_玄幻_三体.epub`
3. Dart 层 `p.basenameWithoutExtension` 提取 → `primary_Books_玄幻_三体`
4. `_fileNameToTitle` 步骤12 把下划线替换为空格 → `primary Books 玄幻 三体`
5. **最终书名 = "primary Books 玄幻 三体"**

## 2. 完整调用链

```
SAF 目录导入
  → import_dialog._importSafDirectoryHierarchy()
    → Kotlin listSafDirectory() 返回 {uri, name, path}
      → name = 真实文件名（正确）
      → uri = content://... 文档 URI
    → 对每个文件:
      → PlatformPath.toLocalPath(content:// URI)
        → _safToLocalCache()
          → Kotlin cacheSafFile()
            → uri.lastPathSegment = "primary:Books/玄幻/三体.epub"  ← BUG
            → safeName = "primary_Books_玄幻_三体.epub"
            → 返回 "/data/.../saf_cache/primary_Books_玄幻_三体.epub"
      → svc.importBook(localPath)
        → importSingleFile(localPath)
          → _fileNameToTitle(localPath)
            → basename → "primary_Books_玄幻_三体"
            → 清洗后 → "primary Books 玄幻 三体"  ← 错误书名
```

## 3. 修复方案

### 3.1 核心修复：Kotlin `cacheSafFile` 使用 ContentResolver 获取真实文件名

**文件**: `android/app/src/main/kotlin/com/example/yunji/MainActivity.kt` 第199-239行

将第207行：
```kotlin
val name = uri.lastPathSegment ?: "unknown"
```

改为通过 `ContentResolver` 查询 `DISPLAY_NAME`：
```kotlin
var displayName: String? = null
try {
    contentResolver.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
        if (cursor.moveToFirst()) {
            displayName = cursor.getString(0)
        }
    }
} catch (_: Exception) {}
val name = displayName ?: uri.lastPathSegment ?: "unknown"
```

这样 `name` 就是纯文件名（如 `三体.epub`），而非包含路径的 document ID。

### 3.2 辅助修复：`_fileNameToTitle` 增加对 SAF 缓存路径特征的识别

**文件**: `lib/core/importer/importer.dart` 第1084行

在 `_fileNameToTitle` 开头增加对 SAF 缓存路径特征（`primary_` 开头 + 多段下划线分隔 + 中文）的识别和清洗，作为防御性措施：

在步骤1之前增加：
```dart
// 0. 识别 SAF 缓存路径产生的"primary_XXX_书名"格式
//    如 "primary_Books_玄幻_三体" → "三体"
if (name.startsWith('primary_') || name.startsWith('secondary_')) {
  final parts = name.split('_').where((s) => s.isNotEmpty).toList();
  if (parts.length > 1) {
    // 取最后一段作为书名（假设最后一段是实际书名）
    name = parts.last;
  }
}
```

### 3.3 清理无效的分类前缀识别

**文件**: `lib/core/importer/importer.dart` 第1216-1258行

之前添加的 `_findClassificationPrefixEnd` 函数匹配的是 `primary 777 书法类` 格式（空格分隔），但实际产生的格式是 `primary_Books_玄幻_三体`（下划线分隔）。此函数可以保留但需要增加对下划线分隔格式的匹配，或者简化为更通用的逻辑。

建议：在 `_findClassificationPrefixEnd` 中增加模式4：
```dart
// 模式4：SAF 缓存产生的 "primary_XXX_书名" 格式
//   "primary_Books_玄幻_三体" → 取最后一段 "三体"
final pattern4 = RegExp(
  r'^\s*(?:primary|secondary|tertiary)_[^_]+(?:_[^_]+)*_',
  caseSensitive: false,
);
final m4 = pattern4.firstMatch(input);
if (m4 != null) return m4.end;
```

## 4. 修改文件清单

| 文件 | 修改内容 | 优先级 |
|------|----------|--------|
| `android/app/src/main/kotlin/com/example/yunji/MainActivity.kt` | `cacheSafFile` 使用 ContentResolver 获取真实文件名 | **高（根因修复）** |
| `lib/core/importer/importer.dart` | `_fileNameToTitle` 增加 SAF 缓存路径特征识别 | 中（防御性修复） |
| `lib/core/importer/importer.dart` | `_findClassificationPrefixEnd` 增加下划线分隔模式 | 低（补充修复） |

## 5. 验证步骤

1. 编译 APK 并安装到手机
2. 通过 SAF 选择包含子目录的电子书目录导入
3. 验证书名是否为纯书名（如 `三体`），而非 `primary Books 玄幻 三体`
4. 运行单元测试 `flutter test test/core/importer/`
5. 使用"重新整理书名"功能修复已有的错误书名
