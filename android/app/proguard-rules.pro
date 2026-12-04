# ML Kit: 仅添加了中文语言包，其他脚本（Devanagari/Japanese/Korean）类缺失，
# 用 -dontwarn 抑制 R8 缺失类警告。
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
