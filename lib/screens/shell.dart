import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  static const _tabs = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.show_chart_rounded, Icons.show_chart_rounded, 'Progress'),
    (Icons.people_outline_rounded, Icons.people_rounded, 'Community'),
    (Icons.restaurant_outlined, Icons.restaurant_rounded, 'Meals'),
    (Icons.article_outlined, Icons.article_rounded, 'News'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: c.nav,
          indicatorColor: c.accentSoft,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (s) => GoogleFonts.inter(
              fontSize: 11,
              fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
              color: s.contains(WidgetState.selected) ? c.accentInk : c.muted,
            ),
          ),
          iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? c.accentInk : c.muted)),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: c.line)),
          ),
          child: NavigationBar(
            height: 68,
            selectedIndex: shell.currentIndex,
            onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
            destinations: [for (final t in _tabs) NavigationDestination(icon: Icon(t.$1), selectedIcon: Icon(t.$2), label: t.$3)],
          ),
        ),
      ),
    );
  }
}
