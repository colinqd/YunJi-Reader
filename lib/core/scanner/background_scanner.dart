import 'dart:async';
import 'dart:io' show Platform;

import 'package:logging/logging.dart';

import '../database/database.dart';
import 'file_scanner.dart';
import 'scanner_factory.dart';
import 'windows_scanner.dart';

final _logger = Logger('BackgroundScanner');

/// 后台扫描服务。
///
/// 平台策略：
/// - **Android**：暂不启用系统级后台任务（workmanager 0.5.x 不兼容 Flutter 3.29 v2 embedding）。
///   后续用 AlarmManager + BroadcastReceiver 或 ForegroundService 实现。
///   当前以 app 前台期间的 `Timer.periodic` 替代。
/// - **Windows**：保留定时器 + FileSystemWatcher。
final class BackgroundScanService {
  final AppDatabase _db;
  BaseFileScanner? _scanner;
  Timer? _periodicTimer;

  BackgroundScanService(this._db);

  // ============================================================
  // Android: 占位（待 AlarmManager/ForegroundService 接入）
  // ============================================================

  static Future<void> initializeWorkManager() async {
    if (!Platform.isAndroid) return;
    _logger.info(
      'Android system-level background scan is not enabled yet; '
      'use [startAndroidForegroundScan] from app lifecycle instead.',
    );
  }

  static Future<void> cancelPeriodicScan() async {
    // no-op：未来平台通道接入时此处取消 AlarmManager / Service
  }

  /// 在 app 进入前台时启动前台内的周期扫描（仅 Android）。
  void startAndroidForegroundScan(Duration interval) {
    if (!Platform.isAndroid) return;
    _scanner ??= ScannerFactory.create(_db);
    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(interval, (_) => _runScan());
    _logger.info('Android foreground periodic scan started: ${interval.inMinutes}min');
  }

  void stopAndroidForegroundScan() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
    _scanner?.dispose();
    _scanner = null;
  }

  // ============================================================
  // Windows: 定时器 + FileSystemWatcher
  // ============================================================

  void startWindowsPeriodicScan(Duration interval) {
    if (!Platform.isWindows) return;

    _scanner = ScannerFactory.create(_db);
    _periodicTimer = Timer.periodic(interval, (_) => _runScan());

    final winScanner = _scanner as WindowsFileScanner;
    _db.getActiveWatchedDirectories().then((dirs) {
      final paths = dirs.map((d) => d.path).toList();
      winScanner.startDirectoryWatch(paths);
    });
  }

  void stopWindowsPeriodicScan() {
    _periodicTimer?.cancel();
    _periodicTimer = null;

    if (_scanner is WindowsFileScanner) {
      (_scanner as WindowsFileScanner).stopAllWatchers();
    }
    _scanner?.dispose();
    _scanner = null;
  }

  // ============================================================
  // 通用扫描逻辑
  // ============================================================

  Future<void> _runScan() async {
    _logger.info('Starting background scan...');
    _scanner ??= ScannerFactory.create(_db);

    try {
      await _scanner!.startScanRecord(ScanMode.scheduled);
      final candidates = await _scanner!.scanCommonDirectories();
      await _scanner!.completeScanRecord();
      _logger.info('Background scan complete: ${candidates.length} files');
    } catch (e) {
      _logger.severe('Background scan failed', e);
    }
  }

  Future<void> dispose() async {
    stopAndroidForegroundScan();
    stopWindowsPeriodicScan();
  }
}
