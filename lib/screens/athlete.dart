import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/nutrition.dart';
import '../ui/kit.dart';

class AthleteScreen extends StatefulWidget {
  const AthleteScreen({super.key, required this.userId});
  final String userId;

  @override
  State<AthleteScreen> createState() => _AthleteScreenState();
}

class _AthleteScreenState extends State<AthleteScreen> {
  Map<String, dynamic>? a;
  bool loading = true, following = false;
  int followers = 0;
  String? error;

  @override
  void initState() {
    super.initState();
    Repo.athleteProfile(widget.userId)
        .then((r) {
          if (!mounted) return;
          setState(() {
            a = r;
            following = (r?['is_following'] as bool?) ?? false;
            followers = (r?['followers'] as num?)?.toInt() ?? 0;
            loading = false;
          });
        })
        .catchError((Object e) {
          if (mounted) {
            setState(() {
              error = errorText(e);
              loading = false;
            });
          }
        });
  }

  Future<void> toggleFollow() async {
    setState(() {
      following = !following;
      followers += following ? 1 : -1;
    });
    try {
      await Repo.follow(widget.userId, following);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        following = !following;
        followers += following ? 1 : -1;
      });
      showSnack(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final units = context.watch<AppSettings>().units;
    final x = a;
    if (loading) {
      return const MxPage(
        children: [
          Header('Athlete', back: true),
          Center(child: CircularProgressIndicator()),
        ],
      );
    }
    if (x == null) {
      return MxPage(
        children: [const Header('Athlete', back: true), ErrorNote(error), if (error == null) const Txt('This athlete’s journey is private.', muted: true)],
      );
    }
    final name = x['name'] as String;
    final isMe = x['is_me'] as bool? ?? false;
    final streak = (x['streak'] as num).toInt();
    final active = ((x['active_days'] as List?) ?? []).cast<String>().toSet();
    final records = ((x['records'] as List?) ?? []).cast<Map>();
    final today = todayKey();
    final start = mondayOf(addDays(today, -77));

    Widget count(String n, String label) =>
        Col([Txt(n, v: TV.number, size: 18, align: TextAlign.center), Txt(label, v: TV.small, muted: true, align: TextAlign.center)], gap: 0);

    return MxPage(
      children: [
        const Header('', back: true),
        Center(child: Avatar(name, size: 88, seed: widget.userId)),
        Txt(name, v: TV.title, size: 26, align: TextAlign.center),
        Txt('${goalOf(x['goal'] as String).short} · ${x['level']} · ${x['days_per_week']} days/week', muted: true, align: TextAlign.center),
        RowX([
          Expanded(child: count(fmtNum(followers), 'followers')),
          Expanded(child: count(fmtNum((x['following'] as num).toInt()), 'following')),
          Expanded(child: count(fmtNum((x['workouts'] as num).toInt()), 'workouts')),
        ]),
        if (!isMe) Btn(following ? 'Following' : 'Follow', kind: following ? BtnKind.secondary : BtnKind.primary, onTap: toggleFollow),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: c.flameSoft, borderRadius: BorderRadius.circular(20)),
          child: RowX([
            Icon(Icons.local_fire_department_rounded, size: 36, color: c.flame),
            Expanded(
              child: Txt(streak > 0 ? '$streak-day streak' : 'No active streak', v: TV.h2, color: c.flame),
            ),
          ], gap: 14),
        ),
        const Txt('Last 12 weeks', v: TV.h2, size: 18),
        Box(
          child: Semantics(
            label: '${active.length} active days in the last 12 weeks',
            excludeSemantics: true,
            child: Row(
              children: [
                for (var w = 0; w < 12; w++) ...[
                  if (w > 0) const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      children: [
                        for (var d = 0; d < 7; d++) ...[
                          if (d > 0) const SizedBox(height: 4),
                          Builder(
                            builder: (context) {
                              final day = addDays(start, w * 7 + d);
                              final future = day.compareTo(today) > 0;
                              return AspectRatio(
                                aspectRatio: 1,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: future
                                        ? Colors.transparent
                                        : active.contains(day)
                                        ? c.accentInk
                                        : c.surface2,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (records.isNotEmpty) ...[
          const Txt('Personal records', v: TV.h2, size: 18),
          for (final r in records)
            Box(
              padding: const EdgeInsets.all(14),
              radius: 16,
              child: RowX([
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.star_outline_rounded, color: c.accentInk),
                ),
                Expanded(child: Txt('${r['exercise']}', v: TV.bodyStrong)),
                Txt(fmtWeight((r['weight_kg'] as num).toDouble(), units), v: TV.number, size: 18),
              ], gap: 14),
            ),
        ],
      ],
    );
  }
}
