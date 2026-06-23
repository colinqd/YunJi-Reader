import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../models/scan_result.dart';
import 'library_state.dart';

final _scanProgressController = StreamController<ScanResult>.broadcast();

final scanProgressProvider = StreamProvider<ScanResult>((ref) {
  ref.onDispose(() {
    _scanProgressController.close();
  });
  return _scanProgressController.stream;
});

final scanDirectoryProvider =
    FutureProvider.family<List<ScanItem>, _ScanParams>(
  (ref, params) async {
    final service = await ref.watch(libraryServiceProvider.future);
    if (service == null) {
      return <ScanItem>[];
    }
    final results =
        await service.scanDirectory(params.path, maxDepth: params.maxDepth);

    return results
        .map((r) => ScanItem(
              filePath: r.filePath,
              fileName: p.basename(r.filePath),
              fileSize: r.fileSize,
              format: r.extension,
              status: ScanFileStatus.newFile,
            ))
        .toList();
  },
);

class _ScanParams {
  final String path;
  final int maxDepth;
  const _ScanParams({required this.path, this.maxDepth = 5});

  @override
  bool operator ==(Object other) =>
      other is _ScanParams && other.path == path && other.maxDepth == maxDepth;

  @override
  int get hashCode => Object.hash(path, maxDepth);
}

final activeScanProvider = StreamProvider<ScanResult>((ref) {
  final serviceAsync = ref.watch(libraryServiceProvider);

  return serviceAsync.when(
    data: (service) {
      if (service == null) {
        return const Stream<ScanResult>.empty();
      }
      return service.importProgressStream.map(
        (progress) => ScanResult(
          dirPath: '',
          status: ScanStatus.scanning,
          filesFound: progress.total,
          filesImported: progress.succeeded,
          filesSkipped: progress.duplicates,
          filesFailed: progress.failed,
          currentFile: progress.currentFile,
        ),
      );
    },
    loading: () => const Stream<ScanResult>.empty(),
    error: (_, __) => const Stream<ScanResult>.empty(),
  );
});