import 'package:anx_reader/page/book_player/image_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// A modal surface inside the existing reader route. The live book remains
/// mounted, laid out and painted below it, but cannot receive pointer, focus
/// or accessibility actions until the image is closed.
class ReaderImageOverlayLayer extends StatelessWidget {
  const ReaderImageOverlayLayer({
    super.key,
    required this.child,
    required this.image,
    required this.bookName,
    required this.onClose,
  });

  final Widget child;
  final String? image;
  final String bookName;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final isOpen = image != null;
    return PopScope<Object?>(
      canPop: !isOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && isOpen) onClose();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            excluding: isOpen,
            child: ExcludeFocus(
              excluding: isOpen,
              child: AbsorbPointer(absorbing: isOpen, child: child),
            ),
          ),
          if (isOpen)
            Positioned.fill(
              child: PointerInterceptor(
                key: const ValueKey('reader-image-overlay'),
                child: FocusScope(
                  autofocus: true,
                  onKeyEvent: (_, event) {
                    if (event is KeyDownEvent &&
                        event.logicalKey == LogicalKeyboardKey.escape) {
                      onClose();
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: ImageViewer(
                    image: image!,
                    bookName: bookName,
                    onClose: onClose,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
