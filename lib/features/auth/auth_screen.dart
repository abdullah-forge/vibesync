import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import '../../data/mock.dart';
import '../../data/session.dart';
import '../../ui/bits.dart';
import '../../ui/city_picker.dart';
import '../../ui/cover_art.dart';
import '../../ui/responsive.dart';
import '../shell/app_shell.dart';
import '../you/privacy_screen.dart';
import 'account_steps.dart';
import 'password_rules.dart';

/// Shows the app once there is a session, the sign-in screen until then. A password reset link
/// opens the new-password screen; a Google sign-in first picks a username and city.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget narrow(Widget child) => ColoredBox(
      color: C.bg,
      child: ContentWidth(maxWidth: 520, child: child),
    );
    if (ref.watch(recoveringProvider)) return narrow(const SetPasswordScreen());
    if (ref.watch(sessionProvider) == null) return const AuthScreen();
    return switch (ref.watch(needsSetupProvider)) {
      AsyncData(value: true) => narrow(const FinishSetupScreen()),
      AsyncLoading() => ColoredBox(color: C.bg),
      _ => const AppShell(),
    };
  }
}

enum _Mode { signUp, signIn, forgot, inbox }

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _mode = _Mode.signUp;
  String? _city;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  String? _note;

  /// After an email goes out, the resend button waits this long, as Supabase does.
  int _cooldown = 0;
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _go(_Mode m) => setState(() {
    _mode = m;
    _error = null;
    _note = null;
  });

  void _startCooldown() {
    _tick?.cancel();
    setState(() => _cooldown = 60);
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _cooldown <= 1) {
        t.cancel();
        if (mounted) setState(() => _cooldown = 0);
        return;
      }
      setState(() => _cooldown--);
    });
  }

  bool get _emailOk {
    final e = _email.text.trim();
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e);
  }

  String? _validate() {
    final signUp = _mode == _Mode.signUp;
    if (signUp && _name.text.trim().isEmpty) return 'Add your name so friends know who voted.';
    if (signUp && _city == null) return 'Pick your city. Your votes count for it.';
    if (signUp && !RegExp(r'^[a-z0-9_.]{3,20}$').hasMatch(_username.text.trim().toLowerCase())) {
      return 'Username: 3 to 20 letters, numbers, dots or underscores.';
    }
    if (!_emailOk) return 'That email does not look right.';
    if (_mode == _Mode.forgot) return null;
    if (signUp) {
      return passwordProblem(_password.text, email: _email.text.trim(), username: _username.text.trim());
    }
    if (_password.text.isEmpty) return 'Type your password.';
    return null;
  }

  /// Runs one call to the server with the busy state and plain error messages.
  Future<void> _run(Future<void> Function() call) async {
    final problem = _validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _note = null;
    });
    try {
      await call();
    } on AuthRetryableFetchException {
      _fail('Could not reach the server. Check your connection and try again.');
    } on AuthException catch (e) {
      _fail(_friendly(e));
    } on PostgrestException {
      _fail('Something went wrong on our side. Try again in a minute.');
    } catch (_) {
      _fail('Could not reach the server. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fail(String message) {
    if (mounted) setState(() => _error = message);
  }

  Future<void> _submit() => switch (_mode) {
    _Mode.signUp => _run(_signUp),
    _Mode.signIn => _run(_signIn),
    _Mode.forgot => _run(_sendReset),
    _Mode.inbox => _resend(),
  };

  Future<void> _signUp() async {
    // Ask first: the database would otherwise quietly hand out a different username,
    // and friends would search for the one you thought you had.
    final free = await sb.rpc('username_available', params: {'u': _username.text.trim().toLowerCase()});
    if (free == false) {
      _fail('That username is taken. Try another one.');
      return;
    }
    final res = await sb.auth.signUp(
      email: _email.text.trim(),
      password: _password.text,
      emailRedirectTo: authRedirect,
      data: {'name': _name.text.trim(), 'username': _username.text.trim().toLowerCase(), 'city': _city},
    );
    if (res.session == null && mounted) {
      _go(_Mode.inbox);
      _startCooldown();
    }
  }

  Future<void> _signIn() => sb.auth.signInWithPassword(email: _email.text.trim(), password: _password.text);

  Future<void> _sendReset() async {
    await sb.auth.resetPasswordForEmail(_email.text.trim(), redirectTo: authRedirect);
    _startCooldown();
    // Same words whether or not the account exists, so nobody can test emails here.
    if (mounted) {
      setState(() => _note = 'If ${_email.text.trim()} has an account, a reset link is on its way. Check spam too.');
    }
  }

  Future<void> _resend() async {
    if (_cooldown > 0 || !_emailOk) return;
    setState(() {
      _busy = true;
      _error = null;
      _note = null;
    });
    try {
      await sb.auth.resend(type: OtpType.signup, email: _email.text.trim(), emailRedirectTo: authRedirect);
      _startCooldown();
      if (mounted) setState(() => _note = 'Sent again. It can take a minute; check spam too.');
    } on AuthException catch (e) {
      _fail(_friendly(e));
    } catch (_) {
      _fail('Could not reach the server. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await sb.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: authRedirect,
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
    } on AuthException catch (e) {
      _fail(_friendly(e));
    } catch (_) {
      _fail('Could not open Google sign-in. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Supabase's own wording, made plainer for the common cases.
  String _friendly(AuthException e) {
    final m = e.message.toLowerCase();
    final code = e.code ?? '';
    if (code == 'email_not_confirmed' || m.contains('email not confirmed')) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _go(_Mode.inbox);
      });
      return 'Confirm your email first.';
    }
    if (code == 'invalid_credentials' || m.contains('invalid login')) return 'Wrong email or password.';
    if (code == 'user_already_exists' || m.contains('already registered') || m.contains('already been registered')) {
      return 'That email already has an account. Sign in instead.';
    }
    if (code == 'weak_password' || m.contains('password should')) {
      return 'Pick a stronger password: at least $kMinPassword characters, not a common one.';
    }
    if (code.contains('rate_limit') || m.contains('rate limit') || m.contains('too many')) {
      return 'Too many tries. Wait a minute and try again.';
    }
    if (code == 'provider_disabled' || m.contains('provider is not enabled')) {
      return 'Google sign-in is not switched on yet. Use email for now.';
    }
    return e.message;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            // A laptop gets the brand on the left and the form on the right; a phone, one column.
            final wide = c.maxWidth >= 960 && (_mode == _Mode.signUp || _mode == _Mode.signIn);
            final content = ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              children: switch (_mode) {
                _Mode.inbox => _inbox(),
                _Mode.forgot => _forgot(),
                _ => _form(wide: wide),
              },
            );
            if (!wide) {
              return Center(
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: content),
              );
            }
            return Row(
              children: [
                Expanded(child: _brandPanel()),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: content),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// The left half on a laptop: big covers and the one line the app is about.
  Widget _brandPanel() {
    const covers = ['after-hours', 'currents', 'blonde', 'damn'];
    return LayoutBuilder(
      builder: (context, c) {
        // The covers take whatever height is left after the words, so the panel fits a short
        // laptop window (about 700 px tall once the browser's own bars are gone) as well as a tall one.
        final short = c.maxHeight < 800;
        final pad = short ? 28.0 : 48.0;
        final textHeight = short ? 150.0 : 190.0;
        final room = c.maxHeight - 40 - 2 * pad - 24 - textHeight - 48;
        final grid = room.clamp(160.0, 460.0);
        return Container(
          margin: const EdgeInsets.fromLTRB(24, 20, 0, 20),
          padding: EdgeInsets.all(pad),
          decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Logo(size: 24),
              const Spacer(),
              SizedBox(
                width: grid,
                height: grid,
                child: GridView.count(
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  children: [for (final id in covers) CoverArt(spec: album(id).art, radius: 8)],
                ),
              ),
              SizedBox(height: short ? 24 : 40),
              Text('Pick a side.', style: T.display(short ? 38 : 54)),
              const SizedBox(height: 4),
              Text('Then see who agrees.', style: T.display(short ? 32 : 46, color: C.muted)),
              SizedBox(height: short ? 12 : 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Text(
                  'Vote in album battles with your friends. One vote each, results after you pick.',
                  style: T.body(16, color: C.muted),
                ),
              ),
              const Spacer(),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _header() {
    const covers = ['after-hours', 'currents', 'blonde', 'damn'];
    return [
      Logo(size: 20),
      const SizedBox(height: 28),
      Row(
        children: [
          for (var i = 0; i < covers.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: CoverArt(spec: album(covers[i]).art, radius: 6)),
          ],
        ],
      ),
      const SizedBox(height: 28),
    ];
  }

  Widget _message() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (_error != null) ...[
        const SizedBox(height: 14),
        Text(
          _error!,
          style: T.body(14, color: C.ember, w: FontWeight.w600),
        ),
      ],
      if (_note != null) ...[
        const SizedBox(height: 14),
        Text(
          _note!,
          style: T.body(14, color: C.muted, w: FontWeight.w500),
        ),
      ],
    ],
  );

  Widget _link(String text, VoidCallback onTap, {Color? color}) => Center(
    child: Pressable(
      dim: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        child: Text(
          text,
          style: T.body(14, w: FontWeight.w600, color: color ?? C.ink),
        ),
      ),
    ),
  );

  Widget _mainButton(String label) => Opacity(
    opacity: _busy ? 0.6 : 1,
    child: Btn(_busy ? 'One moment' : label, expand: true, onTap: _busy ? null : _submit),
  );

  List<Widget> _form({bool wide = false}) {
    final signUp = _mode == _Mode.signUp;
    return [
      if (wide) ...[
        Text(signUp ? 'Create your account' : 'Welcome back', style: T.display(34)),
        const SizedBox(height: 22),
      ] else ...[
        ..._header(),
        Text('Pick a side.', style: T.display(46)),
        const SizedBox(height: 4),
        Text('Then see who agrees.', style: T.display(40, color: C.muted)),
        const SizedBox(height: 14),
        Text(
          'Vote in album battles with your friends. One vote each, results after you pick.',
          style: T.body(15, color: C.muted),
        ),
        const SizedBox(height: 26),
      ],
      _GoogleButton(onTap: _busy ? null : _google),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(child: Divider(color: C.line)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text('or with email', style: T.body(13, color: C.muted)),
          ),
          Expanded(child: Divider(color: C.line)),
        ],
      ),
      const SizedBox(height: 16),
      AutofillGroup(
        child: Column(
          children: [
            if (signUp) ...[
              _Field(controller: _name, hint: 'Your name', action: TextInputAction.next, capitalize: true),
              const SizedBox(height: 10),
              _Field(
                controller: _username,
                hint: 'Username (friends search for this)',
                action: TextInputAction.next,
                autofill: const [AutofillHints.newUsername],
                formatters: [FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_.]'))],
              ),
              const SizedBox(height: 10),
              CityField(
                city: _city,
                onTap: () async {
                  final picked = await pickCity(context, current: _city);
                  if (picked != null) setState(() => _city = picked);
                },
              ),
              const SizedBox(height: 10),
            ],
            _Field(
              controller: _email,
              hint: 'Email',
              keyboard: TextInputType.emailAddress,
              action: TextInputAction.next,
              autofill: const [AutofillHints.email],
            ),
            const SizedBox(height: 10),
            PasswordField(
              controller: _password,
              hint: signUp ? 'Password (at least $kMinPassword characters)' : 'Password',
              visible: _showPassword,
              onToggle: () => setState(() => _showPassword = !_showPassword),
              autofill: [signUp ? AutofillHints.newPassword : AutofillHints.password],
              onSubmit: _submit,
            ),
          ],
        ),
      ),
      if (!signUp)
        Align(
          alignment: Alignment.centerRight,
          child: Pressable(
            dim: true,
            onTap: () => _go(_Mode.forgot),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 2, 0),
              child: Text(
                'Forgot password?',
                style: T.body(14, color: C.accent, w: FontWeight.w600),
              ),
            ),
          ),
        ),
      _message(),
      const SizedBox(height: 18),
      _mainButton(signUp ? 'Create account' : 'Sign in'),
      const SizedBox(height: 14),
      _link(
        signUp ? 'Already have an account? Sign in' : 'New here? Create an account',
        () => _go(signUp ? _Mode.signIn : _Mode.signUp),
      ),
      const SizedBox(height: 18),
      Text(
        'We keep your name, username, email, votes, likes, playlists and friend links. Chats live on your phone; we hold a message only until it is delivered.',
        textAlign: TextAlign.center,
        style: T.body(12, color: C.faint),
      ),
      _link('Privacy and rules', () => Navigator.of(context).push(pushRoute(const PrivacyScreen())), color: C.muted),
    ];
  }

  List<Widget> _forgot() => [
    ..._header(),
    Text('Reset your password', style: T.display(34)),
    const SizedBox(height: 10),
    Text(
      'Type the email you signed up with. We will send a link to set a new password.',
      style: T.body(15, color: C.muted),
    ),
    const SizedBox(height: 22),
    _Field(
      controller: _email,
      hint: 'Email',
      keyboard: TextInputType.emailAddress,
      action: TextInputAction.done,
      autofill: const [AutofillHints.email],
      onSubmit: _submit,
    ),
    _message(),
    const SizedBox(height: 18),
    Opacity(
      opacity: _busy || _cooldown > 0 ? 0.6 : 1,
      child: Btn(
        _busy ? 'One moment' : (_cooldown > 0 ? 'Send again in ${_cooldown}s' : 'Send reset link'),
        expand: true,
        onTap: _busy || _cooldown > 0 ? null : _submit,
      ),
    ),
    const SizedBox(height: 14),
    _link('Back to sign in', () => _go(_Mode.signIn)),
  ];

  List<Widget> _inbox() => [
    ..._header(),
    Icon(Icons.mark_email_unread_outlined, size: 44, color: C.accent),
    const SizedBox(height: 14),
    Text('Check your inbox', style: T.display(34)),
    const SizedBox(height: 10),
    Text.rich(
      TextSpan(
        children: [
          const TextSpan(text: 'We sent a link to '),
          TextSpan(
            text: _email.text.trim(),
            style: T.body(15, w: FontWeight.w700),
          ),
          const TextSpan(text: '. Open it on this phone to finish, then come back here.'),
        ],
      ),
      style: T.body(15, color: C.muted),
    ),
    _message(),
    const SizedBox(height: 22),
    Opacity(
      opacity: _busy || _cooldown > 0 ? 0.6 : 1,
      child: Btn(
        _busy ? 'One moment' : (_cooldown > 0 ? 'Send again in ${_cooldown}s' : 'Send the email again'),
        primary: false,
        expand: true,
        onTap: _busy || _cooldown > 0 ? null : _resend,
      ),
    ),
    const SizedBox(height: 10),
    Btn('I confirmed it, sign me in', expand: true, onTap: () => _go(_Mode.signIn)),
    const SizedBox(height: 14),
    _link('Wrong email? Start again', () => _go(_Mode.signUp)),
  ];
}

/// "Continue with Google". Text only: Google's mark can go in front once its file is in assets/.
class _GoogleButton extends StatelessWidget {
  const _GoogleButton({required this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Container(
      height: 52,
      decoration: BoxDecoration(
        color: C.dark ? C.surface2 : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: C.line),
      ),
      alignment: Alignment.center,
      child: Text('Continue with Google', style: T.body(16, w: FontWeight.w600)),
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    this.keyboard,
    this.action,
    this.autofill,
    this.capitalize = false,
    this.onSubmit,
    this.formatters,
  });
  final TextEditingController controller;
  final String hint;
  final bool capitalize;
  final TextInputType? keyboard;
  final TextInputAction? action;
  final Iterable<String>? autofill;
  final VoidCallback? onSubmit;
  final List<TextInputFormatter>? formatters;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    keyboardType: keyboard,
    textInputAction: action,
    autofillHints: autofill,
    inputFormatters: formatters,
    autocorrect: false,
    textCapitalization: capitalize ? TextCapitalization.words : TextCapitalization.none,
    onSubmitted: onSubmit == null ? null : (_) => onSubmit!(),
    cursorColor: C.accent,
    style: T.body(16),
    decoration: authDecoration(hint),
  );
}

InputDecoration authDecoration(String hint, {Widget? suffix}) {
  OutlineInputBorder border(Color c) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: c),
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: T.body(16, color: C.faint),
    filled: true,
    fillColor: C.surface,
    suffixIcon: suffix,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    enabledBorder: border(C.line),
    focusedBorder: border(C.ink),
  );
}

/// A password box with an eye to show what you typed.
class PasswordField extends StatelessWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.hint,
    required this.visible,
    required this.onToggle,
    this.autofill,
    this.onSubmit,
  });
  final TextEditingController controller;
  final String hint;
  final bool visible;
  final VoidCallback onToggle;
  final Iterable<String>? autofill;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    obscureText: !visible,
    autocorrect: false,
    enableSuggestions: false,
    maxLength: kMaxPassword,
    textInputAction: TextInputAction.done,
    autofillHints: autofill,
    onSubmitted: onSubmit == null ? null : (_) => onSubmit!(),
    cursorColor: C.accent,
    style: T.body(16),
    decoration: authDecoration(
      hint,
      suffix: IconButton(
        tooltip: visible ? 'Hide password' : 'Show password',
        onPressed: onToggle,
        icon: Icon(visible ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: C.muted),
      ),
    ).copyWith(counterText: ''),
  );
}

/// Looks like the text fields, opens the city list when tapped.
class CityField extends StatelessWidget {
  const CityField({super.key, required this.city, required this.onTap});
  final String? city;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      dim: true,
      onTap: onTap,
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: C.line),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(city ?? 'Your city', style: T.body(16, color: city == null ? C.faint : C.ink)),
            ),
            Icon(Icons.keyboard_arrow_down, size: 22, color: C.muted),
          ],
        ),
      ),
    );
  }
}
