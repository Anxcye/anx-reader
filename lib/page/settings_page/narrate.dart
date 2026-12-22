import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/providers/tts_providers.dart';
import 'package:anx_reader/service/tts/local/tts_model_manager.dart';
import 'package:anx_reader/service/tts/local/tts_model_registry.dart';
import 'package:anx_reader/service/tts/openai_tts_backend.dart';
import 'package:anx_reader/service/tts/tts_disk_cache.dart';
import 'package:anx_reader/service/tts/tts_handler.dart';
import 'package:anx_reader/service/tts/tts_service.dart' as tts_svc;
import 'package:anx_reader/service/tts/tts_text_normalizer.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:anx_reader/widgets/reading_page/tts_voice_picker_sheet.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:anx_reader/widgets/settings/service_config_form.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

/// Redesigned Apple Inset Grouped TTS Settings workspace covering:
/// 1. On-device offline neural models (Sherpa-ONNX Kokoro-82M / Matcha)
/// 2. Cloud, OpenAI-compatible self-hosted, custom HTTP, Edge & system engines
/// 3. Text normalization & custom pronunciation rules
/// 4. Listening experience & LRU audio disk cache
class NarrateSettings extends ConsumerStatefulWidget {
  const NarrateSettings({super.key});

  @override
  ConsumerState<NarrateSettings> createState() => _NarrateSettingsState();
}

class _NarrateSettingsState extends ConsumerState<NarrateSettings> {
  TtsCacheStats _cacheStats =
      const TtsCacheStats(entryCount: 0, totalBytes: 0);
  bool _clearingCache = false;

  @override
  void initState() {
    super.initState();
    TtsModelManager.instance.refreshStates();
    _refreshCacheStats();
  }

  Future<void> _refreshCacheStats() async {
    final stats = await TtsDiskCache.instance.getStats();
    if (mounted) setState(() => _cacheStats = stats);
  }

  Future<void> _clearCache() async {
    if (_clearingCache) return;
    setState(() => _clearingCache = true);
    await TtsDiskCache.instance.clear();
    await _refreshCacheStats();
    if (mounted) {
      setState(() => _clearingCache = false);
      AnxToast.show('已清理本地 TTS 音频缓存');
    }
  }

  Future<void> _openVoicePicker() async {
    await TtsVoicePickerSheet.show(
      context,
      sampleText: TtsHandler().sessionNotifier.value.currentText,
    );
    if (mounted) {
      ref.invalidate(ttsServiceProvider);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final ttsServiceId = ref.watch(ttsServiceProvider);
    final currentService = tts_svc.getTtsService(ttsServiceId);
    final currentProvider = currentService.provider;

    return Container(
      color: appleGroupedBackgroundColor(context),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 56),
        children: [
          // 1. Active Engine Summary + 1-Tap Voice Picker
          _sectionHeader(context, '当前朗读声音'),
          AppleNoteSurfaceCard(
            padding: const EdgeInsets.all(14),
            onTap: _openVoicePicker,
            child: Row(
              children: [
                const SettingsIconBadge(
                  icon: CupertinoIcons.waveform,
                  color: Color(0xFF007AFF),
                  size: 36,
                  iconSize: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        currentService.getLabel(context),
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        currentProvider.getSelectedVoiceDisplayName().isNotEmpty
                            ? '当前音色：${currentProvider.getSelectedVoiceDisplayName()}'
                            : currentProvider.tagline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: appleSecondaryLabelColor(context),
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonal(
                  onPressed: _openVoicePicker,
                  child: const Text('选音色 / 试听'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // 2. On-Device Offline Neural TTS Models (Sherpa-ONNX)
          _sectionHeader(context, '端侧离线神经语音模型（免联网 · 免费用）'),
          _buildLocalModelsSection(context, isEInk),

          const SizedBox(height: 18),

          // 3. Engine Selector & Credentials / Presets
          _sectionHeader(context, '语音引擎与接口配置'),
          _buildEngineConfigSection(context, ttsServiceId, currentService),

          const SizedBox(height: 18),

          // 4. Text Normalization & Pronunciation Rules
          _sectionHeader(context, '朗读规则与文本清洗'),
          _buildNormalizationSection(context),

          const SizedBox(height: 18),

          // 5. Listening Experience & Audio Cache
          _sectionHeader(context, '听书体验与本地缓存'),
          _buildExperienceAndCacheSection(context),
        ],
      ),
    );
  }

  Widget _sectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: appleSecondaryLabelColor(context),
        ),
      ),
    );
  }

  Widget _buildLocalModelsSection(BuildContext context, bool isEInk) {
    final secondary = appleSecondaryLabelColor(context);
    final selectedModelId = Prefs().ttsSelectedLocalModelId;
    final currentMirror = Prefs().ttsLocalModelMirror;

    return ValueListenableBuilder<Map<String, LocalModelDownloadState>>(
      valueListenable: TtsModelManager.instance.statesNotifier,
      builder: (context, states, _) {
        return AppleNoteSurfaceCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '下载源',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: secondary,
                    ),
                  ),
                  const Spacer(),
                  AppleNotesFilterPill(
                    label: 'GitHub 官方',
                    selected: currentMirror == 'github',
                    onTap: () {
                      Prefs().ttsLocalModelMirror = 'github';
                      setState(() {});
                    },
                  ),
                  const SizedBox(width: 8),
                  AppleNotesFilterPill(
                    label: '国内加速镜像',
                    selected: currentMirror == 'mirror',
                    onTap: () {
                      Prefs().ttsLocalModelMirror = 'mirror';
                      setState(() {});
                    },
                  ),
                ],
              ),
              Divider(
                height: 20,
                thickness: 0.5,
                color: appleGroupedDividerColor(context),
              ),
              for (var i = 0; i < LocalTtsModelRegistry.models.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 20,
                    thickness: 0.5,
                    color: appleGroupedDividerColor(context),
                  ),
                _buildLocalModelRow(
                  context,
                  LocalTtsModelRegistry.models[i],
                  states[LocalTtsModelRegistry.models[i].id] ??
                      LocalModelDownloadState(
                          modelId: LocalTtsModelRegistry.models[i].id),
                  selectedModelId == LocalTtsModelRegistry.models[i].id,
                  isEInk,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildLocalModelRow(
    BuildContext context,
    LocalTtsModelSpec spec,
    LocalModelDownloadState dlState,
    bool isSelectedModel,
    bool isEInk,
  ) {
    final secondary = appleSecondaryLabelColor(context);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          spec.name,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (spec.recommended) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: isEInk
                                ? Colors.black
                                : theme.colorScheme.primary
                                    .withValues(alpha: 0.12),
                            borderRadius:
                                BorderRadius.circular(isEInk ? 0 : 6),
                          ),
                          child: Text(
                            '推荐',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: isEInk
                                  ? Colors.white
                                  : theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    spec.subtitle,
                    style: TextStyle(fontSize: 12, color: secondary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dlState.isInstalled
                        ? '已安装 · 占用 ${dlState.formattedDiskSize}'
                        : '安装包外按需下载 · 约 ${spec.sizeLabel}',
                    style: TextStyle(fontSize: 11.5, color: secondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (dlState.isBusy)
              TextButton(
                onPressed: () =>
                    TtsModelManager.instance.cancelDownload(spec.id),
                child: Text(dlState.progressBadgeText),
              )
            else if (dlState.isInstalled)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton.tonal(
                    onPressed: () async {
                      Prefs().ttsSelectedLocalModelId = spec.id;
                      await TtsHandler()
                          .switchTtsType(tts_svc.TtsService.localNeural.name);
                      ref
                          .read(ttsServiceProvider.notifier)
                          .setService(tts_svc.TtsService.localNeural.name);
                      if (mounted) {
                        setState(() {});
                        AnxToast.show('已启用离线模型：${spec.name}');
                      }
                    },
                    child: Text(
                      isSelectedModel &&
                              Prefs().ttsService ==
                                  tts_svc.TtsService.localNeural.name
                          ? '使用中'
                          : '启用',
                    ),
                  ),
                  IconButton(
                    tooltip: '删除模型释放空间',
                    onPressed: () async {
                      await TtsModelManager.instance.deleteModel(spec.id);
                      if (mounted) {
                        setState(() {});
                        AnxToast.show('已删除 ${spec.name}');
                      }
                    },
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
              )
            else
              FilledButton(
                onPressed: () =>
                    TtsModelManager.instance.downloadModel(spec.id),
                child: const Text('下载'),
              ),
          ],
        ),
        if (dlState.isBusy) ...[
          const SizedBox(height: 8),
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
            style: TextStyle(fontSize: 12, color: theme.colorScheme.error),
          ),
        ],
      ],
    );
  }

  Widget _buildEngineConfigSection(
    BuildContext context,
    String currentServiceId,
    tts_svc.TtsService currentService,
  ) {
    final secondary = appleSecondaryLabelColor(context);
    final provider = currentService.provider;
    final configItems = provider.getConfigItems(context);
    final config = ref.watch(onlineTtsConfigProvider(currentServiceId));

    return AppleNoteSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            initialValue: currentServiceId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: '选择语音引擎',
              border: OutlineInputBorder(),
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            items: [
              for (final svc in tts_svc.TtsService.values)
                DropdownMenuItem<String>(
                  value: svc.name,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          svc.getLabel(context),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (svc.provider.isConfigured)
                        const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 16,
                          color: Colors.green,
                        ),
                    ],
                  ),
                ),
            ],
            onChanged: (value) async {
              if (value == null || value == currentServiceId) return;
              await TtsHandler().switchTtsType(value);
              ref.read(ttsServiceProvider.notifier).setService(value);
              if (mounted) setState(() {});
            },
          ),
          if (provider.tagline.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              provider.tagline,
              style: TextStyle(fontSize: 12, color: secondary),
            ),
          ],

          // 1-Tap Presets for OpenAI-Compatible Self-Hosted / Cloud Services
          if (currentService == tts_svc.TtsService.openai) ...[
            const SizedBox(height: 12),
            Text(
              '一键填入常用兼容服务预设',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: secondary,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in OpenAiTtsPreset.presets)
                  AppleNotesFilterPill(
                    label: preset.label,
                    selected: config['url']?.toString().trim() == preset.url,
                    onTap: () {
                      OpenAiTtsProvider().applyPreset(preset);
                      ref.invalidate(onlineTtsConfigProvider(currentServiceId));
                      AnxToast.show('已填入 ${preset.label} 预设');
                      setState(() {});
                    },
                  ),
              ],
            ),
          ],

          if (configItems.isNotEmpty) ...[
            const SizedBox(height: 12),
            ServiceConfigForm(
              key: ValueKey('tts-cfg-$currentServiceId-${config['url'] ?? ''}'),
              configItems: configItems,
              initialConfig: config,
              onConfigChanged: (newConfig) {
                for (final entry in newConfig.entries) {
                  ref
                      .read(onlineTtsConfigProvider(currentServiceId).notifier)
                      .updateConfig(entry.key, entry.value);
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNormalizationSection(BuildContext context) {
    final secondary = appleSecondaryLabelColor(context);
    final rules = Prefs().ttsPronunciationRules;

    return AppleNoteSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Column(
        children: [
          _switchRow(
            title: '自动跳过网址链接 (URL)',
            subtitle: '避免逐字母朗读 http:// 或 www. 链接',
            value: Prefs().ttsSkipUrls,
            onChanged: (v) {
              Prefs().ttsSkipUrls = v;
              setState(() {});
            },
          ),
          Divider(height: 1, color: appleGroupedDividerColor(context)),
          _switchRow(
            title: '自动跳过脚注编号',
            subtitle: '忽略 [1]、①、（注1） 等注释标记',
            value: Prefs().ttsSkipFootnotes,
            onChanged: (v) {
              Prefs().ttsSkipFootnotes = v;
              setState(() {});
            },
          ),
          Divider(height: 1, color: appleGroupedDividerColor(context)),
          _switchRow(
            title: '跳过简短括号注释',
            subtitle: '朗读正文时跳过 40 字以内的括号补充说明',
            value: Prefs().ttsSkipBracketedNotes,
            onChanged: (v) {
              Prefs().ttsSkipBracketedNotes = v;
              setState(() {});
            },
          ),
          Divider(height: 1, color: appleGroupedDividerColor(context)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '自定义发音替换词典',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        rules.isEmpty
                            ? '用于修正多音字、人名或专业术语读法'
                            : '已配置 ${rules.length} 条替换规则',
                        style: TextStyle(fontSize: 12, color: secondary),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: _showAddRuleDialog,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('新增规则'),
                ),
              ],
            ),
          ),
          for (final rule in rules) ...[
            Divider(height: 1, color: appleGroupedDividerColor(context)),
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                '${rule.pattern}  →  ${rule.replacement.isEmpty ? "(跳过)" : rule.replacement}',
                style: const TextStyle(fontSize: 13.5),
              ),
              subtitle: rule.isRegex
                  ? Text('正则表达式',
                      style: TextStyle(fontSize: 11.5, color: secondary))
                  : null,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Switch.adaptive(
                    value: rule.enabled,
                    onChanged: (v) {
                      final next = rules
                          .map((r) =>
                              r.id == rule.id ? r.copyWith(enabled: v) : r)
                          .toList();
                      Prefs().ttsPronunciationRules = next;
                      setState(() {});
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () {
                      final next =
                          rules.where((r) => r.id != rule.id).toList();
                      Prefs().ttsPronunciationRules = next;
                      setState(() {});
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showAddRuleDialog() async {
    final patternCtrl = TextEditingController();
    final replaceCtrl = TextEditingController();
    var isRegex = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: const Text('新增发音替换规则'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: patternCtrl,
                decoration: const InputDecoration(
                  labelText: '匹配原文（如「重来」「主角」）',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: replaceCtrl,
                decoration: const InputDecoration(
                  labelText: '替换为（留空表示跳过不读）',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('启用正则表达式'),
                value: isRegex,
                onChanged: (v) => setDialogState(() => isRegex = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && patternCtrl.text.trim().isNotEmpty) {
      final current = List<TtsPronunciationRule>.from(
        Prefs().ttsPronunciationRules,
      );
      current.add(
        TtsPronunciationRule(
          id: const Uuid().v4(),
          pattern: patternCtrl.text.trim(),
          replacement: replaceCtrl.text,
          isRegex: isRegex,
        ),
      );
      Prefs().ttsPronunciationRules = current;
      if (mounted) setState(() {});
    }
    patternCtrl.dispose();
    replaceCtrl.dispose();
  }

  Widget _buildExperienceAndCacheSection(BuildContext context) {
    final secondary = appleSecondaryLabelColor(context);
    return AppleNoteSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Column(
        children: [
          _switchRow(
            title: L10n.of(context).allowMixing,
            subtitle: L10n.of(context).enableMixTip,
            value: Prefs().allowMixWithOtherAudio,
            onChanged: (v) {
              Prefs().allowMixWithOtherAudio = v;
              setState(() {});
            },
          ),
          Divider(height: 1, color: appleGroupedDividerColor(context)),
          _switchRow(
            title: '单书独立记忆音色与语速',
            subtitle: '不同书籍自动记住上次使用的朗读引擎、音色与语速',
            value: Prefs().ttsPerBookMemory,
            onChanged: (v) {
              Prefs().ttsPerBookMemory = v;
              setState(() {});
            },
          ),
          Divider(height: 1, color: appleGroupedDividerColor(context)),
          _switchRow(
            title: '退出阅读页保持后台听书',
            subtitle: '返回书架时在底部显示全局听书条，点击随时回到正文',
            value: Prefs().ttsContinueInBackground,
            onChanged: (v) {
              Prefs().ttsContinueInBackground = v;
              setState(() {});
            },
          ),
          Divider(height: 1, color: appleGroupedDividerColor(context)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '本地语音磁盘缓存',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '已缓存 ${_cacheStats.entryCount} 句 · ${_cacheStats.formattedSize}（上限 200 MB 自动淘汰）',
                        style: TextStyle(fontSize: 12, color: secondary),
                      ),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: _clearingCache ? null : _clearCache,
                  child: Text(_clearingCache ? '清理中…' : '清理缓存'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _switchRow({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: appleSecondaryLabelColor(context),
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
