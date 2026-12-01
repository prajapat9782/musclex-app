import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../ui/game.dart';
import '../ui/kit.dart';

const _icons = <String, IconData>{
  'workouts4': Icons.fitness_center_rounded,
  'sets60': Icons.stacked_line_chart_rounded,
  'tonnes20': Icons.stacked_bar_chart_rounded,
  'active7': Icons.local_fire_department_rounded,
  'food5': Icons.restaurant_rounded,
  'water5': Icons.water_drop_rounded,
  'weigh3': Icons.monitor_weight_outlined,
  'cheer10': Icons.celebration_rounded,
};

String _fmt(String id, int v) => id == 'tonnes20' ? '${fmtInt(v)} kg' : fmtInt(v);

String _endsIn(DateTime end) {
  final d = end.difference(DateTime.now());
  if (d.inDays >= 1) return '${d.inDays} day${d.inDays == 1 ? '' : 's'} left';
  if (d.inHours >= 1) return '${d.inHours} h left';
  return 'Ends soon';
}

/// This week's three community challenges.
class Challenges extends StatefulWidget {
  const Challenges({super.key});

  @override
  State<Challenges> createState() => ChallengesState();
}

class ChallengesState extends State<Challenges> {
  List<Challenge> items = [];
  bool loading = true;
  String? error, busy;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await Repo.weekChallenges();
      if (!mounted) return;
      setState(() {
        items = r;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> toggle(Challenge ch) async {
    setState(() => busy = ch.id);
    try {
      await Repo.joinChallenge(ch.id, !ch.joined);
      if (mounted) showSnack(context, ch.joined ? 'Left ${ch.title}' : 'Joined ${ch.title}. Good luck!');
      await load();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    }
    if (mounted) setState(() => busy = null);
  }

  void openBoard(Challenge ch) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.mx.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => _Board(ch),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    return Col([
      RowX([const Expanded(child: Txt('This week', v: TV.h2, size: 18)), if (items.isNotEmpty) Txt(_endsIn(items.first.endsAt), v: TV.small, muted: true)]),
      const Txt('Three new challenges every Monday. Join to appear on the board; finish one to earn its XP.', v: TV.small, muted: true),
      ErrorNote(error),
      if (loading)
        const Center(
          child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
        ),
      for (final ch in items)
        Box(
          highlight: ch.joined && ch.completed,
          onTap: () => openBoard(ch),
          child: Col([
            RowX([
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(12)),
                child: Icon(_icons[ch.id] ?? Icons.flag_rounded, color: c.accentInk),
              ),
              Expanded(
                child: Col([Txt(ch.title, v: TV.bodyStrong), Txt(ch.description, v: TV.small, muted: true)], gap: 2),
              ),
              Txt('+${ch.xp} XP', v: TV.small, color: c.accentInk),
            ], gap: 12),
            RowX([
              Expanded(child: Bar(value: ch.progress / ch.target, height: 6)),
              Txt('${_fmt(ch.id, ch.progress)} / ${_fmt(ch.id, ch.target)}', v: TV.small, muted: true),
            ], gap: 8),
            RowX([
              Icon(Icons.group_outlined, size: 16, color: c.muted),
              Expanded(child: Txt('${ch.participants} joined · tap for standings', v: TV.small, muted: true)),
              if (ch.joined && ch.completed)
                Txt('Done ✓ +${ch.xp} XP', v: TV.small, color: c.accentInk)
              else
                Btn(
                  ch.joined ? 'Leave' : 'Join',
                  kind: ch.joined ? BtnKind.ghost : BtnKind.primary,
                  height: 36,
                  expand: false,
                  loading: busy == ch.id,
                  onTap: () => toggle(ch),
                ),
            ], gap: 6),
            if (!ch.joined && ch.completed) const Txt('You’ve already hit this one. Join to claim the XP.', v: TV.small, muted: true),
          ], gap: 12),
        ),
    ]);
  }
}

class _Board extends StatefulWidget {
  const _Board(this.ch);
  final Challenge ch;

  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  List<({int rank, String userId, String name, String? country, int value, bool isMe})>? rows;
  String? error;

  @override
  void initState() {
    super.initState();
    Repo.challengeBoard(widget.ch.id)
        .then((r) {
          if (mounted) setState(() => rows = r);
        })
        .catchError((Object e) {
          if (mounted) setState(() => error = errorText(e));
        });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final ch = widget.ch;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.75,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Txt(ch.title, v: TV.h2),
          const SizedBox(height: 4),
          Txt('${ch.description} · ${_endsIn(ch.endsAt)}', v: TV.small, muted: true),
          const SizedBox(height: 16),
          ErrorNote(error),
          if (rows == null && error == null) const Center(child: CircularProgressIndicator()),
          if (rows != null && rows!.isEmpty) const Txt('No one has joined yet. Be the first!', muted: true),
          for (final r in rows ?? const <({int rank, String userId, String name, String? country, int value, bool isMe})>[])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Box(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                radius: 16,
                highlight: r.isMe,
                onTap: r.isMe
                    ? null
                    : () {
                        Navigator.pop(context);
                        context.push('/athlete/${r.userId}');
                      },
                child: RowX([
                  SizedBox(
                    width: 34,
                    child: Txt('#${r.rank}', v: TV.bodyStrong, muted: true, align: TextAlign.center),
                  ),
                  Avatar(r.name, size: 36, seed: r.userId),
                  Expanded(child: Txt('${r.isMe ? 'You' : r.name}${r.country == null ? '' : '  ${flag(r.country)}'}', v: TV.bodyStrong, maxLines: 1)),
                  if (r.value >= ch.target) Icon(Icons.check_circle_rounded, size: 18, color: c.accentInk),
                  Txt(_fmt(ch.id, r.value), v: TV.bodyStrong),
                ], gap: 10),
              ),
            ),
        ],
      ),
    );
  }
}
