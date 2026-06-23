# 调试会话：导入文件和导入目录功能失效

**Session ID**: `import-file-broken`
**Status**: [OPEN]
**Date**: 2026-06-16

---

## 1. 用户报告症状

- **预期**：点击"导入文件"或"导入目录"按钮后，能够选择本地书籍文件/目录，并将其导入到书库中。
- **实际**：用户反馈"导入文件和导入目录的功能都没有用"。
- **影响范围**：核心导入流程，阻塞整个书库使用。
- **复现步骤**：进入书架页面 → 点击导入按钮 → 选择"导入文件"或"导入目录" → 操作无响应/无结果

---

## 2. 初始假设 (5个可证伪假设)

### H1: file_picker 权限/平台适配问题
- **现象**：`file_picker` 在 Android 11+ 上无法正确返回文件路径（返回 SAF URI 而非真实路径）
- **验证点**：检查 `FilePicker.platform.pickFiles()` 的返回值，检查 path/uri 字段
- **反证条件**：如果路径正确传入但导入逻辑仍失败，则不是该原因

### H2: 文件路径处理错误（沙盒/SAF URI）
- **现象**：Android 10+ 的文件访问限制，应用只能看到沙盒目录。导入时获取的是 content:// URI 而不是 /storage/... 路径
- **验证点**：检查 `file_picker` 是否需要配置 SAF，使用 `getApplicationDocumentsDirectory` 处理文件
- **反证条件**：如果文件确实复制到应用沙盒并能读取

### H3: 导入逻辑未真正保存到数据库
- **现象**：UI 显示导入进度/结果，但实际数据库未插入记录（`db.insertBook` 失败或参数错误）
- **验证点**：检查 importer.dart 的 importFile() 流程，检查 db 调用是否成功
- **反证条件**：如果数据库插入成功

### H4: 状态管理未刷新（Riverpod Provider 未 invalidate）
- **现象**：导入成功但 `allBooksProvider` 未刷新，UI 看不到新书
- **验证点**：检查导入完成后是否调用 `ref.invalidate(allBooksProvider)`
- **反证条件**：如果 invalidate 被调用

### H5: UI 按钮 onPressed 回调为空
- **现象**：`import_dialog.dart` 中按钮的 `onPressed` 回调没绑定实际逻辑
- **验证点**：直接查看 import_dialog.dart 源码
- **反证条件**：如果回调有实际逻辑

---

## 3. 插桩/取证计划

第一步：静态分析
- 读取 [import_dialog.dart](file:///d:/MyProg/Read/lib/ui/widgets/import_dialog.dart) - 确认 UI 入口
- 读取 [importer.dart](file:///d:/MyProg/Read/lib/core/importer/importer.dart) - 确认核心逻辑
- 读取 [import_dialog.dart](file:///d:/MyProg/Read/lib/ui/pages/import_dialog.dart)（如存在）— 在两个路径查找

第二步：运行时验证
- 通过 `adb logcat` 抓取 Flutter 日志
- 在 `importFile()` 中插入 `debugPrint` 输出关键变量（path、result、exception）

第三步：实施修复并重新构建 APK 安装

---

## 4. 当前进度

- [x] Step 1: 静态分析
- [x] Step 1.5: 实施修复（withData + 沙盒写入 + 错误反馈）
- [x] Step 2: 运行时验证（logcat 抓取）
  - **证据 1**：mp3 文件格式不支持
  - **证据 2（关键根因）**：`SqliteException(1): unknown column "book_id_id" in foreign key definition`
- [x] Step 2.5: 二次优化 + 真实修复
  - [x] 三个按钮的 subtitle 改为清晰描述
  - [x] "导入文件"在文件格式不支持时给出"已跳过 + 提示"
  - [x] "导入目录"在打开选择器前/后增加 SnackBar 提示
  - [x] 软件名"芸笈"
  - [x] **修复 DB schema bug**：[BookshelfBooks FK](file:///d:/MyProg/Read/lib/core/database/tables.dart#L107-L121)
- [x] Step 3: 清理插桩代码（import_dialog.dart）
- [x] Step 4: 卸载重装（清错误 schema）→ 新版本 PID 28654
- [ ] Step 5: 用户复测

## 5. 关键证据

### 证据 A（首次）：用户选 mp3
```
[DEBUG_IMPORT] file[0]: name=...mp3, hasBytes=true, size=248479
WARNING: Unsupported format: mp3
```

### 证据 B（第二次 - 真正根因）：DB schema bug
```
WARNING: 2026-06-16 16:51:54.868931: DB hash lookup failed: SqliteException(1): 
  while executing, unknown column "book_id_id" in foreign key definition, SQL logic error (code 1)
SEVERE: 2026-06-16 16:51:54.905896: Failed to insert book into DB: ...命理调候宝策.pdf
```

### 修复：[tables.dart:118](file:///d:/MyProg/Read/lib/core/database/tables.dart#L118)
```diff
- 'FOREIGN KEY(book_id_id) REFERENCES bookshelves(id) ON DELETE CASCADE',
+ 'FOREIGN KEY(bookshelf_id) REFERENCES bookshelves(id) ON DELETE CASCADE',
```

## 6. 用户操作指引（新版本已安装 PID 24745，旧数据库已清除）

1. 打开应用（应该看到"芸笈"应用名）
2. 进入"书架"页面
3. 点击右上角"导入"按钮
4. **测试 1 - 导入文件**：选择"导入文件" → 选一个 **.epub 或 .pdf 或 .txt** → 确认
   - 预期：出现"导入成功 1 本"提示
5. **测试 2 - 导入目录**：选择"导入目录" → 弹出系统目录选择器 → 选一个含电子书的目录
   - 预期：先"正在扫描…"，然后"导入完成 X/Y"
6. 完成测试后回复 A/B/C/D
   - A: 修复成功
   - B: 仍无法导入（附 logcat/截图）
   - C: 部分成功
   - D: 不再测试，清理插桩