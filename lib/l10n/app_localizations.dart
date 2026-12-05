
import 'package:flutter/widgets.dart';

import 'en_us.dart';

/// 集中管理所有界面文本。按语言分文件。
abstract class AppLocalizations {
  String get appName;
  String get navBookshelf;
  String get navSearch;
  String get navSettings;

  // 书架页
  String get bookshelfEmpty;
  String get bookshelfEmptyHint;
  String get bookshelfImportButton;
  String get bookshelfGridView;
  String get bookshelfListView;
  String get bookshelfRecentRead;
  String get bookshelfAllBooks;
  String get bookshelfBookCount;
  String get bookshelfDeleteConfirm;
  String get bookshelfDeleteMessage;
  String get bookshelfDeleteConfirmAction;
  String get bookshelfDeleteCancelAction;
  String get bookshelfSortByTitle;
  String get bookshelfSortByAuthor;
  String get bookshelfSortByRecent;
  String get bookshelfRefreshLibrary;
  String get bookshelfManageDirectories;
  String get bookshelfDisplaySettings;
  String get bookshelfFilterAll;
  String get bookshelfFilterRecent;
  String get bookshelfFilterFavorites;
  String get bookshelfFilterUnread;
  String get bookshelfSelectedCount;
  String get bookshelfSelectAll;
  String get bookshelfMoveToShelf;
  String get bookshelfAddTag;

  // 导入对话框
  String get importTitle;
  String get importSingleFile;
  String get importDirectory;
  String get importHint;
  String get importCancel;
  String get importInProgress;
  String get importSuccess;
  String get importFailed;
  String get importCompleted;

  // 书架分类
  String get shelfAll;
  String get shelfDefault;
  String get shelfNew;
  String get shelfNewHint;
  String get shelfCreate;
  String get shelfManage;
  String get shelfDelete;
  String get shelfDeleteConfirm;

  // 阅读器
  String get readerTocTitle;
  String get readerEmpty;
  String get readerTtsVoice;
  String get readerTtsEngine;
  String get readerTtsSystemDefault;
  String get readerTtsDefaultVoice;
  String get readerTtsDefaultEngineSuffix;
  String get readerTtsOnlyChinese;
  String get readerTtsPreview;
  String get readerTtsStopPreview;
  String get readerTtsPreviewText;
  String get readerTtsSpeechRate;
  String get readerTtsRateHint;
  String get readerTtsLoadingVoices;
  String get readerTtsNoVoices;
  String get readerTtsNetworkRequired;
  String get readerTtsLoadEnginesFailed;
  String get readerTtsApplyFailed;
  String get readerNextChapter;
  String get readerPrevChapter;
  String get readerSettings;
  String get readerProgress;
  String get readerBack;
  String get readerToc;
  String get readerSearch;
  String get readerAddBookmark;
  String get readerViewBookmarks;
  String get readerViewHighlights;
  String get readerTheme;
  String get readerTocHeader;
  String get readerParagraphSpacing;
  String get readerMarginLabel;
  String get readerMarginTop;
  String get readerMarginBottom;
  String get readerMarginLeft;
  String get readerMarginRight;
  String get readerFontSerif;
  String get readerFontSans;
  String get readerFontSystem;
  String get readerShowProgressBar;
  String get readerShowBatteryTime;
  String get readerEnableTts;
  String get readerEnableAutoScroll;
  String get readerAutoScrollSpeed;
  String get readerZoomIn;
  String get readerZoomOut;
  String get readerZoomReset;
  String get readerCustomTheme;

  // 搜索
  String get searchHint;
  String get searchEmpty;
  String get searchNoResults;
  String get searchFilters;
  String get searchRecent;
  String get searchClearRecent;

  // 设置
  String get settingsTitle;
  String get settingsAppearance;
  String get settingsTheme;
  String get settingsThemeLight;
  String get settingsThemeDark;
  String get settingsThemeSepia;
  String get settingsThemeEyeCare;
  String get settingsThemeClassic;
  String get settingsThemeInk;
  String get settingsThemeWarmDark;
  String get settingsAccentColor;
  String get settingsReader;
  String get settingsFontSize;
  String get settingsLineHeight;
  String get settingsFontFamily;
  String get settingsPageTurnMode;
  String get settingsPageTurnSlide;
  String get settingsPageTurnCurl;
  String get settingsPageTurnVertical;
  String get settingsPageTurnHorizontal;
  String get settingsShowProgressBar;
  String get settingsShowBatteryTime;
  String get settingsEnableTts;
  String get settingsEnableAutoScroll;
  String get settingsAutoScrollSpeed;
  String get settingsAbout;
  String get settingsVersion;
  String get settingsStorage;
  String get settingsNoWatchedDirectory;
  String get settingsClearCache;
  String get settingsClearCacheConfirm;
  String get settingsLanguage;
  String get settingsLanguageChinese;
  String get settingsLanguageEnglish;
  String get settingsDefaultBrightness;
  String get settingsAutoScan;
  String get settingsAutoScanDesc;
  String get settingsOpenSourceLicenses;

  // 通用
  String get commonOk;
  String get commonCancel;
  String get commonConfirm;
  String get commonDelete;
  String get commonRetry;
  String get commonError;
  String get commonClose;
  String get commonLoading;
  String get commonUnknown;

  // 扫描
  String get scanStarted;
  String get scanProgress;
  String get scanCompleted;
  String get scanFailed;

  // 错误
  String get errorLoadLibrary;
  String get errorPermissionDenied;

  static AppLocalizations of(Locale locale) {
    if (locale.languageCode == 'en') return const EnLocalizations();
    return const ZhLocalizations();
  }
}

/// 默认中文翻译。
class ZhLocalizations implements AppLocalizations {
  const ZhLocalizations();

  @override
  String get appName => '芸笈';

  @override
  String get navBookshelf => '书架';
  @override
  String get navSearch => '搜索';
  @override
  String get navSettings => '设置';

  @override
  String get bookshelfEmpty => '书架空空如也';
  @override
  String get bookshelfEmptyHint => '点击下方按钮导入电子书文件';
  @override
  String get bookshelfImportButton => '导入书籍';
  @override
  String get bookshelfGridView => '网格视图';
  @override
  String get bookshelfListView => '列表视图';
  @override
  String get bookshelfRecentRead => '最近阅读';
  @override
  String get bookshelfAllBooks => '全部书籍';
  @override
  String get bookshelfBookCount => '共 $ARG 本书';
  @override
  String get bookshelfDeleteConfirm => '确认删除';
  @override
  String get bookshelfDeleteMessage => '从书架移除此书？源文件不会删除。';
  @override
  String get bookshelfDeleteConfirmAction => '删除';
  @override
  String get bookshelfDeleteCancelAction => '取消';

  @override
  String get bookshelfSortByTitle => '按标题排序';
  @override
  String get bookshelfSortByAuthor => '按作者排序';
  @override
  String get bookshelfSortByRecent => '按时间排序';
  @override
  String get bookshelfRefreshLibrary => '刷新书架';
  @override
  String get bookshelfManageDirectories => '管理目录';
  @override
  String get bookshelfDisplaySettings => '显示设置';
  @override
  String get bookshelfFilterAll => '全部';
  @override
  String get bookshelfFilterRecent => '最近';
  @override
  String get bookshelfFilterFavorites => '收藏';
  @override
  String get bookshelfFilterUnread => '未读';
  @override
  String get bookshelfSelectedCount => '已选 $ARG 项';
  @override
  String get bookshelfSelectAll => '全选';
  @override
  String get bookshelfMoveToShelf => '移动到书架';
  @override
  String get bookshelfAddTag => '添加标签';

  @override
  String get importTitle => '导入电子书';
  @override
  String get importSingleFile => '导入单个文件';
  @override
  String get importDirectory => '导入整个目录';
  @override
  String get importHint => '选择文件或文件夹导入电子书';
  @override
  String get importCancel => '取消';
  @override
  String get importInProgress => '正在导入，请稍候...';
  @override
  String get importSuccess => '导入成功';
  @override
  String get importFailed => '导入失败';
  @override
  String get importCompleted => '导入完成';

  @override
  String get shelfAll => '全部';
  @override
  String get shelfDefault => '默认';
  @override
  String get shelfNew => '新建目录';
  @override
  String get shelfNewHint => '输入目录名称';
  @override
  String get shelfCreate => '创建';
  @override
  String get shelfManage => '管理目录';
  @override
  String get shelfDelete => '删除';
  @override
  String get shelfDeleteConfirm => '确定要删除此目录？目录中的书籍不会被删除。';

  @override
  String get readerTocTitle => '目录';
  @override
  String get readerEmpty => '暂无内容';
  @override
  String get readerTtsVoice => '朗读语音';
  @override
  String get readerTtsEngine => '语音引擎';
  @override
  String get readerTtsSystemDefault => '系统默认';
  @override
  String get readerTtsDefaultVoice => '默认音色';
  @override
  String get readerTtsDefaultEngineSuffix => '（系统默认）';
  @override
  String get readerTtsOnlyChinese => '仅显示中文音色';
  @override
  String get readerTtsPreview => '试听';
  @override
  String get readerTtsStopPreview => '停止试听';
  @override
  String get readerTtsPreviewText => '这是当前语音的试听效果，语速调整后可以再次试听。';
  @override
  String get readerTtsSpeechRate => '朗读语速';
  @override
  String get readerTtsRateHint => '语速在当前段落读完后生效；重新开始朗读立即生效。';
  @override
  String get readerTtsLoadingVoices => '正在读取语音列表…';
  @override
  String get readerTtsNoVoices => '未找到可用语音，可先在系统设置中安装语音数据';
  @override
  String get readerTtsNetworkRequired => '需联网';
  @override
  String get readerTtsLoadEnginesFailed => '无法读取语音引擎';
  @override
  String get readerTtsApplyFailed => '切换语音失败';
  @override
  String get readerNextChapter => '下一章';
  @override
  String get readerPrevChapter => '上一章';
  @override
  String get readerSettings => '阅读设置';
  @override
  String get readerProgress => '阅读进度';
  @override
  String get readerBack => '返回';
  @override
  String get readerToc => '目录';
  @override
  String get readerSearch => '书内搜索';
  @override
  String get readerAddBookmark => '添加书签';
  @override
  String get readerViewBookmarks => '查看书签';
  @override
  String get readerViewHighlights => '查看高亮';
  @override
  String get readerTheme => '阅读主题';
  @override
  String get readerTocHeader => '目录';
  @override
  String get readerParagraphSpacing => '段落间距';
  @override
  String get readerMarginLabel => '页面边距';
  @override
  String get readerMarginTop => '上';
  @override
  String get readerMarginBottom => '下';
  @override
  String get readerMarginLeft => '左';
  @override
  String get readerMarginRight => '右';
  @override
  String get readerFontSerif => '思源宋体';
  @override
  String get readerFontSans => '思源黑体';
  @override
  String get readerFontSystem => '系统默认';
  @override
  String get readerShowProgressBar => '显示阅读进度条';
  @override
  String get readerShowBatteryTime => '显示电量与时间';
  @override
  String get readerEnableTts => '启用语音朗读';
  @override
  String get readerEnableAutoScroll => '启用自动滚屏';
  @override
  String get readerAutoScrollSpeed => '自动滚屏速度';
  @override
  String get readerZoomIn => '放大';
  @override
  String get readerZoomOut => '缩小';
  @override
  String get readerZoomReset => '重置缩放';
  @override
  String get readerCustomTheme => '自定义';

  @override
  String get searchHint => '搜索书籍';
  @override
  String get searchEmpty => '输入关键词开始搜索';
  @override
  String get searchNoResults => '未找到匹配的书籍';
  @override
  String get searchFilters => '筛选';
  @override
  String get searchRecent => '最近搜索';
  @override
  String get searchClearRecent => '清空最近搜索';

  @override
  String get settingsTitle => '设置';
  @override
  String get settingsAppearance => '外观';
  @override
  String get settingsTheme => '主题';
  @override
  String get settingsThemeLight => '浅色';
  @override
  String get settingsThemeDark => '深色';
  @override
  String get settingsThemeSepia => '护眼（米色）';
  @override
  String get settingsThemeEyeCare => '护眼绿';
  @override
  String get settingsThemeClassic => '古风';
  @override
  String get settingsThemeInk => '墨韵';
  @override
  String get settingsThemeWarmDark => '暖夜';
  @override
  String get settingsAccentColor => '强调色';
  @override
  String get settingsReader => '阅读器';
  @override
  String get settingsFontSize => '字号';
  @override
  String get settingsLineHeight => '行距';
  @override
  String get settingsFontFamily => '字体';
  @override
  String get settingsPageTurnMode => '翻页方式';
  @override
  String get settingsPageTurnSlide => '滑动翻页';
  @override
  String get settingsPageTurnCurl => '仿真翻页';
  @override
  String get settingsPageTurnVertical => '垂直滚动';
  @override
  String get settingsPageTurnHorizontal => '水平滚动';
  @override
  String get settingsShowProgressBar => '显示阅读进度条';
  @override
  String get settingsShowBatteryTime => '显示电量与时间';
  @override
  String get settingsEnableTts => '启用语音朗读';
  @override
  String get settingsEnableAutoScroll => '启用自动滚屏';
  @override
  String get settingsAutoScrollSpeed => '自动滚屏速度';
  @override
  String get settingsAbout => '关于';
  @override
  String get settingsVersion => '版本';
  @override
  String get settingsStorage => '存储';
  @override
  String get settingsNoWatchedDirectory => '尚未添加监视目录';
  @override
  String get settingsClearCache => '清除缓存';
  @override
  String get settingsClearCacheConfirm => '确定要清除所有缓存吗？已下载的封面将被删除。';
  @override
  String get settingsLanguage => '语言';
  @override
  String get settingsLanguageChinese => '中文';
  @override
  String get settingsLanguageEnglish => 'English';
  @override
  String get settingsDefaultBrightness => '默认亮度';
  @override
  String get settingsAutoScan => '自动扫描';
  @override
  String get settingsAutoScanDesc => '自动扫描新书籍';
  @override
  String get settingsOpenSourceLicenses => '开源许可';

  @override
  String get commonOk => '确定';
  @override
  String get commonCancel => '取消';
  @override
  String get commonConfirm => '确认';
  @override
  String get commonDelete => '删除';
  @override
  String get commonRetry => '重试';
  @override
  String get commonError => '错误';
  @override
  String get commonClose => '关闭';
  @override
  String get commonLoading => '加载中…';
  @override
  String get commonUnknown => '未知';

  @override
  String get scanStarted => '开始扫描';
  @override
  String get scanProgress => '正在扫描：$ARG%';
  @override
  String get scanCompleted => '扫描完成，发现 $ARG 本书';
  @override
  String get scanFailed => '扫描失败：$ARG';

  @override
  String get errorLoadLibrary => '加载书库失败';
  @override
  String get errorPermissionDenied => '权限被拒绝，无法访问文件';
}

/// 占位：保留 ARG 占位符以便其他语言版本引用。
// ignore: constant_identifier_names
const String ARG = '\$ARG';

/// 简易 i18n 字符串格式化扩展。
/// 用法：`'共 $ARG 本书'.fillArg(['5'])` => '共 5 本书'
extension AppLocalizationsFormat on String {
  String fillArg(List<Object> args) {
    var result = this;
    for (var i = 0; i < args.length; i++) {
      result = result.replaceAll(ARG, args[i].toString());
    }
    return result;
  }
}

/// 便捷获取本地化字符串的扩展（基于 BuildContext）。
extension AppLocalizationsContext on BuildContext {
  AppLocalizations get l10n {
    final locale = Localizations.localeOf(this);
    return AppLocalizations.of(locale);
  }
}
