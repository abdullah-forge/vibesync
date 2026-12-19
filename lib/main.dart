import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/appearance.dart';
import 'core/config.dart';
import 'core/theme.dart';
import 'data/local_store.dart';
import 'data/session.dart' show closeRealtimeWhenHidden;
import 'features/auth/auth_screen.dart';
import 'features/shell/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Config.live) {
    await Supabase.initialize(url: Config.supabaseUrl, publishableKey: Config.supabaseKey);
    closeRealtimeWhenHidden();
  }
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.vibesync.vibesync.music',
    androidNotificationChannelName: 'Music',
    androidNotificationOngoing: true,
    androidNotificationIcon: 'drawable/ic_stat_music',
  );
  final prefs = await SharedPreferences.getInstance();
  applyAppearance(prefs.getString(appearanceKey) ?? 'system');
  runApp(ProviderScope(
    overrides: [prefsProvider.overrideWithValue(prefs)],
    child: const VibeSyncApp(),
  ));
}

class VibeSyncApp extends ConsumerStatefulWidget {
  const VibeSyncApp({super.key});

  @override
  ConsumerState<VibeSyncApp> createState() => _VibeSyncAppState();
}

class _VibeSyncAppState extends ConsumerState<VibeSyncApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The phone switched between light and dark: follow it unless the person pinned a mode.
  @override
  void didChangePlatformBrightness() => applyAppearance(ref.read(appearanceProvider));

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VibeSync',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Config.live ? const AuthGate() : const AppShell(),
    );
  }
}
