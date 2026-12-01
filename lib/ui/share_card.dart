import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../app/env.dart';
import '../app/theme.dart';
import '../logic/ranks.dart';
import 'kit.dart';

/// Adds the app link (when set) to a share message.
String withLink(String text) => Env.appLink.isEmpty ? text : '$text\n${Env.appLink}';

/// Plain-text share (invite codes etc.).
Future<void> shareText(BuildContext context, String text) async {
  final box = context.findRenderObject() as RenderBox?;
  await SharePlus.instance.share(ShareParams(text: withLink(text), sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size));
}

/// Shows a preview of [card] and shares it as a PNG image with [text].
Future<void> shareCard(BuildContext context, {required Widget card, required String text, String fileName = 'musclex.png'}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: context.mx.bg,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
  builder: (_) => _SharePreview(card: card, text: text, fileName: fileName),
);

class _SharePreview extends StatefulWidget {
  const _SharePreview({required this.card, required this.text, required this.fileName});
  final Widget card;
  final String text, fileName;

  @override
  State<_SharePreview> createState() => _SharePreviewState();
}

class _SharePreviewState extends State<_SharePreview> {
  final key = GlobalKey();
  bool busy = false;

  Future<void> share() async {
    setState(() => busy = true);
    try {
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes == null) throw Exception('Could not create the image');
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          text: withLink(widget.text),
          files: [XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png', name: widget.fileName)],
          fileNameOverrides: [widget.fileName],
          sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Txt('Share image', v: TV.h2),
          const SizedBox(height: 16),
          FittedBox(
            child: RepaintBoundary(key: key, child: widget.card),
          ),
          const SizedBox(height: 16),
          Btn('Share', icon: Icons.ios_share_rounded, loading: busy, onTap: share),
        ],
      ),
    ),
  );
}

/// Branded 4:5 card frame used by every share image. Always dark, so it looks the same everywhere.
class ShareFrame extends StatelessWidget {
  const ShareFrame({super.key, required this.accent, required this.children, this.footer});
  final Color accent;
  final List<Widget> children;
  final String? footer;

  static const bg = Color(0xFF0E0F0C), surface = Color(0xFF1B1D18), muted = Color(0xFF9DA294), text = Color(0xFFF4F6EF);

  @override
  Widget build(BuildContext context) => Container(
    width: 360,
    height: 450,
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(28),
      gradient: RadialGradient(center: const Alignment(1.1, -1.1), radius: 1.3, colors: [Color.alphaBlend(accent.withValues(alpha: 0.32), bg), bg]),
    ),
    child: DefaultTextStyle(
      style: const TextStyle(color: text, fontSize: 14, decoration: TextDecoration.none),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.bolt_rounded, size: 20, color: bg),
              ),
              const SizedBox(width: 8),
              const Text('MuscleX', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
            ],
          ),
          const SizedBox(height: 20),
          ...children,
          const Spacer(),
          if (footer != null) Text(footer!, style: const TextStyle(color: muted, fontSize: 12)),
        ],
      ),
    ),
  );
}

Widget shareStat(String label, String value) => Expanded(
  child: Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: ShareFrame.surface, borderRadius: BorderRadius.circular(14)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: ShareFrame.muted, fontSize: 11)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      ],
    ),
  ),
);

/// Strength summary: overall tier and top lifts.
class StrengthShareCard extends StatelessWidget {
  const StrengthShareCard({super.key, required this.accent, required this.name, required this.overall, required this.lifts, required this.level});
  final Color accent;
  final String name;
  final int? overall;
  final int level;

  /// (lift name, score)
  final List<(String, int)> lifts;

  @override
  Widget build(BuildContext context) {
    final t = overall == null ? null : tierFor(overall!);
    return ShareFrame(
      accent: t?.color ?? accent,
      footer: 'Scores 1–1000, adjusted for body weight and sex',
      children: [
        Text(name, style: const TextStyle(color: ShareFrame.muted, fontSize: 14)),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(Icons.shield_rounded, size: 52, color: t?.color ?? ShareFrame.muted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t?.name ?? 'Unranked', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, height: 1), maxLines: 1),
                  Text(overall == null ? 'Overall strength' : 'Overall strength · $overall', style: const TextStyle(color: ShareFrame.muted), maxLines: 1),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        for (final l in lifts.take(4))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: ShareFrame.surface, borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l.$1,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    tierFor(l.$2).name,
                    style: TextStyle(color: tierFor(l.$2).color, fontWeight: FontWeight.w700),
                  ),
                  Text('  ${l.$2}', style: const TextStyle(color: ShareFrame.muted)),
                ],
              ),
            ),
          ),
        Text(
          'Level $level',
          style: TextStyle(color: accent, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}

/// Workout summary: stats, records and rank-ups.
class WorkoutShareCard extends StatelessWidget {
  const WorkoutShareCard({
    super.key,
    required this.accent,
    required this.title,
    required this.date,
    required this.stats,
    required this.highlights,
    this.streak,
  });
  final Color accent;
  final String title, date;

  /// (label, value) — up to 3.
  final List<(String, String)> stats;

  /// Short lines such as "New PR · Bench press 100 kg × 5".
  final List<String> highlights;
  final int? streak;

  @override
  Widget build(BuildContext context) => ShareFrame(
    accent: accent,
    footer: date,
    children: [
      Text(
        'WORKOUT COMPLETE',
        style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2),
      ),
      const SizedBox(height: 6),
      Text(title, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, height: 1.05), maxLines: 2),
      const SizedBox(height: 16),
      Row(
        children: [
          for (final (i, s) in stats.take(3).indexed) ...[if (i > 0) const SizedBox(width: 8), shareStat(s.$1, s.$2)],
        ],
      ),
      const SizedBox(height: 14),
      for (final h in highlights.take(3))
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Icon(Icons.star_rounded, size: 18, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  h,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      if (streak != null && streak! > 0)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              const Icon(Icons.local_fire_department_rounded, size: 20, color: Color(0xFFFF8A4C)),
              const SizedBox(width: 6),
              Text(
                '$streak-day streak',
                style: const TextStyle(color: Color(0xFFFF8A4C), fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
    ],
  );
}
