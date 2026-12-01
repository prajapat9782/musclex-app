import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../ui/kit.dart';

class NewsScreen extends StatelessWidget {
  const NewsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final topics = context.watch<AppState>().profile?.newsTopics ?? [];
    return MxPage(
      children: [
        const Txt('Industry pulse', v: TV.title),
        Box(
          child: Col([
            const Txt('On hold', v: TV.h2),
            Txt(
              'The news feed is planned for a later build. Your saved topics are ready for it: ${topics.isEmpty ? 'none yet' : topics.join(', ')}.',
              muted: true,
            ),
          ]),
        ),
      ],
    );
  }
}
