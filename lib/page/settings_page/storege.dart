import 'dart:io';
import 'dart:math';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/storege_info_model.dart';
import 'package:anx_reader/providers/storage_info.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';

import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/utils/get_path/storage_migration.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/widgets/common/anx_button.dart';
import 'package:anx_reader/widgets/delete_confirm.dart';
import 'package:anx_reader/widgets/settings/md5_management_section.dart';
import 'package:anx_reader/widgets/settings/settings_section.dart';
import 'package:anx_reader/widgets/settings/settings_tile.dart';
import 'package:anx_reader/widgets/settings/settings_title.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class StorageSettings extends ConsumerStatefulWidget {
  const StorageSettings({super.key});

  @override
  ConsumerState<StorageSettings> createState() => _StorageSettingsState();
}

class _StorageSettingsState extends ConsumerState<StorageSettings>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Custom storage location state
  String? _selectedNewPath;
  bool _isMigrating = false;
  String _migrationCurrentItem = '';
  int _migrationProgress = 0;
  int _migrationTotal = 6;
  String? _currentStoragePath;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadCurrentPath();
  }

  Future<void> _loadCurrentPath() async {
    final path = await getAnxDocumentsPath();
    if (mounted) {
      setState(() {
        _currentStoragePath = path;
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _selectNewPath() async {
    final result = await FilePicker.platform.getDirectoryPath();
    if (result == null) return;

    // Check if directory is empty
    final isEmpty = await isDirectoryEmpty(result);
    if (!isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(L10n.of(context).storagePathNotEmpty),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
      return;
    }

    // Check write permission by creating a test file
    try {
      final testFile =
          File('$result${Platform.pathSeparator}.anx_permission_test');
      await testFile.writeAsString('test');
      await testFile.delete();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(L10n.of(context).storagePathNoPermission),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
      return;
    }

    setState(() {
      _selectedNewPath = result;
    });
  }

  Future<void> _startMigration() async {
    if (_selectedNewPath == null || _currentStoragePath == null) return;

    setState(() {
      _isMigrating = true;
      _migrationProgress = 0;
      _migrationCurrentItem = '';
    });

    final success = await performStorageMigration(
      sourcePath: _currentStoragePath!,
      destinationPath: _selectedNewPath!,
      onProgress: (currentItem, progress, total) {
        if (mounted) {
          setState(() {
            _migrationCurrentItem = currentItem;
            _migrationProgress = progress;
            _migrationTotal = total;
          });
        }
      },
    );

    if (mounted) {
      setState(() {
        _isMigrating = false;
      });

      if (success) {
        Prefs().customStoragePath = _selectedNewPath;
        setState(() {
          _currentStoragePath = _selectedNewPath;
          _selectedNewPath = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(L10n.of(context).storageMigrationSuccess),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(L10n.of(context).storageMigrationFailed),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }

  Future<void> _resetToDefaultPath() async {
    final defaultPath = await getDefaultStoragePath();
    if (_currentStoragePath == defaultPath) return;

    setState(() {
      _selectedNewPath = defaultPath;
    });
  }

  @override
  Widget build(BuildContext context) {
    final storageInfoAsync = ref.watch(storageInfoProvider);
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = tokens.isEInk;
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');

    Widget fileSizeTriling(String? size) {
      if (storageInfoAsync.hasError) {
        return const Text('--');
      }
      if (size == null) {
        return isEInk
            ? const Text('…', style: TextStyle(color: Colors.black))
            : const CircularProgressIndicator.adaptive();
      }
      return Text(
        size,
        style: Theme.of(context).textTheme.bodyMedium,
      );
    }

    Widget cacheSizeTriling(String? size) {
      if (storageInfoAsync.hasError) {
        return const Text('--');
      }
      if (size == null) {
        return isEInk
            ? const Text('…', style: TextStyle(color: Colors.black))
            : const CircularProgressIndicator.adaptive();
      }
      return ElevatedButton(
        onPressed: () async {
          await ref.read(storageInfoProvider.notifier).clearCache();
          ref.invalidate(storageInfoProvider);
        },
        child: Text('${L10n.of(context).storageClearCache} $size'),
      );
    }

    final storageInfo = storageInfoAsync.whenOrNull(data: (value) => value);
    final loadingIndicator = isEInk
        ? const Center(child: Text('…', style: TextStyle(color: Colors.black)))
        : const Center(child: CircularProgressIndicator.adaptive());

    return settingsSections(sections: [
      SettingsSection(
        title: Text(L10n.of(context).storageInfo),
        tiles: [
          CustomSettingsTile(
            child: Column(
              children: [
                _StorageDistributionBar(
                  key: const ValueKey('storage-distribution-bar'),
                  storageInfoAsync: storageInfoAsync,
                  onRetry: () => ref.invalidate(storageInfoProvider),
                  tokens: tokens,
                  isZh: isZh,
                ),
                ListTile(
                  title: Text(L10n.of(context).storageTotalSize),
                  trailing: fileSizeTriling(storageInfo?.totalSizeStr),
                ),
                ListTile(
                  title: Text(L10n.of(context).storageDatabaseFile),
                  trailing: fileSizeTriling(storageInfo?.databaseSizeStr),
                ),
                ListTile(
                  title: Text(L10n.of(context).storageLogFile),
                  trailing: fileSizeTriling(storageInfo?.logSizeStr),
                ),
                ListTile(
                  title: Text(L10n.of(context).storageCacheFile),
                  trailing: cacheSizeTriling(storageInfo?.cacheSizeStr),
                ),
                Padding(
                  key: const ValueKey('storage-cache-safety-tip'),
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      isZh
                          ? '仅清理临时缓存，绝不删除已导入书籍、笔记与生词本。'
                          : 'Clears temporary cache only — books, notes, and vocabulary are never deleted.',
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                ),
                Column(
                  children: [
                    ListTile(
                      title: Text(L10n.of(context).storageDataFile),
                      trailing: fileSizeTriling(storageInfo?.dataFilesSizeStr),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 20.0),
                      child: Column(
                        children: [
                          ListTile(
                            title: Text(L10n.of(context).storageBookFile),
                            trailing: fileSizeTriling(storageInfo?.booksSizeStr),
                          ),
                          ListTile(
                            title: Text(L10n.of(context).storageCoverFile),
                            trailing:
                                fileSizeTriling(storageInfo?.coverSizeStr),
                          ),
                          ListTile(
                            title: Text(L10n.of(context).storageFontFile),
                            trailing: fileSizeTriling(storageInfo?.fontSizeStr),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),

      // Custom storage location (Windows only)
      if (AnxPlatform.isWindows)
        SettingsSection(
          title: Text(L10n.of(context).storageCustomLocation),
          tiles: [
            CustomSettingsTile(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Current storage path
                  ListTile(
                    title: Text(L10n.of(context).storageCurrentPath),
                    subtitle: Text(
                      _currentStoragePath ?? '...',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  // Selected new path (if any)
                  if (_selectedNewPath != null) ...[
                    ListTile(
                      title: Text(L10n.of(context).storageNewPath),
                      subtitle: Text(
                        _selectedNewPath!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.primary,
                            ),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          setState(() {
                            _selectedNewPath = null;
                          });
                        },
                      ),
                    ),
                  ],
                  // Action buttons
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        if (_selectedNewPath == null)
                          Expanded(
                            child: AnxButton(
                              onPressed: _selectNewPath,
                              child: Text(L10n.of(context).storageSelectPath),
                            ),
                          )
                        else
                          Expanded(
                            child: AnxButton(
                              onPressed: _isMigrating ? null : _startMigration,
                              isLoading: _isMigrating,
                              child: Text(L10n.of(context).storageMigrateData),
                            ),
                          ),
                        const SizedBox(width: 8),
                        if (Prefs().customStoragePath != null &&
                            _selectedNewPath == null)
                          AnxButton.outlined(
                            onPressed:
                                _isMigrating ? null : _resetToDefaultPath,
                            child: Text(L10n.of(context).storageResetPath),
                          ),
                      ],
                    ),
                  ),
                  // Migration progress
                  if (_isMigrating) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Column(
                        children: [
                          LinearProgressIndicator(
                            value: _migrationTotal > 0
                                ? _migrationProgress / _migrationTotal
                                : null,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _migrationCurrentItem.isNotEmpty
                                ? '${L10n.of(context).migrationCurrentItem}: $_migrationCurrentItem'
                                : L10n.of(context).migrationPreparing,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Text(
                            '$_migrationProgress / $_migrationTotal',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),

      const Md5ManagementSection(),

      // Tab view for data files details
      SettingsSection(
          title: Text(L10n.of(context).storageDataFileDetails),
          tiles: [
            CustomSettingsTile(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    TabBar(
                      controller: _tabController,
                      tabs: [
                        Tab(
                            text: L10n.of(context).storageBookFile,
                            icon: const Icon(Icons.book)),
                        Tab(
                            text: L10n.of(context).storageCoverFile,
                            icon: const Icon(Icons.image)),
                        Tab(
                            text: L10n.of(context).storageFontFile,
                            icon: const Icon(Icons.font_download)),
                      ],
                    ),
                    SizedBox(
                      height: MediaQuery.of(context).size.height -
                          MediaQuery.of(context).padding.top -
                          MediaQuery.of(context).padding.bottom -
                          kToolbarHeight -
                          140,
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          // Books tab
                          storageInfoAsync.when(
                            data: (_) => DataFilesDetailTab(
                              title: L10n.of(context).storageBookFile,
                              icon: Icons.book,
                              listFiles: ref
                                  .read(storageInfoProvider.notifier)
                                  .listBookFiles(),
                              showDelete: false,
                              ref: ref,
                            ),
                            loading: () => loadingIndicator,
                            error: (_, __) => Center(
                                child: Text(L10n.of(context).commonError)),
                          ),
                          // Covers tab
                          storageInfoAsync.when(
                            data: (_) => DataFilesDetailTab(
                              title: L10n.of(context).storageCoverFile,
                              icon: Icons.image,
                              listFiles: ref
                                  .read(storageInfoProvider.notifier)
                                  .listCoverFiles(),
                              showDelete: false,
                              ref: ref,
                            ),
                            loading: () => loadingIndicator,
                            error: (_, __) => Center(
                                child: Text(L10n.of(context).commonError)),
                          ),
                          // Fonts tab
                          storageInfoAsync.when(
                            data: (_) => DataFilesDetailTab(
                              title: L10n.of(context).storageFontFile,
                              icon: Icons.font_download,
                              listFiles: ref
                                  .read(storageInfoProvider.notifier)
                                  .listFontFiles(),
                              showDelete: true,
                              ref: ref,
                            ),
                            loading: () => loadingIndicator,
                            error: (_, __) => Center(
                                child: Text(L10n.of(context).commonError)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ])
    ]);
  }
}

// Tab content for data files details
class DataFilesDetailTab extends StatelessWidget {
  final String title;
  final IconData icon;
  final Future<List<File>> listFiles;
  final bool showDelete;
  final WidgetRef ref;

  const DataFilesDetailTab({
    super.key,
    required this.title,
    required this.icon,
    required this.listFiles,
    this.showDelete = false,
    required this.ref,
  });

  @override
  Widget build(BuildContext context) {
    String formatSize(int bytes) {
      if (bytes <= 0) return '0 B';

      const suffixes = ['B', 'KB', 'MB', 'GB', 'TB'];
      var i = (log(bytes) / log(1024)).floor();
      return '${(bytes / pow(1024, i)).toStringAsFixed(2)} ${suffixes[i]}';
    }

    Widget fileSizeWidget(File file) {
      return FutureBuilder<int>(
        future: file.length(),
        builder: (context, snapshot) {
          return Text(formatSize(snapshot.data ?? 0));
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: FutureBuilder<List<File>>(
            future: listFiles,
            builder: (context, snapshot) {
              if (snapshot.hasData) {
                final files = snapshot.data!;
                files.sort((a, b) => b.lengthSync().compareTo(a.lengthSync()));
                return ListView.builder(
                  itemCount: files.length,
                  itemBuilder: (context, index) {
                    final file = files[index];
                    return ListTile(
                      title: Text(file.path.split(Platform.pathSeparator).last),
                      subtitle: showDelete ? fileSizeWidget(file) : null,
                      trailing: showDelete
                          ? file.path.endsWith('SourceHanSerifSC-Regular.otf')
                              ? null
                              : DeleteConfirm(
                                  delete: () {
                                    snapshot.data!.remove(file);
                                    ref
                                        .read(storageInfoProvider.notifier)
                                        .deleteFile(file);
                                  },
                                  deleteIcon: const Icon(Icons.delete),
                                  confirmIcon: const Icon(Icons.check),
                                )
                          : fileSizeWidget(file),
                    );
                  },
                );
              }
              if (snapshot.hasError) {
                return Center(child: Text(L10n.of(context).commonFailed));
              }
              return Prefs().eInkMode
                  ? const Center(
                      child: Text('…', style: TextStyle(color: Colors.black)),
                    )
                  : const Center(child: CircularProgressIndicator.adaptive());
            },
          ),
        ),
      ],
    );
  }
}

class _StorageDistributionBar extends StatelessWidget {
  const _StorageDistributionBar({
    super.key,
    required this.storageInfoAsync,
    required this.onRetry,
    required this.tokens,
    required this.isZh,
  });

  final AsyncValue<StorageInfoModel> storageInfoAsync;
  final VoidCallback onRetry;
  final AnxEditorialTokens tokens;
  final bool isZh;

  @override
  Widget build(BuildContext context) {
    final isEInk = tokens.isEInk;
    return storageInfoAsync.when(
      loading: () => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(
          isZh ? '正在统计存储占用…' : 'Calculating storage usage…',
          style: TextStyle(
            fontSize: 12.5,
            color: isEInk ? Colors.black : tokens.textSecondary,
          ),
        ),
      ),
      error: (_, __) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Row(
          key: const ValueKey('storage-distribution-error'),
          children: [
            Expanded(
              child: Text(
                isZh ? '存储统计读取失败' : 'Failed to load storage info',
                style: TextStyle(
                  fontSize: 12.5,
                  color: isEInk ? Colors.black : tokens.accentPrimary,
                ),
              ),
            ),
            TextButton(
              onPressed: onRetry,
              child: Text(isZh ? '重试' : 'Retry'),
            ),
          ],
        ),
      ),
      data: (model) {
        final segments = <(String, int, Color)>[
          (
            L10n.of(context).storageBookFile,
            model.booksSize,
            isEInk ? Colors.black : tokens.accentPrimary,
          ),
          (
            L10n.of(context).storageFontFile,
            model.fontSize,
            isEInk ? Colors.white : tokens.accentWarm,
          ),
          (
            L10n.of(context).storageCoverFile,
            model.coverSize,
            isEInk ? Colors.white : tokens.statusSuccess,
          ),
          (
            L10n.of(context).storageDatabaseFile,
            model.databaseSize,
            isEInk ? Colors.white : tokens.statusWarning,
          ),
          (
            isZh ? '缓存与日志' : 'Cache & Logs',
            model.cacheSize + model.logSize,
            isEInk ? Colors.white : tokens.textSecondary,
          ),
        ];
        final total = segments.fold<int>(0, (sum, s) => sum + s.$2);
        final active = segments.where((s) => s.$2 > 0).toList(growable: false);

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(isEInk ? 0 : 999),
                child: Container(
                  height: 10,
                  decoration: BoxDecoration(
                    color: isEInk ? Colors.white : tokens.bgSubtle,
                    border: isEInk
                        ? Border.all(color: Colors.black, width: 1.2)
                        : null,
                  ),
                  child: total <= 0
                      ? const SizedBox.expand()
                      : Row(
                          children: [
                            for (var i = 0; i < active.length; i++)
                              Expanded(
                                flex: max(1, (active[i].$2 * 1000) ~/ total),
                                child: DecoratedBox(
                                  position: DecorationPosition.foreground,
                                  decoration: BoxDecoration(
                                    border: isEInk && i > 0
                                        ? const Border(
                                            left: BorderSide(
                                              color: Colors.black,
                                              width: 1.2,
                                            ),
                                          )
                                        : null,
                                  ),
                                  child: ColoredBox(
                                    color: active[i].$3,
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  for (final seg in segments)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: seg.$3,
                            border: isEInk
                                ? Border.all(color: Colors.black, width: 0.8)
                                : null,
                            borderRadius: BorderRadius.circular(isEInk ? 0 : 2),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${seg.$1} ${model.formatSize(seg.$2)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isEInk ? Colors.black : tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
