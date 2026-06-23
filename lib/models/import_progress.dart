import 'package:freezed_annotation/freezed_annotation.dart';

part 'import_progress.freezed.dart';
part 'import_progress.g.dart';

@freezed
class ImportProgress with _$ImportProgress {
  const factory ImportProgress({
    @Default(0) int total,
    @Default(0) int completed,
    @Default(0) int succeeded,
    @Default(0) int failed,
    @Default(0) int duplicates,
    String? currentFile,
  }) = _ImportProgress;

  const ImportProgress._();

  double get percentage => total > 0 ? completed / total : 0.0;

  factory ImportProgress.fromJson(Map<String, dynamic> json) =>
      _$ImportProgressFromJson(json);
}