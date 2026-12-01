import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../data/repo.dart';
import '../ui/kit.dart';
import '../ui/share_card.dart';

/// Your invite code, how many friends joined, and a place to enter a friend's code.
class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key});

  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  ({String code, int joined, String? invitedBy, bool canRedeem})? info;
  final code = TextEditingController();
  bool redeeming = false;
  String? error, redeemError;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final r = await Repo.myInvite();
      if (mounted) {
        setState(() {
          info = r;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
  }

  Future<void> redeem() async {
    if (code.text.trim().length != 6) {
      setState(() => redeemError = 'Codes are 6 letters and numbers');
      return;
    }
    setState(() {
      redeeming = true;
      redeemError = null;
    });
    try {
      final name = await Repo.redeemInvite(code.text);
      if (!mounted) return;
      showSnack(context, 'You and $name now follow each other. +100 XP each!');
      code.clear();
      await load();
    } catch (e) {
      if (mounted) setState(() => redeemError = errorText(e));
    }
    if (mounted) setState(() => redeeming = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final i = info;
    return MxPage(
      onRefresh: load,
      children: [
        const Header('Invite friends', back: true),
        ErrorNote(error),
        if (i == null && error == null) const Center(child: CircularProgressIndicator()),
        if (i != null) ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(24)),
            child: Col([
              Txt('Your invite code', v: TV.label, color: c.onAccent),
              Semantics(
                label: 'Invite code ${i.code.split('').join(' ')}',
                excludeSemantics: true,
                child: Txt(i.code, v: TV.display, size: 44, color: c.onAccent),
              ),
              Txt('When a friend enters it in their first 14 days, you follow each other and both get 100 XP.', v: TV.small, color: c.onAccent),
            ], gap: 6),
          ),
          RowX([
            Expanded(
              child: Btn(
                'Copy',
                kind: BtnKind.secondary,
                icon: Icons.copy_rounded,
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: i.code));
                  if (context.mounted) showSnack(context, 'Code copied');
                },
              ),
            ),
            Expanded(
              child: Builder(
                builder: (context) => Btn(
                  'Share invite',
                  icon: Icons.ios_share_rounded,
                  onTap: () => shareText(context, 'Train with me on MuscleX! Use my invite code ${i.code} when you join and we both get 100 XP.'),
                ),
              ),
            ),
          ], gap: 10),
          Box(
            child: RowX([
              Icon(Icons.group_add_rounded, color: c.accentInk, size: 30),
              Expanded(
                child: Col([
                  Txt('${i.joined} friend${i.joined == 1 ? '' : 's'} joined', v: TV.bodyStrong),
                  Txt(i.joined == 0 ? 'Nobody yet. Share your code to train together.' : '+${i.joined * 100} XP earned from invites', v: TV.small, muted: true),
                ], gap: 2),
              ),
            ], gap: 14),
          ),
          if (i.invitedBy != null)
            Txt('You joined with ${i.invitedBy}’s code.', v: TV.small, muted: true)
          else if (i.canRedeem)
            Box(
              child: Col([
                const Txt('Got a friend’s code?', v: TV.bodyStrong),
                Field(label: 'Invite code', controller: code, hint: 'e.g. 7KQ4MZ', onChanged: (_) => setState(() => redeemError = null)),
                if (redeemError != null) ErrorNote(redeemError),
                Btn('Use code', kind: BtnKind.strong, loading: redeeming, onTap: redeem),
              ]),
            ),
        ],
      ],
    );
  }
}
