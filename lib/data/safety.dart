import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config.dart';
import 'local_store.dart';
import 'player.dart' show recentSongsProvider;
import 'providers.dart';
import 'session.dart';

enum ReportKind { user, battle, message }

/// Reasons shown in the report sheet. Keys match the check in schema.sql.
const kReportReasons = <String, String>{
  'spam': 'Spam or ads',
  'harassment': 'Bullying, hate or threats',
  'sexual': 'Sexual content',
  'impersonation': 'Pretending to be someone else',
  'other': 'Something else',
};

/// Sends a report. Returns null when it is filed (or was already filed), or a short reason.
Future<String?> fileReport({
  required ReportKind kind,
  required String targetId,
  required String reason,
  String? note,
  String? evidence,
}) async {
  if (!Config.live) return null; // demo: nothing to send
  final n = note?.trim();
  final e = evidence?.trim();
  try {
    await sb.from('reports').insert({
      'target_kind': kind.name,
      'target_id': targetId,
      'reason': reason,
      if (n != null && n.isNotEmpty) 'note': n.length > 300 ? n.substring(0, 300) : n,
      if (e != null && e.isNotEmpty) 'evidence': e.length > 1000 ? e.substring(0, 1000) : e,
    });
    return null;
  } on PostgrestException catch (x) {
    if (x.code == '23505') return null; // you already reported this one
    if (x.code == '42501') return 'You have sent a lot of reports today. Try again tomorrow.';
    return 'Could not send the report. Try again.';
  } catch (_) {
    return 'Could not send the report. Check your connection.';
  }
}

/// Removes a battle you started, within its first hour. Returns null when it is gone.
Future<String?> removeMyBattle(WidgetRef ref, String id) async {
  if (Config.live) {
    try {
      final gone = await sb.from('battles').delete().eq('id', id).select('id');
      if (gone.isEmpty) return 'You can only remove your own battle in its first hour.';
    } catch (_) {
      return 'Could not remove it. Check your connection.';
    }
  }
  ref.read(battlesProvider.notifier).forget(id);
  return null;
}

/// Removes what this device keeps for the account: chats, friends, pictures, the library copy,
/// streak, and the recently played list (which is not stored per account).
Future<void> forgetOnThisDevice(WidgetRef ref, String uid) async {
  final prefs = ref.read(prefsProvider);
  await LocalStore(prefs, uid).wipeAccount();
  for (final k in const ['player.recent', 'player.resume']) {
    await prefs.remove(k);
  }
  ref.invalidate(recentSongsProvider);
}

/// Deletes the account on the server, wipes this phone's copy of its data, signs out.
/// Returns null on success, or a short reason.
Future<String?> deleteMyAccount(WidgetRef ref) async {
  final uid = sb.auth.currentUser?.id;
  if (uid == null) return 'Sign in first.';
  try {
    await sb.rpc('delete_my_account');
  } catch (_) {
    return 'Could not delete the account. Check your connection and try again.';
  }
  await forgetOnThisDevice(ref, uid);
  try {
    await signOut();
  } catch (_) {
    // The account is gone; a failed sign-out only leaves a dead session behind.
  }
  return null;
}
