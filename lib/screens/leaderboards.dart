import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../logic/ranks.dart';
import '../ui/game.dart';
import '../ui/kit.dart';

typedef BoardRow = ({int rank, String userId, String name, String? country, int value, bool isMe});

/// Strength, level and streak rankings among friends, your country or the world.
class Leaderboards extends StatefulWidget {
  const Leaderboards({super.key});

  @override
  State<Leaderboards> createState() => LeaderboardsState();
}

class LeaderboardsState extends State<Leaderboards> {
  String metric = 'strength', scope = 'world';
  String? exercise;
  List<Exercise> lifts = [];
  List<BoardRow> rows = [];
  bool loading = true;
  String? error;
  int _req = 0;

  @override
  void initState() {
    super.initState();
    Repo.exercises().then((all) {
      if (mounted) setState(() => lifts = all.where((e) => e.ranked).toList()..sort((a, b) => a.name.compareTo(b.name)));
    }, onError: (_) {});
    load();
  }

  Future<void> load() async {
    final req = ++_req;
    setState(() => loading = true);
    try {
      final r = await Repo.leaderboard(metric, scope, exercise: metric == 'strength' ? exercise : null);
      if (!mounted || req != _req) return;
      setState(() {
        rows = r;
        error = null;
      });
    } catch (e) {
      if (mounted && req == _req) setState(() => error = errorText(e));
    }
    if (mounted && req == _req) setState(() => loading = false);
  }

  void set(VoidCallback f) {
    setState(f);
    load();
  }

  String _valueLabel(int v) => switch (metric) {
    'xp' => 'Lv ${levelFor(v).level}',
    'streak' => '$v day${v == 1 ? '' : 's'}',
    _ => '$v',
  };

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final app = context.watch<AppState>();
    final p = app.profile;
    final noCountry = scope == 'country' && p?.country == null;
    final me = rows.where((r) => r.isMe).firstOrNull;
    final others = rows.where((r) => !r.isMe || r.value > 0).toList();

    return Col([
      Segmented(options: const [('strength', 'Strength'), ('xp', 'Level'), ('streak', 'Streak')], value: metric, onChanged: (v) => set(() => metric = v)),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: RowX([
          for (final s in const [('friends', 'Friends'), ('country', 'Country'), ('world', 'World')])
            ChipBtn(
              s.$1 == 'country' && p?.country != null ? '${flag(p!.country)} Country' : s.$2,
              selected: scope == s.$1,
              onTap: () => set(() => scope = s.$1),
            ),
        ], gap: 8),
      ),
      if (metric == 'strength' && lifts.isNotEmpty)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: RowX([
            ChipBtn('Overall', selected: exercise == null, onTap: () => set(() => exercise = null)),
            for (final e in lifts) ChipBtn(e.name, selected: exercise == e.id, onTap: () => set(() => exercise = e.id)),
          ], gap: 8),
        ),
      if (p != null && !p.isPublic)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(14)),
          child: const Txt('Your profile is private, so only you see yourself here. Turn on Public progress in Profile to compete.', v: TV.small),
        ),
      if (noCountry)
        Box(
          highlight: true,
          child: Col([
            const Txt('Set your country to see this board', v: TV.bodyStrong),
            CountryField(
              value: null,
              onChanged: (v) async {
                if (v == null) return;
                await app.update((x) => x.country = v);
                load();
              },
            ),
          ]),
        ),
      ErrorNote(error),
      if (!noCountry && me != null && me.value > 0 && me.rank > 3)
        Txt(
          'You are #${me.rank} ${switch (scope) {
            'friends' => 'among friends',
            'country' => 'in ${countryName(p?.country)}',
            _ => 'in the world',
          }}',
          v: TV.bodyStrong,
          color: c.accentInk,
        ),
      if (loading && rows.isEmpty)
        const Center(
          child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
        ),
      if (!loading && !noCountry && others.isEmpty)
        Box(
          child: Txt(
            switch (metric) {
              'strength' => 'No ranked lifts here yet. Log a weighted set of a main lift to get on the board.',
              'xp' => 'No XP here yet. Finish a workout or a quest to start.',
              _ => 'No streaks here yet. Tick a habit today.',
            },
            muted: true,
            align: TextAlign.center,
          ),
        ),
      if (!noCountry)
        for (final r in others)
          Semantics(
            button: true,
            label: 'Rank ${r.rank}, ${r.isMe ? 'you' : r.name}, ${_valueLabel(r.value)}',
            child: ExcludeSemantics(
              child: Box(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                radius: 16,
                highlight: r.isMe,
                onTap: r.isMe ? null : () => context.push('/athlete/${r.userId}'),
                child: RowX([
                  SizedBox(
                    width: 34,
                    child: r.rank <= 3
                        ? Icon(Icons.emoji_events_rounded, color: [const Color(0xFFE8B931), const Color(0xFFB8C2CC), const Color(0xFFC07A45)][r.rank - 1])
                        : Txt('#${r.rank}', v: TV.bodyStrong, muted: true, align: TextAlign.center),
                  ),
                  Avatar(r.name, size: 36, seed: r.userId),
                  Expanded(child: Txt('${r.isMe ? 'You' : r.name}${r.country == null ? '' : '  ${flag(r.country)}'}', v: TV.bodyStrong, maxLines: 1)),
                  if (metric == 'strength')
                    TierChip(r.value)
                  else if (metric == 'streak')
                    RowX([Icon(Icons.local_fire_department_rounded, size: 16, color: c.flame), Txt(_valueLabel(r.value), v: TV.bodyStrong)], gap: 4)
                  else
                    Col(
                      [Txt(_valueLabel(r.value), v: TV.bodyStrong), Txt('${fmtInt(r.value)} XP', v: TV.small, muted: true)],
                      gap: 0,
                      cross: CrossAxisAlignment.end,
                    ),
                ], gap: 10),
              ),
            ),
          ),
      if (!noCountry && rows.isNotEmpty)
        Txt(
          metric == 'strength'
              ? 'Scores compare each athlete’s best set to their own body weight and sex, so everyone competes fairly. Body weight is never shown.'
              : 'Public profiles only.',
          v: TV.small,
          muted: true,
        ),
    ]);
  }
}
