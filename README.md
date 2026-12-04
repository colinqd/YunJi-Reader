# ReadStone - 电子书阅读器

一个使用 Flutter 构建的 Android 本地电子书阅读器，支持 Android 7.0（API 24）及以上版本。当前仓库只提供 Android 构建入口。

## 功能特性

- 阅读 EPUB、PDF、TXT、DOCX，支持常见图片和音频格式；Markdown、HTML 按纯文本打开。MOBI、AZW/AZW3、FB2、DjVu 和漫画压缩包不在阅读支持范围内。
- 支持手动导入文件与目录，不承诺系统后台定时扫描。
- 现代化的 Material Design 3 UI
- 多主题支持（浅色、深色、护眼）
- 文本高亮和注释功能
- 内置搜索功能
- 阅读进度追踪
- 目录导航
- 字体大小和间距调整

## 技术架构

- **前端框架**: Flutter (Dart)
- **状态管理**: Riverpod
- **数据库**: Drift (SQLite)
- **路由**: GoRouter

应用是纯 Dart 实现，不包含原生（Rust/FFI）核心：原 `native_core/` 与 `lib/ffi/` 因未参与任何构建且无调用方，已于 2026-12-02 移除（需要时可在 git 历史中找回）。

## 项目结构

```
Read/
├── lib/                    # Flutter 应用代码
│   ├── core/              # 核心服务（数据库、导入、阅读器、扫描、备份）
│   ├── models/            # 数据模型
│   ├── state/             # 状态管理
│   ├── ui/                # UI 组件
│   └── main.dart          # 入口文件
├── test/                  # 单元与 Widget 测试
├── docs/                  # 项目文档（含早期设计稿）
└── pubspec.yaml           # 项目配置
```

## 开始使用

最低要求为 Flutter 3.29.0 / Dart 3.7.0；建议使用与 CI 一致的 Flutter 3.29.3（内置 Dart 3.7.2）、JDK 17、Android SDK 平台 36 及 NDK 27.0.12077973。配置设备后，在仓库根目录运行：

```bash
flutter pub get --enforce-lockfile
flutter devices
flutter run -d <device-id>
```

常规构建使用已提交的生成代码。签名发布使用仓库根目录的 `build_release.ps1`；完整环境、调试 APK 和正式签名说明见 [构建说明](BUILD_INSTRUCTIONS.md)。本仓库未提供 Windows、Linux、macOS 或 iOS runner。

## 许可证

本项目采用 MIT 许可证。
