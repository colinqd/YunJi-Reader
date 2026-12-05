# ReadStone 电子书阅读器 - 快速开始

> **历史资料提示**：ReadStone 是「芸笈」的旧暂定名。当前环境要求、测试和正式签名步骤请使用 [Android 构建说明](BUILD_INSTRUCTIONS.md)，不要依据本文构建 Windows 版本。

## 🚀 一分钟快速构建指南

### 方法一：使用自动化脚本（推荐）

在 Windows 上，右键点击 `build_release.ps1`，选择 "使用 PowerShell 运行"，或者在命令行中执行：

```powershell
.\build_release.ps1
```

### 方法二：手动构建

#### 1. 安装 Flutter（如果尚未安装）
下载地址：https://flutter.dev/docs/get-started/install/windows

#### 2. 验证 Flutter 安装
```bash
flutter doctor
```

#### 3. 开始构建
```bash
# 1. 清理并获取依赖
flutter clean
flutter pub get

# 2. 生成代码（Drift、Freezed）
flutter pub run build_runner build --delete-conflicting-outputs

# 3. 构建 Windows 发布版本
flutter build windows --release

# 4. (可选) 构建 Android APK
flutter build apk --release
```

## 📦 输出位置

构建成功后，找到您的应用程序：

### Windows
- **位置**: `build\windows\runner\Release\`
- **可执行文件**: `readstone.exe`

### Android
- **位置**: `build\app\outputs\flutter-apk\`
- **APK 文件名**: `app-release.apk`

## 🎯 开发模式运行

如果您想在开发模式下运行应用程序：

```bash
# Windows
flutter run -d windows

# Android
flutter run -d android
```

## 📋 常见问题

### Q: Flutter 命令提示未找到
**A**: 确保将 Flutter SDK 目录添加到 PATH 环境变量中，重启命令行或 IDE。

### Q: build_runner 报错
**A**: 运行：`flutter pub deactivate build_runner && flutter pub run build_runner clean` 然后重试。

### Q: Windows 构建失败
**A**: 确保安装了 Visual Studio 2022 和 "使用 C++ 的桌面开发" 工作负载。

---
