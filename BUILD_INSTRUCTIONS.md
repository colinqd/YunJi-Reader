# ReadStone 电子书阅读器 - 构建说明

## 前置要求

### 通用要求
- **Flutter SDK**: 3.0 或更高版本
- **Dart SDK**: 3.0 或更高版本（通常随 Flutter 一起安装）

### 各平台专用要求

#### Windows
- Visual Studio 2022 (或更高版本)
  - 需要安装 "使用 C++ 的桌面开发" 工作负载
  - Windows 10 SDK 或 Windows 11 SDK
- PowerShell 5.0 或更高版本

#### Android
- Android Studio
- Android SDK (API 21 或更高版本)
- Android NDK (用于原生代码编译，可选)
- 一个物理设备或模拟器

#### Linux
- GCC 和 G++
- CMake
- GTK 3.0 开发文件
- X11 头文件

#### macOS
- Xcode 13 或更高版本
- CocoaPods

## 构建步骤

### 1. 项目初始化

首先，确保你的 Flutter 环境已正确配置：

```bash
# 检查 Flutter 状态
flutter doctor

# 查看已安装的 Flutter 版本
flutter --version
```

### 2. 获取依赖

在项目根目录下运行：

```bash
flutter pub get
```

### 3. 生成代码

本项目使用了一些代码生成工具（如 Drift、Freezed），需要运行以下命令：

```bash
# 首次运行
flutter pub run build_runner build --delete-conflicting-outputs

# 监听变化并自动重新生成（开发模式）
flutter pub run build_runner watch
```

### 4. 构建应用

#### Windows 平台

```bash
# 调试版本
flutter build windows

# 发布版本
flutter build windows --release
```

输出文件将位于：`build/windows/runner/Release/`

#### Android 平台

```bash
# 生成 APK
flutter build apk

# 生成 App Bundle (aab)
flutter build appbundle

# 发布版本的 APK
flutter build apk --release
```

输出文件将位于：`build/app/outputs/apk/release/` 或 `build/app/outputs/bundle/release/`

#### 其他平台

```bash
# Linux
flutter build linux

# macOS
flutter build macos

# iOS (需要 macOS 和 Xcode)
flutter build ios
```

## 运行应用

### 开发模式运行

```bash
# 运行所有可用平台
flutter devices

# 在特定平台上运行
flutter run -d windows
flutter run -d android
flutter run -d linux
```

## Rust 原生核心 (可选)

如果需要编译和使用 Rust 原生核心库，请参考：

- Windows: [native_core/build_windows.ps1](native_core/build_windows.ps1)
- Android: [native_core/build_android.sh](native_core/build_android.sh)

要求：
- Rust 1.70 或更高版本
- Cargo

安装 Rust:
```bash
# 访问 https://rustup.rs/ 下载并安装
# 或使用：
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
```

## 常见问题

### 1. Flutter SDK 未找到

问题：命令提示 "flutter is not recognized"

解决：
1. 检查 Flutter SDK 是否安装
2. 将 Flutter SDK 的 `bin` 目录添加到系统 PATH 环境变量
3. 重启命令行或 IDE

### 2. 代码生成错误

问题：`pub run build_runner build` 报错

解决：
```bash
# 清理并重新运行
flutter pub deactivate build_runner
flutter pub run build_runner clean
flutter pub run build_runner build --delete-conflicting-outputs
```

### 3. Windows 编译错误

问题：Windows 平台编译失败

解决：
- 确保已安装 Visual Studio 2022 和正确的工作负载
- 运行 `flutter doctor -v` 检查环境

### 4. 依赖冲突

问题：依赖包版本冲突

解决：
```bash
# 删除 .packages 和 .flutter-plugins 文件，重新获取依赖
flutter clean
flutter pub get
```

## 开发 IDE 推荐

- **Android Studio/IntelliJ IDEA**: 安装 Flutter 和 Dart 插件
- **VS Code**: 安装 Flutter 和 Dart 扩展

## 项目结构

```
Read/
├── lib/              # Flutter 应用源代码
│   ├── core/         # 核心功能
│   ├── models/       # 数据模型
│   ├── state/        # 状态管理
│   ├── ui/           # UI 组件
│   └── main.dart     # 入口点
├── native_core/      # Rust 原生代码
├── android/          # Android 平台代码
├── windows/          # Windows 平台代码
├── assets/           # 资源文件
└── docs/             # 项目文档
```
