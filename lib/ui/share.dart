import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/config.dart';
import 'bits.dart';

/// Copies the invite text. On the web it links to the app you are using.
Future<void> copyInvite(BuildContext context) async {
  final url = Config.appUrl;
  final text = url.isEmpty
      ? 'Join me on VibeSync and vote in album battles.'
      : 'Join me on VibeSync, vote in album battles: $url';
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) toast(context, 'Invite copied');
}
