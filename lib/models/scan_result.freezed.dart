// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'scan_result.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
    'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models');

ScanResult _$ScanResultFromJson(Map<String, dynamic> json) {
  return _ScanResult.fromJson(json);
}

/// @nodoc
mixin _$ScanResult {
  String get dirPath => throw _privateConstructorUsedError;
  ScanStatus get status => throw _privateConstructorUsedError;
  int get filesFound => throw _privateConstructorUsedError;
  int get filesImported => throw _privateConstructorUsedError;
  int get filesSkipped => throw _privateConstructorUsedError;
  int get filesFailed => throw _privateConstructorUsedError;
  String? get currentFile => throw _privateConstructorUsedError;
  String? get errorMessage => throw _privateConstructorUsedError;

  /// Serializes this ScanResult to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of ScanResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $ScanResultCopyWith<ScanResult> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $ScanResultCopyWith<$Res> {
  factory $ScanResultCopyWith(
          ScanResult value, $Res Function(ScanResult) then) =
      _$ScanResultCopyWithImpl<$Res, ScanResult>;
  @useResult
  $Res call(
      {String dirPath,
      ScanStatus status,
      int filesFound,
      int filesImported,
      int filesSkipped,
      int filesFailed,
      String? currentFile,
      String? errorMessage});
}

/// @nodoc
class _$ScanResultCopyWithImpl<$Res, $Val extends ScanResult>
    implements $ScanResultCopyWith<$Res> {
  _$ScanResultCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of ScanResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? dirPath = null,
    Object? status = null,
    Object? filesFound = null,
    Object? filesImported = null,
    Object? filesSkipped = null,
    Object? filesFailed = null,
    Object? currentFile = freezed,
    Object? errorMessage = freezed,
  }) {
    return _then(_value.copyWith(
      dirPath: null == dirPath
          ? _value.dirPath
          : dirPath // ignore: cast_nullable_to_non_nullable
              as String,
      status: null == status
          ? _value.status
          : status // ignore: cast_nullable_to_non_nullable
              as ScanStatus,
      filesFound: null == filesFound
          ? _value.filesFound
          : filesFound // ignore: cast_nullable_to_non_nullable
              as int,
      filesImported: null == filesImported
          ? _value.filesImported
          : filesImported // ignore: cast_nullable_to_non_nullable
              as int,
      filesSkipped: null == filesSkipped
          ? _value.filesSkipped
          : filesSkipped // ignore: cast_nullable_to_non_nullable
              as int,
      filesFailed: null == filesFailed
          ? _value.filesFailed
          : filesFailed // ignore: cast_nullable_to_non_nullable
              as int,
      currentFile: freezed == currentFile
          ? _value.currentFile
          : currentFile // ignore: cast_nullable_to_non_nullable
              as String?,
      errorMessage: freezed == errorMessage
          ? _value.errorMessage
          : errorMessage // ignore: cast_nullable_to_non_nullable
              as String?,
    ) as $Val);
  }
}

/// @nodoc
abstract class _$$ScanResultImplCopyWith<$Res>
    implements $ScanResultCopyWith<$Res> {
  factory _$$ScanResultImplCopyWith(
          _$ScanResultImpl value, $Res Function(_$ScanResultImpl) then) =
      __$$ScanResultImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call(
      {String dirPath,
      ScanStatus status,
      int filesFound,
      int filesImported,
      int filesSkipped,
      int filesFailed,
      String? currentFile,
      String? errorMessage});
}

/// @nodoc
class __$$ScanResultImplCopyWithImpl<$Res>
    extends _$ScanResultCopyWithImpl<$Res, _$ScanResultImpl>
    implements _$$ScanResultImplCopyWith<$Res> {
  __$$ScanResultImplCopyWithImpl(
      _$ScanResultImpl _value, $Res Function(_$ScanResultImpl) _then)
      : super(_value, _then);

  /// Create a copy of ScanResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? dirPath = null,
    Object? status = null,
    Object? filesFound = null,
    Object? filesImported = null,
    Object? filesSkipped = null,
    Object? filesFailed = null,
    Object? currentFile = freezed,
    Object? errorMessage = freezed,
  }) {
    return _then(_$ScanResultImpl(
      dirPath: null == dirPath
          ? _value.dirPath
          : dirPath // ignore: cast_nullable_to_non_nullable
              as String,
      status: null == status
          ? _value.status
          : status // ignore: cast_nullable_to_non_nullable
              as ScanStatus,
      filesFound: null == filesFound
          ? _value.filesFound
          : filesFound // ignore: cast_nullable_to_non_nullable
              as int,
      filesImported: null == filesImported
          ? _value.filesImported
          : filesImported // ignore: cast_nullable_to_non_nullable
              as int,
      filesSkipped: null == filesSkipped
          ? _value.filesSkipped
          : filesSkipped // ignore: cast_nullable_to_non_nullable
              as int,
      filesFailed: null == filesFailed
          ? _value.filesFailed
          : filesFailed // ignore: cast_nullable_to_non_nullable
              as int,
      currentFile: freezed == currentFile
          ? _value.currentFile
          : currentFile // ignore: cast_nullable_to_non_nullable
              as String?,
      errorMessage: freezed == errorMessage
          ? _value.errorMessage
          : errorMessage // ignore: cast_nullable_to_non_nullable
              as String?,
    ));
  }
}

/// @nodoc
@JsonSerializable()
class _$ScanResultImpl extends _ScanResult {
  const _$ScanResultImpl(
      {required this.dirPath,
      this.status = ScanStatus.pending,
      this.filesFound = 0,
      this.filesImported = 0,
      this.filesSkipped = 0,
      this.filesFailed = 0,
      this.currentFile,
      this.errorMessage})
      : super._();

  factory _$ScanResultImpl.fromJson(Map<String, dynamic> json) =>
      _$$ScanResultImplFromJson(json);

  @override
  final String dirPath;
  @override
  @JsonKey()
  final ScanStatus status;
  @override
  @JsonKey()
  final int filesFound;
  @override
  @JsonKey()
  final int filesImported;
  @override
  @JsonKey()
  final int filesSkipped;
  @override
  @JsonKey()
  final int filesFailed;
  @override
  final String? currentFile;
  @override
  final String? errorMessage;

  @override
  String toString() {
    return 'ScanResult(dirPath: $dirPath, status: $status, filesFound: $filesFound, filesImported: $filesImported, filesSkipped: $filesSkipped, filesFailed: $filesFailed, currentFile: $currentFile, errorMessage: $errorMessage)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$ScanResultImpl &&
            (identical(other.dirPath, dirPath) || other.dirPath == dirPath) &&
            (identical(other.status, status) || other.status == status) &&
            (identical(other.filesFound, filesFound) ||
                other.filesFound == filesFound) &&
            (identical(other.filesImported, filesImported) ||
                other.filesImported == filesImported) &&
            (identical(other.filesSkipped, filesSkipped) ||
                other.filesSkipped == filesSkipped) &&
            (identical(other.filesFailed, filesFailed) ||
                other.filesFailed == filesFailed) &&
            (identical(other.currentFile, currentFile) ||
                other.currentFile == currentFile) &&
            (identical(other.errorMessage, errorMessage) ||
                other.errorMessage == errorMessage));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(runtimeType, dirPath, status, filesFound,
      filesImported, filesSkipped, filesFailed, currentFile, errorMessage);

  /// Create a copy of ScanResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$ScanResultImplCopyWith<_$ScanResultImpl> get copyWith =>
      __$$ScanResultImplCopyWithImpl<_$ScanResultImpl>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$$ScanResultImplToJson(
      this,
    );
  }
}

abstract class _ScanResult extends ScanResult {
  const factory _ScanResult(
      {required final String dirPath,
      final ScanStatus status,
      final int filesFound,
      final int filesImported,
      final int filesSkipped,
      final int filesFailed,
      final String? currentFile,
      final String? errorMessage}) = _$ScanResultImpl;
  const _ScanResult._() : super._();

  factory _ScanResult.fromJson(Map<String, dynamic> json) =
      _$ScanResultImpl.fromJson;

  @override
  String get dirPath;
  @override
  ScanStatus get status;
  @override
  int get filesFound;
  @override
  int get filesImported;
  @override
  int get filesSkipped;
  @override
  int get filesFailed;
  @override
  String? get currentFile;
  @override
  String? get errorMessage;

  /// Create a copy of ScanResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$ScanResultImplCopyWith<_$ScanResultImpl> get copyWith =>
      throw _privateConstructorUsedError;
}

ScanItem _$ScanItemFromJson(Map<String, dynamic> json) {
  return _ScanItem.fromJson(json);
}

/// @nodoc
mixin _$ScanItem {
  String get filePath => throw _privateConstructorUsedError;
  String get fileName => throw _privateConstructorUsedError;
  int get fileSize => throw _privateConstructorUsedError;
  String get format => throw _privateConstructorUsedError;
  ScanFileStatus get status => throw _privateConstructorUsedError;
  String? get reason => throw _privateConstructorUsedError;

  /// Serializes this ScanItem to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of ScanItem
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $ScanItemCopyWith<ScanItem> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $ScanItemCopyWith<$Res> {
  factory $ScanItemCopyWith(ScanItem value, $Res Function(ScanItem) then) =
      _$ScanItemCopyWithImpl<$Res, ScanItem>;
  @useResult
  $Res call(
      {String filePath,
      String fileName,
      int fileSize,
      String format,
      ScanFileStatus status,
      String? reason});
}

/// @nodoc
class _$ScanItemCopyWithImpl<$Res, $Val extends ScanItem>
    implements $ScanItemCopyWith<$Res> {
  _$ScanItemCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of ScanItem
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? filePath = null,
    Object? fileName = null,
    Object? fileSize = null,
    Object? format = null,
    Object? status = null,
    Object? reason = freezed,
  }) {
    return _then(_value.copyWith(
      filePath: null == filePath
          ? _value.filePath
          : filePath // ignore: cast_nullable_to_non_nullable
              as String,
      fileName: null == fileName
          ? _value.fileName
          : fileName // ignore: cast_nullable_to_non_nullable
              as String,
      fileSize: null == fileSize
          ? _value.fileSize
          : fileSize // ignore: cast_nullable_to_non_nullable
              as int,
      format: null == format
          ? _value.format
          : format // ignore: cast_nullable_to_non_nullable
              as String,
      status: null == status
          ? _value.status
          : status // ignore: cast_nullable_to_non_nullable
              as ScanFileStatus,
      reason: freezed == reason
          ? _value.reason
          : reason // ignore: cast_nullable_to_non_nullable
              as String?,
    ) as $Val);
  }
}

/// @nodoc
abstract class _$$ScanItemImplCopyWith<$Res>
    implements $ScanItemCopyWith<$Res> {
  factory _$$ScanItemImplCopyWith(
          _$ScanItemImpl value, $Res Function(_$ScanItemImpl) then) =
      __$$ScanItemImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call(
      {String filePath,
      String fileName,
      int fileSize,
      String format,
      ScanFileStatus status,
      String? reason});
}

/// @nodoc
class __$$ScanItemImplCopyWithImpl<$Res>
    extends _$ScanItemCopyWithImpl<$Res, _$ScanItemImpl>
    implements _$$ScanItemImplCopyWith<$Res> {
  __$$ScanItemImplCopyWithImpl(
      _$ScanItemImpl _value, $Res Function(_$ScanItemImpl) _then)
      : super(_value, _then);

  /// Create a copy of ScanItem
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? filePath = null,
    Object? fileName = null,
    Object? fileSize = null,
    Object? format = null,
    Object? status = null,
    Object? reason = freezed,
  }) {
    return _then(_$ScanItemImpl(
      filePath: null == filePath
          ? _value.filePath
          : filePath // ignore: cast_nullable_to_non_nullable
              as String,
      fileName: null == fileName
          ? _value.fileName
          : fileName // ignore: cast_nullable_to_non_nullable
              as String,
      fileSize: null == fileSize
          ? _value.fileSize
          : fileSize // ignore: cast_nullable_to_non_nullable
              as int,
      format: null == format
          ? _value.format
          : format // ignore: cast_nullable_to_non_nullable
              as String,
      status: null == status
          ? _value.status
          : status // ignore: cast_nullable_to_non_nullable
              as ScanFileStatus,
      reason: freezed == reason
          ? _value.reason
          : reason // ignore: cast_nullable_to_non_nullable
              as String?,
    ));
  }
}

/// @nodoc
@JsonSerializable()
class _$ScanItemImpl implements _ScanItem {
  const _$ScanItemImpl(
      {required this.filePath,
      required this.fileName,
      required this.fileSize,
      required this.format,
      this.status = ScanFileStatus.newFile,
      this.reason});

  factory _$ScanItemImpl.fromJson(Map<String, dynamic> json) =>
      _$$ScanItemImplFromJson(json);

  @override
  final String filePath;
  @override
  final String fileName;
  @override
  final int fileSize;
  @override
  final String format;
  @override
  @JsonKey()
  final ScanFileStatus status;
  @override
  final String? reason;

  @override
  String toString() {
    return 'ScanItem(filePath: $filePath, fileName: $fileName, fileSize: $fileSize, format: $format, status: $status, reason: $reason)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$ScanItemImpl &&
            (identical(other.filePath, filePath) ||
                other.filePath == filePath) &&
            (identical(other.fileName, fileName) ||
                other.fileName == fileName) &&
            (identical(other.fileSize, fileSize) ||
                other.fileSize == fileSize) &&
            (identical(other.format, format) || other.format == format) &&
            (identical(other.status, status) || other.status == status) &&
            (identical(other.reason, reason) || other.reason == reason));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(
      runtimeType, filePath, fileName, fileSize, format, status, reason);

  /// Create a copy of ScanItem
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$ScanItemImplCopyWith<_$ScanItemImpl> get copyWith =>
      __$$ScanItemImplCopyWithImpl<_$ScanItemImpl>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$$ScanItemImplToJson(
      this,
    );
  }
}

abstract class _ScanItem implements ScanItem {
  const factory _ScanItem(
      {required final String filePath,
      required final String fileName,
      required final int fileSize,
      required final String format,
      final ScanFileStatus status,
      final String? reason}) = _$ScanItemImpl;

  factory _ScanItem.fromJson(Map<String, dynamic> json) =
      _$ScanItemImpl.fromJson;

  @override
  String get filePath;
  @override
  String get fileName;
  @override
  int get fileSize;
  @override
  String get format;
  @override
  ScanFileStatus get status;
  @override
  String? get reason;

  /// Create a copy of ScanItem
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$ScanItemImplCopyWith<_$ScanItemImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
