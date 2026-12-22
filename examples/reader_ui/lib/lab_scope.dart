import 'package:flutter/widgets.dart';
import 'l10n/generated/strings.dart';

/// App routes and standalone previews share the package's translations.
class LabScope extends StatelessWidget {
  const LabScope({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => Localizations.override(
    context: context,
    locale: Localizations.localeOf(context).languageCode == 'zh'
        ? const Locale('zh', 'CN')
        : const Locale('en'),
    delegates: const [Strings.delegate],
    child: child,
  );
}
