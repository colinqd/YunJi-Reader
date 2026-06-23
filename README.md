# ReadStone - 电子书阅读器

一个现代化的、功能丰富的跨平台电子书阅读器，使用 Flutter 和 Rust 构建。

## 功能特性

- 支持多种电子书格式：EPUB、PDF、MOBI、TXT 等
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
- **原生核心**: Rust (用于高性能解析和渲染)

## 项目结构

```
Read/
├── lib/                    # Flutter 应用代码
│   ├── core/              # 核心服务
│   ├── ffi/               # Rust FFI 桥接
│   ├── models/            # 数据模型
│   ├── state/             # 状态管理
│   ├── ui/                # UI 组件
│   └── main.dart          # 入口文件
├── native_core/           # Rust 原生代码
├── docs/                  # 项目文档
└── pubspec.yaml           # 项目配置
```

## 开始使用

### 前置要求

- Flutter SDK 3.0+
- Dart SDK 3.0+
- Rust 1.70+ (可选，用于构建原生核心)
- Android Studio / Visual Studio (根据目标平台)

### 安装步骤

1. 克隆项目
2. 安装 Flutter 依赖：
   ```bash
   flutter pub get
   ```
3. 生成代码：
   ```bash
   dart run build_runner build --delete-conflicting-outputs
   ```
4. 运行应用：
   ```bash
   flutter run
   ```

## 构建说明

### Windows 应用

```bash
flutter build windows --release
```

### Android APK

```bash
flutter build apk --release
```

### 带 Rust 核心构建

参考 `native_core/build_windows.ps1` 或 `native_core/build_android.sh` 脚本。

## 许可证

本项目采用 MIT 许可证。
