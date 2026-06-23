import 'package:freezed_annotation/freezed_annotation.dart';

part 'scan_result.freezed.dart';
part 'scan_result.g.dart';

enum ScanStatus { pending, scanning, completed, failed }

enum ScanFileStatus { newFile, duplicate, failed, unsupported }

@freezed
class ScanResult with _$ScanResult {
  const factory ScanResult({
    required String dirPath,
    @Default(ScanStatus.pending) ScanStatus status,
    @Default(0) int filesFound,
    @Default(0) int filesImported,
    @Default(0) int filesSkipped,
    @Default(0) int filesFailed,
    String? currentFile,
    String? errorMessage,
  }) = _ScanResult;

  const ScanResult._();

  double get percentage =>
      filesFound > 0 ? (filesImported + filesSkipped + filesFailed) / filesFound : 0.0;

  factory ScanResult.fromJson(Map<String, dynamic> json) =>
      _$ScanResultFromJson(json);
}

@freezed
class ScanItem with _$ScanItem {
  const factory ScanItem({
    required String filePath,
    required String fileName,
    required int fileSize,
    required String format,
    @Default(ScanFileStatus.newFile) ScanFileStatus status,
    String? reason,
  }) = _ScanItem;

  factory ScanItem.fromJson(Map<String, dynamic> json) =>
      _$ScanItemFromJson(json);
}