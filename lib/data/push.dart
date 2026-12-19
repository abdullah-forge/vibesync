import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../core/config.dart';
import 'local_store.dart';
import 'session.dart';

/// Push notifications for new messages and friend requests, through Firebase Cloud Messaging.
/// Opt in, per account: the phone leaves its Firebase address with the server (register_device),
/// and the database asks an Edge Function to ping it. The ping carries no names and no text.

// The token API is marked deprecated in favour of registration by installation id, which is off by
// default on Android and newer; the token path is the one the Edge Function's FCM call expects.
// ignore_for_file: deprecated_member_use

/// Firebase starts only when the build has its config (android/app/google-services.json).
/// Without it this returns null and the whole feature stays out of sight.
Future<FirebaseMessaging?> _messaging() async {
  // Never in a browser: starting Firebase there would load Google's scripts for nothing.
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    return FirebaseMessaging.instance;
  } catch (_) {
    return null;
  }
}

/// Whether this build can send notifications: the Android app, with a Supabase project and
/// Firebase set up. In a browser or without google-services.json the switch is not shown.
final pushAvailableProvider = FutureProvider<bool>((ref) async {
  if (!Config.live) return false;
  return await _messaging() != null;
});

final pushProvider = NotifierProvider<PushNotifier, bool>(PushNotifier.new);

/// True while notifications are on for the signed-in account on this phone.
class PushNotifier extends Notifier<bool> {
  StreamSubscription<String>? _refresh;

  String? get _uid => ref.read(sessionProvider)?.user.id;
  String _key(String uid) => 'push.on.$uid';

  @override
  bool build() {
    ref.onDispose(() => _refresh?.cancel());
    final uid = ref.watch(sessionProvider.select((s) => s?.user.id));
    if (uid == null || !(ref.read(prefsProvider).getBool(_key(uid)) ?? false)) return false;
    // Each start: send the token again in case it changed, and keep listening for a new one.
    Future.microtask(_listen);
    return true;
  }

  Future<void> _listen() async {
    final m = await _messaging();
    if (m == null) return;
    await _send(await m.getToken());
    await _refresh?.cancel();
    _refresh = m.onTokenRefresh.listen(_send);
  }

  Future<void> _send(String? token) async {
    if (token == null) return;
    try {
      await sb.rpc('register_device', params: {'p_token': token});
    } catch (_) {
      // Offline or a hiccup: the next start sends it again.
    }
  }

  /// Switches notifications on. Returns null when it worked, or a short reason to show.
  Future<String?> enable() async {
    final uid = _uid;
    if (uid == null) return 'Sign in first.';
    final m = await _messaging();
    if (m == null) return 'Notifications are not set up in this build.';
    final asked = await m.requestPermission();
    if (asked.authorizationStatus == AuthorizationStatus.denied) {
      return 'Notifications are blocked for VibeSync. Allow them in your phone settings.';
    }
    final token = await m.getToken();
    if (token == null) return 'Could not reach Google to set this up. Try again.';
    try {
      await sb.rpc('register_device', params: {'p_token': token});
    } on PostgrestException catch (e) {
      return e.code == 'P0001' ? e.message : 'Could not switch notifications on. Try again.';
    } catch (_) {
      return 'Could not reach the server. Check your connection and try again.';
    }
    await ref.read(prefsProvider).setBool(_key(uid), true);
    state = true;
    await _listen();
    return null;
  }

  Future<void> disable() async {
    final uid = _uid;
    if (uid != null) await ref.read(prefsProvider).setBool(_key(uid), false);
    state = false;
    await _refresh?.cancel();
    await detach();
  }

  /// This phone stops getting this account's pings. Called when switching off and just before
  /// signing out, while the session can still make the call.
  Future<void> detach() async {
    final m = await _messaging();
    final token = await m?.getToken();
    if (token == null) return;
    try {
      await sb.rpc('unregister_device', params: {'p_token': token});
    } catch (_) {
      // Offline: the server keeps the address, and drops it when it is registered to someone else.
    }
  }
}
