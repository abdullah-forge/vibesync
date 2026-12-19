import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/theme.dart';
import '../../data/donations.dart';
import '../../ui/bits.dart';
import 'donation_board.dart';

/// Opens the coffee sheet. Any amount, no minimum; the cups are only a quick way to pick one.
/// The app never touches the money: it shows your link and account details, and the person
/// pays from their own wallet or bank.
Future<void> showDonateSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: C.surface,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
  builder: (_) => _DonateSheet(parent: context),
);

/// A quiet card for the bottom of Home. It says which city leads the coffee board.
class DonateCard extends ConsumerWidget {
  const DonateCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final top = ref.watch(cityDonationsProvider).value?.firstOrNull;
    void openBoard() => Navigator.of(context).push(pushRoute(const DonationBoardScreen()));

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: C.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('VibeSync is free.', style: T.display(20, w: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            'A student made it. If it gave you a good battle, buy the developer a cup of coffee. '
            'About ${rupees(Config.coffeePrice)} a cup, or any amount.',
            style: T.body(14, color: C.muted),
          ),
          const CoffeeGoalBar(),
          if (top != null) ...[
            const SizedBox(height: 12),
            Text(
              '${top.city} leads the coffee board with ${cupsLabel(cupsFor(top.total))}.',
              style: T.body(14, w: FontWeight.w700),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Btn('Buy me a coffee', haptic: true, onTap: () => showDonateSheet(context)),
              const Spacer(),
              Pressable(
                dim: true,
                onTap: openBoard,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                  child: Text('Coffee board ›', style: T.body(14, w: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A plain row for the You tab.
class DonateRow extends StatelessWidget {
  const DonateRow({super.key});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      dim: true,
      onTap: () => showDonateSheet(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Buy me a coffee', style: T.body(16, w: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('About ${rupees(Config.coffeePrice)} a cup, or any amount.', style: T.body(13, color: C.muted)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: C.muted),
          ],
        ),
      ),
    );
  }
}

/// The coffee cup for the top of every page. One tap opens the coffee sheet.
class CoffeeCupButton extends StatelessWidget {
  const CoffeeCupButton({super.key, this.color});

  /// The cup's colour; the page's ink by default.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Buy me a coffee',
      child: Pressable(
        dim: true,
        haptic: true,
        onTap: () => showDonateSheet(context),
        child: SizedBox(width: 44, height: 44, child: Icon(Icons.coffee_rounded, size: 26, color: color ?? C.ink)),
      ),
    );
  }
}

/// The coffee card with its heading, for the bottom of every page.
class CoffeeFooter extends StatelessWidget {
  const CoffeeFooter({super.key});

  @override
  Widget build(BuildContext context) {
    // A card that stays card-sized on a wide page instead of stretching across it.
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHead('Buy me a coffee'),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: S.pad),
              child: DonateCard(),
            ),
            SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _Method {
  const _Method(this.label, this.value);
  final String label, value;
}

class _DonateSheet extends StatefulWidget {
  const _DonateSheet({required this.parent});

  /// The screen that opened the sheet, still alive after the sheet closes.
  final BuildContext parent;

  @override
  State<_DonateSheet> createState() => _DonateSheetState();
}

class _DonateSheetState extends State<_DonateSheet> {
  /// 1 to 3 cups, or 0 for "Custom", where the person types their own amount.
  int _cups = 1;
  final _custom = TextEditingController();

  int get _amount => _cups > 0 ? _cups * Config.coffeePrice : (int.tryParse(_custom.text.trim()) ?? 0);

  /// "Rs 498", or a prompt while a custom amount is still empty.
  String get _amountText => _amount > 0 ? rupees(_amount) : 'your amount';

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  static List<_Method> get _methods => [
    if (Config.donateJazzcash.isNotEmpty) _Method('JazzCash', Config.donateJazzcash),
    if (Config.donateEasypaisa.isNotEmpty) _Method('Easypaisa', Config.donateEasypaisa),
    if (Config.donateRaast.isNotEmpty) _Method('Raast ID', Config.donateRaast),
    if (Config.donateBank.isNotEmpty) _Method('Bank', Config.donateBank),
  ];

  Future<void> _open(BuildContext context) async {
    final uri = Uri.tryParse(Config.donateLink);
    // Only ordinary web links, never anything else a typo could turn into.
    final ok = uri != null && (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty;
    if (ok && await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      return;
    }
    if (context.mounted) toast(context, 'Could not open the link.', bottom: 24);
  }

  @override
  Widget build(BuildContext context) {
    final methods = _methods;
    final hasLink = Config.donateLink.isNotEmpty;
    final parent = widget.parent;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(S.pad, 10, S.pad, 20),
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
              const SizedBox(height: 22),
              Text('Buy me a coffee.', style: T.display(34)),
              const SizedBox(height: 12),
              Text(
                'VibeSync is made by a student and costs nothing to use. If it made your day a bit better, '
                'a cup of coffee keeps the late-night coding going. Nothing is expected in return.',
                style: T.body(15, color: C.muted),
              ),
              const CoffeeGoalBar(),
              const SizedBox(height: 20),
              Row(
                children: [
                  for (var n = 1; n <= 3; n++) ...[
                    if (n > 1) const SizedBox(width: 8),
                    Expanded(
                      child: _CupChip(
                        title: cupsLabel(n),
                        sub: rupees(n * Config.coffeePrice),
                        selected: _cups == n,
                        onTap: () => setState(() => _cups = n),
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Expanded(
                    child: _CupChip(
                      title: 'Custom',
                      sub: 'Any amount',
                      selected: _cups == 0,
                      onTap: () => setState(() => _cups = 0),
                    ),
                  ),
                ],
              ),
              if (_cups == 0) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _custom,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
                  onChanged: (_) => setState(() {}),
                  cursorColor: C.accent,
                  style: T.body(20, w: FontWeight.w700),
                  decoration: InputDecoration(
                    hintText: 'Amount in rupees',
                    hintStyle: T.body(16, color: C.faint),
                    prefixText: 'Rs  ',
                    prefixStyle: T.body(20, color: C.muted),
                    filled: true,
                    fillColor: C.bg,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: C.line),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: C.ink),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                _cups == 0
                    ? 'About ${cupsLabel(cupsFor(_amount))} at ${rupees(Config.coffeePrice)} a cup.'
                    : 'Want to give a different amount? Tap Custom.',
                style: T.body(12, color: C.faint),
              ),
              const SizedBox(height: 20),
              if (hasLink) ...[
                Btn('Buy me a coffee', expand: true, haptic: true, onTap: () => _open(context)),
                const SizedBox(height: 22),
              ],
              if (methods.isNotEmpty) ...[
                Text(
                  hasLink ? 'Or send $_amountText directly' : 'Send $_amountText directly',
                  style: T.body(15, w: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                if (Config.donateName.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('Account name: ${Config.donateName}', style: T.body(13, color: C.muted)),
                  ),
                for (final m in methods) _MethodRow(method: m),
              ] else if (!hasLink && Config.live)
                // No payout details yet: say so instead of showing an empty sheet.
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: C.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: C.line),
                  ),
                  child: Text(
                    'Coffee payments are not open yet. The developer has not added a payout account, '
                    'so there is nothing to send to. Check back soon.',
                    style: T.body(14, color: C.muted),
                  ),
                )
              else if (!hasLink)
                // Demo mode, where there is nothing real to show.
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: C.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: C.line),
                  ),
                  child: Text(
                    'Example only. Your link and your JazzCash, Easypaisa, Raast or bank details appear here '
                    'once you add them to env.json.',
                    style: T.body(14, color: C.muted),
                  ),
                ),
              const SizedBox(height: 24),
              const Rule(indent: 0),
              if (Config.showDonate) ...[
                const SizedBox(height: 18),
                Text('Already sent it?', style: T.body(15, w: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  'Put your city on the coffee board and see which city buys the most.',
                  style: T.body(14, color: C.muted),
                ),
                const SizedBox(height: 14),
                Btn(
                  'I bought a coffee',
                  primary: false,
                  expand: true,
                  haptic: true,
                  onTap: () {
                    Navigator.of(context).pop();
                    showPledgeSheet(parent, amount: _amount > 0 ? _amount : null);
                  },
                ),
              ],
              const SizedBox(height: 4),
              Center(
                child: Pressable(
                  dim: true,
                  onTap: () {
                    Navigator.of(context).pop();
                    Navigator.of(parent).push(pushRoute(const DonationBoardScreen()));
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                    child: Text('See the coffee board ›', style: T.body(14, w: FontWeight.w700)),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'This supports the developer. It is not a registered charity. The app never touches your '
                'money: you pay through your own wallet or bank.',
                style: T.body(12, color: C.faint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "This month: 7 of 30 cups, for the domain and the server." Shown only when you set a
/// goal (COFFEE_GOAL), and only with confirmed coffees: an honest number or nothing.
class CoffeeGoalBar extends ConsumerWidget {
  const CoffeeGoalBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (Config.coffeeGoal <= 0) return const SizedBox.shrink();
    final total = ref.watch(coffeeMonthProvider).value;
    if (total == null) return const SizedBox(height: 14);
    final cups = total <= 0 ? 0 : cupsFor(total);
    final goal = Config.coffeeGoal;
    final frac = (cups / goal).clamp(0.0, 1.0);
    final forWhat = Config.coffeeGoalFor.trim();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'This month',
                style: T.body(13, color: C.muted, w: FontWeight.w600),
              ),
              const Spacer(),
              Text('$cups of $goal cups', style: T.body(13, w: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 6),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: frac),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: v,
                minHeight: 10,
                backgroundColor: C.line,
                valueColor: const AlwaysStoppedAnimation(C.accent),
              ),
            ),
          ),
          if (forWhat.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              cups >= goal ? 'Covered: $forWhat. Thank you.' : 'Pays for $forWhat.',
              style: T.body(12, color: C.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _CupChip extends StatelessWidget {
  const _CupChip({required this.title, required this.sub, required this.selected, required this.onTap});
  final String title, sub;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      haptic: true,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? C.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: selected ? null : Border.all(color: C.line),
        ),
        child: Column(
          children: [
            Text(
              title,
              maxLines: 1,
              style: T.body(14, color: selected ? C.onAccent : C.ink, w: FontWeight.w800, h: 1.1),
            ),
            const SizedBox(height: 3),
            Text(sub, maxLines: 1, style: T.body(12, color: selected ? C.onAccent : C.muted, h: 1.1)),
          ],
        ),
      ),
    );
  }
}

class _MethodRow extends StatefulWidget {
  const _MethodRow({required this.method});
  final _Method method;

  @override
  State<_MethodRow> createState() => _MethodRowState();
}

class _MethodRowState extends State<_MethodRow> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.method.value));
    if (!mounted) return;
    // The sheet covers the usual toast, so say it on the row itself.
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.method;
    return Pressable(
      dim: true,
      haptic: true,
      onTap: _copy,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            SizedBox(
              width: 92,
              child: Text(
                m.label,
                style: T.body(14, color: C.muted, w: FontWeight.w600),
              ),
            ),
            Expanded(
              child: Text(m.value, style: T.mono(14, color: C.ink), softWrap: true),
            ),
            const SizedBox(width: 10),
            Text(
              _copied ? 'Copied' : 'Copy',
              style: T.body(14, w: FontWeight.w700, color: _copied ? C.accent : C.ink),
            ),
          ],
        ),
      ),
    );
  }
}
