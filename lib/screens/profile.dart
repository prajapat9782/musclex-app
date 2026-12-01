import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../logic/nutrition.dart';
import '../logic/health_sync.dart';
import '../ui/kit.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final s = context.watch<AppSettings>();
    final p = app.profile;
    if (p == null) return const SizedBox.shrink();
    final c = context.mx;
    final name = p.name.isEmpty ? 'Athlete' : p.name;

    Widget section(String title, List<Widget> children) => Col([Txt(title, v: TV.label, muted: true), Box(child: Col(children))], gap: 10);

    Future<void> confirmDelete() async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete your account?'),
          content: const Text('This permanently deletes your account, workouts, food logs and posts. This cannot be undone.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('Delete', style: TextStyle(color: c.flame)),
            ),
          ],
        ),
      );
      if (ok != true) return;
      try {
        await Repo.deleteAccount();
      } catch (e) {
        if (context.mounted) showSnack(context, errorText(e));
      }
    }

    return MxPage(
      children: [
        const Header('Profile', back: true),
        Box(
          radius: 22,
          child: Col([
            RowX([
              Avatar(name, size: 64, seed: 'me'),
              Expanded(
                child: Col([
                  Txt(name, v: TV.h2),
                  Txt('${goalOf(p.goal).short} · ${fmtWeight(p.weightKg, s.units)}', v: TV.small, muted: true),
                  Txt(app.email ?? '', v: TV.small, muted: true),
                ], gap: 2),
              ),
            ], gap: 14),
            Btn('Edit profile & goals', kind: BtnKind.secondary, height: 48, onTap: () => context.push('/setup?edit=1')),
          ]),
        ),
        section('Appearance', [
          const Txt('Theme', v: TV.bodyStrong),
          Segmented(options: const [(ThemePref.dark, 'Dark'), (ThemePref.light, 'Light'), (ThemePref.system, 'System')], value: s.theme, onChanged: s.setTheme),
          const Txt('Accent colour', v: TV.bodyStrong),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final a in accents)
                Semantics(
                  button: true,
                  selected: a.color.toARGB32() == s.accent.toARGB32(),
                  label: a.name,
                  excludeSemantics: true,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => s.setAccent(a.color),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: a.color,
                        shape: BoxShape.circle,
                        border: a.color.toARGB32() == s.accent.toARGB32() ? Border.all(color: c.text, width: 3) : null,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const Txt('Default: Volt lime. Applies across the app.', v: TV.small, muted: true),
          const Txt('Units', v: TV.bodyStrong),
          Segmented(
            options: const [(Units.metric, 'Metric · kg, cm'), (Units.imperial, 'Imperial · lb, ft')],
            value: s.units,
            onChanged: (u) {
              s.setUnits(u);
              app.update((p) => p.units = u.name);
            },
          ),
        ]),
        section('Privacy', [
          RowX([
            const Expanded(
              child: Col([
                Txt('Public progress', v: TV.bodyStrong),
                Txt('Others can see your name, goal, streak, posts and records in Community. Your weight and age stay private.', v: TV.small, muted: true),
              ], gap: 2),
            ),
            Toggle(label: 'Public progress', value: p.isPublic, onChanged: (v) => app.update((p) => p.isPublic = v)),
          ]),
        ]),
        section('Friends', [
          Btn('Invite friends · +100 XP each', kind: BtnKind.secondary, height: 48, icon: Icons.group_add_rounded, onTap: () => context.push('/invite')),
        ]),
        if (HealthSync.supported) section(HealthSync.appName, const [_HealthToggle()]),
        section('Notifications', [
          Btn('Reminders', kind: BtnKind.secondary, height: 48, icon: Icons.alarm_rounded, onTap: () => context.push('/reminders')),
          Btn('Notification inbox', kind: BtnKind.secondary, height: 48, icon: Icons.notifications_none_rounded, onTap: () => context.push('/notifications')),
        ]),
        section('News topics · ${p.newsTopics.length} saved', [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in kNewsTopics)
                ChipBtn(
                  t,
                  selected: p.newsTopics.contains(t),
                  onTap: () => app.update((p) => p.newsTopics.contains(t) ? p.newsTopics.remove(t) : p.newsTopics.add(t)),
                ),
            ],
          ),
        ]),
        section('Account', [
          Btn(
            'Log out',
            kind: BtnKind.secondary,
            height: 48,
            icon: Icons.logout_rounded,
            onTap: () async {
              await app.signOut();
            },
          ),
          Btn('Delete account', kind: BtnKind.danger, height: 48, onTap: confirmDelete),
        ]),
        const Txt('MuscleX gives general fitness guidance, not medical advice.', v: TV.small, muted: true, align: TextAlign.center),
      ],
    );
  }
}

class _HealthToggle extends StatefulWidget {
  const _HealthToggle();

  @override
  State<_HealthToggle> createState() => _HealthToggleState();
}

class _HealthToggleState extends State<_HealthToggle> {
  bool on = false, busy = false;

  @override
  void initState() {
    super.initState();
    HealthSync.isEnabled().then((v) {
      if (mounted) setState(() => on = v);
    });
  }

  Future<void> change(bool v) async {
    setState(() => busy = true);
    String? problem;
    if (v) {
      problem = await HealthSync.enable();
    } else {
      await HealthSync.disable();
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      on = v && problem == null;
    });
    showSnack(context, problem ?? (v ? 'Connected to ${HealthSync.appName}' : 'Sync turned off'));
  }

  @override
  Widget build(BuildContext context) => RowX([
    Expanded(
      child: Col([
        Txt('Sync with ${HealthSync.appName}', v: TV.bodyStrong),
        const Txt(
          'Reads your steps (10,000 ticks the steps habit) and weigh-ins from the last 30 days, and saves finished workouts. Nothing is shared with other athletes.',
          v: TV.small,
          muted: true,
        ),
      ], gap: 2),
    ),
    if (busy)
      const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))
    else
      Toggle(label: 'Sync with ${HealthSync.appName}', value: on, onChanged: change),
  ]);
}
