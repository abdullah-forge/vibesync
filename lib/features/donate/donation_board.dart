import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/theme.dart';
import '../../data/donations.dart';
import '../../data/providers.dart';
import '../../ui/bits.dart';
import 'donate.dart';

/// Cities ranked by confirmed coffee money, the coffee buyers wall, and your own pledges.
class DonationBoardScreen extends ConsumerWidget {
  const DonationBoardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cities = ref.watch(cityDonationsProvider);
    final wall = ref.watch(donationWallProvider);
    final mine = ref.watch(myDonationsProvider);
    final myCity = ref.watch(myCityProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 6, S.pad, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Pressable(
                  dim: true,
                  onTap: () => Navigator.of(context).pop(),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(0, 10, 18, 10),
                    child: Icon(
                      Icons.arrow_back_ios_new,
                      size: 20,
                      color: C.ink,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 12, S.pad, 0),
              child: Text('Coffee board', style: T.display(33)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 8, S.pad, 0),
              child: Text(
                'Cities ranked by coffee bought for the VibeSync developer. Only payments the developer has checked count.',
                style: T.body(15, color: C.muted),
              ),
            ),
            const SectionHead('Cities'),
            cities.when(
              loading: () => const SizedBox(height: 120),
              error: (_, _) => _note('Could not load the ranking.'),
              data: (rows) => _CityBoard(rows: rows, myCity: myCity),
            ),
            const SectionHead('Coffee buyers', meta: 'Biggest first'),
            wall.when(
              loading: () => const SizedBox(height: 80),
              error: (_, _) => _note('Could not load the coffee buyers.'),
              data: (rows) => rows.isEmpty
                  ? _note(
                      'Nobody yet. The first confirmed coffee starts the board.',
                    )
                  : Column(
                      children: [
                        for (final r in rows.take(15)) _WallRow(entry: r),
                      ],
                    ),
            ),
            SectionHead(
              'Your coffees',
              meta: mine.value?.isEmpty ?? true
                  ? null
                  : '${mine.value!.length}',
            ),
            mine.when(
              loading: () => const SizedBox(height: 40),
              error: (_, _) => _note('Could not load your coffees.'),
              data: (rows) {
                if (rows.isEmpty) {
                  return _note(
                    'Bought one already? Tell us below and your city goes on the board once it is confirmed.',
                  );
                }
                final ranking = cities.value ?? const <CityDonation>[];
                return Column(
                  children: [
                    for (final d in rows) _MyRow(donation: d, ranking: ranking),
                  ],
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 26, S.pad, 0),
              child: Column(
                children: [
                  Btn(
                    'I bought a coffee',
                    expand: true,
                    haptic: true,
                    onTap: () => showPledgeSheet(context),
                  ),
                  const SizedBox(height: 10),
                  Btn(
                    'How to buy one',
                    primary: false,
                    expand: true,
                    onTap: () => showDonateSheet(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _note(String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: S.pad),
    child: Text(text, style: T.body(15, color: C.muted)),
  );
}

class _CityBoard extends StatelessWidget {
  const _CityBoard({required this.rows, required this.myCity});
  final List<CityDonation> rows;
  final String? myCity;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.pad),
        child: Text(
          'No city is on the board yet. Yours could be the first.',
          style: T.body(15, color: C.muted),
        ),
      );
    }
    final shown = rows.take(8).toList();
    final top = shown.first.total;
    final myIndex = rows.indexWhere((r) => r.city == myCity);

    final String line;
    if (myCity == null || myCity == 'Other') {
      line = 'Pick your city in your profile to put your coffee behind it.';
    } else if (myIndex == -1) {
      line =
          '$myCity is not on the board yet. One confirmed coffee puts it there.';
    } else if (myIndex == 0) {
      line = rows.length > 1
          ? '$myCity leads, ${cupsLabel(cupsFor(rows[0].total - rows[1].total))} ahead of ${rows[1].city}.'
          : '$myCity leads the board.';
    } else {
      line =
          '$myCity is #${myIndex + 1}. ${cupsLabel(cupsFor(rows[myIndex - 1].total - rows[myIndex].total + 1))} more passes ${rows[myIndex - 1].city}.';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < shown.length; i++)
            _CityRow(
              rank: i + 1,
              row: shown[i],
              top: top,
              mine: shown[i].city == myCity,
            ),
          const SizedBox(height: 14),
          Text(line, style: T.body(14, color: C.muted)),
          const SizedBox(height: 16),
          Btn(
            'Share the ranking',
            primary: false,
            small: true,
            haptic: true,
            onTap: () async {
              await Clipboard.setData(
                ClipboardData(text: rankingShareText(rows)),
              );
              if (context.mounted) {
                toast(context, 'Copied. Paste it in a chat.');
              }
            },
          ),
        ],
      ),
    );
  }
}

class _CityRow extends StatelessWidget {
  const _CityRow({
    required this.rank,
    required this.row,
    required this.top,
    required this.mine,
  });
  final int rank;
  final CityDonation row;
  final int top;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 30,
            child: Text(
              '$rank',
              style: T.display(20, color: rank == 1 ? C.ink : C.muted),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      row.city,
                      style: T.body(
                        16,
                        w: mine ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                    if (mine) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: C.accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'You',
                          style: T.body(
                            11,
                            color: C.onAccent,
                            w: FontWeight.w800,
                            h: 1.1,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    Text(
                      '${cupsLabel(cupsFor(row.total))}  ·  ${rupees(row.total)}  ·  ${row.donors} ${row.donors == 1 ? 'buyer' : 'buyers'}',
                      style: T.body(13, color: C.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: top == 0 ? 0 : row.total / top,
                    minHeight: 6,
                    backgroundColor: C.line,
                    valueColor: AlwaysStoppedAnimation(mine ? C.accent : C.faint),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WallRow extends StatelessWidget {
  const _WallRow({required this.entry});
  final WallEntry entry;

  @override
  Widget build(BuildContext context) {
    final anon = entry.name == 'Anonymous';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 8),
      child: Row(
        children: [
          Avatar(anon ? '?' : entry.name, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(16, w: FontWeight.w700),
                ),
                Text(
                  [
                    if (entry.city.isNotEmpty) entry.city,
                    if (entry.at != null) dayLabel(entry.at!),
                  ].join('  ·  '),
                  style: T.body(13, color: C.muted),
                ),
              ],
            ),
          ),
          Text(rupees(entry.amount), style: T.body(16, w: FontWeight.w800)),
        ],
      ),
    );
  }
}

class _MyRow extends ConsumerWidget {
  const _MyRow({required this.donation, required this.ranking});
  final MyDonation donation;
  final List<CityDonation> ranking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = donation;
    final (label, color) = switch (d.status) {
      'confirmed' => ('Confirmed', C.accent),
      'rejected' => ('Not found', C.ember),
      _ => ('Waiting', C.muted),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(rupees(d.amount), style: T.body(17, w: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  '${kPledgeMethods[d.method] ?? d.method}  ·  ${dayLabel(d.at)}',
                  style: T.body(13, color: C.muted),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: color),
            ),
            child: Text(
              label,
              style: T.body(12, color: color, w: FontWeight.w700, h: 1.1),
            ),
          ),
          if (d.pending)
            Pressable(
              dim: true,
              onTap: () async {
                final ok = await withdrawPledge(ref, d);
                if (!ok && context.mounted) {
                  toast(context, 'Could not withdraw. Try again.');
                }
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 0, 8),
                child: Text(
                  'Withdraw',
                  style: T.body(13, color: C.muted, w: FontWeight.w600),
                ),
              ),
            )
          else if (d.confirmed)
            Pressable(
              dim: true,
              haptic: true,
              onTap: () async {
                await Clipboard.setData(
                  ClipboardData(text: donationShareText(d, ranking)),
                );
                if (context.mounted) {
                  toast(context, 'Copied. Paste it in a chat.');
                }
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 0, 8),
                child: Text('Share', style: T.body(13, w: FontWeight.w700)),
              ),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ "I bought a coffee"

Future<void> showPledgeSheet(BuildContext context, {int? amount}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (_) => _PledgeSheet(amount: amount),
    );

class _PledgeSheet extends ConsumerStatefulWidget {
  const _PledgeSheet({this.amount});

  /// Pre-filled when you come from the cup picker.
  final int? amount;
  @override
  ConsumerState<_PledgeSheet> createState() => _PledgeSheetState();
}

class _PledgeSheetState extends ConsumerState<_PledgeSheet> {
  late final _amount = TextEditingController(text: widget.amount?.toString() ?? '');
  final _reference = TextEditingController();
  late String _method;
  bool _showName = false;
  bool _busy = false;
  String? _error;

  List<String> get _methods {
    final configured = [
      if (Config.donateJazzcash.isNotEmpty) 'jazzcash',
      if (Config.donateEasypaisa.isNotEmpty) 'easypaisa',
      if (Config.donateRaast.isNotEmpty) 'raast',
      if (Config.donateBank.isNotEmpty) 'bank',
      if (Config.donateLink.isNotEmpty) 'link',
    ];
    return configured.isEmpty
        ? kPledgeMethods.keys.toList()
        : [...configured, 'other'];
  }

  @override
  void initState() {
    super.initState();
    _method = _methods.first;
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = int.tryParse(_amount.text.trim());
    if (amount == null || amount < 10 || amount > 1000000) {
      setState(
        () => _error =
            'Enter the amount you sent, between Rs 10 and Rs 1,000,000.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final problem = await addPledge(
      ref,
      amount: amount,
      method: _method,
      reference: _reference.text,
      showName: _showName,
      city: ref.read(myCityProvider),
    );
    if (!mounted) return;
    if (problem != null) {
      setState(() {
        _busy = false;
        _error = problem;
      });
      return;
    }
    navigator.pop();
    toastOn(
      messenger,
      'Thank you for the coffee. It shows on the board once the developer confirms it.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    OutlineInputBorder border(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c),
    );
    InputDecoration deco(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: T.body(16, color: C.faint),
      filled: true,
      fillColor: C.bg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      enabledBorder: border(C.line),
      focusedBorder: border(C.ink),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.9,
          ),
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
                    decoration: BoxDecoration(
                      color: C.faint,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text('Put your city on the coffee board', style: T.display(26)),
                const SizedBox(height: 8),
                Text(
                  'After you have sent it, tell us how much. The developer checks the payment, then it counts for your city.',
                  style: T.body(14, color: C.muted),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _amount,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(7),
                  ],
                  cursorColor: C.accent,
                  style: T.body(20, w: FontWeight.w700),
                  decoration: deco('Amount in rupees').copyWith(
                    prefixText: 'Rs  ',
                    prefixStyle: T.body(20, color: C.muted),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var n = 1; n <= 3; n++)
                      Tag(
                        '${cupsLabel(n)} · ${rupees(n * Config.coffeePrice)}',
                        selected: _amount.text == '${n * Config.coffeePrice}',
                        onTap: () => setState(() => _amount.text = '${n * Config.coffeePrice}'),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('How did you pay?', style: T.body(14, w: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in _methods)
                      Tag(
                        kPledgeMethods[m] ?? m,
                        selected: _method == m,
                        onTap: () => setState(() => _method = m),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _reference,
                  maxLength: 40,
                  cursorColor: C.accent,
                  style: T.body(16),
                  decoration: deco(
                    'Transaction ID, last digits (helps us find it)',
                  ).copyWith(counterText: ''),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Show my name on the board',
                            style: T.body(15, w: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Otherwise you show as Anonymous. Your city counts either way.',
                            style: T.body(13, color: C.muted),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _showName,
                      onChanged: (v) => setState(() => _showName = v),
                      activeTrackColor: C.accent,
                      activeThumbColor: C.onAccent,
                      inactiveTrackColor: C.surface2,
                      inactiveThumbColor: C.muted,
                      trackOutlineColor: WidgetStateProperty.all(C.line),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: T.body(14, color: C.ember, w: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 18),
                Opacity(
                  opacity: _busy ? 0.6 : 1,
                  child: Btn(
                    _busy ? 'One moment' : 'Add to the coffee board',
                    expand: true,
                    haptic: true,
                    onTap: _busy ? null : _submit,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Only add a coffee you really paid for. Entries nobody can find in the wallet are removed.',
                  style: T.body(12, color: C.faint),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
