import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/book_sync_status.dart';
import 'package:anx_reader/enums/sync_direction.dart';
import 'package:anx_reader/enums/sync_trigger.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/sync_state_model.dart';
import 'package:anx_reader/providers/sync.dart';
import 'package:anx_reader/providers/sync_status.dart';
import 'package:anx_reader/utils/get_path/databases_path.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/bookshelf/book_sync_status_icon.dart';
import 'package:anx_reader/widgets/common/reader_sheet.dart';
import 'package:anx_reader/widgets/linear_proportion_bar.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart';

Future<void> showSyncStatusBottomSheet(BuildContext context) async {
  final dbPath = await getAnxDataBasesPath();
  if (!context.mounted) return;
  final media = MediaQuery.of(context);
  final availableHeight = media.size.height - media.padding.top;
  // Make both actions visible on a phone and avoid a half-empty tall sheet.
  final targetHeight = 452 + media.padding.bottom;
  await showReaderSheet<void>(
    context: context,
    initialHeight: (targetHeight / availableHeight).clamp(.42, .88),
    builder: (context) => SyncStatusBottomSheet(dbPath: dbPath),
    footerBuilder: (context) => const SyncStatusActions(),
  );
}

class SyncStatusBottomSheet extends ConsumerWidget {
  const SyncStatusBottomSheet({super.key, required this.dbPath});

  final String dbPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncState = ref.watch(syncProvider);
    final theme = Theme.of(context);
    final l10n = L10n.of(context);

    final int localOnlyBooks = ref.watch(syncStatusProvider).whenOrNull(
              data: (data) => data.localOnly.length,
            ) ??
        0;
    final int remoteOnlyBooks = ref.watch(syncStatusProvider).whenOrNull(
              data: (data) => data.remoteOnly.length,
            ) ??
        0;
    final int bothBooks = ref.watch(syncStatusProvider).whenOrNull(
              data: (data) => data.both.length,
            ) ??
        0;
    final int nonExistentBooks = ref.watch(syncStatusProvider).whenOrNull(
              data: (data) => data.nonExistent.length,
            ) ??
        0;
    File localDb = File(join((dbPath), 'app_database.db'));
    final DateTime localUpdateTime = localDb.lastModifiedSync();

    final DateTime? lastUploadTime = Prefs().lastUploadBookDate;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSyncingIndicator(syncState, theme, l10n),
        const SizedBox(height: 10),
        _buildUpdateTimeInfo(localUpdateTime, lastUploadTime, theme, l10n),
        const SizedBox(height: 30),
        _buildBookDistributionChart(localOnlyBooks, remoteOnlyBooks, bothBooks,
            nonExistentBooks, theme),
        _buildBookStats(localOnlyBooks, remoteOnlyBooks, bothBooks,
            nonExistentBooks, theme, l10n),
        const SizedBox(height: 10),
        _buildNonExistentTip(theme, l10n),
      ],
    );
  }

  Widget _buildNonExistentTip(ThemeData theme, L10n l10n) {
    return Row(
      children: [
        const ui.AnxLineIcon(ui.AnxGlyph.info, size: 16),
        Expanded(
          child: Text(
            l10n.bookSyncStatusNonExistentTip,
            style: TextStyle(fontSize: 12),
          ),
        ),
      ],
    );
  }

  Widget _buildSyncingIndicator(
    SyncStateModel syncState,
    ThemeData theme,
    L10n l10n,
  ) {
    String byteToHuman(int byte) {
      if (byte < 1024) {
        return '$byte B';
      } else if (byte < 1024 * 1024) {
        return '${(byte / 1024).toStringAsFixed(2)} KB';
      } else if (byte < 1024 * 1024 * 1024) {
        return '${(byte / 1024 / 1024).toStringAsFixed(2)} MB';
      } else {
        return '${(byte / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
      }
    }

    if (!syncState.isSyncing) {
      return Text(
        l10n.bookSyncStatusNotSyncing,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
        ),
      );
    }

    final syncDirection = syncState.direction == SyncDirection.upload
        ? l10n.bookSyncStatusUploadingTitle
        : l10n.bookSyncStatusDownloadingTitle;
    final uploading = syncState.direction == SyncDirection.upload;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ui.AnxBanner(
        title: syncDirection,
        glyph: uploading ? ui.AnxGlyph.upload : ui.AnxGlyph.download,
        detail:
            '${syncState.fileName}\n${byteToHuman(syncState.count)} / ${byteToHuman(syncState.total)}',
        progress: syncState.total > 0
            ? (syncState.count / syncState.total).clamp(0.0, 1.0)
            : null,
      ),
    );
  }

  Widget _buildUpdateTimeInfo(
    DateTime localTime,
    DateTime? lastUploadTime,
    ThemeData theme,
    L10n l10n,
  ) {
    Widget buildTimeRow(
      String label,
      String time,
      ThemeData theme,
    ) {
      return Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(label, style: theme.textTheme.bodyMedium),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(time,
                textAlign: TextAlign.end, style: theme.textTheme.bodyMedium),
          ),
        ],
      );
    }

    final dateFormatter = DateFormat('yyyy-MM-dd HH:mm:ss');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildTimeRow(l10n.bookSyncStatusLocalUpdateTime,
            dateFormatter.format(localTime), theme),
        const SizedBox(height: 5),
        buildTimeRow(
            l10n.bookSyncStatusLastSyncTime,
            lastUploadTime != null
                ? dateFormatter.format(lastUploadTime)
                : l10n.bookSyncStatusNoSyncYet,
            theme),
      ],
    );
  }

  List<BookSyncStatusEnum> _getBookDistributionStatus(
    bool showUploading,
    bool showChecking,
  ) {
    return [
      BookSyncStatusEnum.localOnly,
      BookSyncStatusEnum.remoteOnly,
      BookSyncStatusEnum.both,
      BookSyncStatusEnum.nonExistent,
      if (showUploading) BookSyncStatusEnum.uploading,
      if (showChecking) BookSyncStatusEnum.checking,
    ];
  }

  List<Color> _getBookDistributionColors() {
    return _getBookDistributionStatus(false, false)
        .map((e) => BookSyncStatusIcon(syncStatus: e).color)
        .toList();
  }

  Widget _buildBookDistributionChart(
    int localOnly,
    int remoteOnly,
    int both,
    int nonExistent,
    ThemeData theme,
  ) {
    final total = localOnly + remoteOnly + both + nonExistent;

    return LinearProportionBar(segments: [
      SegmentData(
        proportion: total > 0 ? localOnly / total : 0,
        color: _getBookDistributionColors()[0],
        showLabel: true,
      ),
      SegmentData(
        proportion: total > 0 ? remoteOnly / total : 0,
        color: _getBookDistributionColors()[1],
        showLabel: true,
      ),
      SegmentData(
        proportion: total > 0 ? both / total : 0,
        color: _getBookDistributionColors()[2],
        showLabel: true,
      ),
      SegmentData(
        proportion: total > 0 ? nonExistent / total : 0,
        color: _getBookDistributionColors()[3],
        showLabel: true,
      ),
    ]);
  }

  Widget _buildBookStats(
    int localOnly,
    int remoteOnly,
    int both,
    int nonExistent,
    ThemeData theme,
    L10n l10n,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        _buildStatRow(
            l10n.bookSyncStatusLocalOnlyBooks,
            l10n.bookSyncStatusBooksCount(localOnly),
            BookSyncStatusEnum.localOnly,
            theme),
        const SizedBox(height: 5),
        _buildStatRow(
            l10n.bookSyncStatusRemoteOnlyBooks,
            l10n.bookSyncStatusBooksCount(remoteOnly),
            BookSyncStatusEnum.remoteOnly,
            theme),
        const SizedBox(height: 5),
        _buildStatRow(
            l10n.bookSyncStatusBothBooks,
            l10n.bookSyncStatusBooksCount(both),
            BookSyncStatusEnum.both,
            theme),
        const SizedBox(height: 5),
        _buildStatRow(
            l10n.bookSyncStatusNonExistentBooks,
            l10n.bookSyncStatusBooksCount(nonExistent),
            BookSyncStatusEnum.nonExistent,
            theme),
      ],
    );
  }

  Widget _buildStatRow(
    String label,
    String value,
    BookSyncStatusEnum syncStatus,
    ThemeData theme,
  ) {
    return Row(
      children: [
        BookSyncStatusIcon(syncStatus: syncStatus),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: Text(label, style: theme.textTheme.bodyMedium),
        ),
        Text(value,
            style: theme.textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.bold)),
      ],
    );
  }
}

class SyncStatusActions extends ConsumerWidget {
  const SyncStatusActions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context);
    final download = OutlinedButton.icon(
      icon: const Icon(Icons.download_for_offline),
      label: Text(l10n.downloadAllBooks, textAlign: TextAlign.center),
      onPressed: () {
        final remoteOnlyIds = ref
                .read(syncStatusProvider)
                .whenData((data) => data.remoteOnly)
                .valueOrNull ??
            [];
        if (remoteOnlyIds.isNotEmpty) {
          ref.read(syncProvider.notifier).downloadMultipleBooks(remoteOnlyIds);
          AnxToast.show('');
        } else {
          AnxToast.show(l10n.allBooksAreDownloaded);
        }
      },
    );
    final sync = FilledButton.icon(
      icon: const ui.AnxLineIcon(ui.AnxGlyph.sync),
      label: Text(l10n.syncNow, textAlign: TextAlign.center),
      onPressed: () {
        if (ref.read(syncProvider).isSyncing) {
          AnxToast.show(l10n.webdavSyncing);
        } else {
          ref
              .read(syncProvider.notifier)
              .syncData(SyncDirection.both, ref, trigger: SyncTrigger.manual);
        }
      },
    );
    double widthFor(String label) {
      final painter = TextPainter(
        text: TextSpan(
            text: label, style: Theme.of(context).textTheme.labelLarge),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width + 80; // Button padding, icon and gap.
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final downloadWidth = widthFor(l10n.downloadAllBooks);
        final syncWidth = widthFor(l10n.syncNow);
        if (constraints.maxWidth < downloadWidth + syncWidth + 12) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [download, const SizedBox(height: 6), sync],
          );
        }
        return Row(children: [
          SizedBox(width: downloadWidth, child: download),
          const SizedBox(width: 12),
          Expanded(child: sync),
        ]);
      },
    );
  }
}
