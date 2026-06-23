// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'import_progress.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$ImportProgressImpl _$$ImportProgressImplFromJson(Map<String, dynamic> json) =>
    _$ImportProgressImpl(
      total: (json['total'] as num?)?.toInt() ?? 0,
      completed: (json['completed'] as num?)?.toInt() ?? 0,
      succeeded: (json['succeeded'] as num?)?.toInt() ?? 0,
      failed: (json['failed'] as num?)?.toInt() ?? 0,
      duplicates: (json['duplicates'] as num?)?.toInt() ?? 0,
      currentFile: json['currentFile'] as String?,
    );

Map<String, dynamic> _$$ImportProgressImplToJson(
        _$ImportProgressImpl instance) =>
    <String, dynamic>{
      'total': instance.total,
      'completed': instance.completed,
      'succeeded': instance.succeeded,
      'failed': instance.failed,
      'duplicates': instance.duplicates,
      'currentFile': instance.currentFile,
    };
