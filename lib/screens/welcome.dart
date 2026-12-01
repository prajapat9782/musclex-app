import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../ui/kit.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    Widget feature(IconData icon, Color tone, String text) => RowX([
      Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.line),
        ),
        child: Icon(icon, color: tone),
      ),
      Expanded(child: Txt(text, v: TV.bodyStrong)),
    ], gap: 14);

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RowX([
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.close_rounded, color: c.onAccent, size: 28),
                ),
                const Txt('MuscleX', v: TV.h2, size: 24),
              ], gap: 10),
              const Spacer(),
              Semantics(
                header: true,
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Show up.\nTrack it.\n'),
                      TextSpan(
                        text: 'Get stronger.',
                        style: TextStyle(color: c.accentInk),
                      ),
                    ],
                  ),
                  style: Txt.style(context, TV.display, size: 52).copyWith(height: 1.04, letterSpacing: -2),
                ),
              ),
              const SizedBox(height: 28),
              Col([
                feature(Icons.local_fire_department_outlined, c.flame, 'Build habits and keep your streak alive'),
                feature(Icons.restaurant_outlined, c.accentInk, 'Calories and meals built for your goal'),
                feature(Icons.people_outline_rounded, c.sky, 'Follow athletes and share your journey'),
              ]),
              const Spacer(),
              Btn('Get started', onTap: () => context.push('/sign-in?mode=signup')),
              const SizedBox(height: 12),
              Btn('I already have an account', kind: BtnKind.secondary, onTap: () => context.push('/sign-in?mode=login')),
            ],
          ),
        ),
      ),
    );
  }
}
