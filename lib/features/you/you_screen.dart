import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/appearance.dart';
import '../../core/config.dart';
import '../../core/theme.dart';
import '../../data/donations.dart';
import '../../data/habit.dart';
import '../../data/library.dart';
import '../../data/mock.dart';
import '../../data/my_profile.dart';
import '../../data/player.dart' show playerProvider;
import '../../data/progress.dart';
import '../../data/push.dart';
import '../../data/providers.dart';
import '../../data/safety.dart' show forgetOnThisDevice;
import '../../data/session.dart';
import '../../data/social.dart';
import '../../ui/bits.dart';
import '../../ui/responsive.dart';
import '../../ui/city_picker.dart';
import '../../ui/cover_art.dart';
import '../../ui/hour_chart.dart';
import '../../ui/share.dart';
import '../battles/city_widgets.dart';
import '../discover/discover_screen.dart';
import '../donate/donate.dart';
import '../friends/blocked_sheet.dart';
import '../home/home_screen.dart' show hourLabel, nightShare, peakHour;
import 'delete_account_sheet.dart';
import 'edit_profile_sheet.dart';
import 'privacy_screen.dart';
import 'profile_progress.dart';
import 'share_card_screen.dart';
import '../library/library_ui.dart';

class YouScreen extends ConsumerStatefulWidget {
  const YouScreen({super.key, this.onGo});

  /// Jumps to another tab (0 Home, 2 Battles, 3 Friends).
  final ValueChanged<int>? onGo;

  @override
  ConsumerState<YouScreen> createState() => _YouScreenState();
}

class _YouScreenState extends ConsumerState<YouScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    if (Config.live) return _LiveYou(onGo: widget.onGo);
    final person = ref.watch(personProvider);
    final mine = ref.watch(myProfileProvider);
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(S.pad, 22, S.pad, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Avatar(person.name, size: 76, tone: me.tone, photo: mine.avatar),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(person.name, style: T.display(32), maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 6),
                      Text('@${me.handle}', style: T.mono(12, color: C.muted)),
                      const SizedBox(height: 4),
                      const CityLine(),
                      const SizedBox(height: 6),
                      Text(mine.bio ?? me.persona, style: T.body(15, color: C.muted)),
                    ],
                  ),
                ),
                const CoffeeCupButton(),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const Rule(),
          IntrinsicHeight(
            child: Row(
              children: const [
                _Stat('128', 'Followers', first: true),
                _Stat('94', 'Following'),
                _Stat('7', 'Battles won', last: true),
              ],
            ),
          ),
          const Rule(),
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.pad),
            child: Row(
              children: [
                Expanded(
                  child: Btn(
                    'Share soundprint',
                    expand: true,
                    haptic: true,
                    onTap: () => Navigator.of(context).push(modalRoute(const ShareCardScreen())),
                  ),
                ),
                const SizedBox(width: 10),
                Btn('Edit profile', primary: false, onTap: () => showEditProfile(context)),
              ],
            ),
          ),
          const SizedBox(height: 30),
          Tabs(
            labels: const ['Soundprint', 'Library', 'Badges'],
            index: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
          switch (_tab) {
            0 => const _SoundprintTab(key: ValueKey('s')),
            1 => const _LibraryTab(key: ValueKey('l')),
            _ => const _BadgesTab(key: ValueKey('b')),
          },
          const Rule(),
          const _AppearanceRow(),
          const Rule(),
          const _PrivacyRow(),
          const SizedBox(height: 28),
          const CoffeeFooter(),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, {this.first = false, this.last = false});
  final String value, label;
  final bool first, last;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: EdgeInsets.fromLTRB(first ? S.pad : 16, 16, 0, 16),
      decoration: BoxDecoration(
        border: last ? null : Border(right: BorderSide(color: C.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: T.display(30)),
          const SizedBox(height: 6),
          Caption(label),
        ],
      ),
    ),
  );
}

// ------------------------------------------------------------------ soundprint

class _SoundprintTab extends StatelessWidget {
  const _SoundprintTab({super.key});

  @override
  Widget build(BuildContext context) {
    final maxG = myGenres.values.reduce((a, b) => a > b ? a : b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(S.pad, 28, S.pad, 0),
          child: Text('The Night Listener', style: T.display(34)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(S.pad, 12, S.pad, 0),
          child: Text(
            '${nightShare()}% of your plays land between 10 pm and 4 am, and your peak hour is ${hourLabel(peakHour())}.',
            style: T.body(15, color: C.muted),
          ),
        ),
        const SectionHead('Genres', meta: 'Share of plays'),
        for (final g in myGenres.entries)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 8),
            child: Column(
              children: [
                Row(
                  children: [
                    Text(g.key, style: T.body(16, w: FontWeight.w600)),
                    const Spacer(),
                    Text('${g.value}%', style: T.mono(12, color: C.muted)),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: g.value / maxG,
                    minHeight: 6,
                    backgroundColor: C.line,
                    valueColor: AlwaysStoppedAnimation(C.ink),
                  ),
                ),
              ],
            ),
          ),
        const SectionHead('Hour by hour'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: S.pad),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: C.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: C.line),
            ),
            child: HourChart(
              hours: myHours,
              ink: C.faint.withValues(alpha: 0.8),
              hot: C.ink,
              labelColor: C.muted,
              height: 92,
            ),
          ),
        ),
        const SectionHead('Top artists'),
        for (var i = 0; i < myTopArtists.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 7),
            child: Row(
              children: [
                SizedBox(
                  width: 30,
                  child: Text('${i + 1}', style: T.display(20, color: i == 0 ? C.ink : C.faint)),
                ),
                CoverArt(spec: artist(myTopArtists[i]).art, size: 46, circle: true),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(myTopArtists[i], style: T.body(17, w: FontWeight.w600)),
                ),
                Text(artist(myTopArtists[i]).genre, style: T.body(13, color: C.muted)),
              ],
            ),
          ),
        const SectionHead('Top tracks'),
        for (var i = 0; i < myTopTracks.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 7),
            child: Row(
              children: [
                CoverArt(spec: album(myTopTracks[i].$3).art, size: 46),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        myTopTracks[i].$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.body(16, w: FontWeight.w600),
                      ),
                      Text(myTopTracks[i].$2, style: T.body(13, color: C.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------------ library

const _collections = [
  ('Late night drives', ['currents', 'blonde', 'after-hours', 'am']),
  ('Exam week', ['in-rainbows', 'ok-computer', 'discovery', 'ram']),
  ('Loud', ['damn', 'igor', 'tpab', 'chromakopia']),
];

class _LibraryTab extends ConsumerWidget {
  const _LibraryTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedProvider).map(album).toList();
    final voted = ref.watch(battlesProvider).where((b) => b.voted).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const LibraryShelf(),
        SectionHead('Saved albums', meta: '${saved.length}'),
        if (saved.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.pad),
            child: Text(
              'Tap the bookmark on any album in Discover and it lands here.',
              style: T.body(15, color: C.muted),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.pad),
            child: GridView.count(
              crossAxisCount: 3,
              mainAxisSpacing: 16,
              crossAxisSpacing: 12,
              childAspectRatio: 0.78,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final a in saved)
                  Pressable(
                    onTap: () => showAlbumSheet(context, a),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CoverArt(spec: a.art),
                        const SizedBox(height: 7),
                        Text(
                          a.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.body(13, w: FontWeight.w700),
                        ),
                        Text(
                          a.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.body(12, color: C.muted),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        if (!Config.live) ...[
          const SectionHead('Collections'),
          SizedBox(
            height: 190,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: S.pad),
              itemCount: _collections.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (_, i) {
                final c = _collections[i];
                return SizedBox(
                  width: 140,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: GridView.count(
                          crossAxisCount: 2,
                          mainAxisSpacing: 0,
                          crossAxisSpacing: 0,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          children: [for (final id in c.$2) CoverArt(spec: album(id).art, radius: 0)],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(c.$1, style: T.display(16, w: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text('${c.$2.length} albums', style: T.body(13, color: C.muted)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
        SectionHead('Voting history', meta: '${voted.length} this session'),
        if (voted.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.pad),
            child: Text('Your votes will be listed here.', style: T.body(15, color: C.muted)),
          )
        else
          for (final b in voted)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 9),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: b.myVote == 0 ? C.ember : C.cobalt, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${b.myVote == 0 ? b.a.name : b.b.name} over ${b.myVote == 0 ? b.b.name : b.a.name}',
                      style: T.body(16, w: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

// ------------------------------------------------------------------ badges

typedef _Badge = ({
  String name,
  String glyph,
  String how,
  Color color,
  Color on,
  ShapeBorder shape,
  bool earned,
  String? progress,
});

final _badges = <_Badge>[
  (
    name: 'Night owl',
    glyph: '2am',
    how: 'Five nights listening after 2 am',
    color: C.accent,
    on: C.onAccent,
    shape: StarBorder(points: 8, innerRadiusRatio: 0.82, pointRounding: 0.4),
    earned: true,
    progress: null,
  ),
  (
    name: 'First vote',
    glyph: '1',
    how: 'Pick a side in a battle',
    color: C.ember,
    on: const Color(0xFF1A0A04),
    shape: const StarBorder.polygon(sides: 6),
    earned: true,
    progress: null,
  ),
  (
    name: 'Taste twin',
    glyph: '90',
    how: 'Reach a 90% match with a friend',
    color: C.paper,
    on: C.paperInk,
    shape: StarBorder(points: 12, innerRadiusRatio: 0.88, pointRounding: 0.5),
    earned: false,
    progress: '87/90',
  ),
  (
    name: 'Seven in a row',
    glyph: '7',
    how: 'Vote seven days running',
    color: C.cobalt,
    on: const Color(0xFF050B24),
    shape: const StarBorder(points: 5, innerRadiusRatio: 0.62, pointRounding: 0.3),
    earned: false,
    progress: '6/7',
  ),
  (
    name: 'Genre hopper',
    glyph: '6',
    how: 'Play six genres in one week',
    color: C.ink,
    on: C.bg,
    shape: const StarBorder.polygon(sides: 8),
    earned: false,
    progress: '5/6',
  ),
  (
    name: 'Crate digger',
    glyph: '25',
    how: 'Save 25 albums',
    color: C.ink,
    on: C.bg,
    shape: const StarBorder(points: 7, innerRadiusRatio: 0.7, pointRounding: 0.2),
    earned: false,
    progress: '4/25',
  ),
];

class _BadgesTab extends StatelessWidget {
  const _BadgesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final earned = _badges.where((b) => b.earned).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHead('Badges', meta: '$earned of ${_badges.length}'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: S.pad),
          child: GridView.count(
            crossAxisCount: 3,
            mainAxisSpacing: 22,
            crossAxisSpacing: 12,
            childAspectRatio: 0.7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [for (final b in _badges) _BadgeCell(b: b)],
          ),
        ),
      ],
    );
  }
}

class _BadgeCell extends StatelessWidget {
  const _BadgeCell({required this.b});
  final _Badge b;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 88,
          height: 88,
          alignment: Alignment.center,
          decoration: ShapeDecoration(shape: b.shape, color: b.earned ? b.color : C.surface2),
          child: b.earned
              ? Text(b.glyph, style: T.display(b.glyph.length > 2 ? 24 : 34, color: b.on))
              : Text(b.progress ?? '', style: T.mono(13, color: C.muted)),
        ),
        const SizedBox(height: 10),
        Text(
          b.name,
          textAlign: TextAlign.center,
          style: T.body(13, color: b.earned ? C.ink : C.muted, w: FontWeight.w700, h: 1.15),
        ),
        const SizedBox(height: 3),
        Text(
          b.how,
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: T.body(11, color: C.faint, h: 1.25),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ live mode

/// Profile for a real account: who you are, what you have really done, sign out.
/// On a phone, chats stay for next time. A browser may be a shared computer, so there the
/// person chooses whether chats and play history stay behind.
Future<void> _signOut(BuildContext context, WidgetRef ref) async {
  final uid = sb.auth.currentUser?.id;
  // This phone stops getting the account's notifications while the session can still say so.
  if (ref.read(pushProvider)) await ref.read(pushProvider.notifier).detach();
  if (!context.mounted) return;
  if (!kIsWeb || uid == null) return signOut();
  final forget = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (c) => AlertDialog(
      backgroundColor: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text('Sign out', style: T.display(19)),
      content: Text(
        'Your chats and recently played songs are kept in this browser. On a shared computer, remove them.',
        style: T.body(15, color: C.muted),
      ),
      actions: [
        Btn('Keep them', primary: false, small: true, onTap: () => Navigator.of(c).pop(false)),
        Btn('Remove', small: true, onTap: () => Navigator.of(c).pop(true)),
      ],
    ),
  );
  if (forget == null) return;
  await ref.read(playerProvider.notifier).stop();
  if (forget) await forgetOnThisDevice(ref, uid);
  await signOut();
}

class _LiveYou extends ConsumerWidget {
  const _LiveYou({this.onGo});
  final ValueChanged<int>? onGo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider);
    final mine = ref.watch(myProfileProvider);
    final battles = ref.watch(battlesProvider);
    final votes = battles.where((b) => b.voted).length;
    final started = battles.where((b) => b.createdBy == person.id).length;
    final habit = ref.watch(habitProvider).on(DateTime.now());
    final crowd = crowdRecord(battles);
    final friends = ref.watch(friendsProvider.select((f) => f.friends.length));
    final city = ref.watch(myCityProvider);
    final steps = profileSteps(
      hasPhoto: mine.avatar != null,
      hasBio: mine.bio != null,
      cityPicked: city != null && city != 'Other',
      votes: votes,
      friends: friends,
    );
    final badges = badgesFor(
      votes: votes,
      bestStreak: habit.best > habit.streak ? habit.best : habit.streak,
      crowdAgree: crowd?.agree ?? 0,
      started: started,
      friends: friends,
      coffees: ref.watch(myDonationsProvider).value?.where((d) => d.confirmed).length ?? 0,
      likes: ref.watch(libraryProvider.select((l) => l.liked.length)),
    );

    Future<void> openStep(String id) async {
      switch (id) {
        case 'photo' || 'bio':
          await showEditProfile(context);
        case 'city':
          final picked = await pickCity(context, current: city);
          if (picked != null && picked != city) {
            final problem = await ref.read(myCityProvider.notifier).change(picked);
            if (problem != null && context.mounted) toast(context, problem);
          }
        case 'vote':
          onGo?.call(2);
        case 'friend':
          onGo?.call(3);
      }
    }

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(S.pad, 22, S.pad, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Pressable(
                  onTap: () => showEditProfile(context),
                  child: Avatar(person.name, size: 76, tone: person.tone, photo: mine.avatar, ring: mine.supporter),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(person.name, style: T.display(32), maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 6),
                      Text('@${person.handle}', style: T.mono(12, color: C.muted)),
                      const SizedBox(height: 4),
                      const CityLine(),
                      if (mine.bio != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          mine.bio!,
                          style: T.body(14, color: C.muted),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                const CoffeeCupButton(),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const Rule(),
          LayoutBuilder(
            builder: (context, c) {
              final best = habit.best > habit.streak ? habit.best : habit.streak;
              final stats = [
                ('$votes', 'Votes cast'),
                ('$started', 'Battles started'),
                ('${habit.streak}', 'Day streak'),
                ('$best', 'Best streak'),
              ];
              Widget row(List<(String, String)> items) => IntrinsicHeight(
                child: Row(
                  children: [
                    for (final (i, e) in items.indexed) _Stat(e.$1, e.$2, first: i == 0, last: i == items.length - 1),
                  ],
                ),
              );
              // One row of four on a wide screen, two rows of two on a phone.
              if (c.maxWidth >= kStackBelow) return row(stats);
              return Column(children: [row(stats.sublist(0, 2)), const Rule(), row(stats.sublist(2))]);
            },
          ),
          const Rule(),
          if (crowd != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 16, S.pad, 0),
              child: Text(
                'Your picks matched the crowd in ${crowd.agree} of ${crowd.of} battles.',
                style: T.body(14, color: C.muted),
              ),
            ),
          TwoColumns(
            left: [
              ProfileProgressCard(steps: steps, onStep: openStep),
              BadgeShelf(badges: badges),
              const SizedBox(height: 22),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: S.pad),
                child: Row(
                  children: [
                    Expanded(
                      child: Btn('Copy invite link', expand: true, haptic: true, onTap: () => copyInvite(context)),
                    ),
                    const SizedBox(width: 10),
                    Btn('Edit profile', primary: false, onTap: () => showEditProfile(context)),
                  ],
                ),
              ),
            ],
            right: [
              const _LibraryTab(),
              const SizedBox(height: 24),
              const Rule(),
              const BlockedRow(),
              const Rule(),
              const _AppearanceRow(),
              const _PushRow(),
              const Rule(),
              const _PrivacyRow(),
            ],
          ),
          const SizedBox(height: 28),
          const CoffeeFooter(),
          const SizedBox(height: 18),
          Center(
            child: Pressable(
              dim: true,
              onTap: () => _signOut(context, ref),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Text(
                  'Sign out',
                  style: T.body(14, color: C.muted, w: FontWeight.w600),
                ),
              ),
            ),
          ),
          Center(
            child: Pressable(
              dim: true,
              onTap: () => showDeleteAccount(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Text(
                  'Delete account',
                  style: T.body(14, color: C.ember, w: FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Automatic follows the phone; Light and Dark pin the app to one look.
class _AppearanceRow extends ConsumerWidget {
  const _AppearanceRow();
  static const _modes = ['system', 'light', 'dark'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appearanceProvider);
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.pad),
            child: Text('Appearance', style: T.body(16, w: FontWeight.w700)),
          ),
          const SizedBox(height: 8),
          Tabs(
            labels: const ['Automatic', 'Light', 'Dark'],
            index: _modes.indexOf(mode).clamp(0, 2),
            onChanged: (i) => ref.read(appearanceProvider.notifier).set(_modes[i]),
          ),
        ],
      ),
    );
  }
}

/// The notifications switch. Shown only in the Android app, once Firebase is set up in the build.
class _PushRow extends ConsumerWidget {
  const _PushRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!(ref.watch(pushAvailableProvider).value ?? false)) return const SizedBox.shrink();
    final on = ref.watch(pushProvider);
    return Column(
      children: [
        const Rule(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Notifications', style: T.body(16, w: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      'A ping for new messages and friend requests. It never says who or what.',
                      style: T.body(13, color: C.muted),
                    ),
                  ],
                ),
              ),
              Switch(
                value: on,
                onChanged: (v) async {
                  final messenger = ScaffoldMessenger.of(context);
                  final notifier = ref.read(pushProvider.notifier);
                  if (!v) return notifier.disable();
                  final problem = await notifier.enable();
                  if (problem != null) toastOn(messenger, problem);
                },
                activeTrackColor: C.accent,
                activeThumbColor: C.onAccent,
                inactiveTrackColor: C.surface2,
                inactiveThumbColor: C.muted,
                trackOutlineColor: WidgetStateProperty.all(C.line),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PrivacyRow extends StatelessWidget {
  const _PrivacyRow();

  @override
  Widget build(BuildContext context) => Pressable(
    dim: true,
    onTap: () => Navigator.of(context).push(pushRoute(const PrivacyScreen())),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Privacy and rules', style: T.body(16, w: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('What we keep, how to report, how to delete.', style: T.body(13, color: C.muted)),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: C.muted),
        ],
      ),
    ),
  );
}
