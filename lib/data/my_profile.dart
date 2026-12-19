import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import 'local_store.dart';
import 'session.dart';

/// The parts of your own profile you can edit. A null [name] means "the one from sign-up".
@immutable
class MyProfile {
  const MyProfile({this.name, this.bio, this.avatar, this.supporter = false});
  final String? name, bio;

  /// Set by the server once a coffee you bought (and agreed to be named for) is confirmed.
  final bool supporter;

  /// A small JPEG as base64, or null for the lettered circle.
  final String? avatar;

  factory MyProfile.fromJson(Map<String, dynamic> j) => MyProfile(
        name: j['name'] as String?,
        bio: j['bio'] as String?,
        avatar: j['avatar'] as String?,
        supporter: j['supporter'] == true,
      );

  Map<String, dynamic> toJson() => {'name': name, 'bio': bio, 'avatar': avatar, 'supporter': supporter};
}

/// Largest picture the server accepts, in base64 characters. Keep in step with schema.sql.
const kMaxAvatarChars = 40000;
const kMaxBioChars = 80;
const kMaxNameChars = 40;

final myProfileProvider = NotifierProvider<MyProfileNotifier, MyProfile>(MyProfileNotifier.new);

class MyProfileNotifier extends Notifier<MyProfile> {
  String _key = 'myprofile.demo';

  @override
  MyProfile build() {
    final uid = Config.live ? ref.watch(sessionProvider.select((s) => s?.user.id)) : null;
    _key = 'myprofile.${uid ?? 'demo'}';
    final raw = ref.watch(prefsProvider).getString(_key);
    MyProfile cached = const MyProfile();
    if (raw != null) {
      try {
        cached = MyProfile.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
      } catch (_) {
        // A damaged copy is replaced by the server's.
      }
    }
    if (uid != null) Future.microtask(() => _load(uid));
    return cached;
  }

  Future<void> _load(String uid) async {
    try {
      final row = await sb.from('profiles').select('name, bio, avatar, supporter').eq('id', uid).single();
      state = MyProfile(
        name: row['name'] as String?,
        bio: row['bio'] as String?,
        avatar: row['avatar'] as String?,
        supporter: row['supporter'] == true,
      );
      await _remember();
    } catch (_) {
      // Keep the copy from the phone.
    }
  }

  Future<void> _remember() => ref.read(prefsProvider).setString(_key, jsonEncode(state.toJson()));

  /// Saves all three together. Throws if the server refuses, so the sheet can say so.
  Future<void> save({required String name, required String bio, required String? avatar}) async {
    final cleanName = name.trim();
    final cleanBio = bio.trim();
    if (Config.live) {
      final uid = sb.auth.currentUser?.id;
      if (uid == null) throw StateError('Not signed in');
      await sb.from('profiles').update({
        'name': cleanName,
        'bio': cleanBio.isEmpty ? null : cleanBio,
        'avatar': avatar,
      }).eq('id', uid);
    }
    state = MyProfile(
      name: cleanName,
      bio: cleanBio.isEmpty ? null : cleanBio,
      avatar: avatar,
      supporter: state.supporter,
    );
    await _remember();
  }
}
