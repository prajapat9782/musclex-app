import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/push.dart';
import '../logic/reminders.dart';
import '../logic/workout_plan.dart';
import '../ui/kit.dart';

const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

class ReminderSettingsScreen extends StatefulWidget {
  const ReminderSettingsScreen({super.key});

  @override
  State<ReminderSettingsScreen> createState() => _ReminderSettingsScreenState();
}

class _ReminderSettingsScreenState extends State<ReminderSettingsScreen> {
  ReminderSettings? s;

  @override
  void initState() {
    super.initState();
    ReminderSettings.load(daysPerWeek: context.read<AppState>().profile?.daysPerWeek ?? 4).then((v) {
      if (mounted) setState(() => s = v);
    });
  }

  /// Saves and reschedules after every change.
  Future<void> change(void Function(ReminderSettings s) edit) async {
    final x = s!;
    setState(() => edit(x));
    await x.save();
    if (!x.allowed) return;
    try {
      final today = todayKey();
      final r = await Future.wait([Repo.habits(today), Repo.completedWorkouts()]);
      final ticked = ((r[0] as Map<String, Set<String>>)[today] ?? {}).isNotEmpty;
      if (!mounted) return;
      final p = context.read<AppState>().profile;
      await Reminders.apply(x, tickedToday: ticked, workoutTitle: p == null ? null : nextSession(p.daysPerWeek, r[1] as int).title);
    } catch (_) {
      await Reminders.apply(x, tickedToday: false);
    }
  }

  Future<void> allow() async {
    final ok = await Reminders.requestPermission();
    await change((s) {
      s.allowed = ok;
      s.asked = true;
    });
    if (ok) Push.register(ask: true);
    if (!ok && mounted) showSnack(context, 'Notifications are off for MuscleX. Turn them on in your phone’s Settings › Notifications.');
  }

  Future<void> pickTime(int minutes, void Function(int) set) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (t != null) await change((_) => set(t.hour * 60 + t.minute));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final x = s;
    String fmt(int m) => MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay(hour: m ~/ 60, minute: m % 60));

    if (!Reminders.supported) {
      return const MxPage(
        children: [
          Header('Reminders', back: true),
          Box(child: Txt('Reminders work in the MuscleX phone app (Android and iPhone). They are not available in the browser.', muted: true)),
        ],
      );
    }
    if (x == null) return const MxPage(children: [Header('Reminders', back: true)]);

    Widget row(String title, String sub, bool value, ValueChanged<bool> onChanged) => RowX([
      Expanded(
        child: Col([Txt(title, v: TV.bodyStrong), Txt(sub, v: TV.small, muted: true)], gap: 2),
      ),
      Toggle(label: title, value: value, onChanged: onChanged),
    ]);

    Widget timeButton(int minutes, void Function(int) set, String label) => Semantics(
      button: true,
      label: '$label, ${fmt(minutes)}',
      excludeSemantics: true,
      child: Material(
        color: c.surface2,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => pickTime(minutes, set),
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            child: RowX([Icon(Icons.schedule_rounded, size: 18, color: c.text), Txt(fmt(minutes), v: TV.bodyStrong)], gap: 8),
          ),
        ),
      ),
    );

    return MxPage(
      children: [
        const Header('Reminders', subtitle: 'Sent by your phone, even when MuscleX is closed', back: true),
        if (!x.allowed)
          Box(
            highlight: true,
            child: Col([
              const Txt('Notifications are off', v: TV.bodyStrong),
              const Txt('Allow notifications so MuscleX can remind you to train and protect your streak.', v: TV.small, muted: true),
              Btn('Allow notifications', height: 48, onTap: allow),
            ]),
          ),
        Opacity(
          opacity: x.allowed ? 1 : 0.5,
          child: IgnorePointer(
            ignoring: !x.allowed,
            child: Col([
              Box(
                child: Col([
                  row('Workout reminder', 'On your training days', x.workout, (v) => change((s) => s.workout = v)),
                  if (x.workout) ...[
                    timeButton(x.workoutMinutes, (m) => x.workoutMinutes = m, 'Workout reminder time'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var d = 1; d <= 7; d++)
                          ChipBtn(
                            _dayNames[d - 1],
                            selected: x.days.contains(d),
                            onTap: () => change((s) => s.days.contains(d) ? s.days.remove(d) : s.days.add(d)),
                          ),
                      ],
                    ),
                  ],
                ]),
              ),
              Box(
                child: Col([
                  row('Streak alert', 'Only if nothing is ticked yet that day', x.streak, (v) => change((s) => s.streak = v)),
                  if (x.streak) timeButton(x.streakMinutes, (m) => x.streakMinutes = m, 'Streak alert time'),
                ]),
              ),
              Box(child: row('Water reminders', 'Every 2 hours, 10:00 to 20:00', x.water, (v) => change((s) => s.water = v))),
            ]),
          ),
        ),
        const Txt(
          'Some phones (for example Xiaomi or Huawei) stop apps in the background. If reminders don’t arrive, allow MuscleX to run in the background in your phone’s battery settings.',
          v: TV.small,
          muted: true,
        ),
      ],
    );
  }
}
