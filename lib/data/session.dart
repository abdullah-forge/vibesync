import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config.dart';
import 'local_store.dart';
import 'mock.dart';
import 'my_profile.dart';
import 'models.dart';

/// Only call this when [Config.live] is true.
SupabaseClient get sb => Supabase.instance.client;

/// The free plan allows 200 live connections at once. On a phone, supabase_flutter already
/// closes the socket when the app goes to the background. A browser tab never reaches that
/// state, so a forgotten tab would hold a connection forever: close it after two minutes
/// hidden. When the tab shows again, supabase_flutter reconnects and rejoins the channels,
/// and the lists reload on resume to catch what they missed.
void closeRealtimeWhenHidden() {
  if (!kIsWeb) return;
  Timer? wait;
  AppLifecycleListener(
    onHide: () {
      wait?.cancel();
      wait = Timer(const Duration(minutes: 2), () => sb.realtime.disconnect());
    },
    onShow: () => wait?.cancel(),
  );
}

/// The signed-in session, or null. Always null in demo mode.
final sessionProvider = NotifierProvider<SessionNotifier, Session?>(SessionNotifier.new);

class SessionNotifier extends Notifier<Session?> {
  @override
  Session? build() {
    if (!Config.live) return null;
    final sub = sb.auth.onAuthStateChange.listen((event) {
      // The link in a "reset your password" email signs you in to set a new one.
      if (event.event == AuthChangeEvent.passwordRecovery) ref.read(recoveringProvider.notifier).set(true);
      if (event.event == AuthChangeEvent.signedOut) ref.read(recoveringProvider.notifier).set(false);
      state = event.session;
    });
    ref.onDispose(sub.cancel);
    return sb.auth.currentSession;
  }
}

/// True after a password reset link opened the app, until a new password is saved.
final recoveringProvider = NotifierProvider<RecoveringNotifier, bool>(RecoveringNotifier.new);

class RecoveringNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool on) => state = on;
}

/// Where sign-in links (Google, email confirmation, password reset) bring people back to:
/// the web page itself, or the Android app through its own link (AndroidManifest.xml).
String? get authRedirect => kIsWeb ? (Config.appUrl.isEmpty ? null : Config.appUrl) : 'com.vibesync.vibesync://login-callback';

/// Whether the signed-in person still has to pick a username and city: true for a Google
/// sign-in until they have, because Google gives neither. Remembered on the phone once done.
final needsSetupProvider = FutureProvider<bool>((ref) async {
  final uid = ref.watch(sessionProvider.select((s) => s?.user.id));
  if (uid == null) return false;
  final prefs = ref.read(prefsProvider);
  if (prefs.getBool('setup.done.$uid') ?? false) return false;
  try {
    final row = await sb.from('profiles').select('username_picked').eq('id', uid).single();
    final done = row['username_picked'] == true;
    if (done) await prefs.setBool('setup.done.$uid', true);
    return !done;
  } catch (_) {
    return false; // offline: let them in; the next start asks again
  }
});

/// Your username (what friends search for). Starts from sign-up, then the profile row has the final say.
final myUsernameProvider = NotifierProvider<UsernameNotifier, String?>(UsernameNotifier.new);

class UsernameNotifier extends Notifier<String?> {
  @override
  String? build() {
    if (!Config.live) return me.handle;
    final uid = ref.watch(sessionProvider.select((s) => s?.user.id));
    if (uid == null) return null;
    Future.microtask(() => _load(uid));
    return sb.auth.currentUser?.userMetadata?['username'] as String?;
  }

  Future<void> _load(String uid) async {
    try {
      final row = await sb.from('profiles').select('username').eq('id', uid).single();
      state = row['username'] as String?;
    } catch (_) {
      // Keep what sign-up gave us.
    }
  }
}

/// Who "me" is: the signed-in user, or the sample user in demo mode. A name you edited wins.
final personProvider = Provider<Person>((ref) {
  final edited = ref.watch(myProfileProvider.select((m) => m.name))?.trim();
  final hasEdit = edited != null && edited.isNotEmpty;
  if (!Config.live) return hasEdit ? Person(me.id, edited, me.handle, me.persona, me.tone) : me;
  final user = ref.watch(sessionProvider)?.user;
  final username = ref.watch(myUsernameProvider);
  final name = (user?.userMetadata?['name'] as String?)?.trim();
  final signedUp = (name != null && name.isNotEmpty) ? name : (user?.email?.split('@').first ?? 'You');
  final shown = hasEdit ? edited : signedUp;
  return Person(
    user?.id ?? 'me',
    shown,
    username ?? signedUp.toLowerCase().replaceAll(RegExp(r'\s+'), ''),
    'New listener',
    0,
  );
});

Future<void> signOut() => sb.auth.signOut();
