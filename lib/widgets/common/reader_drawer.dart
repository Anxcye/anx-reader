import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

/// Retains the Scaffold drawer's semantics and edge gestures, using the same
/// bounded material as other modal surfaces. No opaque Material is behind it.
class ReaderDrawer extends StatelessWidget {
  const ReaderDrawer({super.key, this.width, required this.child});
  final double? width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = ui.AnxTheme.of(context);
    final radius = s.corners(26).topLeft;
    return Drawer(
      width: width,
      elevation: 0,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      shape: const RoundedRectangleBorder(),
      child: ui.AnxOverlaySurface(
        radius: BorderRadiusDirectional.only(
          topEnd: radius,
          bottomEnd: radius,
        ).resolve(Directionality.of(context)),
        child: SafeArea(child: child),
      ),
    );
  }
}
