import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import '../app/theme.dart';

// ---- text ---------------------------------------------------------------------

enum TV { display, title, h2, body, bodyStrong, small, label, number }

class Txt extends StatelessWidget {
  const Txt(this.text, {super.key, this.v = TV.body, this.muted = false, this.color, this.maxLines, this.align, this.size});

  final String text;
  final TV v;
  final bool muted;
  final Color? color;
  final int? maxLines;
  final TextAlign? align;
  final double? size;

  static TextStyle style(BuildContext context, TV v, {Color? color, double? size}) {
    final c = context.mx;
    final col = color ?? c.text;
    TextStyle grotesk(double s, {FontWeight w = FontWeight.w700, double ls = 0}) =>
        GoogleFonts.spaceGrotesk(fontSize: size ?? s, fontWeight: w, letterSpacing: ls, color: col, height: 1.15);
    TextStyle inter(double s, {FontWeight w = FontWeight.w400, double ls = 0, double h = 1.4}) =>
        GoogleFonts.inter(fontSize: size ?? s, fontWeight: w, letterSpacing: ls, color: col, height: h);
    return switch (v) {
      TV.display => grotesk(40, ls: -1.2),
      TV.title => grotesk(28, ls: -0.5),
      TV.h2 => grotesk(20),
      TV.number => grotesk(20),
      TV.body => inter(15),
      TV.bodyStrong => inter(15, w: FontWeight.w600),
      TV.small => inter(13),
      TV.label => inter(12, w: FontWeight.w700, ls: 1),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    return Text(
      v == TV.label ? text.toUpperCase() : text,
      maxLines: maxLines,
      overflow: maxLines != null ? TextOverflow.ellipsis : null,
      textAlign: align,
      style: style(context, v, color: color ?? (muted ? c.muted : c.text), size: size),
    );
  }
}

// ---- layout -----------------------------------------------------------------

/// A page with the app background, safe area and optional sticky footer.
class MxPage extends StatelessWidget {
  const MxPage({super.key, required this.children, this.footer, this.onRefresh, this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 32)});

  final List<Widget> children;
  final Widget? footer;
  final Future<void> Function()? onRefresh;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: padding,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: 16), w],
      ],
    );
    return Scaffold(
      backgroundColor: context.mx.bg,
      body: SafeArea(
        bottom: footer == null,
        child: Column(
          children: [
            Expanded(
              child: onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list),
            ),
            ?footer,
          ],
        ),
      ),
    );
  }
}

class Footer extends StatelessWidget {
  const Footer({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.paddingOf(context).bottom),
    decoration: BoxDecoration(
      color: context.mx.nav,
      border: Border(top: BorderSide(color: context.mx.line)),
    ),
    child: child,
  );
}

class Box extends StatelessWidget {
  const Box({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.highlight = false, this.color, this.radius = 20, this.onTap});

  final Widget child;
  final EdgeInsets padding;
  final bool highlight;
  final Color? color;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? c.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: highlight ? c.accentInk : c.line),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(borderRadius: BorderRadius.circular(radius), onTap: onTap, child: box),
    );
  }
}

class Col extends StatelessWidget {
  const Col(this.children, {super.key, this.gap = 12, this.cross = CrossAxisAlignment.stretch});
  final List<Widget> children;
  final double gap;
  final CrossAxisAlignment cross;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: cross,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (i, w) in children.indexed) ...[if (i > 0) SizedBox(height: gap), w],
    ],
  );
}

class RowX extends StatelessWidget {
  const RowX(this.children, {super.key, this.gap = 12, this.cross = CrossAxisAlignment.center, this.main = MainAxisAlignment.start});
  final List<Widget> children;
  final double gap;
  final CrossAxisAlignment cross;
  final MainAxisAlignment main;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: cross,
    mainAxisAlignment: main,
    children: [
      for (final (i, w) in children.indexed) ...[if (i > 0) SizedBox(width: gap), w],
    ],
  );
}

class Header extends StatelessWidget {
  const Header(this.title, {super.key, this.subtitle, this.back = false, this.trailing});
  final String title;
  final String? subtitle;
  final bool back;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => RowX([
    if (back) RoundButton(icon: Icons.arrow_back_rounded, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
    Expanded(
      child: Col([Txt(title, v: back ? TV.h2 : TV.title), if (subtitle != null) Txt(subtitle!, v: TV.small, muted: true)], gap: 2),
    ),
    ?trailing,
  ]);
}

// ---- controls ---------------------------------------------------------------

enum BtnKind { primary, secondary, strong, ghost, danger }

class Btn extends StatelessWidget {
  const Btn(this.label, {super.key, this.onTap, this.kind = BtnKind.primary, this.icon, this.loading = false, this.height = 54, this.expand = true});

  final String label;
  final VoidCallback? onTap;
  final BtnKind kind;
  final IconData? icon;
  final bool loading, expand;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final off = onTap == null || loading;
    final (bg, fg) = switch (kind) {
      BtnKind.primary => off ? (c.surface2, c.muted) : (c.accent, c.onAccent),
      BtnKind.secondary => (c.surface, off ? c.muted : c.text),
      BtnKind.strong => (c.strong, c.onStrong),
      BtnKind.ghost => (Colors.transparent, c.accentInk),
      BtnKind.danger => (c.flameSoft, c.flame),
    };
    final child = loading
        ? SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg))
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 8)],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: fg),
                ),
              ),
            ],
          );
    return SizedBox(
      height: height,
      width: expand ? double.infinity : null,
      child: TextButton(
        onPressed: off ? null : onTap,
        style: TextButton.styleFrom(
          backgroundColor: bg,
          disabledBackgroundColor: bg,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: kind == BtnKind.secondary ? BorderSide(color: c.line) : BorderSide.none,
          ),
        ),
        child: child,
      ),
    );
  }
}

class RoundButton extends StatelessWidget {
  const RoundButton({super.key, required this.icon, required this.label, this.onTap, this.filled = false});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: filled ? c.accent : c.surface,
        shape: CircleBorder(side: BorderSide(color: filled ? Colors.transparent : c.line)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(dimension: 44, child: Icon(icon, size: 20, color: filled ? c.onAccent : c.text)),
        ),
      ),
    );
  }
}

class ChipBtn extends StatelessWidget {
  const ChipBtn(this.label, {super.key, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.accent : c.surface,
        shape: StadiumBorder(side: BorderSide(color: selected ? Colors.transparent : c.line)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            child: Txt(label, v: TV.bodyStrong, size: 14, color: selected ? c.onAccent : c.text),
          ),
        ),
      ),
    );
  }
}

class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.options, required this.value, required this.onChanged});
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.line),
      ),
      child: Row(
        children: [
          for (final (i, o) in options.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                button: true,
                selected: o.$1 == value,
                child: Material(
                  color: o.$1 == value ? c.strong : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => onChanged(o.$1),
                    child: Container(
                      height: 44,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Txt(o.$2, v: TV.bodyStrong, size: 13, maxLines: 1, color: o.$1 == value ? c.onStrong : c.muted),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class OptionCard extends StatelessWidget {
  const OptionCard({super.key, required this.title, this.desc, required this.selected, required this.onTap});
  final String title;
  final String? desc;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? c.accentSoft : c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: selected ? c.accentInk : c.line, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Col([Txt(title, v: TV.bodyStrong), if (desc != null) Txt(desc!, v: TV.small, muted: true)], gap: 2),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: selected ? c.accentInk : c.muted, width: selected ? 7 : 2),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Stepper2 extends StatelessWidget {
  const Stepper2({super.key, required this.label, required this.value, this.unit, required this.onDec, required this.onInc});
  final String label, value;
  final String? unit;
  final VoidCallback onDec, onInc;

  @override
  Widget build(BuildContext context) => Box(
    padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
    child: Row(
      children: [
        Expanded(
          child: Col([
            Txt(label, v: TV.small, muted: true),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: value, style: Txt.style(context, TV.title)),
                  if (unit != null)
                    TextSpan(
                      text: ' $unit',
                      style: Txt.style(context, TV.body, color: context.mx.muted),
                    ),
                ],
              ),
            ),
          ], gap: 2),
        ),
        SquareButton(label: 'Decrease ${label.toLowerCase()}', text: '−', onTap: onDec),
        const SizedBox(width: 8),
        SquareButton(label: 'Increase ${label.toLowerCase()}', text: '+', onTap: onInc),
      ],
    ),
  );
}

class SquareButton extends StatelessWidget {
  const SquareButton({super.key, required this.label, this.text, this.icon, required this.onTap, this.size = 48, this.danger = false});
  final String label;
  final String? text;
  final IconData? icon;
  final VoidCallback onTap;
  final double size;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: danger ? c.flameSoft : c.surface2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: danger ? BorderSide.none : BorderSide(color: c.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox.square(
            dimension: size,
            child: Center(
              child: icon != null ? Icon(icon, size: 20, color: danger ? c.flame : c.text) : Txt(text ?? '', v: TV.h2),
            ),
          ),
        ),
      ),
    );
  }
}

class Bar extends StatelessWidget {
  const Bar({super.key, required this.value, this.color, this.height = 8});
  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height / 2),
    child: LinearProgressIndicator(
      value: value.isFinite ? value.clamp(0, 1) : 0,
      minHeight: height,
      backgroundColor: context.mx.surface2,
      color: color ?? context.mx.accentInk,
    ),
  );
}

class Toggle extends StatelessWidget {
  const Toggle({super.key, required this.value, required this.onChanged, required this.label});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: Switch(
      value: value,
      onChanged: onChanged,
      activeTrackColor: context.mx.accentInk,
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      inactiveTrackColor: context.mx.line,
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
  );
}

class Field extends StatelessWidget {
  const Field({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.keyboard,
    this.obscure = false,
    this.onChanged,
    this.autofill,
    this.autofocus = false,
    this.textInputAction,
  });
  final String label;
  final TextEditingController? controller;
  final String? hint;
  final TextInputType? keyboard;
  final bool obscure, autofocus;
  final ValueChanged<String>? onChanged;
  final Iterable<String>? autofill;
  final TextInputAction? textInputAction;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    return Col([
      Txt(label, v: TV.small, muted: true),
      TextField(
        controller: controller,
        keyboardType: keyboard,
        obscureText: obscure,
        onChanged: onChanged,
        autofillHints: autofill,
        autofocus: autofocus,
        textInputAction: textInputAction,
        style: Txt.style(context, TV.body, size: 16),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: Txt.style(context, TV.body, color: c.muted, size: 16),
          filled: true,
          fillColor: c.surface,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: c.line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: c.accentInk, width: 2),
          ),
        ),
      ),
    ], gap: 6);
  }
}

class ErrorNote extends StatelessWidget {
  const ErrorNote(this.message, {super.key});
  final String? message;

  @override
  Widget build(BuildContext context) {
    if (message == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: context.mx.flameSoft, borderRadius: BorderRadius.circular(12)),
        child: Txt(message!, v: TV.small, color: context.mx.flame),
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 44, this.seed});
  final String name;
  final double size;
  final String? seed;

  static const _tints = [Color(0xFFC6F432), Color(0xFFFF8A4C), Color(0xFF7CC8FF), Color(0xFFE9B8FF), Color(0xFF5EEAD4), Color(0xFFFFD43B)];

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    final initials = parts.isEmpty ? '?' : parts.take(2).map((s) => s[0].toUpperCase()).join();
    final tint = _tints[(seed ?? name).codeUnits.fold<int>(0, (a, b) => a + b) % _tints.length];
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
        child: Txt(initials, v: TV.h2, size: size * 0.36, color: const Color(0xFF0E0F0C)),
      ),
    );
  }
}

void showSnack(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));

String errorText(Object e) {
  final s = e.toString();
  if (s.contains('SocketException') || s.contains('ClientException') || s.contains('TimeoutException')) {
    return 'No connection. Check your internet and try again.';
  }
  final m = RegExp(r'message: ([^,)]+)').firstMatch(s);
  return m?.group(1) ?? 'Something went wrong. Please try again.';
}
