import 'dart:io';

/// 音频文件元数据读取引擎
///
/// 音频时长读取依赖 just_audio，在导入阶段仅做文件名解析。
/// 播放功能由 reader_page.dart 中的 _AudioPlayerView 组件负责。
final class AudioPlayerEngine {
  AudioPlayerEngine._();

  /// 获取音频文件大小（格式化）
  static Future<String?> getFormattedSize(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;
      final size = await file.length();
      return _formatFileSize(size);
    } catch (_) {
      return null;
    }
  }

  /// 获取音频文件扩展名
  static String getExtension(String filePath) {
    final ext = filePath.split('.').last.toLowerCase();
    return ext;
  }

  static String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}