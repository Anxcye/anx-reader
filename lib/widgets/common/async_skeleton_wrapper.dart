import 'dart:math' as math;

import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Render placeholders directly so loading never builds fake book models,
/// database-backed covers or interactive chart subtrees.
class ReaderSkeleton extends StatelessWidget {
  const ReaderSkeleton({super.key, this.lines = 3}) : assert(lines > 0);
  final int lines;
  @override
  Widget build(BuildContext context) => ReaderComponentTheme.ensure(
        context,
        ui.AnxSkeleton(
          label: L10n.of(context).componentLoading,
          child: LayoutBuilder(builder: (context, c) {
            final count = c.hasBoundedHeight
                ? math.max(1, math.min(lines, ((c.maxHeight + 8) / 19).floor()))
                : lines;
            final width = c.hasBoundedWidth ? c.maxWidth : 72.0;
            return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < count; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    ui.AnxPlaceholder(
                        width: width *
                            (i == count - 1
                                ? .6
                                : i == 0
                                    ? .94
                                    : .83),
                        height: math.min(11, c.maxHeight)),
                  ],
                ]);
          }),
        ),
      );
}

class AsyncSkeletonWrapper<T> extends StatelessWidget {
  const AsyncSkeletonWrapper(
      {super.key,
      required this.asyncValue,
      required this.builder,
      this.skeleton = const ReaderSkeleton(),
      this.errorBuilder});
  final AsyncValue<T> asyncValue;
  final Widget Function(T data) builder;
  final Widget skeleton;
  final Widget Function(Object error, StackTrace? stackTrace)? errorBuilder;
  @override
  Widget build(BuildContext context) => asyncValue.when(
        data: builder,
        loading: () => skeleton,
        error: (error, trace) =>
            errorBuilder?.call(error, trace) ??
            ReaderComponentTheme.ensure(
                context,
                ui.AnxTooltip(
                  message: error.toString(),
                  child: Text(L10n.of(context).commonFailed,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall),
                )),
      );
}

AsyncValue<List<dynamic>> combineAsyncValues(List<AsyncValue> values) {
  // Check if any is loading
  if (values.any((v) => v.isLoading && !v.hasValue)) {
    return const AsyncValue.loading();
  }

  // Check for errors and return the first one found
  for (final value in values) {
    if (value.hasError) {
      return AsyncValue.error(value.error!, value.stackTrace!);
    }
  }

  // All have data, extract values
  final data = values.map((v) => v.requireValue).toList();
  return AsyncValue.data(data);
}
