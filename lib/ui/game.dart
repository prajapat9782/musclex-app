import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../logic/ranks.dart';
import 'kit.dart';

typedef Quest = ({String id, String title, int target, int progress, int xp, bool claimed});

/// Opens a searchable list of countries. Returns the chosen code, '' for "none", or null if dismissed.
Future<String?> pickCountry(BuildContext context, String? current) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  backgroundColor: context.mx.surface,
  builder: (_) => _CountrySheet(current: current),
);

class _CountrySheet extends StatefulWidget {
  const _CountrySheet({this.current});
  final String? current;

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  final q = TextEditingController();

  @override
  void dispose() {
    q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final s = q.text.trim().toLowerCase();
    final list = [
      for (final x in countries)
        if (s.isEmpty || x.$2.toLowerCase().contains(s) || x.$1.toLowerCase() == s) x,
    ];
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Padding(
        padding: EdgeInsets.only(left: 16, right: 16, top: 16, bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          children: [
            const Txt('Your country', v: TV.h2),
            const SizedBox(height: 4),
            const Txt('Used for country leaderboards. Optional.', v: TV.small, muted: true),
            const SizedBox(height: 12),
            Field(label: 'Search', controller: q, hint: 'e.g. India', onChanged: (_) => setState(() {})),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  if (s.isEmpty)
                    ListTile(
                      title: const Txt('Prefer not to say', v: TV.body),
                      trailing: widget.current == null ? Icon(Icons.check_rounded, color: c.accentInk) : null,
                      onTap: () => Navigator.pop(context, ''),
                    ),
                  for (final x in list)
                    ListTile(
                      leading: Txt(flag(x.$1), size: 22),
                      title: Txt(x.$2, v: TV.body),
                      trailing: widget.current == x.$1 ? Icon(Icons.check_rounded, color: c.accentInk) : null,
                      onTap: () => Navigator.pop(context, x.$1),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Emoji flag from an ISO-2 code ('IN' → 🇮🇳).
String flag(String? code) {
  if (code == null || code.length != 2) return '';
  return String.fromCharCodes(code.toUpperCase().codeUnits.map((u) => 0x1F1E6 + u - 65));
}

/// A tappable row showing the chosen country.
class CountryField extends StatelessWidget {
  const CountryField({super.key, required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    return Semantics(
      button: true,
      label: 'Country, ${value == null ? 'not set' : countryName(value)}',
      child: Box(
        onTap: () async {
          final v = await pickCountry(context, value);
          if (v != null) onChanged(v.isEmpty ? null : v);
        },
        child: ExcludeSemantics(
          child: RowX([
            Expanded(
              child: Col([
                const Txt('Country (for leaderboards)', v: TV.small, muted: true),
                Txt(value == null ? 'Choose country' : '${flag(value)}  ${countryName(value)}', v: TV.bodyStrong),
              ], gap: 2),
            ),
            Icon(Icons.expand_more_rounded, color: c.muted),
          ]),
        ),
      ),
    );
  }
}

/// Small coloured pill with the tier name for a strength score.
class TierChip extends StatelessWidget {
  const TierChip(this.score, {super.key, this.showScore = true});
  final int score;
  final bool showScore;

  @override
  Widget build(BuildContext context) {
    final t = tierFor(score);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: t.color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: t.color.withValues(alpha: 0.7)),
      ),
      child: RowX([
        Icon(Icons.shield_rounded, size: 13, color: t.color),
        Txt(showScore ? '${t.name} · $score' : t.name, v: TV.small, size: 12, color: context.mx.text),
      ], gap: 4),
    );
  }
}

/// Level badge with XP progress to the next level.
class LevelCard extends StatelessWidget {
  const LevelCard({super.key, required this.xp, this.xpToday = 0, this.overall, this.onTap});
  final int xp, xpToday;
  final int? overall;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final l = levelFor(xp);
    return Box(
      onTap: onTap,
      child: Col([
        RowX([
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.accentSoft,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.accentInk, width: 2),
            ),
            child: Txt('${l.level}', v: TV.number, size: 22, color: c.accentInk),
          ),
          Expanded(
            child: Col([
              Txt('Level ${l.level}', v: TV.h2, size: 20),
              Txt('${fmtInt(l.into)} / ${fmtInt(l.needed)} XP to level ${l.level + 1}${xpToday > 0 ? ' · +$xpToday today' : ''}', v: TV.small, muted: true),
            ], gap: 2),
          ),
          if (overall != null) TierChip(overall!, showScore: false),
          if (onTap != null) Icon(Icons.chevron_right_rounded, color: c.muted),
        ], gap: 12),
        Bar(value: l.into / l.needed, color: c.accentInk),
      ]),
    );
  }
}

String fmtInt(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

/// Today's three quests with Claim buttons.
class QuestsCard extends StatelessWidget {
  const QuestsCard({super.key, required this.quests, required this.onClaim, this.claiming});
  final List<Quest> quests;
  final Future<void> Function(Quest q) onClaim;
  final String? claiming;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final done = quests.where((q) => q.claimed).length;
    return Box(
      child: Col([
        RowX([
          Icon(Icons.flag_rounded, color: c.accentInk, size: 20),
          const Expanded(child: Txt('Daily quests', v: TV.h2, size: 18)),
          Txt('$done/${quests.length} claimed', v: TV.small, muted: true),
        ], gap: 8),
        for (final q in quests)
          RowX([
            Expanded(
              child: Col([
                Txt(q.title, v: TV.bodyStrong, color: q.claimed ? c.muted : null),
                RowX([
                  Expanded(
                    child: Bar(value: q.progress / q.target, color: q.claimed ? c.muted : c.accentInk, height: 6),
                  ),
                  Txt('${q.progress.clamp(0, q.target)}/${q.target}', v: TV.small, muted: true),
                ], gap: 8),
              ], gap: 6),
            ),
            SizedBox(
              width: 92,
              child: q.claimed
                  ? Center(child: Txt('+${q.xp} ✓', v: TV.small, muted: true))
                  : Btn(
                      q.progress >= q.target ? 'Claim' : '+${q.xp} XP',
                      kind: q.progress >= q.target ? BtnKind.primary : BtnKind.ghost,
                      height: 38,
                      loading: claiming == q.id,
                      onTap: q.progress >= q.target ? () => onClaim(q) : null,
                    ),
            ),
          ], gap: 12),
        const Txt('New quests every day at midnight.', v: TV.small, muted: true),
      ], gap: 14),
    );
  }
}
