import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/reader/tts_service.dart';
import '../../l10n/app_localizations.dart';
import '../../models/reader_settings.dart';
import '../../state/library_state.dart';

/// 朗读语音选择页：选择系统 TTS 引擎、音色，试听并调节语速。
class TtsVoicePage extends ConsumerStatefulWidget {
  const TtsVoicePage({super.key});

  @override
  ConsumerState<TtsVoicePage> createState() => _TtsVoicePageState();
}

class _TtsVoicePageState extends ConsumerState<TtsVoicePage> {
  late final TtsService _service = ref.read(ttsServiceProvider);

  List<String> _engines = const [];
  String? _defaultEngine;
  List<TtsVoice> _voices = const [];
  bool _loadingEngines = true;
  bool _loadingVoices = true;
  bool _onlyChinese = true;
  bool _busy = false;
  double? _dragRate;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(readerSettingsProvider);
    _service.applyPreferences(
      engine: settings.ttsEngine,
      voiceName: settings.ttsVoiceName,
      voiceLocale: settings.ttsVoiceLocale,
      rate: settings.ttsSpeechRate,
    );
    unawaited(_loadEngines());
  }

  @override
  void dispose() {
    // 离开页面时停止试听，避免继续朗读。
    if (_service.isPreviewing || _service.isPlaying) {
      unawaited(_service.stop());
    }
    super.dispose();
  }

  Future<void> _loadEngines() async {
    setState(() => _loadingEngines = true);
    final engines = await _service.getEngines();
    final defaultEngine = await _service.getDefaultEngine();
    if (!mounted) return;
    setState(() {
      _engines = engines;
      _defaultEngine = defaultEngine;
      _loadingEngines = false;
    });
    await _loadVoices();
  }

  Future<void> _loadVoices() async {
    setState(() => _loadingVoices = true);
    final voices = await _service.getVoices();
    if (!mounted) return;
    setState(() {
      _voices = voices;
      _loadingVoices = false;
    });
    _discardInvalidVoice(voices);
  }

  /// 当前保存的音色不在引擎列表中时清除，避免朗读时下发无效音色。
  void _discardInvalidVoice(List<TtsVoice> voices) {
    final settings = ref.read(readerSettingsProvider);
    if (settings.ttsVoiceName == null || voices.isEmpty) return;
    final exists = voices.any((voice) =>
        voice.name == settings.ttsVoiceName &&
        voice.locale == settings.ttsVoiceLocale);
    if (exists) return;
    ref.read(readerSettingsProvider.notifier).setTtsVoice(null, null);
    _service.applyPreferences(engine: settings.ttsEngine);
  }

  Future<void> _onEngineChanged(String? engine) async {
    if (_busy) return;
    setState(() => _busy = true);
    await _service.stop();
    ref.read(readerSettingsProvider.notifier).setTtsEngine(engine);
    _service.applyPreferences(
      engine: engine,
      rate: ref.read(readerSettingsProvider).ttsSpeechRate,
    );
    await _loadVoices();
    if (!mounted) return;
    setState(() => _busy = false);
  }

  Future<void> _onVoiceSelected(TtsVoice voice) async {
    if (_busy) return;
    setState(() => _busy = true);
    await _service.stop();
    final settings = ref.read(readerSettingsProvider);
    ref.read(readerSettingsProvider.notifier).setTtsVoice(voice.name, voice.locale);
    _service.applyPreferences(
      engine: settings.ttsEngine,
      voiceName: voice.name,
      voiceLocale: voice.locale,
      rate: settings.ttsSpeechRate,
    );
    final ok = await _service.preview(_previewText);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) _showError(_service.lastError);
  }

  Future<void> _togglePreview() async {
    if (_service.isPreviewing) {
      await _service.stop();
      return;
    }
    final ok = await _service.preview(_previewText);
    if (!ok && mounted) _showError(_service.lastError);
  }

  void _showError(String? message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message ?? context.l10n.readerTtsApplyFailed),
      duration: const Duration(seconds: 4),
    ));
  }

  void _onRateChanged(double value) {
    setState(() => _dragRate = value);
    // 拖动时实时下发，试听可立即感知；松手后再持久化。
    unawaited(_service.setRate(value));
  }

  void _onRateChangeEnd(double value) {
    ref.read(readerSettingsProvider.notifier).setTtsSpeechRate(value);
    setState(() => _dragRate = null);
  }

  String get _previewText => context.l10n.readerTtsPreviewText;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(readerSettingsProvider);
    // 监听服务状态，让试听按钮在播放/停止之间切换。
    ref.watch(ttsServiceProvider);
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final rate = _dragRate ?? settings.ttsSpeechRate;
    final voices = _onlyChinese
        ? _voices.where((voice) => voice.isChinese).toList()
        : _voices;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.readerTtsVoice),
      ),
      body: _loadingEngines && _engines.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                if (_busy) const LinearProgressIndicator(minHeight: 2),
                _buildEngineCard(context, theme, settings, l10n),
                _buildVoiceCard(context, theme, settings, l10n, voices),
                _buildPreviewCard(context, theme, l10n, rate),
              ],
            ),
    );
  }

  Widget _buildEngineCard(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    AppLocalizations l10n,
  ) {
    final selected = _engines.contains(settings.ttsEngine) ? settings.ttsEngine : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.readerTtsEngine,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                value: selected,
                isExpanded: true,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(l10n.readerTtsSystemDefault),
                  ),
                  ..._engines.map((engine) => DropdownMenuItem<String?>(
                        value: engine,
                        child: Text(
                          engine == _defaultEngine
                              ? '$engine${l10n.readerTtsDefaultEngineSuffix}'
                              : engine,
                          overflow: TextOverflow.ellipsis,
                        ),
                      )),
                ],
                onChanged: _loadingEngines ? null : _onEngineChanged,
              ),
              if (_engines.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    l10n.readerTtsLoadEnginesFailed,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVoiceCard(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    AppLocalizations l10n,
    List<TtsVoice> voices,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.translate),
              title: Text(l10n.readerTtsOnlyChinese),
              value: _onlyChinese,
              onChanged: (value) => setState(() => _onlyChinese = value),
            ),
            const Divider(height: 1),
            if (_loadingVoices)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 12),
                    Text(l10n.readerTtsLoadingVoices),
                  ],
                ),
              )
            else if (voices.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  l10n.readerTtsNoVoices,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              )
            else
              ...voices.map((voice) => _buildVoiceTile(theme, settings, l10n, voice)),
          ],
        ),
      ),
    );
  }

  Widget _buildVoiceTile(
    ThemeData theme,
    ReaderSettings settings,
    AppLocalizations l10n,
    TtsVoice voice,
  ) {
    final selected = settings.ttsVoiceName == voice.name &&
        settings.ttsVoiceLocale == voice.locale;
    final parts = <String>[
      if (voice.locale.isNotEmpty) voice.locale,
      if (voice.quality.isNotEmpty) voice.quality,
    ];
    return ListTile(
      title: Text(voice.label),
      subtitle: Row(
        children: [
          Flexible(child: Text(parts.join(' · '))),
          if (voice.networkRequired)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  l10n.readerTtsNetworkRequired,
                  style: theme.textTheme.labelSmall?.copyWith(color: Colors.orange.shade800),
                ),
              ),
            ),
        ],
      ),
      trailing: selected ? Icon(Icons.check, color: theme.colorScheme.primary) : null,
      onTap: () => _onVoiceSelected(voice),
    );
  }

  Widget _buildPreviewCard(
    BuildContext context,
    ThemeData theme,
    AppLocalizations l10n,
    double rate,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.readerTtsSpeechRate,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '${(rate * 2).toStringAsFixed(1)}×',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Slider(
                value: rate,
                min: 0.3,
                max: 1.0,
                divisions: 14,
                label: '${(rate * 2).toStringAsFixed(1)}×',
                onChanged: _onRateChanged,
                onChangeEnd: _onRateChangeEnd,
              ),
              Text(
                l10n.readerTtsRateHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _togglePreview,
                  icon: Icon(_service.isPreviewing ? Icons.stop : Icons.play_arrow),
                  label: Text(
                    _service.isPreviewing ? l10n.readerTtsStopPreview : l10n.readerTtsPreview,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
