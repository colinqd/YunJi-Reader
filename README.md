# 芸笈 - 本地电子书阅读器

「芸笈」是一款使用 Flutter 构建的 Android 本地电子书阅读器，支持 Android 7.0（API 24）及以上版本。当前仓库只提供 Android 构建入口。

无需注册账号，不提供在线书店；书库、阅读进度和设置保存在本机。主程序未实现书籍上传接口，但第三方依赖可能合并网络权限，正式发布前仍需完成 SDK 与网络行为审计。

## 功能特性

- 阅读 EPUB、PDF、TXT、DOCX，支持常见图片和音频格式；Markdown、HTML 按纯文本打开。MOBI、AZW/AZW3、FB2、DjVu 和漫画压缩包不在阅读支持范围内。
- 支持手动导入文件与目录、SAF 目录授权、多层文件夹管理、书籍移动与批量操作，不承诺系统后台定时扫描。
- 支持 TXT 编码自动识别与手动切换，降低 GBK、Big5、UTF-16 等编码导致的乱码。
- 提供字体、字号、行高、段落间距、页边距、翻页模式、亮度和自动滚屏等阅读设置。
- 支持阅读进度恢复、章节目录、书签、文本高亮、注释、书名/作者搜索和阅读统计。
- 提供 TTS 朗读（依赖设备语音引擎）、离线 OCR 中文识别与重排、自定义字体、多套阅读主题。
- 支持书库数据备份与恢复、搜索历史、每日阅读目标。
- 适配手机和平板，支持列表、网格、封面等书架展示方式。

## 发布与更新日志

- [v1.0.0 正式版更新说明](docs/release-v1.0.0.md)
- [GitHub Releases](https://github.com/colinqd/YunJi-Reader/releases)
- [芸笈推广与收费方案](docs/yunji-growth-pricing/yunji-growth-pricing.html)

## v1.0.0 更新内容

- 完善本地书库、目录层级、批量导入、移动、标签、筛选和排序。
- 完善 EPUB/PDF/TXT/DOCX 阅读、编码识别、进度恢复、字体与排版控制。
- 增加阅读统计、搜索历史、备份恢复、自定义字体、TTS 朗读、OCR 重排和自动滚屏。
- 统一系统返回键与边缘返回手势：上层页面先返回；书架根页面需连续两次返回，并在确认框中确认后退出。
- 移除未参与构建的 Rust FFI、旧扫描模块和废弃页面，补充 Flutter/Android 测试与 CI。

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
