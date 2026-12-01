import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../logic/dates.dart';
import '../screens/achievements.dart';
import '../screens/athlete.dart';
import '../screens/community.dart';
import '../screens/exercises.dart';
import '../screens/food_diary.dart';
import '../screens/food_log.dart';
import '../screens/home.dart';
import '../screens/invite.dart';
import '../screens/meal_detail.dart';
import '../screens/meals.dart';
import '../screens/news.dart';
import '../screens/notifications.dart';
import '../screens/reminder_settings.dart';
import '../screens/profile.dart';
import '../screens/progress.dart';
import '../screens/scan.dart';
import '../screens/setup.dart';
import '../screens/shell.dart';
import '../screens/sign_in.dart';
import '../screens/water.dart';
import '../screens/welcome.dart';
import '../screens/workout.dart';
import '../screens/workout_done.dart';
import 'theme.dart';

GoRouter buildRouter(AppState state) {
  const open = {'/welcome', '/sign-in'};
  return GoRouter(
    initialLocation: '/',
    refreshListenable: state,
    redirect: (context, s) {
      final loc = s.matchedLocation;
      if (state.loading) return loc == '/' ? null : '/';
      if (!state.signedIn) return open.contains(loc) ? null : '/welcome';
      if (state.profile == null) return loc == '/setup' ? null : '/setup';
      if (loc == '/' || open.contains(loc)) return '/home';
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (_, _) => const _Splash()),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(
        path: '/sign-in',
        builder: (_, s) => SignInScreen(login: s.uri.queryParameters['mode'] == 'login'),
      ),
      GoRoute(
        path: '/setup',
        builder: (_, s) => SetupScreen(edit: s.uri.queryParameters['edit'] == '1'),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: '/home', builder: (_, _) => const HomeScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/progress', builder: (_, _) => const ProgressScreen())],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/community',
                builder: (_, st) => CommunityScreen(tab: st.uri.queryParameters['tab']),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/meals', builder: (_, _) => const MealsScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/news', builder: (_, _) => const NewsScreen())],
          ),
        ],
      ),
      GoRoute(path: '/workout', builder: (_, _) => const WorkoutScreen()),
      GoRoute(
        path: '/workout/done',
        builder: (_, s) => WorkoutDoneScreen(summary: s.extra as WorkoutSummary?),
      ),
      GoRoute(
        path: '/exercises',
        builder: (_, s) => ExercisesScreen(picking: s.uri.queryParameters['pick'] == '1', muscle: s.uri.queryParameters['muscle']),
      ),
      GoRoute(
        path: '/athlete/:id',
        builder: (_, s) => AthleteScreen(userId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/food/diary',
        builder: (_, s) => FoodDiaryScreen(date: s.uri.queryParameters['date'] ?? todayKey()),
      ),
      GoRoute(
        path: '/food/log',
        builder: (_, s) => FoodLogScreen(date: s.uri.queryParameters['date'] ?? todayKey(), slot: SlotX.parse(s.uri.queryParameters['slot'])),
      ),
      GoRoute(
        path: '/food/meal',
        builder: (_, s) => MealDetailScreen(date: s.uri.queryParameters['date'] ?? todayKey(), slot: SlotX.parse(s.uri.queryParameters['slot'])),
      ),
      GoRoute(
        path: '/food/scan',
        builder: (_, s) => ScanScreen(date: s.uri.queryParameters['date'] ?? todayKey(), slot: SlotX.parse(s.uri.queryParameters['slot'])),
      ),
      GoRoute(path: '/water', builder: (_, _) => const WaterScreen()),
      GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
      GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: '/invite', builder: (_, _) => const InviteScreen()),
      GoRoute(path: '/achievements', builder: (_, _) => const AchievementsScreen()),
      GoRoute(path: '/reminders', builder: (_, _) => const ReminderSettingsScreen()),
    ],
  );
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.mx.bg,
    body: const Center(child: CircularProgressIndicator()),
  );
}
