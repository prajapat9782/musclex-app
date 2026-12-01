import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/health_sync.dart';
import '../logic/nutrition.dart';
import '../logic/push.dart';
import '../logic/reminders.dart';
import '../logic/tz.dart';
import '../logic/workout_draft.dart';
import '../logic/workout_plan.dart';
import '../ui/game.dart';
import '../ui/kit.dart';

const _manualHabits = [
  ('workout', 'Complete workout', 'Ticks itself when you finish a workout'),
  ('sleep', 'Sleep 8 hours', 'Tick it when you wake up rested'),
  ('steps', '10,000 steps', 'Walk, run or hike'),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final today = todayKey();
  Map<String, Set<String>> habits = {};
  Totals eaten = const Totals(0, 0, 0, 0);
  int water = 0, completed = 0, unread = 0;
  WorkoutDraft? draft;
  ReminderSettings? reminders;
  String? error;
  ({int xp, int xpToday, int? overall})? stats;
  List<Quest> quests = [];
  String? claiming;
  int? steps;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    Push.register();
    loadGame();
    syncHealth();
    try {
      final r = await Future.wait([
        Repo.habits(addDays(today, -180), today),
        Repo.listEntries(today),
        Repo.water(today),
        Repo.completedWorkouts(),
        WorkoutDraft.load(),
        Repo.unreadCount(),
        ReminderSettings.load(daysPerWeek: context.read<AppState>().profile?.daysPerWeek ?? 4),
      ]);
      if (!mounted) return;
      setState(() {
        habits = r[0] as Map<String, Set<String>>;
        eaten = Totals.of(r[1] as List<FoodEntry>);
        water = (r[2] as Map<String, int>)[today] ?? 0;
        completed = r[3] as int;
        draft = r[4] as WorkoutDraft?;
        unread = r[5] as int;
        reminders = r[6] as ReminderSettings;
        error = null;
      });
      reschedule();
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
  }

  /// Pulls steps (ticks the 10,000-steps habit) and new weigh-ins from the phone's health app.
  Future<void> syncHealth() async {
    if (!await HealthSync.isEnabled()) return;
    final s = await HealthSync.stepsToday();
    if (!mounted) return;
    setState(() => steps = s);
    try {
      if (s != null && s >= stepGoal && !(habits[today]?.contains('steps') ?? false)) {
        await Repo.setHabit(today, 'steps', true);
        if (mounted) setState(() => habits.putIfAbsent(today, () => {}).add('steps'));
        reschedule();
        loadGame();
      }
      final fromHealth = await HealthSync.recentWeights();
      if (fromHealth.isEmpty) return;
      final logged = await Repo.weights();
      final add = weightsToImport(fromHealth, logged.map((w) => w.$1));
      for (final w in add) {
        await Repo.logWeight(w.$1, w.$2);
      }
      if (add.isNotEmpty && mounted) {
        final newest = [...logged, ...add]..sort((a, b) => a.$1.compareTo(b.$1));
        await context.read<AppState>().update((p) => p.weightKg = newest.last.$2);
        if (mounted) showSnack(context, 'Imported ${add.length} weigh-in${add.length == 1 ? '' : 's'} from ${HealthSync.appName}');
      }
    } catch (_) {
      // Sync is best-effort; Home keeps working without it.
    }
  }

  /// Level and quests load on their own so a slow call never blocks the rest of Home.
  Future<void> loadGame() async {
    try {
      final tz = await localTimezone();
      final r = await Future.wait([Repo.myStats(), Repo.quests(today, tz)]);
      if (!mounted) return;
      setState(() {
        stats = r[0] as ({int xp, int xpToday, int? overall});
        quests = r[1] as List<Quest>;
      });
    } catch (_) {
      // Home still works without the game cards.
    }
  }

  Future<void> claim(Quest q) async {
    setState(() => claiming = q.id);
    try {
      final xp = await Repo.claimQuest(today, await localTimezone(), q.id);
      if (mounted) showSnack(context, '+$xp XP · ${q.title}');
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    }
    if (mounted) setState(() => claiming = null);
    loadGame();
  }

  /// Keeps phone reminders in step with today: no streak alert once a habit is ticked.
  void reschedule() {
    final s = reminders;
    final p = context.read<AppState>().profile;
    if (s == null || p == null) return;
    Reminders.apply(s, tickedToday: (habits[today] ?? {}).isNotEmpty, workoutTitle: nextSession(p.daysPerWeek, completed).title);
  }

  Future<void> enableReminders() async {
    final s = reminders ?? await ReminderSettings.load();
    s
      ..asked = true
      ..allowed = await Reminders.requestPermission();
    await s.save();
    if (s.allowed) Push.register(ask: true);
    if (!mounted) return;
    setState(() => reminders = s);
    reschedule();
    showSnack(context, s.allowed ? 'Reminders on. Change them anytime in Profile.' : 'Notifications are off for MuscleX in your phone settings.');
  }

  Future<void> dismissReminders() async {
    final s = reminders;
    if (s == null) return;
    s.asked = true;
    await s.save();
    if (mounted) setState(() {});
  }

  Future<void> toggle(String id) async {
    final done = !(habits[today]?.contains(id) ?? false);
    setState(() => done ? habits.putIfAbsent(today, () => {}).add(id) : habits[today]?.remove(id));
    try {
      await Repo.setHabit(today, id, done);
      reschedule();
      loadGame();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
      load();
    }
  }

  Future<void> openWorkout() async {
    await context.push('/workout');
    load();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AppState>().profile;
    if (p == null) return const SizedBox.shrink();
    final c = context.mx;
    final units = context.watch<AppSettings>().units;
    final t = targetsFor(p);
    final waterGoal = waterGoalMl(p.weightKg);
    final active = {
      for (final e in habits.entries)
        if (e.value.isNotEmpty) e.key,
    };
    final streak = currentStreak(active, today);
    final best = bestStreak(active);
    final todays = habits[today] ?? {};
    final name = p.name.isEmpty ? 'Athlete' : p.name;
    final monday = mondayOf(today);
    final session = nextSession(p.daysPerWeek, completed);
    final scheme = defaultScheme(p.level);
    final on = streak > 0;
    final ink = on ? c.onAccent : c.text;

    return MxPage(
      onRefresh: load,
      children: [
        RowX([
          Expanded(
            child: Col([Txt(DateFormat('EEEE, d MMM').format(DateTime.now()), v: TV.small, muted: true), Txt('Hey, $name', v: TV.title)], gap: 4),
          ),
          Stack(
            clipBehavior: Clip.none,
            children: [
              RoundButton(
                icon: Icons.notifications_none_rounded,
                label: unread > 0 ? 'Notifications, $unread unread' : 'Notifications',
                onTap: () async {
                  await context.push('/notifications');
                  load();
                },
              ),
              if (unread > 0)
                Positioned(
                  right: -2,
                  top: -2,
                  child: ExcludeSemantics(
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 20),
                      height: 20,
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.flame,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: c.bg, width: 2),
                      ),
                      child: Txt(unread > 9 ? '9+' : '$unread', v: TV.small, size: 10, color: c.bg),
                    ),
                  ),
                ),
            ],
          ),
          Semantics(
            button: true,
            label: 'Profile and settings',
            child: InkWell(
              onTap: () => context.push('/profile'),
              customBorder: const CircleBorder(),
              child: Avatar(name, seed: 'me'),
            ),
          ),
        ], gap: 8),
        ErrorNote(error),
        if (Reminders.supported && reminders != null && !reminders!.asked)
          Box(
            highlight: true,
            child: Col([
              RowX([Icon(Icons.notifications_active_outlined, color: c.accentInk), const Expanded(child: Txt('Turn on reminders?', v: TV.bodyStrong))]),
              const Txt('A nudge on your training days, and an alert before your streak breaks.', v: TV.small, muted: true),
              RowX([
                Expanded(
                  child: Btn('Not now', kind: BtnKind.secondary, height: 44, onTap: dismissReminders),
                ),
                Expanded(child: Btn('Turn on', height: 44, onTap: enableReminders)),
              ], gap: 10),
            ]),
          ),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: on ? c.accent : c.accentSoft,
            borderRadius: BorderRadius.circular(24),
            border: on ? null : Border.all(color: c.accentInk, width: 2),
          ),
          child: Col([
            RowX([
              Expanded(
                child: Col([
                  Txt(on ? 'Current streak' : 'Start your streak', v: TV.label, color: ink),
                  Txt(on ? '$streak day${streak == 1 ? '' : 's'}' : 'Day 1 starts today', v: TV.display, size: on ? 52 : 28, color: ink),
                  Txt(on ? 'Best: $best days · Tick a habit today to keep it' : 'Tick at least one habit a day to build it.', v: TV.small, color: ink),
                ], gap: 2),
              ),
              Icon(Icons.local_fire_department_rounded, size: 38, color: on ? c.onAccent : c.accentInk),
            ], cross: CrossAxisAlignment.start),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < 7; i++)
                  Builder(
                    builder: (context) {
                      final d = addDays(monday, i);
                      final done = active.contains(d);
                      return Col(
                        [
                          Txt(weekdayLetter(d), v: TV.small, size: 11, color: ink),
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: done ? (on ? const Color(0xFF0E0F0C) : c.accentInk) : null,
                              border: done ? null : Border.all(color: d == today ? ink : ink.withValues(alpha: 0.3), width: 2),
                            ),
                            child: done ? Icon(Icons.check_rounded, size: 18, color: on ? c.accent : c.bg) : null,
                          ),
                        ],
                        gap: 6,
                        cross: CrossAxisAlignment.center,
                      );
                    },
                  ),
              ],
            ),
          ], gap: 16),
        ),
        if (stats != null)
          LevelCard(
            xp: stats!.xp,
            xpToday: stats!.xpToday,
            overall: stats!.overall,
            onTap: () async {
              await context.push('/achievements');
              loadGame();
            },
          ),
        if (quests.isNotEmpty) QuestsCard(quests: quests, onClaim: claim, claiming: claiming),
        Box(
          child: Col([
            RowX([
              Expanded(child: Txt(draft != null ? 'Workout in progress' : 'Today’s workout', v: TV.label, muted: true)),
              Txt('${p.daysPerWeek} days/week', v: TV.small, muted: true),
            ]),
            Txt(draft?.title ?? session.title, v: TV.h2, size: 22),
            Txt(
              draft != null
                  ? '${draft!.doneSets} of ${draft!.totalSets} sets done · started ${DateFormat.Hm().format(draft!.startedAt)}'
                  : '${session.focus} · ${session.exerciseIds.length} exercises · ${scheme.$1}×${scheme.$2}',
              v: TV.small,
              muted: true,
            ),
            Btn(draft != null ? 'Resume workout' : 'Start workout', kind: BtnKind.strong, icon: Icons.play_arrow_rounded, height: 50, onTap: openWorkout),
          ]),
        ),
        Box(
          onTap: () => context.go('/meals'),
          child: Col([
            RowX([Expanded(child: Txt('Fuel · ${goalOf(p.goal).short}', v: TV.label, muted: true)), Icon(Icons.chevron_right_rounded, color: c.muted)]),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: fmtNum(eaten.kcal), style: Txt.style(context, TV.title)),
                  TextSpan(
                    text: '  / ${fmtNum(t.kcal)} kcal',
                    style: Txt.style(context, TV.body, color: c.muted),
                  ),
                ],
              ),
            ),
            Bar(value: eaten.kcal / t.kcal, color: eaten.kcal > t.kcal * 1.1 ? c.flame : c.accentInk),
            Txt(
              '${eaten.kcal <= t.kcal ? '${fmtNum(t.kcal - eaten.kcal)} kcal left' : '${fmtNum(eaten.kcal - t.kcal)} kcal over'} · Protein ${eaten.protein.round()} / ${t.protein} g',
              v: TV.small,
              muted: true,
            ),
          ]),
        ),
        RowX([const Expanded(child: Txt('Daily habits', v: TV.h2)), Txt('${todays.length} ticked today', v: TV.small, muted: true)]),
        for (final h in _manualHabits)
          _HabitRow(
            title: h.$2,
            detail: h.$1 == 'steps' && steps != null ? '${fmtNum(steps!)} steps today · from ${HealthSync.appName}' : h.$3,
            done: todays.contains(h.$1),
            streak: _habitStreak(h.$1),
            onTap: () => toggle(h.$1),
          ),
        _HabitRow(
          title: 'Drink ${fmtVolume(waterGoal, units)} water',
          detail: '${fmtVolume(water, units)} logged · tap to add',
          done: water >= waterGoal,
          auto: true,
          onTap: () async {
            await context.push('/water');
            load();
          },
        ),
        _HabitRow(
          title: 'Hit ${t.protein} g protein',
          detail: '${eaten.protein.round()} g from food logged today',
          done: eaten.protein >= t.protein,
          auto: true,
          onTap: () => context.go('/meals'),
        ),
      ],
    );
  }

  int _habitStreak(String id) {
    var d = (habits[today]?.contains(id) ?? false) ? today : addDays(today, -1);
    var n = 0;
    while (habits[d]?.contains(id) ?? false) {
      n++;
      d = addDays(d, -1);
    }
    return n;
  }
}

class _HabitRow extends StatelessWidget {
  const _HabitRow({required this.title, required this.detail, required this.done, required this.onTap, this.streak = 0, this.auto = false});
  final String title, detail;
  final bool done, auto;
  final int streak;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    return Semantics(
      checked: auto ? null : done,
      button: true,
      child: Material(
        color: done ? c.accentSoft : c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: done ? c.accentInk : c.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: RowX([
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: done ? c.accentInk : null,
                  borderRadius: BorderRadius.circular(9),
                  border: done ? null : Border.all(color: c.muted, width: 2),
                ),
                child: done ? Icon(Icons.check_rounded, size: 18, color: c.bg) : null,
              ),
              Expanded(
                child: Col([Txt(title, v: TV.bodyStrong), Txt(detail, v: TV.small, muted: true)], gap: 2),
              ),
              if (auto)
                Icon(Icons.chevron_right_rounded, color: c.muted)
              else if (streak > 0)
                RowX([Icon(Icons.local_fire_department_rounded, size: 16, color: c.flame), Txt('$streak', v: TV.small, color: c.flame)], gap: 4),
            ], gap: 14),
          ),
        ),
      ),
    );
  }
}
