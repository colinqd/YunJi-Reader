# ReadStone - Final Build Guide

> **历史资料提示**：本文中的 Windows 可执行文件等内容已过时。当前应用名为「芸笈」，仅支持 Android 构建；请参阅 [README](README.md) 与 [Android 构建说明](BUILD_INSTRUCTIONS.md)。

## 🎯 What's Happening Right Now

Flutter SDK is currently being downloaded and installed into your project folder!

---

## 📋 What To Do Next

### Option 1 (Easiest): Run the Script Again
If the download was interrupted, just run it again:
```powershell
cd D:\MyProg\Read
.\download_and_build.ps1
```

### Option 2 (Manual): Download and Install Flutter
1. **Visit:** https://flutter.dev/docs/get-started/install/windows
2. **Download:** Flutter Stable SDK zip file
3. **Extract to:** `D:\MyProg\Read\flutter_sdk` (or any folder)
4. **Run:**
   ```powershell
   cd D:\MyProg\Read
   .\flutter_sdk\flutter\bin\flutter.bat pub get
   .\flutter_sdk\flutter\bin\flutter.bat pub run build_runner build --delete-conflicting-outputs
   .\flutter_sdk\flutter\bin\flutter.bat build windows --release
   ```

---

## 📦 What You'll Get

When the build completes successfully, you'll have:
- **Windows App:** `build\windows\runner\Release\readstone.exe`

---

## ⚙️ Requirements for a Successful Build

You'll need to install:
- **Visual Studio 2022** (free Community edition is fine)
  - With "Desktop development with C++" workload

Run `flutter doctor` to check your environment.

---

## 📝 All Project Scripts

- **`download_and_build.ps1`** - Full auto build script ⭐
- **`build_release.ps1`** - Build script (requires Flutter in PATH)
- **`build_with_puro.ps1`** - Build script using Puro

---

Good luck! 📚✨
