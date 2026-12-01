import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../data/repo.dart';
import '../logic/ranks.dart';
import '../ui/game.dart';
import '../ui/kit.dart';

typedef Medal = ({String id, String title, String description, int goal, int progress, DateTime? earnedAt});

const _medalIcons = <String, IconData>{
  'first_workout': Icons.flag_rounded,
  'workouts_10': Icons.fitness_center_rounded,
  'workouts_50': Icons.fitness_center_rounded,
  'workouts_100': Icons.fitness_center_rounded,
  'streak_7': Icons.local_fire_department_rounded,
  'streak_30': Icons.local_fire_department_rounded,
  'streak_100': Icons.local_fire_department_rounded,
  'gold_lift': Icons.shield_rounded,
  'diamond_lift': Icons.diamond_rounded,
  'volume_10t': Icons.stacked_bar_chart_rounded,
  'volume_100t': Icons.stacked_bar_chart_rounded,
  'food_7': Icons.restaurant_rounded,
  'followers_5': Icons.group_rounded,
  'level_10': Icons.military_tech_rounded,
};

const _xpRules = [
  ('Finish a workout', 100),
  ('New best on a lift', 25),
  ('Each set logged', 5),
  ('Weigh-in', 10),
  ('Tick a habit', 10),
  ('Share a post', 10),
  ('Log a meal', 5),
  ('Reach your water goal', 20),
  ('Earn a medal', 100),
  ('Finish a weekly challenge', 100),
];

class AchievementsScreen extends StatefulWidget {
  const AchievementsScreen({super.key});

  @override
  State<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends State<AchievementsScreen> {
  ({int xp, int xpToday, int? overall})? stats;
  List<Medal> medals = [];
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      // Medals first: checking them can award XP, which the stats then include.
      final m = await Repo.medals();
      final s = await Repo.myStats();
      if (!mounted) return;
      setState(() {
        medals = m;
        stats = s;
        error = null;
        loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          error = errorText(e);
          loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final earned = medals.where((m) => m.earnedAt != null).toList();
    final locked = medals.where((m) => m.earnedAt == null).toList()..sort((a, b) => (b.progress / b.goal).compareTo(a.progress / a.goal));
    final l = levelFor(stats?.xp ?? 0);
    return MxPage(
      onRefresh: load,
      children: [
        const Header('Achievements', back: true),
        ErrorNote(error),
        if (loading)
          const Center(
            child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()),
          ),
        if (stats != null) ...[
          LevelCard(xp: stats!.xp, xpToday: stats!.xpToday, overall: stats!.overall),
          Txt('${fmtInt(stats!.xp)} XP in total · level ${l.level + 1} at ${fmtInt(xpForLevel(l.level + 1))} XP', v: TV.small, muted: true),
          RowX([const Expanded(child: Txt('Medals', v: TV.h2)), Txt('${earned.length} of ${medals.length}', v: TV.small, muted: true)]),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.95,
            children: [
              for (final m in [...earned, ...locked]) _MedalTile(m),
            ],
          ),
          const Txt('How to earn XP', v: TV.h2),
          Box(
            child: Col([
              for (final r in _xpRules) RowX([Expanded(child: Txt(r.$1, v: TV.body)), Txt('+${r.$2}', v: TV.bodyStrong, color: c.accentInk)]),
              const Txt(
                'Daily quests add 30–60 XP each; weekly challenges 100–200. Sets, meals and lift bests have daily limits so XP stays fair.',
                v: TV.small,
                muted: true,
              ),
            ], gap: 10),
          ),
        ],
      ],
    );
  }
}

class _MedalTile extends StatelessWidget {
  const _MedalTile(this.m);
  final Medal m;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final got = m.earnedAt != null;
    return Semantics(
      label: '${m.title}, ${got ? 'earned' : '${m.progress} of ${m.goal}'}. ${m.description}',
      child: ExcludeSemantics(
        child: Box(
          highlight: got,
          child: Col([
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(shape: BoxShape.circle, color: got ? c.accentInk : c.surface2),
              child: Icon(_medalIcons[m.id] ?? Icons.emoji_events_rounded, color: got ? c.bg : c.muted, size: 24),
            ),
            Txt(m.title, v: TV.bodyStrong, maxLines: 1),
            Txt(m.description, v: TV.small, muted: true, maxLines: 2),
            const Spacer(),
            if (got)
              Txt('Earned ${DateFormat('d MMM y').format(m.earnedAt!.toLocal())}', v: TV.small, color: c.accentInk)
            else ...[
              Bar(value: m.progress / m.goal, height: 6),
              Txt('${fmtInt(m.progress.clamp(0, m.goal))} / ${fmtInt(m.goal)}', v: TV.small, muted: true),
            ],
          ], gap: 6),
        ),
      ),
    );
  }
}
