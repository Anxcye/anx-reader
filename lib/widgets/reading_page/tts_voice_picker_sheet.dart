import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/page/settings_page/narrate.dart';
import 'package:anx_reader/service/tts/local/tts_model_manager.dart';
import 'package:anx_reader/service/tts/local/tts_model_registry.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:anx_reader/service/tts/online_tts.dart';
import 'package:anx_reader/service/tts/openai_tts_backend.dart';
import 'package:anx_reader/service/tts/system_tts.dart';
import 'package:anx_reader/service/tts/tts_handler.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:anx_reader/service/tts/tts_service_provider.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/common/progressive_sheet.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// Lightweight Apple/WeRead-inspired Voice Picker sheet decoupling everyday
/// voice switching & contextual audition from heavy API/model configuration.
class TtsVoicePickerSheet extends StatefulWidget {
  const TtsVoicePickerSheet({
    super.key,
    this.sampleText,
    this.sheetController,
  });

  /// Optional live book sentence used when auditioning voices.
  final String? sampleText;
  final ProgressiveSheetController? sheetController;

  static Future<void> show(
    BuildContext context, {
    String? sampleText,
  }) async {
    final sheetController = ProgressiveSheetController(
      initialDetent: SheetDetent.half,
    );
    try {
      await showProgressiveSheet<void>(
        context: context,
        controller: sheetController,
        initialDetent: SheetDetent.half,
        halfFraction: 0.52,
        fullFraction: 0.94,
        expandOnKeyboard: true,
        showBuiltInChrome: false,
        builder: (_) => PointerInterceptor(
          child: TtsVoicePickerSheet(
            sampleText: sampleText,
            sheetController: sheetController,
          ),
        ),
      );
    } finally {
      sheetController.dispose();
    }
  }

  @override
  State<TtsVoicePickerSheet> createState() => _TtsVoicePickerSheetState();
}

class _TtsVoicePickerSheetState extends State<TtsVoicePickerSheet> {
  late TtsProviderCategory _selectedCategory;
  late String _selectedServiceId;
  String _langFilter = 'all'; // all | fav | zh | en
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  List<TtsVoice> _voices = const [];
  bool _loadingVoices = false;
  String? _loadError;
  String? _auditioningVoice;

  @override
  void initState() {
    super.initState();
    _selectedServiceId = Prefs().ttsService;
    _selectedCategory = getTtsService(_selectedServiceId).provider.category;
    TtsModelManager.instance.refreshStates().then((_) {
      if (mounted) setState(() {});
    });
    _loadVoices();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<TtsService> _servicesForCategory(TtsProviderCategory category) {
    return TtsService.values
        .where((s) => s.provider.category == category)
        .toList();
  }

  Future<void> _loadVoices() async {
    setState(() {
      _loadingVoices = true;
      _loadError = null;
    });
    try {
      final service = getTtsService(_selectedServiceId);
      final List<TtsVoice> voices;
      if (service == TtsService.system) {
        voices = await SystemTts().getVoices();
      } else {
        voices = await service.provider.getVoices();
      }
      if (!mounted) return;
      setState(() {
        _voices = voices;
        _loadingVoices = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _voices = const [];
        _loadError = e.toString().replaceFirst('Exception: ', '');
        _loadingVoices = false;
      });
    }
  }

  String _resolveAuditionText(TtsVoice voice) {
    final live = widget.sampleText?.trim() ??
        TtsHandler().sessionNotifier.value.currentText.trim();
    if (live.isNotEmpty) {
      return live.length > 60 ? live.substring(0, 60) : live;
    }
    final locale = voice.locale.toLowerCase();
    if (locale.startsWith('en')) {
      return 'Reading opens a quiet window to another world.';
    }
    if (locale.startsWith('ja')) {
      return '静かな夜に、本の一ページを開く時間が好きです。';
    }
    return '深夜读书时，一段自然温润的声音，能让文字在耳边缓缓流淌。';
  }

  Future<void> _auditionVoice(TtsVoice voice) async {
    if (_auditioningVoice != null) return;
    setState(() => _auditioningVoice = voice.shortName);
    try {
      final text = _resolveAuditionText(voice);
      final service = getTtsService(_selectedServiceId);
      if (service == TtsService.system) {
        await SystemTts().speakWithVoice(text, voice.shortName);
      } else {
        await OnlineTts().speakWithVoice(
          text,
          voice.shortName,
          serviceOverride: _selectedServiceId,
        );
      }
    } catch (e) {
      AnxToast.show('试听失败：${e.toString().replaceFirst('Exception: ', '')}');
    } finally {
      if (mounted) {
        setState(() => _auditioningVoice = null);
      }
    }
  }

  Future<void> _selectVoice(TtsVoice voice) async {
    final service = getTtsService(_selectedServiceId);
    if (!service.provider.isConfigured) {
      AnxToast.show('请先配置该引擎后再选用');
      return;
    }
    await TtsHandler().selectServiceAndVoice(_selectedServiceId, voice.shortName);
    if (mounted) {
      setState(() {});
      AnxToast.show('已切换为「${voice.name}」');
    }
  }

  Future<void> _openFullSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('听书语音与模型设置')),
          body: const NarrateSettings(),
        ),
      ),
    );
    if (mounted) {
      await TtsModelManager.instance.refreshStates();
      await _loadVoices();
      setState(() {});
    }
  }

  List<TtsVoice> get _filteredVoices {
    final q = _query.trim().toLowerCase();
    final activeServiceId = Prefs().ttsService;
    final activeVoiceId =
        getTtsService(_selectedServiceId).provider.getSelectedVoice();

    final list = _voices.where((v) {
      if (_langFilter == 'fav' &&
          !Prefs().isTtsFavoriteVoice(_selectedServiceId, v.shortName)) {
        return false;
      }
      if (_langFilter == 'zh') {
        final l = v.locale.toLowerCase();
        if (!l.startsWith('zh') && !l.startsWith('yue') && !l.startsWith('wuu')) {
          return false;
        }
      } else if (_langFilter == 'en') {
        if (!v.locale.toLowerCase().startsWith('en')) return false;
      }
      if (q.isNotEmpty) {
        final haystack =
            '${v.name} ${v.shortName} ${v.description} ${v.locale}'.toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();

    int rank(TtsVoice v) {
      if (activeServiceId == _selectedServiceId && v.shortName == activeVoiceId) {
        return 0;
      }
      if (Prefs().isTtsFavoriteVoice(_selectedServiceId, v.shortName)) {
        return 1;
      }
      final l = v.locale.toLowerCase();
      if (l.startsWith('zh') || l.startsWith('yue') || l.startsWith('wuu')) {
        return 2;
      }
      if (l.startsWith('en')) return 3;
      return 4;
    }

    list.sort((a, b) => rank(a).compareTo(rank(b)));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = isSettingsEInkMode(context) || tokens.isEInk;
    final minTap = tokens.minTapTarget;
    final theme = Theme.of(context);
    final secondary = appleSecondaryLabelColor(context);
    final activeServiceId = Prefs().ttsService;
    final currentService = getTtsService(_selectedServiceId);
    final currentProvider = currentService.provider;
    final activeVoiceId = currentProvider.getSelectedVoice();
    final servicesInCategory = _servicesForCategory(_selectedCategory);
    final isWide = ProgressiveSheetHost.usesSplit(
      MediaQuery.sizeOf(context).width,
    );

    return SafeArea(
      top: false,
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '选择朗读声音',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '当前：${getTtsService(activeServiceId).getLabel(context)}',
                        style: TextStyle(fontSize: 12.5, color: secondary),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: _openFullSettings,
                  icon: const Icon(Icons.tune_rounded, size: 17),
                  label: const Text('引擎与模型管理'),
                ),
                if (widget.sheetController != null && !isWide)
                  ListenableBuilder(
                    listenable: widget.sheetController!,
                    builder: (context, _) {
                      final isFull = widget.sheetController!.isFull;
                      return IconButton(
                        key: const ValueKey('tts-voice-picker-toggle-btn'),
                        constraints: BoxConstraints(
                          minWidth: minTap,
                          minHeight: minTap,
                        ),
                        tooltip: isFull ? '收起半框' : '展开全框',
                        onPressed: () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          widget.sheetController!.toggleExpanded();
                        },
                        icon: Icon(
                          isFull ? Icons.unfold_less : Icons.unfold_more,
                        ),
                      );
                    },
                  ),
                IconButton(
                  tooltip: '关闭',
                  constraints: BoxConstraints(
                    minWidth: minTap,
                    minHeight: minTap,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),

          // Category segmented control
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: AppleNotesSegmentedControl<TtsProviderCategory>(
              segments: const [
                (TtsProviderCategory.local, '离线神经'),
                (TtsProviderCategory.cloud, '云端精选'),
                (TtsProviderCategory.custom, '自建/兼容'),
                (TtsProviderCategory.system, '系统'),
              ],
              selected: _selectedCategory,
              onChanged: (cat) {
                final list = _servicesForCategory(cat);
                if (list.isEmpty) return;
                setState(() {
                  _selectedCategory = cat;
                  if (!list.any((s) => s.name == _selectedServiceId)) {
                    _selectedServiceId = list.first.name;
                  }
                });
                _loadVoices();
              },
            ),
          ),

          // Sub-engine pills when a category has > 1 service
          if (servicesInCategory.length > 1) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: servicesInCategory.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final svc = servicesInCategory[index];
                  final selected = svc.name == _selectedServiceId;
                  final ready = svc.provider.isConfigured;
                  return AppleNotesFilterPill(
                    label: ready
                        ? svc.getLabel(context)
                        : '${svc.getLabel(context)} · 未配置',
                    selected: selected,
                    onTap: () {
                      setState(() => _selectedServiceId = svc.name);
                      _loadVoices();
                    },
                  );
                },
              ),
            ),
          ],

          // Local neural quick status / download banner
          if (_selectedCategory == TtsProviderCategory.local)
            _buildLocalModelBanner(context),

          // OpenAI-compatible 1-tap self-hosted presets
          if (_selectedServiceId == TtsService.openai.name)
            _buildOpenAiQuickPresets(context),

          // Unconfigured cloud/custom banner
          if (_selectedCategory != TtsProviderCategory.local &&
              !currentProvider.isConfigured)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: AppleNoteSurfaceCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(
                      Icons.key_rounded,
                      size: 20,
                      color: isEInk ? Colors.black : theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${currentService.getLabel(context)} 尚未填写密钥/地址',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            currentProvider.tagline,
                            style: TextStyle(fontSize: 12, color: secondary),
                          ),
                        ],
                      ),
                    ),
                    FilledButton(
                      onPressed: _openFullSettings,
                      child: const Text('去配置'),
                    ),
                  ],
                ),
              ),
            ),

          // Search + language filter pills
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(
              children: [
                AppleSettingsSearchBar(
                  controller: _searchController,
                  placeholder: '搜索音色名称、风格或语种…',
                  onChanged: (v) => setState(() => _query = v),
                  onClear: () => setState(() => _query = ''),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final entry in const [
                      ('all', '全部'),
                      ('fav', '收藏'),
                      ('zh', '中文'),
                      ('en', 'English'),
                    ]) ...[
                      AppleNotesFilterPill(
                        label: entry.$2,
                        selected: _langFilter == entry.$1,
                        onTap: () => setState(() => _langFilter = entry.$1),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ],
            ),
          ),

          // Voice list
          Expanded(
            child: _loadingVoices
                ? Center(
                    child: isEInk
                        ? const Text(
                            '加载音色中…',
                            style: TextStyle(color: Colors.black),
                          )
                        : const CircularProgressIndicator(),
                  )
                : _loadError != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '获取音色失败：$_loadError',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: secondary),
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton(
                                onPressed: _loadVoices,
                                child: const Text('重试'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _filteredVoices.isEmpty
                        ? Center(
                            child: Text(
                              '没有匹配的音色',
                              style: TextStyle(color: secondary),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                            itemCount: _filteredVoices.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final voice = _filteredVoices[index];
                              final isSelected =
                                  activeServiceId == _selectedServiceId &&
                                      activeVoiceId == voice.shortName;
                              final isFav = Prefs().isTtsFavoriteVoice(
                                _selectedServiceId,
                                voice.shortName,
                              );
                              final isAuditioning =
                                  _auditioningVoice == voice.shortName;

                              return _VoiceCard(
                                voice: voice,
                                selected: isSelected,
                                favorite: isFav,
                                auditioning: isAuditioning,
                                isEInk: isEInk,
                                onTap: () => _selectVoice(voice),
                                onToggleFavorite: () {
                                  Prefs().toggleTtsFavoriteVoice(
                                    _selectedServiceId,
                                    voice.shortName,
                                  );
                                  setState(() {});
                                },
                                onAudition: () => _auditionVoice(voice),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocalModelBanner(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final secondary = appleSecondaryLabelColor(context);
    final selectedId = Prefs().ttsSelectedLocalModelId;
    final spec = LocalTtsModelRegistry.byId(selectedId);

    return ValueListenableBuilder<Map<String, LocalModelDownloadState>>(
      valueListenable: TtsModelManager.instance.statesNotifier,
      builder: (context, states, _) {
        final dlState =
            states[spec.id] ?? LocalModelDownloadState(modelId: spec.id);
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: AppleNoteSurfaceCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      dlState.isInstalled
                          ? Icons.check_circle_rounded
                          : Icons.download_for_offline_outlined,
                      size: 20,
                      color: isEInk
                          ? Colors.black
                          : (dlState.isInstalled
                              ? Colors.green
                              : Theme.of(context).colorScheme.primary),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            spec.name,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            dlState.isInstalled
                                ? '已就绪 · 完全离线免联网 (${dlState.formattedDiskSize})'
                                : '${spec.subtitle} (${spec.sizeLabel})',
                            style: TextStyle(fontSize: 12, color: secondary),
                          ),
                        ],
                      ),
                    ),
                    if (!dlState.isInstalled && !dlState.isBusy)
                      FilledButton(
                        onPressed: () =>
                            TtsModelManager.instance.downloadModel(spec.id),
                        child: const Text('一键下载'),
                      )
                    else if (dlState.isBusy)
                      TextButton(
                        onPressed: () =>
                            TtsModelManager.instance.cancelDownload(spec.id),
                        child: Text(dlState.progressBadgeText),
                      )
                    else
                      TextButton(
                        onPressed: _openFullSettings,
                        child: const Text('切换模型'),
                      ),
                  ],
                ),
                if (dlState.isBusy) ...[
                  const SizedBox(height: 8),
                  if (isEInk)
                    dlState.status == LocalModelStatus.extracting
                        ? Text(
                            dlState.progressBadgeText,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black,
                            ),
                          )
                        : Container(
                            height: 8,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(color: Colors.black, width: 1),
                            ),
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: dlState.progress.clamp(0.0, 1.0),
                              heightFactor: 1,
                              child: const ColoredBox(color: Colors.black),
                            ),
                          )
                  else
                    LinearProgressIndicator(
                      value: dlState.status == LocalModelStatus.extracting
                          ? null
                          : dlState.progress,
                    ),
                ],
                if (dlState.errorMessage != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    dlState.errorMessage!,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildOpenAiQuickPresets(BuildContext context) {
    final currentUrl =
        OpenAiTtsProvider().getConfig()['url']?.toString().trim() ?? '';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        height: 34,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: OpenAiTtsPreset.presets.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final preset = OpenAiTtsPreset.presets[index];
            final selected = currentUrl == preset.url;
            return AppleNotesFilterPill(
              label: preset.label,
              selected: selected,
              onTap: () {
                OpenAiTtsProvider().applyPreset(preset);
                AnxToast.show('已应用预设：${preset.label}');
                _loadVoices();
              },
            );
          },
        ),
      ),
    );
  }
}

class _VoiceCard extends StatelessWidget {
  const _VoiceCard({
    required this.voice,
    required this.selected,
    required this.favorite,
    required this.auditioning,
    required this.isEInk,
    required this.onTap,
    required this.onToggleFavorite,
    required this.onAudition,
  });

  final TtsVoice voice;
  final bool selected;
  final bool favorite;
  final bool auditioning;
  final bool isEInk;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;
  final VoidCallback onAudition;

  IconData _genderIcon() {
    switch (voice.gender.toLowerCase()) {
      case 'female':
        return Icons.face_3_rounded;
      case 'male':
        return Icons.face_6_rounded;
      default:
        return Icons.record_voice_over_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = appleSecondaryLabelColor(context);
    final subtitleParts = <String>[
      if (voice.locale.isNotEmpty) voice.locale,
      if (voice.description.isNotEmpty) voice.description,
    ];

    return AppleNoteSurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: selected
                  ? (isEInk ? Colors.black : theme.colorScheme.primary)
                  : (isEInk
                      ? Colors.white
                      : theme.colorScheme.primary.withValues(alpha: 0.10)),
              borderRadius: BorderRadius.circular(isEInk ? 0 : 10),
              border: isEInk
                  ? Border.all(color: Colors.black, width: 1.2)
                  : null,
            ),
            child: Icon(
              selected ? Icons.check_rounded : _genderIcon(),
              size: 20,
              color: selected
                  ? (isEInk ? Colors.white : theme.colorScheme.onPrimary)
                  : (isEInk ? Colors.black : theme.colorScheme.primary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  voice.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: isEInk ? Colors.black : theme.colorScheme.onSurface,
                  ),
                ),
                if (subtitleParts.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitleParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: secondary),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: favorite ? '取消收藏' : '收藏音色',
            visualDensity: VisualDensity.compact,
            onPressed: onToggleFavorite,
            icon: Icon(
              favorite ? CupertinoIcons.star_fill : CupertinoIcons.star,
              size: 18,
              color: favorite
                  ? (isEInk ? Colors.black : Colors.amber.shade700)
                  : secondary,
            ),
          ),
          SizedBox(
            width: 36,
            height: 36,
            child: auditioning
                ? (isEInk
                    ? const Center(
                        child: Icon(
                          Icons.graphic_eq_rounded,
                          size: 20,
                          color: Colors.black,
                        ),
                      )
                    : const Padding(
                        padding: EdgeInsets.all(8),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ))
                : IconButton(
                    tooltip: '用当前句试听',
                    padding: EdgeInsets.zero,
                    onPressed: onAudition,
                    icon: Icon(
                      Icons.play_circle_outline_rounded,
                      size: 24,
                      color: isEInk ? Colors.black : theme.colorScheme.primary,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
