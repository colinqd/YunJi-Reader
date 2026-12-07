# 芸笈 v1.0.0

芸笈是一款本地优先的 Android 电子书阅读器，支持 Android 7.0（API 24）及以上版本。无需注册账号，不提供在线书店；书库、阅读进度和设置保存在本机。主程序未实现书籍上传接口，但第三方依赖可能合并网络权限，正式上架前需完成 SDK 与网络行为审计。

## 本版本亮点

- **本地书库管理**：支持文件与目录导入、SAF 目录授权、多层文件夹、批量移动、标签、筛选和排序。
- **列表批量管理**：播放列表、书架和搜索结果支持左滑删除、长按多选、全选与批量操作；删除书籍时可选择同时清理本地文件。
- **多格式阅读**：支持 EPUB、PDF、TXT、DOCX，以及常见图片和音频格式；Markdown、HTML 按纯文本打开。
- **TXT 编码处理**：自动识别 UTF-8、UTF-16、GBK/GB18030、Big5 等编码，也可手动切换。
- **个性化阅读**：字体、字号、行高、段落间距、页边距、翻页模式、亮度、自动滚屏和多套主题。
- **阅读记录**：进度恢复、章节目录、书签、高亮、注释、书名/作者搜索、阅读统计和每日目标。
- **实用工具**：TTS 朗读（依赖设备语音引擎）、离线 OCR 中文识别与重排、自定义字体、书库备份与恢复、搜索历史。
- **返回导航**：系统返回键和边缘返回先关闭上层页面；书架根页面连续两次返回后，经确认对话框退出，避免一次滑动直接退出。

## 源码与构建

本 Release 提供完整源码与正式签名的 APK，安装包可从 GitHub Releases 下载；也可按以下说明自行编译和签名。

- 最低 Flutter：3.29.0 / Dart 3.7.0
- 推荐版本：Flutter 3.29.3 / Dart 3.7.2
- Android：JDK 17、SDK Platform 36、NDK 27.0.12077973

```bash
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub -j 1
flutter build apk --release
```

正式签名必须按 `BUILD_INSTRUCTIONS.md` 配置本地 `android/key.properties` 或 `YUNJI_SIGNING_*` 环境变量，不要把密钥库和口令提交到仓库。

## 验证情况

- `flutter analyze --no-pub`：无问题。
- Flutter 测试：172 项全部通过（单并发）。
- Android 原生单元测试：`:app:testDebugUnitTest` 通过。
- 调试 APK 已完成真机安装验证。

## 支持范围与已知边界

- 当前仓库只提供 Android 构建入口，不提供 Windows、Linux、macOS 或 iOS runner。
- MOBI、AZW/AZW3、FB2、DjVu 和漫画压缩包不在阅读支持范围内。
- 不承诺系统后台定时扫描；可手动导入文件和目录。
- 恢复备份后，部分外部文件或 SAF 目录可能需要重新授权。

## 许可证

源代码按 MIT License 发布，详见仓库 `LICENSE`。第三方依赖保留其各自许可证。
