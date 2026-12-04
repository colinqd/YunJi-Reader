# ReadStone Android 构建说明

当前仓库只支持 Android 构建，应用最低支持 Android 7.0（API 24）。仓库没有 Windows、Linux、macOS 或 iOS runner。应用为纯 Dart 实现，无原生（Rust/FFI）构建步骤。

## 工具链

| 工具 | 版本与说明 |
| --- | --- |
| Flutter / Dart | 最低 Flutter 3.29.0、Dart 3.7.0；推荐使用固定的 Flutter **3.29.3**（内置 Dart **3.7.2**），与 CI 一致。通过 [Flutter SDK 归档](https://docs.flutter.dev/install/archive) 安装，将 `bin` 加入 `PATH`。 |
| Java | JDK **17**。运行 `flutter doctor -v` 核对 Flutter 实际选用的 JDK；如选中了其他版本，可用 `flutter config --jdk-dir <JDK-17-目录>` 指定。 |
| Android 工具链 | 通过 Android Studio 的 SDK Manager 安装 Android SDK Platform **36**、NDK **27.0.12077973**（Side by side）、Command-line Tools、Platform-Tools，并接受 Android SDK 许可。 |
| Gradle / AGP | 使用仓库的 Gradle Wrapper（**8.10.2**），不需要全局安装 Gradle。Android Gradle Plugin 为 **8.7.0**。 |

首次构建需要联网获取 Pub 和 Maven 依赖以及 Gradle 分发包。不要通过升级或删除锁文件来解决环境配置问题。

## 调试和验证

以下命令从仓库根目录执行。常规构建直接使用已提交的生成代码；仅在修改相关源码或依赖后，才运行 `dart run build_runner build --delete-conflicting-outputs` 并检查生成差异。

```bash
flutter --version
flutter doctor -v
flutter doctor --android-licenses
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub
```

调试 APK 位于 `build/app/outputs/flutter-apk/app-debug.apk`。连接真机或启动模拟器后，运行 `flutter devices` 确认设备 ID，再运行 `flutter run -d <device-id>`。调试无需正式签名。

[Android clean checkout](.github/workflows/android-check.yml) 从干净检出验证锁定依赖、静态分析、测试和调试 APK。CI 仍显示现有 warning 和 lint，但仅 analyzer error 会使分析步骤失败。该流程不需要发布密钥，也不验证正式包签名。

## 正式发布

唯一受支持的正式构建脚本为根目录的 [`build_release.ps1`](build_release.ps1)。默认生成 APK，也可生成 AAB。脚本从自身位置定位仓库，可从其他工作目录使用绝对路径调用；需要覆盖 Flutter 命令时，通过 `-Flutter <path>` 指定。

```powershell
.\build_release.ps1               # 等同 -Target Apk
.\build_release.ps1 -Target AppBundle
```

APK 和 AAB 分别输出到 `build/app/outputs/flutter-apk/app-release.apk` 和 `build/app/outputs/bundle/release/app-release.aab`。正式构建不回退到 debug 签名；必须选择下列签名配置之一：

- 本地：创建 `android/key.properties`，填写 `storeFile`、`storePassword`、`keyAlias`、`keyPassword`。`storeFile` 可用绝对路径；相对路径从 `android/` 解析。Windows 路径在 properties 中可使用正斜杠（如 `C:/path/to/release.jks`）。
- CI：通过密钥管理注入 `YUNJI_SIGNING_STORE_FILE`、`YUNJI_SIGNING_STORE_PASSWORD`、`YUNJI_SIGNING_KEY_ALIAS`、`YUNJI_SIGNING_KEY_PASSWORD`。设置其中任意一项时，全部签名配置均来自环境变量，不与本地文件混用。

不要提交密钥库、签名配置或口令。发布前检查包名、版本码和签名证书指纹，并验证同签名版本可覆盖安装、保留书库与设置。

旧 `auto_build.ps1`、`auto_build_en.ps1`、`build_with_puro.ps1` 和 `download_and_build.ps1` 仅转发到正式构建脚本，不再下载 Flutter 或构建 Windows。`direct_build.ps1` 和 `install_flutter.ps1` 已停用：它们只提供迁移提示，并返回非零退出码。
