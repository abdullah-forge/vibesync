import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/safety.dart';
import 'bits.dart';

/// Asks why, then files the report. [evidence] is text the person saw (a message, a battle's
/// names), sent along because messages leave the server once delivered.
Future<void> showReportSheet(
  BuildContext context, {
  required ReportKind kind,
  required String targetId,
  required String title,
  String? evidence,
}) {
  final messenger = ScaffoldMessenger.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
    builder: (_) => _ReportSheet(
      kind: kind,
      targetId: targetId,
      title: title,
      evidence: evidence,
      messenger: messenger,
    ),
  );
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.kind,
    required this.targetId,
    required this.title,
    required this.evidence,
    required this.messenger,
  });
  final ReportKind kind;
  final String targetId, title;
  final String? evidence;
  final ScaffoldMessengerState messenger;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  String? _reason;
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final problem = await fileReport(
      kind: widget.kind,
      targetId: widget.targetId,
      reason: reason,
      note: _note.text,
      evidence: widget.evidence,
    );
    if (!mounted) return;
    if (problem != null) {
      setState(() {
        _busy = false;
        _error = problem;
      });
      return;
    }
    Navigator.of(context).pop();
    toastOn(widget.messenger, 'Thanks for telling us. The developer will look at it.');
  }

  @override
  Widget build(BuildContext context) {
    final what = switch (widget.kind) {
      ReportKind.user => 'this person',
      ReportKind.battle => 'this battle',
      ReportKind.message => 'this message',
    };
    OutlineInputBorder border(Color c) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c));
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
              Text('Report $what', style: T.display(26)),
              const SizedBox(height: 4),
              Text(widget.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.body(14, color: C.muted)),
              const SizedBox(height: 14),
              for (final e in kReportReasons.entries)
                Pressable(
                  dim: true,
                  onTap: () => setState(() => _reason = e.key),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: Row(
                      children: [
                        Expanded(child: Text(e.value, style: T.body(16, w: FontWeight.w600))),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _reason == e.key ? C.accent : Colors.transparent,
                            border: Border.all(color: _reason == e.key ? C.accent : C.faint, width: 2),
                          ),
                          child: _reason == e.key ? const Icon(Icons.check, size: 14, color: C.onAccent) : null,
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              TextField(
                controller: _note,
                maxLength: 300,
                maxLines: 3,
                minLines: 1,
                cursorColor: C.accent,
                style: T.body(15),
                decoration: InputDecoration(
                  hintText: 'Anything we should know (optional)',
                  hintStyle: T.body(15, color: C.faint),
                  counterStyle: T.body(11, color: C.faint),
                  filled: true,
                  fillColor: C.bg,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  enabledBorder: border(C.line),
                  focusedBorder: border(C.ink),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: T.body(14, color: C.ember, w: FontWeight.w600)),
              ],
              const SizedBox(height: 12),
              Opacity(
                opacity: _reason == null || _busy ? 0.4 : 1,
                child: Btn(
                  _busy ? 'Sending…' : 'Send report',
                  expand: true,
                  haptic: true,
                  onTap: _reason == null || _busy ? null : _send,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Reports go only to the developer, never to the person you report. '
                'A battle reported by three established accounts is hidden straight away.',
                style: T.body(12, color: C.faint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
