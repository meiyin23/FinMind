import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'paywall_screen.dart';

enum PaywallTrigger {
  scanLimit,
  forecastLimit,
  groupLimit,
  groupScanLimit,
  general,
}

Future<void> showPaywall(
  BuildContext context, {
  required PaywallTrigger trigger,
}) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => PaywallScreen(trigger: trigger)));
}

/// Explains why a free-tier limit was hit and lets the user choose whether
/// to see the paywall, rather than being dropped straight into it.
Future<void> showLimitReachedDialog(
  BuildContext context, {
  required PaywallTrigger trigger,
  required String message,
}) async {
  final shouldUpgrade = await showCupertinoDialog<bool>(
    context: context,
    builder: (context) => CupertinoAlertDialog(
      title: const Text('Free Plan Limit Reached'),
      content: Text(message),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Not Now'),
        ),
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Upgrade'),
        ),
      ],
    ),
  );
  if (shouldUpgrade == true && context.mounted) {
    await showPaywall(context, trigger: trigger);
  }
}
