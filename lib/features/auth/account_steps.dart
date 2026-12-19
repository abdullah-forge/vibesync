import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import '../../data/local_store.dart';
import '../../data/providers.dart';
import '../../data/session.dart';
import '../../ui/bits.dart';
import '../../ui/city_picker.dart';
import 'auth_screen.dart';
import 'password_rules.dart';

/// Opened by the link in a "reset your password" email: type a new one twice.
class SetPasswordScreen extends ConsumerStatefulWidget {
  const SetPasswordScreen({super.key});

  @override
  ConsumerState<SetPasswordScreen> createState() => _SetPasswordScreenState();
}

class _SetPasswordScreenState extends ConsumerState<SetPasswordScreen> {
  final _password = TextEditingController();
  final _again = TextEditingController();
  bool _visible = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final email = sb.auth.currentUser?.email ?? '';
    final problem = passwordProblem(_password.text, email: email) ??
        (_password.text != _again.text ? 'The two passwords are not the same.' : null);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await sb.auth.updateUser(UserAttributes(password: _password.text));
      ref.read(recoveringProvider.notifier).set(false);
      if (mounted) toast(context, 'New password saved');
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      setState(() => _error = m.contains('different from the old')
          ? 'Pick a password you have not used here before.'
          : (m.contains('session') ? 'This link has expired. Ask for a new one from the sign-in screen.' : e.message));
    } catch (_) {
      setState(() => _error = 'Could not reach the server. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              children: [
                Logo(size: 20),
                const SizedBox(height: 40),
                Text('Set a new password', style: T.display(34)),
                const SizedBox(height: 10),
                Text('At least $kMinPassword characters. Not one you use anywhere else.',
                    style: T.body(15, color: C.muted)),
                const SizedBox(height: 22),
                AutofillGroup(
                  child: Column(children: [
                    PasswordField(
                      controller: _password,
                      hint: 'New password',
                      visible: _visible,
                      onToggle: () => setState(() => _visible = !_visible),
                      autofill: const [AutofillHints.newPassword],
                    ),
                    const SizedBox(height: 10),
                    PasswordField(
                      controller: _again,
                      hint: 'The same again',
                      visible: _visible,
                      onToggle: () => setState(() => _visible = !_visible),
                      autofill: const [AutofillHints.newPassword],
                      onSubmit: _save,
                    ),
                  ]),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Text(_error!, style: T.body(14, color: C.ember, w: FontWeight.w600)),
                ],
                const SizedBox(height: 18),
                Opacity(
                  opacity: _busy ? 0.6 : 1,
                  child: Btn(_busy ? 'One moment' : 'Save password', expand: true, onTap: _busy ? null : _save),
                ),
                const SizedBox(height: 10),
                Center(
                  child: Pressable(
                    dim: true,
                    onTap: () async {
                      ref.read(recoveringProvider.notifier).set(false);
                      await signOut();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text('Cancel', style: T.body(14, color: C.muted, w: FontWeight.w600)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// After signing in with Google: pick the username friends search for, and your city.
/// Google gives neither. Asked once; the username is made up until then.
class FinishSetupScreen extends ConsumerStatefulWidget {
  const FinishSetupScreen({super.key});

  @override
  ConsumerState<FinishSetupScreen> createState() => _FinishSetupScreenState();
}

class _FinishSetupScreenState extends ConsumerState<FinishSetupScreen> {
  final _username = TextEditingController();
  String? _city;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _username.text = ref.read(myUsernameProvider) ?? '';
    final c = ref.read(myCityProvider);
    _city = c == null || c == 'Other' ? null : c;
  }

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final u = _username.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9_.]{3,20}$').hasMatch(u)) {
      setState(() => _error = 'Username: 3 to 20 letters, numbers, dots or underscores.');
      return;
    }
    if (_city == null) {
      setState(() => _error = 'Pick your city. Your votes count for it.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ok = await sb.rpc('claim_username', params: {'u': u});
      if (ok != true) {
        setState(() => _error = 'That username is taken. Try another one.');
        return;
      }
      if (_city != ref.read(myCityProvider)) {
        final problem = await ref.read(myCityProvider.notifier).change(_city!);
        if (problem != null) {
          setState(() => _error = problem);
          return;
        }
      }
      final uid = sb.auth.currentUser?.id;
      if (uid != null) await ref.read(prefsProvider).setBool('setup.done.$uid', true);
      ref.invalidate(myUsernameProvider);
      ref.invalidate(needsSetupProvider);
    } catch (_) {
      setState(() => _error = 'Could not reach the server. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = ref.watch(personProvider).name;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
            children: [
              Logo(size: 20),
              const SizedBox(height: 40),
              Text('Hi $name', style: T.display(34)),
              const SizedBox(height: 10),
              Text('Two things before you vote: the name friends search for, and the city your votes count for.',
                  style: T.body(15, color: C.muted)),
              const SizedBox(height: 22),
              TextField(
                controller: _username,
                autocorrect: false,
                maxLength: 20,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_.]'))],
                cursorColor: C.accent,
                style: T.body(16),
                decoration: authDecoration('Username').copyWith(counterText: '', prefixText: '@'),
              ),
              const SizedBox(height: 10),
              CityField(
                city: _city,
                onTap: () async {
                  final picked = await pickCity(context, current: _city);
                  if (picked != null) setState(() => _city = picked);
                },
              ),
              const SizedBox(height: 8),
              Text('You can change your city once a month. The username stays.', style: T.body(12, color: C.faint)),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(_error!, style: T.body(14, color: C.ember, w: FontWeight.w600)),
              ],
              const SizedBox(height: 18),
              Opacity(
                opacity: _busy ? 0.6 : 1,
                child: Btn(_busy ? 'One moment' : 'Start voting', expand: true, onTap: _busy ? null : _save),
              ),
              const SizedBox(height: 10),
              Center(
                child: Pressable(
                  dim: true,
                  onTap: signOut,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text('Use another account', style: T.body(14, color: C.muted, w: FontWeight.w600)),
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
