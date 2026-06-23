// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'scan_result.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$ScanResultImpl _$$ScanResultImplFromJson(Map<String, dynamic> json) =>
    _$ScanResultImpl(
      dirPath: json['dirPath'] as String,
      status: $enumDecodeNullable(_$ScanStatusEnumMap, json['status']) ??
          ScanStatus.pending,
      filesFound: (json['filesFound'] as num?)?.toInt() ?? 0,
      filesImported: (json['filesImported'] as num?)?.toInt() ?? 0,
      filesSkipped: (json['filesSkipped'] as num?)?.toInt() ?? 0,
      filesFailed: (json['filesFailed'] as num?)?.toInt() ?? 0,
      currentFile: json['currentFile'] as String?,
      errorMessage: json['errorMessage'] as String?,
    );

Map<String, dynamic> _$$ScanResultImplToJson(_$ScanResultImpl instance) =>
    <String, dynamic>{
      'dirPath': instance.dirPath,
      'status': _$ScanStatusEnumMap[instance.status]!,
      'filesFound': instance.filesFound,
      'filesImported': instance.filesImported,
      'filesSkipped': instance.filesSkipped,
      'filesFailed': instance.filesFailed,
      'currentFile': instance.currentFile,
      'errorMessage': instance.errorMessage,
    };

const _$ScanStatusEnumMap = {
  ScanStatus.pending: 'pending',
  ScanStatus.scanning: 'scanning',
  ScanStatus.completed: 'completed',
  ScanStatus.failed: 'failed',
};

_$ScanItemImpl _$$ScanItemImplFromJson(Map<String, dynamic> json) =>
    _$ScanItemImpl(
      filePath: json['filePath'] as String,
      fileName: json['fileName'] as String,
      fileSize: (json['fileSize'] as num).toInt(),
      format: json['format'] as String,
      status: $enumDecodeNullable(_$ScanFileStatusEnumMap, json['status']) ??
          ScanFileStatus.newFile,
      reason: json['reason'] as String?,
    );

Map<String, dynamic> _$$ScanItemImplToJson(_$ScanItemImpl instance) =>
    <String, dynamic>{
      'filePath': instance.filePath,
      'fileName': instance.fileName,
      'fileSize': instance.fileSize,
      'format': instance.format,
      'status': _$ScanFileStatusEnumMap[instance.status]!,
      'reason': instance.reason,
    };

const _$ScanFileStatusEnumMap = {
  ScanFileStatus.newFile: 'newFile',
  ScanFileStatus.duplicate: 'duplicate',
  ScanFileStatus.failed: 'failed',
  ScanFileStatus.unsupported: 'unsupported',
};
