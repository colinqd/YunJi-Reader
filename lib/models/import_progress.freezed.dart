// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'import_progress.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
    'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models');

ImportProgress _$ImportProgressFromJson(Map<String, dynamic> json) {
  return _ImportProgress.fromJson(json);
}

/// @nodoc
mixin _$ImportProgress {
  int get total => throw _privateConstructorUsedError;
  int get completed => throw _privateConstructorUsedError;
  int get succeeded => throw _privateConstructorUsedError;
  int get failed => throw _privateConstructorUsedError;
  int get duplicates => throw _privateConstructorUsedError;
  String? get currentFile => throw _privateConstructorUsedError;

  /// Serializes this ImportProgress to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of ImportProgress
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $ImportProgressCopyWith<ImportProgress> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $ImportProgressCopyWith<$Res> {
  factory $ImportProgressCopyWith(
          ImportProgress value, $Res Function(ImportProgress) then) =
      _$ImportProgressCopyWithImpl<$Res, ImportProgress>;
  @useResult
  $Res call(
      {int total,
      int completed,
      int succeeded,
      int failed,
      int duplicates,
      String? currentFile});
}

/// @nodoc
class _$ImportProgressCopyWithImpl<$Res, $Val extends ImportProgress>
    implements $ImportProgressCopyWith<$Res> {
  _$ImportProgressCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of ImportProgress
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? total = null,
    Object? completed = null,
    Object? succeeded = null,
    Object? failed = null,
    Object? duplicates = null,
    Object? currentFile = freezed,
  }) {
    return _then(_value.copyWith(
      total: null == total
          ? _value.total
          : total // ignore: cast_nullable_to_non_nullable
              as int,
      completed: null == completed
          ? _value.completed
          : completed // ignore: cast_nullable_to_non_nullable
              as int,
      succeeded: null == succeeded
          ? _value.succeeded
          : succeeded // ignore: cast_nullable_to_non_nullable
              as int,
      failed: null == failed
          ? _value.failed
          : failed // ignore: cast_nullable_to_non_nullable
              as int,
      duplicates: null == duplicates
          ? _value.duplicates
          : duplicates // ignore: cast_nullable_to_non_nullable
              as int,
      currentFile: freezed == currentFile
          ? _value.currentFile
          : currentFile // ignore: cast_nullable_to_non_nullable
              as String?,
    ) as $Val);
  }
}

/// @nodoc
abstract class _$$ImportProgressImplCopyWith<$Res>
    implements $ImportProgressCopyWith<$Res> {
  factory _$$ImportProgressImplCopyWith(_$ImportProgressImpl value,
          $Res Function(_$ImportProgressImpl) then) =
      __$$ImportProgressImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call(
      {int total,
      int completed,
      int succeeded,
      int failed,
      int duplicates,
      String? currentFile});
}

/// @nodoc
class __$$ImportProgressImplCopyWithImpl<$Res>
    extends _$ImportProgressCopyWithImpl<$Res, _$ImportProgressImpl>
    implements _$$ImportProgressImplCopyWith<$Res> {
  __$$ImportProgressImplCopyWithImpl(
      _$ImportProgressImpl _value, $Res Function(_$ImportProgressImpl) _then)
      : super(_value, _then);

  /// Create a copy of ImportProgress
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? total = null,
    Object? completed = null,
    Object? succeeded = null,
    Object? failed = null,
    Object? duplicates = null,
    Object? currentFile = freezed,
  }) {
    return _then(_$ImportProgressImpl(
      total: null == total
          ? _value.total
          : total // ignore: cast_nullable_to_non_nullable
              as int,
      completed: null == completed
          ? _value.completed
          : completed // ignore: cast_nullable_to_non_nullable
              as int,
      succeeded: null == succeeded
          ? _value.succeeded
          : succeeded // ignore: cast_nullable_to_non_nullable
              as int,
      failed: null == failed
          ? _value.failed
          : failed // ignore: cast_nullable_to_non_nullable
              as int,
      duplicates: null == duplicates
          ? _value.duplicates
          : duplicates // ignore: cast_nullable_to_non_nullable
              as int,
      currentFile: freezed == currentFile
          ? _value.currentFile
          : currentFile // ignore: cast_nullable_to_non_nullable
              as String?,
    ));
  }
}

/// @nodoc
@JsonSerializable()
class _$ImportProgressImpl extends _ImportProgress {
  const _$ImportProgressImpl(
      {this.total = 0,
      this.completed = 0,
      this.succeeded = 0,
      this.failed = 0,
      this.duplicates = 0,
      this.currentFile})
      : super._();

  factory _$ImportProgressImpl.fromJson(Map<String, dynamic> json) =>
      _$$ImportProgressImplFromJson(json);

  @override
  @JsonKey()
  final int total;
  @override
  @JsonKey()
  final int completed;
  @override
  @JsonKey()
  final int succeeded;
  @override
  @JsonKey()
  final int failed;
  @override
  @JsonKey()
  final int duplicates;
  @override
  final String? currentFile;

  @override
  String toString() {
    return 'ImportProgress(total: $total, completed: $completed, succeeded: $succeeded, failed: $failed, duplicates: $duplicates, currentFile: $currentFile)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$ImportProgressImpl &&
            (identical(other.total, total) || other.total == total) &&
            (identical(other.completed, completed) ||
                other.completed == completed) &&
            (identical(other.succeeded, succeeded) ||
                other.succeeded == succeeded) &&
            (identical(other.failed, failed) || other.failed == failed) &&
            (identical(other.duplicates, duplicates) ||
                other.duplicates == duplicates) &&
            (identical(other.currentFile, currentFile) ||
                other.currentFile == currentFile));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(runtimeType, total, completed, succeeded,
      failed, duplicates, currentFile);

  /// Create a copy of ImportProgress
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$ImportProgressImplCopyWith<_$ImportProgressImpl> get copyWith =>
      __$$ImportProgressImplCopyWithImpl<_$ImportProgressImpl>(
          this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$$ImportProgressImplToJson(
      this,
    );
  }
}

abstract class _ImportProgress extends ImportProgress {
  const factory _ImportProgress(
      {final int total,
      final int completed,
      final int succeeded,
      final int failed,
      final int duplicates,
      final String? currentFile}) = _$ImportProgressImpl;
  const _ImportProgress._() : super._();

  factory _ImportProgress.fromJson(Map<String, dynamic> json) =
      _$ImportProgressImpl.fromJson;

  @override
  int get total;
  @override
  int get completed;
  @override
  int get succeeded;
  @override
  int get failed;
  @override
  int get duplicates;
  @override
  String? get currentFile;

  /// Create a copy of ImportProgress
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$ImportProgressImplCopyWith<_$ImportProgressImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
