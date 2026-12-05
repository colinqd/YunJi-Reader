enum PageMode { scroll, slide, simulation }
enum PageTurnMode { curl, slide, none }
enum ReaderTheme { light, dark, sepia, eyeCare, classic, ink, warmDark, custom }
enum ReaderThemeMode { light, dark, sepia }
enum FontFamily { systemDefault, sourceHanSerif, sourceHanSans }

class ReaderSettings {
  final String fontFamily;
  final double fontSize;
  final double lineHeight;
  final double paragraphSpacing;
  final double marginTop;
  final double marginBottom;
  final double marginLeft;
  final double marginRight;
  final PageMode pageMode;
  final PageTurnMode pageTurnMode;
  final ReaderTheme readerTheme;
  final ReaderThemeMode themeMode;
  final double brightness;
  final double zoomLevel;
  final double pageZoomLevel;
  final bool showProgressBar;
  final bool showBatteryTime;
  final bool enableTts;
  final bool enableAutoScroll;
  final double autoScrollSpeed;
  final bool autoOcrCurrentPage;
  /// 朗读使用的系统 TTS 引擎包名；为空表示系统默认引擎
  final String? ttsEngine;
  /// 朗读音色名称；为空表示该引擎的默认音色
  final String? ttsVoiceName;
  /// 朗读音色语言（BCP-47，如 zh-CN）
  final String? ttsVoiceLocale;
  /// 朗读语速：0.3 - 1.0，0.5 对应系统正常语速 1.0×
  final double ttsSpeechRate;
  /// OCR 识别前去水印（二值化预处理，移除浅色水印以提升识别准确率）
  final bool ocrRemoveWatermark;
  /// 智能居中：根据字号自动计算最佳文本宽度并水平居中
  final bool smartCenter;
  final String? customCss;
  final String? customFontPath;
  final String? customFontFamily;

  const ReaderSettings({
    this.fontFamily = 'SystemDefault',
    this.fontSize = 16.0,
    this.lineHeight = 1.6,
    this.paragraphSpacing = 8.0,
    this.marginTop = 16.0,
    this.marginBottom = 16.0,
    this.marginLeft = 24.0,
    this.marginRight = 24.0,
    this.pageMode = PageMode.slide,
    this.pageTurnMode = PageTurnMode.slide,
    this.readerTheme = ReaderTheme.light,
    this.themeMode = ReaderThemeMode.light,
    this.brightness = 1.0,
    this.zoomLevel = 1.0,
    this.pageZoomLevel = 1.0,
    this.showProgressBar = true,
    this.showBatteryTime = true,
    this.enableTts = false,
    this.enableAutoScroll = false,
    this.autoScrollSpeed = 50.0,
    this.autoOcrCurrentPage = false,
    this.ttsEngine,
    this.ttsVoiceName,
    this.ttsVoiceLocale,
    this.ttsSpeechRate = 0.5,
    this.ocrRemoveWatermark = false,
    this.smartCenter = true,
    this.customCss,
    this.customFontPath,
    this.customFontFamily,
  });

  ReaderSettings copyWith({
    String? fontFamily,
    double? fontSize,
    double? lineHeight,
    double? paragraphSpacing,
    double? marginTop,
    double? marginBottom,
    double? marginLeft,
    double? marginRight,
    PageMode? pageMode,
    PageTurnMode? pageTurnMode,
    ReaderTheme? readerTheme,
    ReaderThemeMode? themeMode,
    double? brightness,
    double? zoomLevel,
    double? pageZoomLevel,
    bool? showProgressBar,
    bool? showBatteryTime,
    bool? enableTts,
    bool? enableAutoScroll,
    double? autoScrollSpeed,
    bool? autoOcrCurrentPage,
    String? ttsEngine,
    String? ttsVoiceName,
    String? ttsVoiceLocale,
    double? ttsSpeechRate,
    bool? ocrRemoveWatermark,
    bool? smartCenter,
    String? customCss,
    String? customFontPath,
    String? customFontFamily,
    bool clearCustomFont = false,
    bool clearCustomCss = false,
    bool clearTtsEngine = false,
    bool clearTtsVoice = false,
  }) {
    return ReaderSettings(
      fontFamily: fontFamily ?? this.fontFamily,
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      paragraphSpacing: paragraphSpacing ?? this.paragraphSpacing,
      marginTop: marginTop ?? this.marginTop,
      marginBottom: marginBottom ?? this.marginBottom,
      marginLeft: marginLeft ?? this.marginLeft,
      marginRight: marginRight ?? this.marginRight,
      pageMode: pageMode ?? this.pageMode,
      pageTurnMode: pageTurnMode ?? this.pageTurnMode,
      readerTheme: readerTheme ?? this.readerTheme,
      themeMode: themeMode ?? this.themeMode,
      brightness: brightness ?? this.brightness,
      zoomLevel: zoomLevel ?? this.zoomLevel,
      pageZoomLevel: pageZoomLevel ?? this.pageZoomLevel,
      showProgressBar: showProgressBar ?? this.showProgressBar,
      showBatteryTime: showBatteryTime ?? this.showBatteryTime,
      enableTts: enableTts ?? this.enableTts,
      enableAutoScroll: enableAutoScroll ?? this.enableAutoScroll,
      autoScrollSpeed: autoScrollSpeed ?? this.autoScrollSpeed,
      autoOcrCurrentPage: autoOcrCurrentPage ?? this.autoOcrCurrentPage,
      ttsEngine: clearTtsEngine ? null : (ttsEngine ?? this.ttsEngine),
      ttsVoiceName: clearTtsVoice ? null : (ttsVoiceName ?? this.ttsVoiceName),
      ttsVoiceLocale: clearTtsVoice ? null : (ttsVoiceLocale ?? this.ttsVoiceLocale),
      ttsSpeechRate: ttsSpeechRate ?? this.ttsSpeechRate,
      ocrRemoveWatermark: ocrRemoveWatermark ?? this.ocrRemoveWatermark,
      smartCenter: smartCenter ?? this.smartCenter,
      customCss: clearCustomCss ? null : (customCss ?? this.customCss),
      customFontPath: clearCustomFont ? null : (customFontPath ?? this.customFontPath),
      customFontFamily: clearCustomFont ? null : (customFontFamily ?? this.customFontFamily),
    );
  }

  String get effectiveFontFamily {
    if (customFontFamily != null && customFontFamily!.isNotEmpty) {
      return customFontFamily!;
    }
    switch (fontFamily) {
      case 'SourceHanSerif':
        return 'Source Han Serif SC, serif';
      case 'SourceHanSans':
        return 'Source Han Sans SC, sans-serif';
      case 'SystemDefault':
      default:
        return 'system-ui, -apple-system, sans-serif';
    }
  }

  /// 缩放后实际渲染的字号（用于内容重排）
  double get effectiveFontSize => fontSize * zoomLevel;

  /// 缩放后实际渲染的段落间距
  double get effectiveParagraphSpacing => paragraphSpacing * zoomLevel;

  /// PDF/图片整页缩放后的有效比例
  double get effectivePageZoom => pageZoomLevel.clamp(0.5, 5.0);

  Map<String, String> toCssVariables() {
    return {
      '--read-font-family': effectiveFontFamily,
      '--read-font-size': '${fontSize}px',
      '--read-line-height': lineHeight.toString(),
      '--read-para-spacing': '${paragraphSpacing}px',
      '--read-margin-top': '${marginTop}px',
      '--read-margin-bottom': '${marginBottom}px',
      '--read-margin-left': '${marginLeft}px',
      '--read-margin-right': '${marginRight}px',
    };
  }
}