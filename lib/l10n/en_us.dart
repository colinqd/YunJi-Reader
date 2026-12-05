import 'app_localizations.dart';

class EnLocalizations implements AppLocalizations {
  const EnLocalizations();

  @override
  String get appName => 'YunJi';

  @override
  String get navBookshelf => 'Bookshelf';
  @override
  String get navSearch => 'Search';
  @override
  String get navSettings => 'Settings';

  @override
  String get bookshelfEmpty => 'Your bookshelf is empty';
  @override
  String get bookshelfEmptyHint => 'Tap the button below to import an e-book';
  @override
  String get bookshelfImportButton => 'Import books';
  @override
  String get bookshelfGridView => 'Grid view';
  @override
  String get bookshelfListView => 'List view';
  @override
  String get bookshelfRecentRead => 'Recently read';
  @override
  String get bookshelfAllBooks => 'All books';
  @override
  String get bookshelfBookCount => '$ARG books in total';
  @override
  String get bookshelfDeleteConfirm => 'Confirm deletion';
  @override
  String get bookshelfDeleteMessage =>
      'Remove this book from the bookshelf? Source files will not be deleted.';
  @override
  String get bookshelfDeleteConfirmAction => 'Delete';
  @override
  String get bookshelfDeleteCancelAction => 'Cancel';

  @override
  String get bookshelfSortByTitle => 'Sort by Title';
  @override
  String get bookshelfSortByAuthor => 'Sort by Author';
  @override
  String get bookshelfSortByRecent => 'Sort by Recent';
  @override
  String get bookshelfRefreshLibrary => 'Refresh Library';
  @override
  String get bookshelfManageDirectories => 'Manage Directories';
  @override
  String get bookshelfDisplaySettings => 'Display Settings';
  @override
  String get bookshelfFilterAll => 'All';
  @override
  String get bookshelfFilterRecent => 'Recent';
  @override
  String get bookshelfFilterFavorites => 'Favorites';
  @override
  String get bookshelfFilterUnread => 'Unread';
  @override
  String get bookshelfSelectedCount => '$ARG selected';
  @override
  String get bookshelfSelectAll => 'Select All';
  @override
  String get bookshelfMoveToShelf => 'Move to Shelf';
  @override
  String get bookshelfAddTag => 'Add Tag';

  @override
  String get importTitle => 'Import e-books';
  @override
  String get importSingleFile => 'Import a single file';
  @override
  String get importDirectory => 'Import a whole directory';
  @override
  String get importHint => 'Select files or folders to import e-books';
  @override
  String get importCancel => 'Cancel';
  @override
  String get importInProgress => 'Importing, please wait...';
  @override
  String get importSuccess => 'Import successful';
  @override
  String get importFailed => 'Import failed';
  @override
  String get importCompleted => 'Import completed';

  @override
  String get shelfAll => 'All';
  @override
  String get shelfDefault => 'Default';
  @override
  String get shelfNew => 'New Directory';
  @override
  String get shelfNewHint => 'Enter directory name';
  @override
  String get shelfCreate => 'Create';
  @override
  String get shelfManage => 'Manage Directories';
  @override
  String get shelfDelete => 'Delete';
  @override
  String get shelfDeleteConfirm => 'Delete this directory? Books in it will not be deleted.';

  @override
  String get readerTocTitle => 'Table of Contents';
  @override
  String get readerEmpty => 'No content';
  @override
  String get readerTtsVoice => 'Reading voice';
  @override
  String get readerTtsEngine => 'Speech engine';
  @override
  String get readerTtsSystemDefault => 'System default';
  @override
  String get readerTtsDefaultVoice => 'Default voice';
  @override
  String get readerTtsDefaultEngineSuffix => ' (system default)';
  @override
  String get readerTtsOnlyChinese => 'Chinese voices only';
  @override
  String get readerTtsPreview => 'Preview';
  @override
  String get readerTtsStopPreview => 'Stop preview';
  @override
  String get readerTtsPreviewText =>
      'This is a preview of the selected voice. Adjust the speed and preview again.';
  @override
  String get readerTtsSpeechRate => 'Speech rate';
  @override
  String get readerTtsRateHint =>
      'The new rate applies after the current paragraph; restarting reading applies it immediately.';
  @override
  String get readerTtsLoadingVoices => 'Loading voices…';
  @override
  String get readerTtsNoVoices =>
      'No voices found. Install voice data in system settings first.';
  @override
  String get readerTtsNetworkRequired => 'Online';
  @override
  String get readerTtsLoadEnginesFailed => 'Unable to read speech engines';
  @override
  String get readerTtsApplyFailed => 'Failed to switch voice';
  @override
  String get readerNextChapter => 'Next chapter';
  @override
  String get readerPrevChapter => 'Previous chapter';
  @override
  String get readerSettings => 'Reader settings';
  @override
  String get readerProgress => 'Reading progress';
  @override
  String get readerBack => 'Back';
  @override
  String get readerToc => 'Table of contents';
  @override
  String get readerSearch => 'Search in book';
  @override
  String get readerAddBookmark => 'Add bookmark';
  @override
  String get readerViewBookmarks => 'View Bookmarks';
  @override
  String get readerViewHighlights => 'View Highlights';
  @override
  String get readerTheme => 'Reader Theme';
  @override
  String get readerTocHeader => 'Table of Contents';
  @override
  String get readerParagraphSpacing => 'Paragraph spacing';
  @override
  String get readerMarginLabel => 'Page margins';
  @override
  String get readerMarginTop => 'T';
  @override
  String get readerMarginBottom => 'B';
  @override
  String get readerMarginLeft => 'L';
  @override
  String get readerMarginRight => 'R';
  @override
  String get readerFontSerif => 'Source Han Serif';
  @override
  String get readerFontSans => 'Source Han Sans';
  @override
  String get readerFontSystem => 'System Default';
  @override
  String get readerShowProgressBar => 'Show reading progress bar';
  @override
  String get readerShowBatteryTime => 'Show battery & time';
  @override
  String get readerEnableTts => 'Enable text-to-speech';
  @override
  String get readerEnableAutoScroll => 'Enable auto scroll';
  @override
  String get readerAutoScrollSpeed => 'Auto scroll speed';
  @override
  String get readerZoomIn => 'Zoom in';
  @override
  String get readerZoomOut => 'Zoom out';
  @override
  String get readerZoomReset => 'Reset zoom';
  @override
  String get readerCustomTheme => 'Custom';

  @override
  String get searchHint => 'Search books';
  @override
  String get searchEmpty => 'Type keywords to start searching';
  @override
  String get searchNoResults => 'No matching books found';
  @override
  String get searchFilters => 'Filters';
  @override
  String get searchRecent => 'Recent searches';
  @override
  String get searchClearRecent => 'Clear recent searches';

  @override
  String get settingsTitle => 'Settings';
  @override
  String get settingsAppearance => 'Appearance';
  @override
  String get settingsTheme => 'Theme';
  @override
  String get settingsThemeLight => 'Light';
  @override
  String get settingsThemeDark => 'Dark';
  @override
  String get settingsThemeSepia => 'Sepia (eye-care)';
  @override
  String get settingsThemeEyeCare => 'Green (eye-care)';
  @override
  String get settingsThemeClassic => 'Classic';
  @override
  String get settingsThemeInk => 'Ink';
  @override
  String get settingsThemeWarmDark => 'Warm Night';
  @override
  String get settingsAccentColor => 'Accent color';
  @override
  String get settingsReader => 'Reader';
  @override
  String get settingsFontSize => 'Font size';
  @override
  String get settingsLineHeight => 'Line height';
  @override
  String get settingsFontFamily => 'Font family';
  @override
  String get settingsPageTurnMode => 'Page turn mode';
  @override
  String get settingsPageTurnSlide => 'Slide';
  @override
  String get settingsPageTurnCurl => 'Curl (simulation)';
  @override
  String get settingsPageTurnVertical => 'Vertical scroll';
  @override
  String get settingsPageTurnHorizontal => 'Horizontal scroll';
  @override
  String get settingsShowProgressBar => 'Show reading progress bar';
  @override
  String get settingsShowBatteryTime => 'Show battery & time';
  @override
  String get settingsEnableTts => 'Enable text-to-speech';
  @override
  String get settingsEnableAutoScroll => 'Enable auto scroll';
  @override
  String get settingsAutoScrollSpeed => 'Auto scroll speed';
  @override
  String get settingsAbout => 'About';
  @override
  String get settingsVersion => 'Version';
  @override
  String get settingsStorage => 'Storage';
  @override
  String get settingsNoWatchedDirectory => 'No watched directories yet';
  @override
  String get settingsClearCache => 'Clear cache';
  @override
  String get settingsClearCacheConfirm =>
      'Clear all cached data? Downloaded covers will be removed.';
  @override
  String get settingsLanguage => 'Language';
  @override
  String get settingsLanguageChinese => '中文';
  @override
  String get settingsLanguageEnglish => 'English';
  @override
  String get settingsDefaultBrightness => 'Default Brightness';
  @override
  String get settingsAutoScan => 'Auto Scan';
  @override
  String get settingsAutoScanDesc => 'Automatically scan for new books';
  @override
  String get settingsOpenSourceLicenses => 'Open Source Licenses';

  @override
  String get commonOk => 'OK';
  @override
  String get commonCancel => 'Cancel';
  @override
  String get commonConfirm => 'Confirm';
  @override
  String get commonDelete => 'Delete';
  @override
  String get commonRetry => 'Retry';
  @override
  String get commonError => 'Error';
  @override
  String get commonClose => 'Close';
  @override
  String get commonLoading => 'Loading...';
  @override
  String get commonUnknown => 'Unknown';

  @override
  String get scanStarted => 'Scan started';
  @override
  String get scanProgress => 'Scanning: $ARG%';
  @override
  String get scanCompleted => 'Scan complete, $ARG books found';
  @override
  String get scanFailed => 'Scan failed: $ARG';

  @override
  String get errorLoadLibrary => 'Failed to load library';
  @override
  String get errorPermissionDenied => 'Permission denied, cannot access files';
}
