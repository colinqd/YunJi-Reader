enum PageMode { scroll, slide, simulation }
enum PageTurnMode { curl, slide, none }
enum ReaderTheme { light, dark, sepia, custom }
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
  final bool showProgressBar;
  final bool showBatteryTime;
  final bool enableTts;
  final bool enableAutoScroll;
  final double autoScrollSpeed;
  final String? customCss;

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
    this.showProgressBar = true,
    this.showBatteryTime = true,
    this.enableTts = false,
    this.enableAutoScroll = false,
    this.autoScrollSpeed = 50.0,
    this.customCss,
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
    bool? showProgressBar,
    bool? showBatteryTime,
    bool? enableTts,
    bool? enableAutoScroll,
    double? autoScrollSpeed,
    String? customCss,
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
      showProgressBar: showProgressBar ?? this.showProgressBar,
      showBatteryTime: showBatteryTime ?? this.showBatteryTime,
      enableTts: enableTts ?? this.enableTts,
      enableAutoScroll: enableAutoScroll ?? this.enableAutoScroll,
      autoScrollSpeed: autoScrollSpeed ?? this.autoScrollSpeed,
      customCss: customCss ?? this.customCss,
    );
  }

  String get effectiveFontFamily {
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