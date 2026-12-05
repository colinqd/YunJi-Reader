/// 可预期的阅读格式/内容问题。
///
/// 解析层只抛这个异常，阅读页直接展示 [message]，不再拼接“加载失败:”。
final class ReaderFormatException implements Exception {
  final String message;

  const ReaderFormatException(this.message);

  @override
  String toString() => message;
}
