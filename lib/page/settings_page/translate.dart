import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/external_dictionary.dart';
import 'package:anx_reader/enums/lang_list.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/service/translate/index.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/common/container/filled_container.dart';
import 'package:anx_reader/widgets/common/reader_dropdown.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:anx_reader/widgets/common/reader_sheet.dart';
import 'package:anx_reader/widgets/settings/service_config_form.dart';
import 'package:anx_reader/widgets/settings/settings_section.dart';
import 'package:anx_reader/widgets/settings/settings_tile.dart';
import 'package:anx_reader/widgets/settings/settings_title.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

class TranslateSetting extends StatefulWidget {
  const TranslateSetting({super.key});

  @override
  State<TranslateSetting> createState() => _TranslateSettingState();
}

class _TranslateSettingState extends State<TranslateSetting> {
  Widget autoTranslateSelection() {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      trailing: ui.AnxSwitch(
        compact: true,
        label: L10n.of(context).readingPageAutoTranslateSelection,
        value: Prefs().autoTranslateSelection,
        onChanged: (bool value) => setState(() {
          Prefs().autoTranslateSelection = value;
        }),
      ),
      title: Text(L10n.of(context).readingPageAutoTranslateSelection),
    );
  }

  @override
  Widget build(BuildContext context) {
    return settingsSections(
      sections: [
        SettingsSection(
          title: Text(L10n.of(context).underlineTranslation),
          tiles: [
            CustomSettingsTile(
              child: FilledContainer(
                margin: const EdgeInsets.all(2.0),
                color: Theme.of(context).cardColor,
                radius: 28,
                child: Padding(
                  padding: EdgeInsets.all(8.0),
                  child: Column(
                    children: [
                      TranslationConfig(
                        setState: () => setState(() {}),
                      ),
                      Row(
                        children: [
                          Icon(Icons.info_outline, color: Colors.blue),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              L10n.of(context).underlineTranslationTip,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey[600],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            CustomSettingsTile(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: autoTranslateSelection(),
              ),
            ),
          ],
        ),
        SettingsSection(
          title: Text(L10n.of(context).fullTextTranslation),
          tiles: [
            CustomSettingsTile(
              child: FilledContainer(
                margin: const EdgeInsets.all(2.0),
                color: Theme.of(context).cardColor,
                radius: 28,
                child: Padding(
                  padding: EdgeInsets.all(8.0),
                  child: Column(
                    children: [
                      FullTextTranslationConfig(
                        setState: () => setState(() {}),
                      ),
                      Row(
                        children: [
                          Icon(Icons.info_outline, color: Colors.orange),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              L10n.of(context).fullTextTranslationTip,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey[600],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        SettingsSection(
          title: Text(L10n.of(context).translationServiceConfiguration),
          tiles: [
            for (var service in TranslateService.activeValues)
              CustomSettingsTile(
                child: TranslateSettingItem(service: service),
              ),
          ],
        ),
        SettingsSection(
          title: Text(L10n.of(context).externalDictionary),
          tiles: [
            CustomSettingsTile(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ReaderDropdown<ExternalDictionary>(
                      label: L10n.of(context).externalDictionary,
                      value: Prefs().externalDictionary,
                      options: {
                        for (final dictionary in ExternalDictionary.values)
                          dictionary: dictionary.getLabel(context),
                      },
                      onChanged: (dictionary) {
                        setState(() {
                          Prefs().externalDictionary = dictionary;
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      L10n.of(context).externalDictionaryTip,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class TranslationConfig extends StatelessWidget {
  const TranslationConfig({super.key, required this.setState});

  final VoidCallback setState;

  static const currentServiceTextStyle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.bold,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: () {
                _chooseService(context, fullText: false).then((value) {
                  if (context.mounted && value == true) setState();
                });
              },
              child: Text(
                Prefs().translateService.getLabel(context),
                style: currentServiceTextStyle,
              ),
            ),
            Text(L10n.of(context).settingsTranslateCurrentService),
          ],
        ),
        const Divider(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: TextButton(
                onPressed: () {
                  showTranslationLanguageSheet(context,
                          isFrom: true, fullText: false)
                      .then((value) {
                    if (context.mounted && value == true) setState();
                  });
                },
                child: Text(Prefs().translateFrom.getNative(context)),
              ),
            ),
            const Icon(Icons.arrow_forward_ios),
            Expanded(
              child: TextButton(
                onPressed: () {
                  showTranslationLanguageSheet(context,
                          isFrom: false, fullText: false)
                      .then((value) {
                    if (context.mounted && value == true) setState();
                  });
                },
                child: Text(
                  Prefs().translateTo.getNative(context),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class FullTextTranslationConfig extends StatelessWidget {
  const FullTextTranslationConfig({super.key, required this.setState});

  final VoidCallback setState;

  static const currentServiceTextStyle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.bold,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: () {
                _chooseService(context, fullText: true).then((value) {
                  if (context.mounted && value == true) setState();
                });
              },
              child: Text(
                Prefs().fullTextTranslateService.getLabel(context),
                style: currentServiceTextStyle,
              ),
            ),
            Text(L10n.of(context).settingsTranslateCurrentService),
          ],
        ),
        const Divider(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: TextButton(
                onPressed: () {
                  showTranslationLanguageSheet(context,
                          isFrom: true, fullText: true)
                      .then((value) {
                    if (context.mounted && value == true) setState();
                  });
                },
                child: Text(Prefs().fullTextTranslateFrom.getNative(context)),
              ),
            ),
            const Icon(Icons.arrow_forward_ios),
            Expanded(
              child: TextButton(
                onPressed: () {
                  showTranslationLanguageSheet(context,
                          isFrom: false, fullText: true)
                      .then((value) {
                    if (context.mounted && value == true) setState();
                  });
                },
                child: Text(
                  Prefs().fullTextTranslateTo.getNative(context),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

Future<bool?> _chooseService(BuildContext context, {required bool fullText}) {
  final services = TranslateService.activeValues
      .where((s) => !fullText || !s.isWebView)
      .toList();
  final prefs = Prefs();
  final selected =
      fullText ? prefs.fullTextTranslateService : prefs.translateService;
  return showReaderSheet<bool>(
    context: context,
    sliverBuilder: (context) => SliverList.builder(
      itemCount: services.length,
      itemBuilder: (context, index) {
        final service = services[index];
        return ui.AnxChoiceRow(
          radio: true,
          selected: selected == service,
          label: service.getLabel(context),
          onTap: () {
            if (fullText) {
              prefs.fullTextTranslateService = service;
            } else {
              prefs.translateService = service;
            }
            Navigator.pop(context, true);
          },
        );
      },
    ),
  );
}

Future<bool?> showTranslationLanguageSheet(BuildContext context,
    {required bool isFrom, required bool fullText}) async {
  final filter = ValueNotifier('');
  final prefs = Prefs();
  final selected = fullText
      ? (isFrom ? prefs.fullTextTranslateFrom : prefs.fullTextTranslateTo)
      : (isFrom ? prefs.translateFrom : prefs.translateTo);
  try {
    return await showReaderSheet<bool>(
      context: context,
      initialHeight: .62,
      headerBuilder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: ValueListenableBuilder(
            valueListenable: filter,
            builder: (context, query, _) => ui.AnxSearchField(
                  embedded: true,
                  query: query,
                  hint: L10n.of(context).contextMenuSearch,
                  clearLabel:
                      MaterialLocalizations.of(context).deleteButtonTooltip,
                  onChanged: (v) => filter.value = v,
                )),
      ),
      sliverBuilder: (context) => ValueListenableBuilder(
          valueListenable: filter,
          builder: (context, query, _) {
            final needle = query.trim().toLowerCase();
            final matches = LangListEnum.values
                .where((lang) => '${lang.name} ${lang.getNative(context)}'
                    .toLowerCase()
                    .contains(needle))
                .toList();
            if (matches.isEmpty) {
              return SliverToBoxAdapter(
                  child: ui.AnxStatusView(
                      title: L10n.of(context).componentNoMatch,
                      glyph: ui.AnxGlyph.search));
            }
            return SliverList.builder(
                itemCount: matches.length,
                itemBuilder: (context, index) {
                  final lang = matches[index];
                  final native = lang.getNative(context);
                  final name = lang.name.replaceAllMapped(
                    RegExp(r'(^.|[A-Z])'),
                    (m) => m.start == 0 ? m[0]!.toUpperCase() : ' ${m[0]}',
                  );
                  return ui.AnxChoiceRow(
                    label: native == name ? native : '$native · $name',
                    radio: true,
                    selected: lang == selected,
                    onTap: () {
                      if (fullText) {
                        if (isFrom) {
                          prefs.fullTextTranslateFrom = lang;
                        } else {
                          prefs.fullTextTranslateTo = lang;
                        }
                      } else {
                        if (isFrom) {
                          prefs.translateFrom = lang;
                        } else {
                          prefs.translateTo = lang;
                        }
                      }
                      Navigator.pop(context, true);
                    },
                  );
                });
          }),
    );
  } finally {
    filter.dispose();
  }
}

class TranslateSettingItem extends StatefulWidget {
  const TranslateSettingItem({super.key, required this.service});

  final TranslateService service;

  @override
  State<TranslateSettingItem> createState() => _TranslateSettingItemState();
}

class _TranslateSettingItemState extends State<TranslateSettingItem> {
  bool isExpanded = false;
  static const testText = "Hello, world!";
  static const languageTextStyle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.bold,
  );

  Map<String, dynamic> _currentConfig = {};

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  void _loadConfig() {
    _currentConfig = getTranslateServiceConfig(widget.service);
    setState(() {});
  }

  Widget languageText(String text) {
    return Expanded(
      child: Text(
        text,
        style: languageTextStyle,
        textAlign: TextAlign.center,
      ),
    );
  }

  void _saveConfig() {
    try {
      saveTranslateServiceConfig(widget.service, _currentConfig);
      AnxToast.show(L10n.of(context).commonSaved);
    } catch (e) {
      AnxToast.show(L10n.of(context).commonFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final configItems = getTranslateServiceConfigItems(context, widget.service);

    return Card(
      margin: const EdgeInsets.all(10),
      color: isExpanded
          ? Theme.of(context).colorScheme.secondaryContainer
          : Colors.transparent,
      shadowColor: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.translate_outlined),
            title: Text(widget.service.getLabel(context)),
            onTap: () {
              setState(() {
                isExpanded = !isExpanded;
              });
            },
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.bounceInOut,
            alignment: Alignment.topCenter,
            child: isExpanded
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ServiceConfigForm(
                          configItems: configItems,
                          initialConfig: _currentConfig,
                          onConfigChanged: (newConfig) {
                            _currentConfig = newConfig;
                          },
                        ),
                        const Divider(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () {
                                _saveConfig();
                                showReaderDialog(
                                  context: context,
                                  builder: (context) => ReaderDialog(
                                    title: const Center(
                                      child: Icon(Icons.check_circle),
                                    ),
                                    content: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            languageText(
                                              Prefs()
                                                  .translateFrom
                                                  .getNative(context),
                                            ),
                                            const Icon(Icons.arrow_forward_ios),
                                            languageText(
                                              Prefs()
                                                  .translateTo
                                                  .getNative(context),
                                            ),
                                          ],
                                        ),
                                        const Divider(),
                                        const Text(testText),
                                        const Icon(Icons.arrow_downward),
                                        translateText(testText,
                                            service: widget.service),
                                      ],
                                    ),
                                  ),
                                );
                              },
                              child: Text(L10n.of(context).commonTest),
                            ),
                            TextButton(
                              onPressed: () {
                                _saveConfig();
                                setState(() {
                                  isExpanded = !isExpanded;
                                });
                              },
                              child: Text(L10n.of(context).commonSave),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
