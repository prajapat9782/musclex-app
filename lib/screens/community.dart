import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/nutrition.dart';
import '../ui/kit.dart';
import 'challenges.dart';
import 'leaderboards.dart';

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key, this.tab});

  /// 'ranks' opens Leaderboards, 'challenges' the weekly challenges; anything else the feed.
  final String? tab;

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  String scope = 'all';
  late String tab = _tabOf(widget.tab);
  final challengesKey = GlobalKey<ChallengesState>();

  static String _tabOf(String? t) => const ['ranks', 'challenges'].contains(t) ? t! : 'feed';
  final boardKey = GlobalKey<LeaderboardsState>();
  List<FeedPost> posts = [];
  List<Athlete> leaders = [], results = [];
  bool loading = true, more = true, loadingMore = false, searching = false;
  Timer? debounce;
  String q = '';
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(CommunityScreen old) {
    super.didUpdateWidget(old);
    if (widget.tab != old.tab && widget.tab != null) setState(() => tab = _tabOf(widget.tab));
  }

  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    setState(() => loading = posts.isEmpty);
    try {
      final r = await Future.wait([Repo.feed(scope: scope), Repo.topStreaks()]);
      if (!mounted) return;
      setState(() {
        posts = r[0] as List<FeedPost>;
        leaders = r[1] as List<Athlete>;
        more = posts.length == 20;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> loadMore() async {
    if (loadingMore || !more || posts.isEmpty) return;
    setState(() => loadingMore = true);
    try {
      final next = await Repo.feed(scope: scope, before: posts.last.createdAt);
      if (mounted) {
        setState(() {
          posts.addAll(next);
          more = next.length == 20;
        });
      }
    } catch (_) {}
    if (mounted) setState(() => loadingMore = false);
  }

  void search(String v) {
    q = v;
    debounce?.cancel();
    if (v.trim().length < 2) {
      setState(() {
        results = [];
        searching = false;
      });
      return;
    }
    setState(() => searching = true);
    debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await Repo.searchAthletes(v);
        if (mounted && v == q) setState(() => results = r);
      } catch (_) {}
      if (mounted) setState(() => searching = false);
    });
  }

  Future<void> cheer(FeedPost p) async {
    setState(() {
      p.cheered = !p.cheered;
      p.cheers += p.cheered ? 1 : -1;
    });
    try {
      await Repo.cheer(p.id, p.cheered);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        p.cheered = !p.cheered;
        p.cheers += p.cheered ? 1 : -1;
      });
      showSnack(context, errorText(e));
    }
  }

  Future<void> follow(Athlete a) async {
    setState(() => a.isFollowing = !a.isFollowing);
    try {
      await Repo.follow(a.id, a.isFollowing);
    } catch (e) {
      if (!mounted) return;
      setState(() => a.isFollowing = !a.isFollowing);
      showSnack(context, errorText(e));
    }
  }

  Future<void> openAthlete(String id) async {
    await context.push('/athlete/$id');
    load();
  }

  Future<void> compose() async {
    final posted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.mx.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => const _Composer(),
    );
    if (posted == true) load();
  }

  Future<void> delete(FeedPost p) async {
    try {
      await Repo.deletePost(p.id);
      setState(() => posts.remove(p));
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final isPublic = context.watch<AppState>().profile?.isPublic ?? true;
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (tab == 'feed' && n.metrics.pixels > n.metrics.maxScrollExtent - 400) loadMore();
        return false;
      },
      child: MxPage(
        onRefresh: () => switch (tab) {
          'feed' => load(),
          'ranks' => boardKey.currentState?.load() ?? Future.value(),
          _ => challengesKey.currentState?.load() ?? Future.value(),
        },
        children: [
          Header(
            'Community',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RoundButton(icon: Icons.group_add_outlined, label: 'Invite friends', onTap: () => context.push('/invite')),
                const SizedBox(width: 8),
                RoundButton(icon: Icons.edit_outlined, label: 'Post an update', filled: true, onTap: compose),
              ],
            ),
          ),
          Segmented(options: const [('feed', 'Feed'), ('ranks', 'Leaderboards')], value: tab, onChanged: (v) => setState(() => tab = v)),
          if (tab == 'ranks') Leaderboards(key: boardKey),
          if (tab == 'challenges') Challenges(key: challengesKey),
          if (tab == 'feed') ...[
            TextField(
              onChanged: search,
              style: Txt.style(context, TV.body),
              decoration: InputDecoration(
                hintText: 'Search athletes',
                prefixIcon: Icon(Icons.search_rounded, color: c.muted),
                suffixIcon: searching
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : null,
                filled: true,
                fillColor: c.surface,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: c.line),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: c.accentInk, width: 2),
                ),
              ),
            ),
            if (q.trim().length >= 2) ...[
              if (!searching && results.isEmpty) Txt('No public athletes named “${q.trim()}”.', muted: true),
              for (final a in results)
                Box(
                  padding: const EdgeInsets.all(12),
                  radius: 16,
                  onTap: () => openAthlete(a.id),
                  child: RowX([
                    Avatar(a.name, seed: a.id),
                    Expanded(
                      child: Col([
                        Txt(a.name, v: TV.bodyStrong),
                        Txt('${goalOf(a.goal ?? 'muscle').short} · ${a.streak}-day streak', v: TV.small, muted: true),
                      ], gap: 2),
                    ),
                    Btn(
                      a.isFollowing ? 'Following' : 'Follow',
                      kind: a.isFollowing ? BtnKind.secondary : BtnKind.primary,
                      height: 40,
                      expand: false,
                      onTap: () => follow(a),
                    ),
                  ]),
                ),
            ],
            if (!isPublic)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(14)),
                child: const Txt('Your profile is private: only you see your posts. Turn on Public progress in Profile to share.', v: TV.small),
              ),
            if (leaders.isNotEmpty) ...[
              const Txt('Top streaks', v: TV.h2, size: 18),
              SizedBox(
                height: 136,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: leaders.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, i) {
                    final a = leaders[i];
                    return SizedBox(
                      width: 108,
                      child: Box(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
                        radius: 18,
                        onTap: () => openAthlete(a.id),
                        child: Col([
                          Center(child: Avatar(a.name, size: 48, seed: a.id)),
                          Txt(a.name, v: TV.bodyStrong, size: 13, maxLines: 1, align: TextAlign.center),
                          RowX(
                            [Icon(Icons.local_fire_department_rounded, size: 14, color: c.flame), Txt('${a.streak}', v: TV.small, color: c.flame)],
                            gap: 4,
                            main: MainAxisAlignment.center,
                          ),
                        ], gap: 6),
                      ),
                    );
                  },
                ),
              ),
            ],
            Segmented(
              options: const [('all', 'Everyone'), ('following', 'Following')],
              value: scope,
              onChanged: (v) {
                setState(() {
                  scope = v;
                  posts = [];
                });
                load();
              },
            ),
            ErrorNote(error),
            if (loading)
              const Center(
                child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
              ),
            if (!loading && posts.isEmpty)
              Box(
                child: Col([
                  Txt(scope == 'following' ? 'Nothing here yet' : 'Be the first to post', v: TV.h2, align: TextAlign.center),
                  Txt(
                    scope == 'following'
                        ? 'Follow athletes from search or Top streaks to fill this feed.'
                        : 'Finish a workout and share it, or post an update.',
                    muted: true,
                    align: TextAlign.center,
                  ),
                ], gap: 6),
              ),
            for (final p in posts) _PostCard(post: p, onCheer: () => cheer(p), onOpen: () => openAthlete(p.userId), onDelete: () => delete(p)),
            if (loadingMore) const Center(child: CircularProgressIndicator()),
          ],
        ],
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({required this.post, required this.onCheer, required this.onOpen, required this.onDelete});
  final FeedPost post;
  final VoidCallback onCheer, onOpen, onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final p = post;
    return Box(
      child: Col([
        RowX([
          InkWell(
            onTap: onOpen,
            customBorder: const CircleBorder(),
            child: Avatar(p.authorName, seed: p.userId),
          ),
          Expanded(
            child: Col([
              Txt(p.isMine ? '${p.authorName} (you)' : p.authorName, v: TV.bodyStrong),
              Txt('${goalOf(p.authorGoal).short} · ${timeAgo(p.createdAt)}', v: TV.small, muted: true),
            ], gap: 2),
          ),
          if (p.streak > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: c.flameSoft, borderRadius: BorderRadius.circular(10)),
              child: RowX([Icon(Icons.local_fire_department_rounded, size: 14, color: c.flame), Txt('${p.streak} days', v: TV.small, color: c.flame)], gap: 4),
            ),
          if (p.isMine)
            PopupMenuButton<String>(
              tooltip: 'Post options',
              icon: Icon(Icons.more_horiz_rounded, color: c.muted),
              onSelected: (_) => onDelete(),
              itemBuilder: (_) => const [PopupMenuItem(value: 'delete', child: Text('Delete post'))],
            ),
        ]),
        Txt(p.title, v: TV.bodyStrong, size: 16),
        if (p.body.isNotEmpty) Txt(p.body),
        if (p.stats.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                for (final s in p.stats.take(3))
                  Expanded(
                    child: Col([Txt('${s['k']}', v: TV.small, size: 11, muted: true), Txt('${s['v']}', v: TV.number, size: 17)], gap: 2),
                  ),
              ],
            ),
          ),
        RowX([
          Btn(
            'Cheer · ${p.cheers}',
            kind: p.cheered ? BtnKind.danger : BtnKind.secondary,
            icon: p.cheered ? Icons.local_fire_department_rounded : Icons.local_fire_department_outlined,
            height: 44,
            expand: false,
            onTap: p.isMine ? null : onCheer,
          ),
          if (!p.isMine) Btn('View journey', kind: BtnKind.secondary, height: 44, expand: false, onTap: onOpen),
        ], gap: 8),
      ]),
    );
  }
}

class _Composer extends StatefulWidget {
  const _Composer();

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final title = TextEditingController(), body = TextEditingController();
  bool busy = false;
  String? error;

  Future<void> post() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await Repo.createPost(title: title.text.trim(), body: body.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom),
    child: Col([
      const Txt('Post an update', v: TV.h2),
      Field(label: 'Headline', controller: title, hint: 'e.g. 12 weeks in, down 5 kg', autofocus: true, onChanged: (_) => setState(() {})),
      Field(label: 'Details (optional)', controller: body, hint: 'What’s working for you?'),
      ErrorNote(error),
      Btn('Post', loading: busy, onTap: title.text.trim().isEmpty ? null : post),
    ]),
  );
}
