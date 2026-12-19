import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_store.dart';
import 'theme.dart';

/// Light or dark: 'system' follows the phone, 'light' and 'dark' pin it.
const appearanceKey = 'appearance';

bool wantsDark(String mode) =>
    mode == 'dark' ||
    (mode == 'system' && WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark);

/// Switches the colour tokens to [mode] and redraws every widget so nothing keeps the old ground.
void applyAppearance(String mode) {
  final dark = wantsDark(mode);
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    statusBarBrightness: dark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: dark ? Colors.black : Colors.white,
    systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
  ));
  if (dark == C.dark) return;
  C.dark = dark;
  // Colours are read at build time, so a full rebuild repaints the app in the new mode
  // without losing any screen state.
  void visit(Element e) {
    e.markNeedsBuild();
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
}

final appearanceProvider = NotifierProvider<AppearanceNotifier, String>(AppearanceNotifier.new);

class AppearanceNotifier extends Notifier<String> {
  @override
  String build() => ref.read(prefsProvider).getString(appearanceKey) ?? 'system';

  void set(String mode) {
    ref.read(prefsProvider).setString(appearanceKey, mode);
    state = mode;
    applyAppearance(mode);
  }
}
