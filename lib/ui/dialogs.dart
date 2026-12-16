import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ssh/session.dart';
import '../theme.dart';
import 'motion.dart';

/// Dialogs a connection needs, shown on top of whatever page is open.
class DialogSessionUi implements SessionUi {
  final GlobalKey<NavigatorState> nav;
  DialogSessionUi(this.nav);

  @override
  Future<HostKeyAnswer> verifyHostKey(HostKeyAsk ask) async {
    final ctx = nav.currentContext;
    if (ctx == null) return HostKeyAnswer.reject;
    final r = await showAppDialog<HostKeyAnswer>(context: ctx, barrierDismissible: false, builder: (_) => _HostKeyDialog(ask));
    return r ?? HostKeyAnswer.reject;
  }

  @override
  Future<String?> askSecret({required String title, required String prompt, bool secret = true}) async {
    final ctx = nav.currentContext;
    if (ctx == null) return null;
    return promptText(ctx, title: title, label: prompt, secret: secret, action: 'Continue');
  }
}

class _HostKeyDialog extends StatelessWidget {
  final HostKeyAsk ask;
  const _HostKeyDialog(this.ask);

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final changed = ask.previous != null;
    final mono = TextStyle(fontFamily: 'CascadiaMono', fontSize: 12.5, color: p.text);
    return AlertDialog(
      icon: Icon(changed ? Icons.gpp_maybe_rounded : Icons.fingerprint_rounded, color: changed ? p.red : p.accent, size: 32),
      title: Text(changed ? 'Server key changed' : 'New server', textAlign: TextAlign.center),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            changed
                ? 'The key of ${ask.host}:${ask.port} is not the one you trusted before. This happens after a reinstall — or when someone is in the middle. Only continue if you expected it.'
                : 'This is the first connection to ${ask.host}:${ask.port}. Check the fingerprint with the server owner if you can.',
            style: TextStyle(color: p.dim, height: 1.4),
          ),
          const SizedBox(height: 14),
          Text(ask.keyType, style: TextStyle(color: p.dim, fontSize: 12)),
          const SizedBox(height: 4),
          if (changed) ...[
            Text('Before', style: TextStyle(color: p.red, fontSize: 12, fontWeight: FontWeight.w600)),
            SelectableText(ask.previous!, style: mono),
            const SizedBox(height: 8),
            Text('Now', style: TextStyle(color: p.amber, fontSize: 12, fontWeight: FontWeight.w600)),
          ],
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: p.control, borderRadius: BorderRadius.circular(8), border: Border.all(color: p.border)),
            child: SelectableText(ask.fingerprint, style: mono),
          ),
        ]),
      ),
      actionsAlignment: MainAxisAlignment.end,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, HostKeyAnswer.reject), child: Text('Cancel', style: TextStyle(color: p.dim))),
        TextButton(onPressed: () => Navigator.pop(context, HostKeyAnswer.once), child: const Text('Once')),
        FilledButton(
          style: changed ? FilledButton.styleFrom(backgroundColor: p.red, foregroundColor: Colors.white, minimumSize: const Size(0, 40)) : FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => Navigator.pop(context, HostKeyAnswer.trust),
          child: Text(changed ? 'Replace & trust' : 'Trust'),
        ),
      ],
    );
  }
}

Future<String?> promptText(
  BuildContext context, {
  required String title,
  String label = '',
  String initial = '',
  bool secret = false,
  String action = 'Save',
  int maxLines = 1,
  TextInputType? keyboard,
}) {
  return showAppDialog<String>(
    context: context,
    builder: (ctx) => _PromptDialog(title: title, label: label, initial: initial, secret: secret, action: action, maxLines: maxLines, keyboard: keyboard),
  );
}

class _PromptDialog extends StatefulWidget {
  final String title, label, initial, action;
  final bool secret;
  final int maxLines;
  final TextInputType? keyboard;
  const _PromptDialog({required this.title, required this.label, required this.initial, required this.secret, required this.action, required this.maxLines, this.keyboard});

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  late final c = TextEditingController(text: widget.initial);
  bool hide = true;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (widget.label.isNotEmpty) ...[Text(widget.label, style: TextStyle(color: p.dim)), const SizedBox(height: 12)],
        TextField(
          controller: c,
          autofocus: true,
          obscureText: widget.secret && hide,
          maxLines: widget.secret ? 1 : widget.maxLines,
          keyboardType: widget.keyboard,
          autocorrect: false,
          enableSuggestions: !widget.secret,
          onSubmitted: widget.maxLines == 1 ? (v) => Navigator.pop(context, v) : null,
          decoration: InputDecoration(
            suffixIcon: widget.secret ? IconButton(icon: SwapIcon(hide ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 20), onPressed: () => setState(() => hide = !hide)) : null,
          ),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel', style: TextStyle(color: p.dim))),
        FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 40)), onPressed: () => Navigator.pop(context, c.text), child: Text(widget.action)),
      ],
    );
  }
}

Future<bool> confirm(BuildContext context, {required String title, String body = '', String action = 'Delete', bool danger = true}) async {
  final p = Pal.of(context);
  final r = await showAppDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: body.isEmpty ? null : Text(body, style: TextStyle(color: p.dim, height: 1.4)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel', style: TextStyle(color: p.dim))),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40), backgroundColor: danger ? p.red : p.accent, foregroundColor: danger ? Colors.white : p.onAccent),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return r == true;
}

/// Leaving an editor whose changes are not saved (the desktop asks the same).
Future<bool> confirmDiscard(BuildContext context) =>
    confirm(context, title: 'Discard your changes?', body: 'What you changed here has not been saved.', action: 'Discard changes');

/// Saving over something that already exists: [what] names it, like `server “web-01”`.
Future<bool> confirmSave(BuildContext context, String what, {String body = 'What is saved now is replaced. With sync on, your other devices get the change too.'}) =>
    confirm(context, title: 'Save changes to $what?', body: body, action: 'Save changes', danger: false);

/// Wraps an editor page so the back button and the back gesture ask before throwing changes away.
/// Saving pops the route itself with `Navigator.pop`, which this does not stop.
class UnsavedGuard extends StatelessWidget {
  final bool Function() dirty;
  final Widget child;
  const UnsavedGuard({super.key, required this.dirty, required this.child});

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (did, _) async {
          if (did) return;
          if (!dirty() || await confirmDiscard(context)) {
            if (context.mounted) Navigator.of(context).pop();
          }
        },
        child: child,
      );
}

void toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));
}

Future<void> copyText(BuildContext context, String text, [String what = 'Copied']) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) toast(context, what);
}
