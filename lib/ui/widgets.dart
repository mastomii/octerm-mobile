import 'package:flutter/material.dart';

import '../model.dart';
import '../theme.dart';
import 'motion.dart';
import 'osicon.dart';

/// Small uppercase label above a group of rows, like the desktop's "GROUPS" / "SERVERS".
class SectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionLabel(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 8),
      child: Row(
        children: [
          Text(
            text.toUpperCase(),
            style: TextStyle(fontSize: 11.5, letterSpacing: 0.8, fontWeight: FontWeight.w600, color: p.faint),
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

/// A bordered card row. It eases in the first time it shows ([index] staggers a list) and gives a
/// little under the finger.
class Tile extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final int index;
  const Tile({super.key, required this.child, this.onTap, this.onLongPress, this.padding = const EdgeInsets.all(14), this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 10), this.index = 0});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Entrance(
      index: index,
      child: Padding(
        padding: margin,
        child: PressScale(
          builder: (context, highlight) => Material(
            color: p.elevated,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: p.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              onLongPress: onLongPress,
              onHighlightChanged: onTap == null && onLongPress == null ? null : highlight,
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// A tinted square with an icon. A new icon or colour animates in.
class IconBox extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconBox(this.icon, {super.key, required this.color, this.size = 40});

  @override
  Widget build(BuildContext context) {
    // Always its own square, also where the parent stretches it (a ListView row).
    return Align(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: 1,
      heightFactor: 1,
      child: AnimatedContainer(
      duration: Motion.medium,
      curve: Motion.curve,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Center(child: SwapIcon(icon, color: color, size: size * 0.5)),
      ),
    );
  }
}

/// Operating-system mark for a server once it has told us its OS, its initials before that
/// (as on the desktop).
class HostAvatar extends StatelessWidget {
  final Host host;
  final double size;
  const HostAvatar(this.host, {super.key, this.size = 40});

  /// Two letters for a tile: the initials of the first two words, or the first two letters.
  static String monogram(String label) {
    final words = label.split(RegExp(r'[^A-Za-z0-9]+')).where((w) => w.isNotEmpty).toList();
    if (words.length >= 2) return '${words[0][0]}${words[1][0]}'.toUpperCase();
    if (words.isEmpty) return '#';
    final w = words[0];
    return w.length == 1 ? w.toUpperCase() : '${w[0].toUpperCase()}${w[1].toLowerCase()}';
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fam = OsIcon.family(host.os);
    final color = fam == null ? p.accent : OsIcon.color(fam);
    final fill = Color.lerp(p.elevated, color, dark ? 0.16 : 0.12)!;
    if (host.id == 'local') {
      // The phone's own shell.
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(size * 0.28), border: Border.all(color: color.withValues(alpha: 0.30))),
        child: Icon(Icons.phone_android_rounded, size: size * 0.52, color: color),
      );
    }
    final tile = AnimatedContainer(
        duration: Motion.medium,
        curve: Motion.curve,
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(size * 0.28),
          border: Border.all(color: color.withValues(alpha: 0.30)),
        ),
        child: AnimatedSwitcher(
          duration: Motion.medium,
          transitionBuilder: (c, a) => ScaleTransition(scale: Tween(begin: 0.6, end: 1.0).animate(CurvedAnimation(parent: a, curve: Motion.curve)), child: FadeTransition(opacity: a, child: c)),
          child: fam != null
              ? OsMark(fam, key: ValueKey(fam), size: size * 0.56, color: color, bg: fill)
              : Text(
                  monogram(host.displayLabel),
                  key: const ValueKey('initials'),
                  style: TextStyle(fontFamily: 'SpaceGrotesk', fontWeight: FontWeight.w600, color: Color.lerp(color, p.text, 0.35), fontSize: size * 0.36),
                ),
        ),
      );
    return fam == null ? tile : Tooltip(message: OsIcon.name(fam), child: tile);
  }
}

/// The OS of a connected server as a small pill: its mark and name.
class OsPill extends StatelessWidget {
  final String os;
  const OsPill(this.os, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final fam = OsIcon.family(os);
    if (os.isEmpty) return const SizedBox.shrink();
    return PopIn(
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 2, 8, 2),
        decoration: BoxDecoration(color: p.control, borderRadius: BorderRadius.circular(11), border: Border.all(color: p.border)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (fam != null) ...[OsMark(fam, size: 13, bg: p.control), const SizedBox(width: 5)],
          Text(fam != null ? OsIcon.name(fam) : os, style: TextStyle(fontSize: 11.5, color: p.dim)),
        ]),
      ),
    );
  }
}

class TagChip extends StatelessWidget {
  final String tag;
  const TagChip(this.tag, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final c = p.tagColor(tag);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: p.control,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Flexible(child: Text(tag, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: p.text))),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.title, this.body = '', this.action});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Entrance(
          lift: 20,
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconBox(icon, color: p.accent, size: 56),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 18, fontWeight: FontWeight.w600, color: p.text),
              textAlign: TextAlign.center,
            ),
            if (body.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                body,
                style: TextStyle(color: p.dim, height: 1.4),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
        ),
      ),
    );
  }
}

class SearchField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hint;
  const SearchField({super.key, required this.controller, required this.onChanged, this.hint = 'Search'});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: Icon(Icons.search_rounded, color: p.faint, size: 20),
        ),
      ),
    );
  }
}

class NoMatches extends StatelessWidget {
  final String message;
  final VoidCallback onClear;
  const NoMatches(this.message, {super.key, required this.onClear});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(children: [
      Text(message, style: TextStyle(color: Pal.of(context).dim), textAlign: TextAlign.center),
      TextButton(onPressed: onClear, child: const Text('Clear filters')),
    ]),
  );
}

/// A status dot.
class Dot extends StatelessWidget {
  final Color color;
  final double size;

  /// A soft ring that keeps spreading out from the dot: something is live.
  final bool pulse;
  const Dot(this.color, {super.key, this.size = 8, this.pulse = false});

  @override
  Widget build(BuildContext context) {
    final dot = AnimatedContainer(
      duration: Motion.medium,
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    if (!pulse || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) return dot;
    return _Pulse(color: color, size: size, child: dot);
  }
}

class _Pulse extends StatefulWidget {
  final Color color;
  final double size;
  final Widget child;
  const _Pulse({required this.color, required this.size, required this.child});

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: widget.size,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          AnimatedBuilder(
            animation: c,
            builder: (_, _) {
              final t = Curves.easeOut.transform(c.value);
              return Transform.scale(
                scale: 1 + t * 1.6,
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color.withValues(alpha: 0.45 * (1 - t))),
                ),
              );
            },
          ),
          widget.child,
        ]),
      );
}

String ago(int ms) {
  if (ms <= 0) return 'never';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  if (d.inDays < 30) return '${d.inDays} d ago';
  final t = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
}

String bytesText(int n) {
  if (n < 1024) return '$n B';
  if (n < 1024 * 1024) return '${(n / 1024).toStringAsFixed(1)} KB';
  if (n < 1024 * 1024 * 1024) return '${(n / 1024 / 1024).toStringAsFixed(1)} MB';
  return '${(n / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}

/// Tags as chips: typing a comma (or pressing Enter) turns what was typed into a chip right away.
class TagInput extends StatefulWidget {
  final List<String> tags;
  final List<String> suggestions;
  final ValueChanged<List<String>> onChanged;
  final String label;
  const TagInput({super.key, required this.tags, required this.onChanged, this.suggestions = const [], this.label = 'Tags'});

  @override
  State<TagInput> createState() => TagInputState();
}

class TagInputState extends State<TagInput> {
  final c = TextEditingController();
  final focus = FocusNode();
  late List<String> tags = [...widget.tags];

  @override
  void initState() {
    super.initState();
    focus.addListener(() {
      if (!focus.hasFocus && c.text.trim().isNotEmpty) commit();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    c.dispose();
    focus.dispose();
    super.dispose();
  }

  void _add(Iterable<String> raw) {
    var changed = false;
    for (final t in raw.map((t) => t.trim()).where((t) => t.isNotEmpty)) {
      if (!tags.contains(t)) {
        tags.add(t);
        changed = true;
      }
    }
    if (changed) widget.onChanged([...tags]);
  }

  /// Adds whatever is still typed in the box. The form calls this before saving.
  List<String> commit() {
    _add([c.text]);
    c.clear();
    return [...tags];
  }

  void _onText(String v) {
    if (!v.contains(',')) {
      setState(() {});
      return;
    }
    final parts = v.split(',');
    final rest = parts.removeLast();
    setState(() => _add(parts));
    c.value = TextEditingValue(
      text: rest.trimLeft(),
      selection: TextSelection.collapsed(offset: rest.trimLeft().length),
    );
  }

  void _remove(String t) {
    setState(() => tags.remove(t));
    widget.onChanged([...tags]);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final q = c.text.trim().toLowerCase();
    final sugg = widget.suggestions.where((s) => !tags.contains(s) && (q.isEmpty || s.toLowerCase().contains(q))).take(8).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: focus.requestFocus,
          child: InputDecorator(
            isFocused: focus.hasFocus,
            isEmpty: tags.isEmpty && c.text.isEmpty,
            decoration: InputDecoration(labelText: widget.label, hintText: 'Type, then a comma', contentPadding: const EdgeInsets.fromLTRB(12, 14, 12, 10)),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final t in tags)
                  PopIn(
                    key: ValueKey(t),
                    child: InputChip(
                    label: Text(t),
                    avatar: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: p.tagColor(t), shape: BoxShape.circle),
                    ),
                    onDeleted: () => _remove(t),
                    deleteIcon: const Icon(Icons.close_rounded, size: 16),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    labelStyle: TextStyle(fontSize: 13, color: p.text),
                    backgroundColor: p.control,
                    side: BorderSide(color: p.border),
                  ),
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 80, maxWidth: 220),
                  child: IntrinsicWidth(
                    child: TextField(
                      controller: c,
                      focusNode: focus,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        isCollapsed: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 6),
                      ),
                      onChanged: _onText,
                      onSubmitted: (v) {
                        setState(() => _add([v]));
                        c.clear();
                        focus.requestFocus();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (sugg.isNotEmpty && focus.hasFocus) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in sugg)
                ActionChip(
                  label: Text(s),
                  avatar: Icon(Icons.add_rounded, size: 16, color: p.dim),
                  visualDensity: VisualDensity.compact,
                  labelStyle: TextStyle(fontSize: 12.5, color: p.dim),
                  onPressed: () {
                    setState(() => _add([s]));
                    c.clear();
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}
