import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'i18n.dart';

/// Opens the dialer, messages, mail or a web page. When the phone cannot, it
/// shows [shown] (the number or address) so the person can still use it: an
/// emergency button must never do nothing.
///
/// Deliberately does not ask `canLaunchUrl` first. Since Android 11 that says
/// "no" for `tel:` even though the dialer opens fine.
Future<void> openOutside(BuildContext context, Uri uri, {required String shown}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    // Told below.
  }
  if (opened) return;
  if (context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(uri.isScheme('tel') ? coreTrx('Call this number', 'ይህን ቁጥር ይደውሉ') : coreTrx('Use this', 'ይህን ይጠቀሙ')),
        content: SelectableText(shown, style: Theme.of(d).textTheme.headlineMedium),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: Text(coreTrx('Done', 'ጨርሻለሁ')))],
      ),
    );
  } else {
    messenger?.showSnackBar(SnackBar(content: Text(shown)));
  }
}

/// Calls [number], or shows it when this phone cannot call.
Future<void> callNumber(BuildContext context, String number) =>
    openOutside(context, Uri(scheme: 'tel', path: number.replaceAll(RegExp(r'[^0-9+*#]'), '')), shown: number);
