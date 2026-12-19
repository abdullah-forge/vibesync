import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/theme.dart';
import '../../data/providers.dart';
import '../../data/social.dart';
import '../../ui/bits.dart';
import '../../ui/mini_player.dart';
import '../../ui/responsive.dart';
import '../battles/battle_widgets.dart';
import '../battles/battles_screen.dart';
import '../discover/discover_screen.dart';
import '../friends/friends_screen.dart';
import '../home/home_screen.dart';
import '../you/you_screen.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});
  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _i = 0;
  // A shared link looks like https://app/?battle=<id>. Open that battle once it has loaded.
  String? _linkedBattle = Config.live ? Uri.base.queryParameters['battle'] : null;

  void go(int i) {
    if (i == 0 || i == 2) ref.read(battlesProvider.notifier).refreshIfStale();
    setState(() => _i = i);
  }

  @override
  void initState() {
    super.initState();
    if (_linkedBattle != null) {
      ref.listenManual(battlesProvider, (_, battles) {
        final id = _linkedBattle;
        if (id == null || !battles.any((b) => b.id == id)) return;
        _linkedBattle = null;
        setState(() => _i = 2);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) openBattle(context, id);
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // A lime dot on BATTLES while today's battle has no vote from you yet.
    final todayOpen = ref.watch(
      featuredBattleProvider.select((b) => b != null && !b.voted && b.endsAt.isAfter(DateTime.now())),
    );

    // A dot on FRIENDS for unread messages or a request waiting for you.
    final friendsAlert =
        ref.watch(unreadTotalProvider) > 0 || ref.watch(friendsProvider.select((s) => s.incoming.isNotEmpty));
    final dots = {2: todayOpen, 3: friendsAlert};

    const names = ['Home', 'Discover', 'Battles', 'Friends', 'You'];

    final pages = IndexedStack(
      index: _i,
      children: [
        HomeScreen(onGo: go),
        const ContentWidth(maxWidth: kPageMax, child: DiscoverScreen()),
        const BattlesScreen(),
        const ContentWidth(maxWidth: kPageMax, child: FriendsScreen()),
        ContentWidth(
          maxWidth: kPageMax,
          child: YouScreen(onGo: go),
        ),
      ],
    );

    // Laptop and tablet: navigation down the left, pages beside it.
    if (isWideScreen(context)) {
      return Scaffold(
        body: Row(
          children: [
            _SideNav(names: names, index: _i, dots: dots, onGo: go),
            VerticalDivider(width: 1, thickness: 1, color: C.line),
            Expanded(
              child: Column(
                children: [
                  Expanded(child: pages),
                  const MiniPlayer(),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: pages,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MiniPlayer(),
          DecoratedBox(
            decoration: BoxDecoration(
              color: C.bar,
              border: Border(top: BorderSide(color: C.barLine, width: 0.5)),
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: 60,
                child: Row(
                  children: [
                    for (var i = 0; i < names.length; i++)
                      Expanded(
                        child: Pressable(
                          dim: true,
                          onTap: () => go(i),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Icon(i == _i ? _navOn[i] : _navOff[i], size: 25, color: i == _i ? C.accent : C.muted),
                                  if (dots[i] == true)
                                    const Positioned(
                                      right: -3,
                                      top: -1,
                                      child: SizedBox(
                                        width: 8,
                                        height: 8,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(color: C.accent, shape: BoxShape.circle),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                names[i],
                                style: T.body(
                                  10.5,
                                  color: i == _i ? C.accent : C.muted,
                                  w: i == _i ? FontWeight.w700 : FontWeight.w500,
                                  h: 1.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _navOff = [
  Icons.home_outlined,
  Icons.search_rounded,
  Icons.bolt_outlined,
  Icons.people_outline_rounded,
  Icons.person_outline_rounded,
];
const _navOn = [
  Icons.home_filled,
  Icons.manage_search_rounded,
  Icons.bolt_rounded,
  Icons.people_alt_rounded,
  Icons.person_rounded,
];

class _SideNav extends StatelessWidget {
  const _SideNav({required this.names, required this.index, required this.dots, required this.onGo});
  final List<String> names;
  final int index;
  final Map<int, bool> dots;
  final ValueChanged<int> onGo;

  static const _icons = [
    Icons.home_rounded,
    Icons.explore_rounded,
    Icons.bolt_rounded,
    Icons.people_alt_rounded,
    Icons.person_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 232,
      child: SafeArea(
        right: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: EdgeInsets.only(left: 10), child: Logo(size: 22)),
              const SizedBox(height: 30),
              for (var i = 0; i < names.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Pressable(
                    dim: true,
                    onTap: () => onGo(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      decoration: BoxDecoration(
                        color: i == index ? C.surface2 : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(_icons[i], size: 22, color: i == index ? C.accent : C.muted),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              names[i],
                              style: T.body(
                                16,
                                color: i == index ? C.ink : C.muted,
                                w: i == index ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                          ),
                          if (dots[i] == true)
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(color: C.accent, shape: BoxShape.circle),
                            ),
                        ],
                      ),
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
