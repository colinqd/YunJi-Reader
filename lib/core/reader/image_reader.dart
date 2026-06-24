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

  /// 读取图片并返回 RGBA 像素数据，供 OCR 引擎使用。
  /// 若图片存在透明通道，会先合成到白底以提高 OCR 准确率。
  static Future<ImageRgba?> readRgba(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;

      // 透明通道合成到白底：逐像素强制 alpha=255。
      // image 3.x 的像素是 32 位 AARRGGBB 整数，通过 setPixelRgba 写入。
      if (decoded.channels == img.Channels.rgba) {
        final w = decoded.width;
        final h = decoded.height;
        for (int y = 0; y < h; y++) {
          for (int x = 0; x < w; x++) {
            final pixel = decoded.getPixel(x, y);
            decoded.setPixelRgba(
              x,
              y,
              img.getRed(pixel),
              img.getGreen(pixel),
              img.getBlue(pixel),
              255,
            );
          }
        }
      }

      // image 3.x 的 getBytes 默认返回 RGBA 字节数组
      final rgba = decoded.getBytes();
      return ImageRgba(
        pixels: rgba,
        width: decoded.width,
        height: decoded.height,
      );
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

class ImageRgba {
  final Uint8List pixels;
  final int width;
  final int height;

  const ImageRgba({
    required this.pixels,
    required this.width,
    required this.height,
  });
}