import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/safety.dart';
import '../../data/session.dart';
import '../../ui/bits.dart';

/// "Delete account": says exactly what goes and what stays, and asks for the username
/// so nobody deletes by accident.
Future<void> showDeleteAccount(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (_) => const _DeleteAccount(),
    );

class _DeleteAccount extends ConsumerStatefulWidget {
  const _DeleteAccount();

  @override
  ConsumerState<_DeleteAccount> createState() => _DeleteAccountState();
}

class _DeleteAccountState extends ConsumerState<_DeleteAccount> {
  final _typed = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final problem = await deleteMyAccount(ref);
    if (!mounted) return;
    if (problem != null) {
      setState(() {
        _busy = false;
        _error = problem;
      });
      return;
    }
    nav.pop();
    toastOn(messenger, 'Your account is deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final handle = ref.watch(personProvider).handle;
    final ok = _typed.text.trim().toLowerCase() == handle.toLowerCase();
    OutlineInputBorder border(Color c) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c));
    Widget line(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('·  $t', style: T.body(14, color: C.muted, h: 1.4)),
        );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(S.pad, 10, S.pad, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: C.faint, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 20),
              Text('Delete your account?', style: T.display(26)),
              const SizedBox(height: 12),
              Text('Gone for good:', style: T.body(14, w: FontWeight.w700)),
              const SizedBox(height: 6),
              line('your login, profile, photo and bio'),
              line('your friends, blocks and any messages still waiting on the server'),
              line('your votes, and this phone\'s copy of your chats and streak'),
              const SizedBox(height: 8),
              Text('Stays, without your name:', style: T.body(14, w: FontWeight.w700)),
              const SizedBox(height: 6),
              line('vote totals on battles, and battles you started'),
              line('confirmed coffees, shown as Anonymous'),
              const SizedBox(height: 14),
              Text('Type your username, $handle, to confirm.', style: T.body(14, color: C.ink)),
              const SizedBox(height: 8),
              TextField(
                controller: _typed,
                autocorrect: false,
                enableSuggestions: false,
                cursorColor: C.accent,
                style: T.body(16),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: handle,
                  hintStyle: T.body(16, color: C.faint),
                  filled: true,
                  fillColor: C.bg,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  enabledBorder: border(C.line),
                  focusedBorder: border(C.ember),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: T.body(14, color: C.ember, w: FontWeight.w600)),
              ],
              const SizedBox(height: 16),
              Opacity(
                opacity: ok && !_busy ? 1 : 0.35,
                child: Btn(
                  _busy ? 'Deleting…' : 'Delete my account',
                  expand: true,
                  color: C.ember,
                  onColor: Colors.white,
                  onTap: ok && !_busy ? _delete : null,
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Pressable(
                  dim: true,
                  onTap: () => Navigator.of(context).pop(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                    child: Text('Keep my account', style: T.body(15, w: FontWeight.w700)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
