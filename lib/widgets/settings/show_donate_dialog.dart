import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

void showDonateDialog(BuildContext context) {
  showReaderDialog(
    context: context,
    builder: (context) => ReaderDialog(
      title: Text(L10n.of(context).appDonate),
      content: Text(L10n.of(context).appDonateTips),
      actions: [
        ReaderDialogAction(
          primary: true,
          onPressed: () {
            launchUrl(
              Uri.parse('https://anxcye.com/home/7'),
              mode: LaunchMode.externalApplication,
            );
          },
          label: L10n.of(context).appDonate,
        ),
      ],
    ),
  );
}
