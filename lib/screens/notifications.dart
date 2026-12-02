import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../ui/kit.dart';

/// Inbox of cheers and new followers.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> items = [];
  String filter = 'all';
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await Repo.notifications();
      if (!mounted) return;
      setState(() {
        items = r;
        loading = false;
        error = null;
      });
      // Seen now; unread ones stay highlighted until the next visit.
      if (r.any((n) => n['read_at'] == null)) await Repo.markAllRead();
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = errorText(e);
        });
      }
    }
  }

  Future<void> followBack(Map<String, dynamic> n) async {
    setState(() => n['is_following_back'] = true);
    try {
      await Repo.follow(n['actor_id'] as String, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => n['is_following_back'] = false);
      showSnack(context, errorText(e));
    }
  }

  Future<void> remove(Map<String, dynamic> n) async {
    setState(() => items.remove(n));
    try {
      await Repo.deleteNotification(n['id'] as String);
    } catch (_) {
      load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final shown = items.where((n) => filter == 'all' || n['kind'] == filter).toList();
    final today = DateTime.now();
    bool isToday(Map<String, dynamic> n) {
      final t = DateTime.parse(n['created_at'] as String).toLocal();
      return t.year == today.year && t.month == today.month && t.day == today.day;
    }

    final groups = [('Today', shown.where(isToday).toList()), ('Earlier', shown.where((n) => !isToday(n)).toList())];

    return MxPage(
      onRefresh: load,
      children: [
        Header(
          'Notifications',
          back: true,
          trailing: RoundButton(icon: Icons.tune_rounded, label: 'Reminder settings', onTap: () => context.push('/reminders')),
        ),
        Segmented(options: const [('all', 'All'), ('cheer', 'Cheers'), ('follow', 'Followers')], value: filter, onChanged: (v) => setState(() => filter = v)),
        ErrorNote(error),
        if (loading)
          const Center(
            child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
          ),
        if (!loading && shown.isEmpty)
          Box(
            child: Col([
              const Txt('You’re all caught up', v: TV.h2, align: TextAlign.center),
              Txt(
                filter == 'follow' ? 'New followers will show up here.' : 'Cheers, new followers and updates from MuscleX show up here.',
                muted: true,
                align: TextAlign.center,
              ),
            ], gap: 6),
          ),
        for (final (label, list) in groups)
          if (list.isNotEmpty) ...[
            Txt(label, v: TV.label, muted: true),
            for (final n in list)
              Dismissible(
                key: ValueKey(n['id']),
                direction: DismissDirection.endToStart,
                onDismissed: (_) => remove(n),
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  decoration: BoxDecoration(color: c.flameSoft, borderRadius: BorderRadius.circular(16)),
                  child: Icon(Icons.delete_outline_rounded, color: c.flame),
                ),
                child: n['kind'] == 'welcome'
                    ? _WelcomeRow(n: n, onOpen: () => context.go('/home'))
                    : _Row(n: n, onOpen: () => context.push('/athlete/${n['actor_id']}'), onFollowBack: () => followBack(n)),
              ),
          ],
      ],
    );
  }
}

/// The one-time welcome a new athlete gets after setup.
class _WelcomeRow extends StatelessWidget {
  const _WelcomeRow({required this.n, required this.onOpen});
  final Map<String, dynamic> n;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final first = (n['actor_name'] as String).trim().split(RegExp(r'\s+')).first;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Box(
        padding: const EdgeInsets.all(12),
        radius: 16,
        highlight: n['read_at'] == null,
        onTap: onOpen,
        child: RowX([
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset('assets/brand/logo_small.png', width: 44, height: 44, semanticLabel: 'MuscleX'),
          ),
          Expanded(
            child: Col([
              Txt(first == 'Athlete' ? 'Welcome to MuscleX! 💪' : 'Welcome to MuscleX, $first! 💪', v: TV.bodyStrong, size: 14),
              const Txt('Your plan is ready. Start your first workout, tick a habit to begin your streak, and invite a friend.', v: TV.small),
              Txt(timeAgo(DateTime.parse(n['created_at'] as String).toLocal()), v: TV.small, muted: true),
            ], gap: 2),
          ),
          if (n['read_at'] == null)
            Semantics(
              label: 'Unread',
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: c.accentInk, shape: BoxShape.circle),
              ),
            ),
        ], gap: 12),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.n, required this.onOpen, required this.onFollowBack});
  final Map<String, dynamic> n;
  final VoidCallback onOpen, onFollowBack;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final unread = n['read_at'] == null;
    final cheer = n['kind'] == 'cheer';
    final name = n['actor_name'] as String;
    final text = cheer ? 'cheered “${n['post_title'] ?? 'your post'}”' : 'started following you';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Box(
        padding: const EdgeInsets.all(12),
        radius: 16,
        highlight: unread,
        onTap: onOpen,
        child: RowX([
          Stack(
            clipBehavior: Clip.none,
            children: [
              Avatar(name, seed: n['actor_id'] as String),
              Positioned(
                right: -4,
                bottom: -4,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: cheer ? c.flame : c.sky,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.surface, width: 2),
                  ),
                  child: Icon(cheer ? Icons.local_fire_department_rounded : Icons.person_add_alt_1_rounded, size: 12, color: c.bg),
                ),
              ),
            ],
          ),
          Expanded(
            child: Col([
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: name, style: Txt.style(context, TV.bodyStrong, size: 14)),
                    TextSpan(text: ' $text', style: Txt.style(context, TV.body, size: 14)),
                  ],
                ),
              ),
              Txt(timeAgo(DateTime.parse(n['created_at'] as String).toLocal()), v: TV.small, muted: true),
            ], gap: 2),
          ),
          if (!cheer && n['is_following_back'] != true) Btn('Follow back', height: 40, expand: false, onTap: onFollowBack),
          if (unread && (cheer || n['is_following_back'] == true))
            Semantics(
              label: 'Unread',
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: c.accentInk, shape: BoxShape.circle),
              ),
            ),
        ], gap: 12),
      ),
    );
  }
}
