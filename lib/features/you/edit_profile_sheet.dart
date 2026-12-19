import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme.dart';
import '../../data/my_profile.dart';
import '../../data/session.dart';
import '../../ui/bits.dart';

/// Change your photo, name and one-line bio.
Future<void> showEditProfile(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
    builder: (_) => const _EditProfile(),
  );
}

class _EditProfile extends ConsumerStatefulWidget {
  const _EditProfile();

  @override
  ConsumerState<_EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends ConsumerState<_EditProfile> {
  late final TextEditingController _name;
  late final TextEditingController _bio;
  String? _avatar;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final mine = ref.read(myProfileProvider);
    _name = TextEditingController(text: ref.read(personProvider).name);
    _bio = TextEditingController(text: mine.bio ?? '');
    _avatar = mine.avatar;
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      // The picker shrinks the photo for us: about 190 px, a few KB.
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 192,
        maxHeight: 192,
        imageQuality: 60,
      );
      if (file == null) return;
      final data = base64Encode(await file.readAsBytes());
      if (!mounted) return;
      if (data.length > kMaxAvatarChars) {
        setState(() => _error = 'That photo is too big. Pick another one.');
        return;
      }
      setState(() {
        _avatar = data;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open your photos.');
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Add a name first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      await ref.read(myProfileProvider.notifier).save(name: name, bio: _bio.text, avatar: _avatar);
      nav.pop();
      toastOn(messenger, 'Profile saved.');
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not save. Check your connection and try again.';
        });
      }
    }
  }

  InputDecoration _decoration(String hint, {String? counter}) {
    OutlineInputBorder border(Color c) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c));
    return InputDecoration(
      hintText: hint,
      hintStyle: T.body(16, color: C.faint),
      counterText: counter ?? '',
      counterStyle: T.body(12, color: C.faint),
      filled: true,
      fillColor: C.surface2,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      enabledBorder: border(C.line),
      focusedBorder: border(C.ink),
    );
  }

  @override
  Widget build(BuildContext context) {
    final person = ref.watch(personProvider);
    final shownName = _name.text.trim().isEmpty ? person.name : _name.text.trim();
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
              Text('Edit profile', style: T.display(28)),
              const SizedBox(height: 18),
              Row(
                children: [
                  Pressable(
                    onTap: _busy ? null : _pick,
                    child: Avatar(shownName, size: 88, tone: person.tone, photo: _avatar),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Btn(_avatar == null ? 'Add a photo' : 'Change photo', small: true, onTap: _busy ? null : _pick),
                        if (_avatar != null) ...[
                          const SizedBox(height: 10),
                          Pressable(
                            dim: true,
                            onTap: _busy ? null : () => setState(() => _avatar = null),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text('Remove photo', style: T.body(14, color: C.muted, w: FontWeight.w600)),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Text('Name', style: T.body(13, color: C.muted)),
              const SizedBox(height: 6),
              TextField(
                controller: _name,
                maxLength: kMaxNameChars,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                cursorColor: C.accent,
                style: T.body(16),
                onChanged: (_) => setState(() {}),
                decoration: _decoration('Your name'),
              ),
              const SizedBox(height: 14),
              Text('Your taste in one line', style: T.body(13, color: C.muted)),
              const SizedBox(height: 6),
              TextField(
                controller: _bio,
                maxLength: kMaxBioChars,
                textInputAction: TextInputAction.done,
                cursorColor: C.accent,
                style: T.body(16),
                onSubmitted: (_) => _save(),
                decoration: _decoration('Slow songs, loud guitars, anything Nusrat'),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('@${person.handle} can not be changed. Friends find you by it.',
                    style: T.body(12, color: C.faint)),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: T.body(14, color: C.ember, w: FontWeight.w600)),
              ],
              const SizedBox(height: 18),
              Btn(_busy ? 'Saving…' : 'Save', expand: true, haptic: true, onTap: _busy ? null : _save),
            ],
          ),
        ),
      ),
    );
  }
}
