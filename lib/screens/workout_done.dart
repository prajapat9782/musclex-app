import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/nutrition.dart';
import '../logic/ranks.dart';
import '../ui/game.dart';
import '../ui/kit.dart';
import '../ui/share_card.dart';

class WorkoutSummary {
  const WorkoutSummary({
    required this.workoutId,
    required this.title,
    required this.duration,
    required this.volumeKg,
    required this.sets,
    required this.records,
    this.gains,
  });
  final String workoutId, title;
  final Duration duration;
  final double volumeKg;
  final int sets;

  /// (exercise, weight kg, reps) for each new personal record.
  final List<(String, double, int)> records;

  /// XP, rank-ups and medals from this workout (null if they couldn't be loaded).
  final GameGains? gains;
}

class GameGains {
  const GameGains({required this.xp, required this.levelBefore, required this.levelAfter, required this.rankUps, required this.medals});
  final int xp, levelBefore, levelAfter;

  /// (lift name, new score, previous tier name or null when first ranked)
  final List<(String, int, String?)> rankUps;
  final List<String> medals;
}

/// Game state captured before saving a workout, so the gains can be shown after.
class GameSnapshot {
  GameSnapshot._(this.xp, this.scores, this.medals);
  final int xp;
  final Map<String, int> scores;
  final Set<String> medals;

  static Future<GameSnapshot?> take() async {
    try {
      final r = await Future.wait([Repo.myStats(), Repo.liftScores(), Repo.medals()]);
      return GameSnapshot._(
        (r[0] as ({int xp, int xpToday, int? overall})).xp,
        {for (final l in r[1] as List<({String exerciseId, int score, double weightKg, int reps})>) l.exerciseId: l.score},
        {
          for (final m in r[2] as List<({String id, String title, String description, int goal, int progress, DateTime? earnedAt})>)
            if (m.earnedAt != null) m.id,
        },
      );
    } catch (_) {
      return null;
    }
  }

  Future<GameGains?> diff() async {
    try {
      // Medals first: newly earned ones add XP.
      final medalsNow = await Repo.medals();
      final r = await Future.wait([Repo.myStats(), Repo.liftScores(), Repo.exercises()]);
      final xpNow = (r[0] as ({int xp, int xpToday, int? overall})).xp;
      final names = {for (final e in r[2] as List<Exercise>) e.id: e.name};
      final ups = <(String, int, String?)>[];
      for (final l in r[1] as List<({String exerciseId, int score, double weightKg, int reps})>) {
        final old = scores[l.exerciseId];
        if (old == null) {
          ups.add((names[l.exerciseId] ?? l.exerciseId, l.score, null));
        } else if (tierFor(l.score).name != tierFor(old).name) {
          ups.add((names[l.exerciseId] ?? l.exerciseId, l.score, tierFor(old).name));
        }
      }
      return GameGains(
        xp: xpNow - xp,
        levelBefore: levelFor(xp).level,
        levelAfter: levelFor(xpNow).level,
        rankUps: ups,
        medals: [
          for (final m in medalsNow)
            if (m.earnedAt != null && !medals.contains(m.id)) m.title,
        ],
      );
    } catch (_) {
      return null;
    }
  }
}

class WorkoutDoneScreen extends StatefulWidget {
  const WorkoutDoneScreen({super.key, this.summary});
  final WorkoutSummary? summary;

  @override
  State<WorkoutDoneScreen> createState() => _WorkoutDoneScreenState();
}

class _WorkoutDoneScreenState extends State<WorkoutDoneScreen> {
  bool share = true, posting = false;
  final caption = TextEditingController();
  int? streak;
  String? error;

  @override
  void initState() {
    super.initState();
    final today = todayKey();
    Repo.habits(addDays(today, -365), today)
        .then((h) {
          final active = {
            for (final e in h.entries)
              if (e.value.isNotEmpty) e.key,
          };
          if (mounted) setState(() => streak = currentStreak(active, today));
        })
        .catchError((_) {});
  }

  Future<void> done() async {
    final s = widget.summary;
    if (s != null && share) {
      final units = context.read<AppSettings>().units;
      setState(() => posting = true);
      try {
        await Repo.createPost(
          title: s.records.isNotEmpty ? 'New PR: ${s.records.first.$1} ${fmtWeight(s.records.first.$2, units)}' : 'Finished ${s.title}',
          body: caption.text.trim(),
          workoutId: s.workoutId,
          stats: [
            {'k': 'Duration', 'v': '${s.duration.inMinutes} min'},
            {'k': 'Volume', 'v': fmtWeight(s.volumeKg, units, digits: 0)},
            {'k': 'Sets', 'v': '${s.sets}'},
          ],
        );
      } catch (e) {
        if (mounted) {
          setState(() {
            posting = false;
            error = errorText(e);
          });
        }
        return;
      }
    }
    if (mounted) context.go(share ? '/community' : '/home');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final s = widget.summary;
    final units = context.watch<AppSettings>().units;
    final isPublic = context.watch<AppState>().profile?.isPublic ?? true;
    if (s == null) {
      return MxPage(children: [const Header('Workout', back: true), const Txt('Nothing to show.')]);
    }

    Widget stat(String label, String value) => Expanded(
      child: Box(
        padding: const EdgeInsets.all(14),
        child: Col([Txt(label, v: TV.small, muted: true), Txt(value, v: TV.number, size: 22)], gap: 2),
      ),
    );

    return MxPage(
      footer: Footer(
        child: Col([ErrorNote(error), Btn(share ? 'Post & finish' : 'Done', loading: posting, onTap: done)]),
      ),
      children: [
        const SizedBox(height: 12),
        Center(
          child: Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(28)),
            child: Icon(Icons.emoji_events_outlined, size: 44, color: c.onAccent),
          ),
        ),
        const Txt('Workout complete', v: TV.title, align: TextAlign.center),
        Txt(s.title, muted: true, align: TextAlign.center),
        if (streak != null && streak! > 0)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: c.flameSoft, borderRadius: BorderRadius.circular(20)),
            child: RowX([
              Icon(Icons.local_fire_department_rounded, size: 36, color: c.flame),
              Expanded(
                child: Col([Txt('$streak-day streak', v: TV.h2, color: c.flame), const Txt('Workout ticked for today', v: TV.small)], gap: 2),
              ),
            ], gap: 14),
          ),
        RowX([stat('Duration', '${s.duration.inMinutes} min'), stat('Volume', fmtWeight(s.volumeKg, units, digits: 0))], gap: 10),
        RowX([stat('Sets', '${s.sets}'), stat('Records', '${s.records.length}')], gap: 10),
        for (final r in s.records)
          Box(
            highlight: true,
            child: RowX([
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.star_outline_rounded, color: c.accentInk),
              ),
              Expanded(
                child: Col([
                  Txt('New personal record', v: TV.label, color: c.accentInk),
                  Txt('${r.$1} · ${fmtWeight(r.$2, units)} × ${r.$3}', v: TV.bodyStrong),
                ], gap: 2),
              ),
            ], gap: 14),
          ),
        if (s.gains case final g?) ...[
          Box(
            child: RowX([
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(12)),
                child: Txt('${g.levelAfter}', v: TV.number, size: 18, color: c.accentInk),
              ),
              Expanded(
                child: Col([
                  Txt(g.levelAfter > g.levelBefore ? 'Level up! Level ${g.levelAfter}' : 'Level ${g.levelAfter}', v: TV.bodyStrong),
                  Txt('+${fmtInt(g.xp)} XP from this workout', v: TV.small, muted: true),
                ], gap: 2),
              ),
            ], gap: 14),
          ),
          for (final u in g.rankUps)
            Box(
              highlight: true,
              child: RowX([
                Icon(Icons.shield_rounded, size: 40, color: tierFor(u.$2).color),
                Expanded(
                  child: Col([
                    Txt(u.$3 == null ? 'New rank' : 'Rank up · ${u.$3} → ${tierFor(u.$2).name}', v: TV.label, color: c.accentInk),
                    Txt(u.$1, v: TV.bodyStrong),
                  ], gap: 2),
                ),
                TierChip(u.$2),
              ], gap: 14),
            ),
          for (final m in g.medals)
            Box(
              highlight: true,
              child: RowX([
                Icon(Icons.military_tech_rounded, size: 40, color: c.accentInk),
                Expanded(
                  child: Col([Txt('Medal earned · +100 XP', v: TV.label, color: c.accentInk), Txt(m, v: TV.bodyStrong)], gap: 2),
                ),
              ], gap: 14),
            ),
        ],
        Builder(
          builder: (context) => Btn(
            'Share as image',
            kind: BtnKind.secondary,
            icon: Icons.image_outlined,
            onTap: () => shareCard(
              context,
              text: 'Just finished ${s.title} on MuscleX 💪',
              fileName: 'musclex-workout.png',
              card: WorkoutShareCard(
                accent: c.accent,
                title: s.title,
                date: DateFormat('EEEE d MMMM y').format(DateTime.now()),
                stats: [('Time', '${s.duration.inMinutes} min'), ('Volume', fmtWeight(s.volumeKg, units, digits: 0)), ('Sets', '${s.sets}')],
                highlights: [
                  for (final r in s.records) 'New PR · ${r.$1} ${fmtWeight(r.$2, units)} × ${r.$3}',
                  for (final u in s.gains?.rankUps ?? const <(String, int, String?)>[]) '${tierFor(u.$2).name} rank · ${u.$1}',
                  if (s.gains != null && s.gains!.levelAfter > s.gains!.levelBefore) 'Reached level ${s.gains!.levelAfter}',
                ],
                streak: streak,
              ),
            ),
          ),
        ),
        Box(
          child: Col([
            RowX([
              Expanded(
                child: Col([
                  const Txt('Share to community', v: TV.bodyStrong),
                  Txt(
                    isPublic ? 'Everyone in Community sees your stats and streak' : 'Your profile is private, so only you will see this post',
                    v: TV.small,
                    muted: true,
                  ),
                ], gap: 2),
              ),
              Toggle(label: 'Share to community', value: share, onChanged: (v) => setState(() => share = v)),
            ]),
            if (share) Field(label: 'Caption', controller: caption, hint: 'How did it feel?'),
          ]),
        ),
      ],
    );
  }
}
