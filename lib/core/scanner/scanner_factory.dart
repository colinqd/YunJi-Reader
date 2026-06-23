import 'dart:io' show Platform;

import 'file_scanner.dart';
import 'android_scanner.dart';
import 'windows_scanner.dart';
import '../database/database.dart';

final class ScannerFactory {
  ScannerFactory._();

  static BaseFileScanner create(AppDatabase db) {
    if (Platform.isAndroid) {
      return AndroidFileScanner(db);
    } else if (Platform.isWindows) {
      return WindowsFileScanner(db);
    } else if (Platform.isLinux || Platform.isMacOS) {
      return BaseFileScanner(db);
    }
    throw UnsupportedError('Unsupported platform for file scanning');
  }
}