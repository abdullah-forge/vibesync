import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import 'responsive.dart';

// ---------------------------------------------------------------- routes

/// Modal screens (share card) rise from the bottom like a sheet.
/// Everything else uses the platform's own push transition.
Route<R> modalRoute<R>(Widget page) => PageRouteBuilder<R>(
  transitionDuration: const Duration(milliseconds: 320),
  reverseTransitionDuration: const Duration(milliseconds: 240),
  pageBuilder: (_, _, _) => page,
  transitionsBuilder: (_, a, _, child) => SlideTransition(
    position: Tween(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).chain(CurveTween(curve: Curves.easeOutQuart)).animate(a),
    child: child,
  ),
);

Route<R> pushRoute<R>(Widget page) => MaterialPageRoute<R>(builder: (_) => PageWidth(child: page));

// ---------------------------------------------------------------- tap

/// Buttons squash a little. List rows only dim, like a native list.
/// Haptics are reserved for taps that change something (vote, save, react).
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.96,
    this.dim = false,
    this.haptic = false,
  });
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool dim;
  final bool haptic;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap == null
            ? null
            : () {
                if (widget.haptic) HapticFeedback.selectionClick();
                widget.onTap!();
              },
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        child: AnimatedOpacity(
          opacity: _down && widget.dim ? 0.55 : 1,
          duration: Duration(milliseconds: _down ? 60 : 180),
          child: AnimatedScale(
            scale: _down && !widget.dim ? widget.scale : 1,
            duration: Duration(milliseconds: _down ? 80 : 220),
            curve: _down ? Curves.easeOut : Curves.easeOutBack,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- text bits

/// Small muted sentence-case line. Mono caps are kept for data only.
class Caption extends StatelessWidget {
  Caption(this.text, {super.key, Color? color, this.size = 13}) : color = color ?? C.muted;
  final String text;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Text(text, style: T.body(size, color: color));
}

class SectionHead extends StatelessWidget {
  const SectionHead(this.title, {super.key, this.action, this.onAction, this.meta});
  final String title;
  final String? action;
  final String? meta;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(S.pad, 30, S.pad, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(child: Text(title, style: T.display(21))),
          if (action != null)
            Pressable(
              dim: true,
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(action!, style: T.body(15, color: C.accent)),
              ),
            )
          else if (meta != null)
            Text(meta!, style: T.body(13, color: C.muted)),
        ],
      ),
    );
  }
}

class Rule extends StatelessWidget {
  const Rule({super.key, this.indent = S.pad});
  final double indent;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: indent),
    child: Divider(height: 1, thickness: 1, color: C.line),
  );
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color, this.onTap, this.selected});
  final String text;
  final Color? color;
  final bool? selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final on = selected ?? false;
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: on ? C.accent : (color?.withValues(alpha: 0.16) ?? C.surface2),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: T.body(13, color: on ? C.onAccent : (color ?? C.ink), w: FontWeight.w600, h: 1.1),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- buttons

class Btn extends StatelessWidget {
  const Btn(
    this.text, {
    super.key,
    this.onTap,
    this.primary = true,
    this.color,
    this.onColor,
    this.expand = false,
    this.small = false,
    this.haptic = false,
  });
  final String text;
  final VoidCallback? onTap;
  final bool primary;
  final bool expand;
  final bool small;
  final bool haptic;
  final Color? color;
  final Color? onColor;

  @override
  Widget build(BuildContext context) {
    // Apple style: the main action is a filled accent button; a second action is a grey
    // button with accent text. On a coloured ground (a colour is passed) it stays an outline.
    final outline = !primary && color != null;
    final bg = primary ? (color ?? C.accent) : (outline ? Colors.transparent : C.surface2);
    final fg = primary ? (onColor ?? C.onAccent) : (color ?? C.accent);
    return Pressable(
      onTap: onTap,
      haptic: haptic,
      // Faded while it cannot be pressed (not ready yet, or busy), so it never looks broken.
      child: AnimatedOpacity(
        opacity: onTap == null ? 0.4 : 1,
        duration: const Duration(milliseconds: 180),
        child: Container(
          width: expand ? double.infinity : null,
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: small ? 11 : 15),
          alignment: expand ? Alignment.center : null,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(small ? 9 : 12),
            border: outline ? Border.all(color: color!) : null,
          ),
          child: Text(
            text,
            style: T.body(small ? 14 : 16, color: fg, w: FontWeight.w600, h: 1.1),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- people

const _avatarTones = <List<Color>>[
  [Color(0xFFFF5A2E), Color(0xFF1A0A04)],
  [Color(0xFFE9B42E), Color(0xFF1A1405)],
  [Color(0xFF2BB3A3), Color(0xFF04201D)],
  [Color(0xFFF2A7B8), Color(0xFF2A0C14)],
  [Color(0xFF4C7CFF), Color(0xFF050B24)],
  [Color(0xFF7FD1E8), Color(0xFF06222A)],
];

/// Decoded pictures, so a list that rebuilds does not decode the same photo again and again.
final _photoBytes = <String, Uint8List>{};

Uint8List? _decodePhoto(String data) {
  final hit = _photoBytes[data];
  if (hit != null) return hit;
  try {
    final bytes = base64Decode(data);
    if (_photoBytes.length >= 80) _photoBytes.remove(_photoBytes.keys.first);
    return _photoBytes[data] = bytes;
  } catch (_) {
    return null;
  }
}

/// A person's circle: their photo when they have one, otherwise a lettered circle in a colour
/// chosen from their name.
class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 44, this.tone, this.live = false, this.photo, this.ring = false});
  final String name;
  final double size;
  final int? tone; // null: a colour chosen from the name
  final bool live;
  final String? photo; // base64 JPEG or PNG

  /// A lime ring: this person bought the developer a coffee.
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final t = _avatarTones[(tone ?? name.codeUnits.fold<int>(0, (a, c) => a + c)) % _avatarTones.length];
    final letter = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: t[0], shape: BoxShape.circle),
      child: Padding(
        padding: EdgeInsets.zero,
        child: Text(
          name.characters.first.toUpperCase(),
          style: T.display(size * 0.46, color: t[1], w: FontWeight.w700),
        ),
      ),
    );
    final bytes = photo == null || photo!.isEmpty ? null : _decodePhoto(photo!);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (bytes == null)
            letter
          else
            ClipOval(
              child: Image.memory(
                bytes,
                width: size,
                height: size,
                fit: BoxFit.cover,
                // Decode at the size shown, not the photo's own size: a friend's picture can
                // be up to 40,000 characters and lists show many at once.
                cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => letter,
              ),
            ),
          if (ring)
            Positioned(
              left: -3,
              top: -3,
              right: -3,
              bottom: -3,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: C.accent, width: size > 60 ? 3 : 2),
                  ),
                ),
              ),
            ),
          if (live)
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                width: size * 0.3,
                height: size * 0.3,
                decoration: BoxDecoration(
                  color: C.accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: C.bg, width: 2.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- motion bits

/// Four bars that jump about while a track plays. Each bar picks its own new
/// height at its own pace, so it never looks like a sine wave.
class EqBars extends StatefulWidget {
  const EqBars({super.key, this.color = C.accent, this.height = 14, this.active = true});
  final Color color;
  final double height;
  final bool active;

  @override
  State<EqBars> createState() => _EqBarsState();
}

class _EqBarsState extends State<EqBars> {
  final _rnd = math.Random();
  Timer? _t;
  List<double> _h = const [0.5, 0.9, 0.4, 0.7];

  @override
  void initState() {
    super.initState();
    if (widget.active) _start();
  }

  void _start() {
    _t?.cancel();
    _t = Timer.periodic(const Duration(milliseconds: 170), (_) {
      if (!mounted) return;
      setState(() {
        _h = [for (final h in _h) _rnd.nextDouble() < 0.55 ? 0.2 + _rnd.nextDouble() * 0.8 : h];
      });
    });
  }

  @override
  void didUpdateWidget(EqBars old) {
    super.didUpdateWidget(old);
    if (widget.active && _t == null) _start();
    if (!widget.active) {
      _t?.cancel();
      _t = null;
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 4; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeInOut,
              width: 3,
              height: widget.height * (widget.active ? _h[i] : 0.3),
              decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(1)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Counts up to [value] once. Kept for the two moments it means something:
/// a vote landing and a match score being revealed.
class CountUp extends StatelessWidget {
  const CountUp(
    this.value, {
    super.key,
    required this.style,
    this.suffix = '',
    this.duration = const Duration(milliseconds: 900),
  });
  final num value;
  final TextStyle style;
  final String suffix;
  final Duration duration;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value.toDouble()),
    duration: duration,
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => Text('${v.round()}$suffix', style: style),
  );
}

class Ring extends StatelessWidget {
  Ring({super.key, required this.value, this.size = 56, this.stroke = 5, Color? color, Color? track, this.child})
    : color = color ?? C.ink,
      track = track ?? C.line;
  final double value; // 0..1
  final double size;
  final double stroke;
  final Color color;
  final Color track;
  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(
      painter: _RingPainter(value, stroke, color, track),
      child: Center(child: child),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.stroke, this.color, this.track);
  final double v, stroke;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, p..color = track);
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color;
}

/// Wordmark with a four-bar signal mark.
class Logo extends StatelessWidget {
  Logo({super.key, this.size = 22, Color? text, Color? mark}) : text = text ?? C.ink, mark = mark ?? C.accent;
  final double size;
  final Color text, mark;

  @override
  Widget build(BuildContext context) {
    const hs = [0.45, 0.9, 0.62, 1.0];
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          height: size,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) SizedBox(width: size * 0.09),
                Container(
                  width: size * 0.16,
                  height: size * hs[i],
                  decoration: BoxDecoration(color: mark, borderRadius: BorderRadius.circular(size * 0.08)),
                ),
              ],
            ],
          ),
        ),
        SizedBox(width: size * 0.36),
        Text(
          'vibesync',
          style: T.display(size * 1.05, color: text, w: FontWeight.w800),
        ),
      ],
    );
  }
}

/// A plain dot. It sits still; the equalizer is what moves.
class LiveDot extends StatelessWidget {
  const LiveDot({super.key, this.color = C.accent, this.size = 8});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(size * 0.35),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.22), shape: BoxShape.circle),
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    ),
  );
}

// ---------------------------------------------------------------- tabs

/// An iOS segmented control: a grey track with the selected segment raised in white.
class Tabs extends StatelessWidget {
  const Tabs({super.key, required this.labels, required this.index, required this.onChanged, this.ink});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  /// Set when the control sits on a coloured ground: it is drawn in that ink instead.
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final track = ink?.withValues(alpha: 0.14) ?? C.fill;
    final knob = ink ?? C.knob;
    final onKnob = ink == null ? C.ink : (ink!.computeLuminance() > 0.5 ? C.ink : Colors.white);
    return Padding(
      padding: const EdgeInsets.fromLTRB(S.pad, 4, S.pad, 8),
      child: Container(
        height: 34,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(color: track, borderRadius: BorderRadius.circular(9)),
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth / labels.length;
            return Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: w * index,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: knob,
                      borderRadius: BorderRadius.circular(7),
                      boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 4, offset: Offset(0, 2))],
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < labels.length; i++)
                      Expanded(
                        child: Pressable(
                          onTap: () => onChanged(i),
                          child: Center(
                            child: Text(
                              labels[i],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.body(
                                13,
                                color: i == index ? onKnob : (ink ?? C.ink),
                                w: i == index ? FontWeight.w600 : FontWeight.w500,
                                h: 1.1,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- vote bar

/// Two-sided result bar. Sits at 50/50 until [revealed], then settles to the real split
/// with a small overshoot, like something with weight.
class VoteBar extends StatelessWidget {
  const VoteBar({
    super.key,
    required this.fracA,
    required this.revealed,
    this.height = 8,
    this.colorA = C.ember,
    this.colorB = C.cobalt,
  });
  final double fracA;
  final bool revealed;
  final double height;
  final Color colorA, colorB;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: revealed ? fracA : 0.5),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutBack,
      builder: (_, f, _) => LayoutBuilder(
        builder: (_, c) {
          final inner = c.maxWidth - 3;
          final wA = (inner * f).clamp(0.0, inner);
          final wB = inner - wA;
          return Row(
            children: [
              Container(
                width: wA,
                height: height,
                decoration: BoxDecoration(
                  color: revealed ? colorA : colorA.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.horizontal(left: Radius.circular(height / 2)),
                ),
              ),
              const SizedBox(width: 3),
              Container(
                width: wB,
                height: height,
                decoration: BoxDecoration(
                  color: revealed ? colorB : colorB.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.horizontal(right: Radius.circular(height / 2)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// "1 vote", "3,452 votes".
String votesLabel(int n) => '${thousands(n)} ${n == 1 ? 'vote' : 'votes'}';

String compact(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(n >= 10000 ? 0 : 1)}k' : '$n';

String thousands(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// A small lime pill at the bottom of the screen.
void toast(BuildContext context, String text, {double bottom = 24}) =>
    toastOn(ScaffoldMessenger.of(context), text, bottom: bottom);

/// Same, for when the screen that asked for it has already closed: grab the messenger first.
void toastOn(ScaffoldMessengerState messenger, String text, {double bottom = 24}) {
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(
          text,
          style: T.body(14, color: Colors.white, w: FontWeight.w600),
        ),
        backgroundColor: const Color(0xF21C1C1E),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: EdgeInsets.fromLTRB(40, 0, 40, bottom),
      ),
    );
}

// ---------------------------------------------------------------- time

const _monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// 14:32
String clockLabel(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// "Today", "Yesterday" or "12 Dec".
String dayLabel(DateTime t) {
  final now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(t.year, t.month, t.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  return '${t.day} ${_monthNames[t.month - 1]}';
}

/// What the chat list shows on the right: the time today, otherwise the day.
String chatStamp(DateTime t) => dayLabel(t) == 'Today' ? clockLabel(t) : dayLabel(t);
