# Flutter SDK 安装指南

> **历史资料提示**：本文是早期环境安装记录，其中部分路径和步骤已过时。当前应用名为「芸笈」，构建、测试与签名请以 [Android 构建说明](BUILD_INSTRUCTIONS.md) 为准。

## 📦 方法一：使用 Puro（推荐）

Puro 是一个 Flutter SDK 版本管理工具，可以轻松安装和切换不同的 Flutter 版本。

### 步骤：

1. **安装 Puro**
   ```powershell
   winget install puro
   ```

2. **使用 Puro 安装 Flutter**
   ```powershell
   puro install stable
   ```

3. **设置当前 Flutter 版本**
   ```powershell
   puro use stable
   ```

4. **验证安装**
   ```powershell
   puro flutter --version
   ```

---

## 📦 方法二：手动下载安装（最可靠）

### 步骤：

1. **下载 Flutter SDK**
   - 访问：https://flutter.dev/docs/get-started/install/windows
   - 下载 Stable 版本的 zip 压缩包

2. **解压文件**
   - 建议解压到：`C:\flutter` 或 `D:\flutter`
   - 将压缩包内容解压到该目录

3. **配置环境变量**
   - 右键点击 "此电脑" → "属性" → "高级系统设置" → "环境变量"
   - 在 "用户变量" 或 "系统变量" 中编辑 `Path`
   - 添加新条目：`C:\flutter\bin`（或您的解压路径加 \bin）

4. **打开新的 PowerShell 窗口并验证**
   ```powershell
   flutter --version
   ```

---

## 📦 方法三：使用 Chocolatey（备选）

如果您有 Chocolatey 包管理器：

```powershell
# 先安装 Chocolatey（如果没有）
Set-ExecutionPolicy Bypass -Scope Process -Force
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
iex ((New-Object System.Net.WebClient).DownloadString('https://chocolatey.org/install.ps1'))

# 安装 Flutter
choco install flutter
```

---

## 🔧 安装完成后的步骤

### 1. 运行 Flutter Doctor

```powershell
flutter doctor
```

这将检查您的开发环境并报告任何问题。

### 2. 配置 Windows 开发（如果需要）

确保已安装 Visual Studio 2022 及以下工作负载：
- "使用 C++ 的桌面开发"

### 3. 构建 ReadStone 项目

进入项目根目录，运行：
```powershell
cd D:\MyProg\Read
.\build_release.ps1
```

---

## 📋 验证 Flutter 安装

运行以下命令确认一切正常：

```powershell
flutter --version
flutter doctor
flutter devices
```

---

## ❓ 常见问题

### Q: flutter 命令提示未找到
**A**: 确保已将 Flutter SDK 的 `bin` 目录添加到 PATH，并重新打开命令行窗口。

### Q: 找不到 Visual Studio
**A**: 安装 Visual Studio 2022（免费版即可），并确保勾选 "使用 C++ 的桌面开发" 工作负载。

### Q: Android 构建问题
**A**: 安装 Android Studio 和 Android SDK（API 21 或更高）。
