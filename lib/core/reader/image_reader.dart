import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// 图片文件元数据读取引擎
final class ImageReader {
  ImageReader._();

  /// 获取图片尺寸
  static Future<ImageSize?> getSize(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded != null) {
        return ImageSize(width: decoded.width, height: decoded.height);
      }
    } catch (_) {}
    return null;
  }

  /// 生成缩略图
  static Future<Uint8List?> generateThumbnail(
    String filePath, {
    int width = 300,
    int height = 400,
  }) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final original = img.decodeImage(bytes);
      if (original != null) {
        final thumbnail = img.copyResize(original, width: width, height: height);
        return Uint8List.fromList(img.encodeJpg(thumbnail, quality: 80));
      }
    } catch (_) {}
    return null;
  }
}

class ImageSize {
  final int width;
  final int height;

  const ImageSize({required this.width, required this.height});

  @override
  String toString() => '$width x $height';
}