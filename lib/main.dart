import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/env.dart';
import 'app/router.dart';
import 'app/theme.dart';
import 'data/app_state.dart';
import 'logic/push.dart';
import 'logic/reminders.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: Env.supabaseUrl, publishableKey: Env.supabaseKey);
  final settings = AppSettings();
  await settings.load();
  await Reminders.init();
  await Push.init();
  runApp(MuscleXApp(settings: settings, state: AppState()));
}

class MuscleXApp extends StatefulWidget {
  const MuscleXApp({super.key, required this.settings, required this.state});
  final AppSettings settings;
  final AppState state;

  @override
  State<MuscleXApp> createState() => _MuscleXAppState();
}

class _MuscleXAppState extends State<MuscleXApp> {
  late final router = buildRouter(widget.state);

  @override
  void initState() {
    super.initState();
    // Tapping a reminder opens the screen it is about.
    Reminders.onOpen = (route) => router.push(route);
    final launch = Reminders.launchRoute;
    if (launch != null) {
      Reminders.launchRoute = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (widget.state.signedIn) router.push(launch);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: widget.settings),
        ChangeNotifierProvider.value(value: widget.state),
      ],
      child: Consumer<AppSettings>(
        builder: (context, s, _) {
          final light = s.isLight(MediaQuery.platformBrightnessOf(context));
          final colors = MxColors.build(light: light, accent: s.accent);
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
            child: MaterialApp.router(title: 'MuscleX', debugShowCheckedModeBanner: false, theme: buildTheme(colors), routerConfig: router),
          );
        },
      ),
    );
  }
}
