import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../logic/dates.dart';
import '../logic/reminders.dart';
import 'models.dart';

/// All reads and writes go through here. Row Level Security in Supabase
/// limits every query to the signed-in user's own rows; other athletes are
/// only reachable through the community functions.
class Repo {
  static SupabaseClient get _db => Supabase.instance.client;
  static String get _uid => _db.auth.currentUser!.id;

  // ---- profile --------------------------------------------------------------

  static Future<Profile?> getProfile() async {
    final r = await _db.from('profiles').select().eq('id', _uid).maybeSingle();
    return r == null ? null : Profile.fromJson(r);
  }

  static Future<void> saveProfile(Profile p) => _db.from('profiles').upsert({'id': _uid, ...p.toJson()});

  // ---- food -------------------------------------------------------------------

  static const _entryCols = 'id,eaten_on,slot,source,ref,name,serving,kcal,protein,carbs,fat,quantity';

  static Future<List<FoodEntry>> listEntries(String from, [String? to]) async {
    final rows = await _db.from('food_entries').select(_entryCols).gte('eaten_on', from).lte('eaten_on', to ?? from).order('created_at');
    return rows.map(FoodEntry.fromRow).toList();
  }

  static Future<void> addEntries(String date, Slot slot, List<Food> items) async {
    if (items.isEmpty) return;
    await _db.from('food_entries').insert([
      for (final i in items) {...i.toJson(), 'eaten_on': date, 'slot': slot.name},
    ]);
  }

  static Future<void> updateQuantity(String id, double q) => _db.from('food_entries').update({'quantity': q}).eq('id', id);

  static Future<void> deleteEntry(String id) => _db.from('food_entries').delete().eq('id', id);

  /// Copies one day's entries (optionally one meal) onto another day.
  static Future<int> copyDay(String from, String to, {Slot? slot}) async {
    final src = (await listEntries(from)).where((e) => slot == null || e.slot == slot).toList();
    if (src.isEmpty) return 0;
    await _db.from('food_entries').insert([
      for (final e in src) {...e.food.toJson(), 'eaten_on': to, 'slot': e.slot.name},
    ]);
    return src.length;
  }

  static Future<List<Food>> recentFoods() async {
    final from = addDays(todayKey(), -21);
    final all = (await listEntries(from, todayKey())).reversed;
    final seen = <String>{};
    final out = <Food>[];
    for (final e in all) {
      if (seen.add('${e.source}:${e.ref ?? e.name}')) out.add(e.food.withQty(1));
      if (out.length >= 15) break;
    }
    return out;
  }

  static Future<List<SavedMeal>> savedMeals() async {
    final rows = await _db.from('saved_meals').select('id,name,items').order('created_at', ascending: false);
    return [
      for (final r in rows)
        SavedMeal(r['id'] as String, r['name'] as String, ((r['items'] as List?) ?? []).map((i) => Food.fromJson((i as Map).cast<String, dynamic>())).toList()),
    ];
  }

  static Future<void> saveMeal(String name, List<Food> items) => _db.from('saved_meals').insert({'name': name, 'items': items.map((i) => i.toJson()).toList()});

  // ---- water & habits -------------------------------------------------------

  static Future<Map<String, int>> water(String from, [String? to]) async {
    final rows = await _db.from('water_logs').select('logged_on,ml').gte('logged_on', from).lte('logged_on', to ?? from);
    return {for (final r in rows) r['logged_on'] as String: (r['ml'] as num).toInt()};
  }

  static Future<void> setWater(String date, int ml) => _db.from('water_logs').upsert({'user_id': _uid, 'logged_on': date, 'ml': ml < 0 ? 0 : ml});

  static Future<Map<String, Set<String>>> habits(String from, [String? to]) async {
    final rows = await _db.from('habit_logs').select('logged_on,habit').gte('logged_on', from).lte('logged_on', to ?? from);
    final out = <String, Set<String>>{};
    for (final r in rows) {
      out.putIfAbsent(r['logged_on'] as String, () => {}).add(r['habit'] as String);
    }
    return out;
  }

  static Future<void> setHabit(String date, String habit, bool done) async {
    if (done) {
      await _db.from('habit_logs').upsert({'user_id': _uid, 'logged_on': date, 'habit': habit});
    } else {
      await _db.from('habit_logs').delete().eq('logged_on', date).eq('habit', habit);
    }
  }

  // ---- workouts ---------------------------------------------------------------

  static List<Exercise>? _exercises;

  static Future<List<Exercise>> exercises() async {
    if (_exercises != null) return _exercises!;
    final rows = await _db.from('exercises').select().order('muscle_group').order('name');
    return _exercises = rows.map(Exercise.fromRow).toList();
  }

  static Future<int> completedWorkouts() async {
    final res = await _db.from('workouts').select('id').not('ended_at', 'is', null).count(CountOption.exact);
    return res.count;
  }

  /// Sets from the most recent workout that included each exercise ("previous" column).
  static Future<Map<String, List<(double, int)>>> lastSets(List<String> exerciseIds) async {
    if (exerciseIds.isEmpty) return {};
    final rows = await _db
        .from('workout_sets')
        .select('exercise_id,workout_id,set_index,weight_kg,reps,created_at')
        .inFilter('exercise_id', exerciseIds)
        .order('created_at', ascending: false)
        .limit(400);
    final latestWorkout = <String, String>{};
    final out = <String, List<(int, double, int)>>{};
    for (final r in rows) {
      final ex = r['exercise_id'] as String;
      final w = latestWorkout.putIfAbsent(ex, () => r['workout_id'] as String);
      if (w != r['workout_id']) continue;
      out.putIfAbsent(ex, () => []).add(((r['set_index'] as num).toInt(), (r['weight_kg'] as num).toDouble(), (r['reps'] as num).toInt()));
    }
    return {for (final e in out.entries) e.key: (e.value..sort((a, b) => a.$1.compareTo(b.$1))).map((s) => (s.$2, s.$3)).toList()};
  }

  /// Heaviest weight ever lifted per exercise.
  static Future<Map<String, double>> bestWeights([List<String>? exerciseIds]) async {
    var q = _db.from('workout_sets').select('exercise_id,weight_kg').gt('weight_kg', 0);
    if (exerciseIds != null) q = q.inFilter('exercise_id', exerciseIds);
    final rows = await q.order('weight_kg', ascending: false).limit(1000);
    final out = <String, double>{};
    for (final r in rows) {
      out.putIfAbsent(r['exercise_id'] as String, () => (r['weight_kg'] as num).toDouble());
    }
    return out;
  }

  /// Saves a finished workout and its sets. Returns the workout id.
  static Future<String> saveWorkout({
    required String title,
    required DateTime startedAt,
    required DateTime endedAt,
    required List<({String exerciseId, int index, double weight, int reps})> sets,
  }) async {
    final volume = sets.fold<double>(0, (a, s) => a + s.weight * s.reps);
    final w = await _db
        .from('workouts')
        .insert({
          'title': title,
          'started_at': startedAt.toUtc().toIso8601String(),
          'ended_at': endedAt.toUtc().toIso8601String(),
          'duration_s': endedAt.difference(startedAt).inSeconds,
          'volume_kg': double.parse(volume.toStringAsFixed(1)),
          'sets_done': sets.length,
        })
        .select('id')
        .single();
    final id = w['id'] as String;
    if (sets.isNotEmpty) {
      await _db.from('workout_sets').insert([
        for (final s in sets) {'workout_id': id, 'exercise_id': s.exerciseId, 'set_index': s.index, 'weight_kg': s.weight, 'reps': s.reps},
      ]);
    }
    return id;
  }

  static Future<List<Map<String, dynamic>>> recentWorkouts({int limit = 10}) => _db
      .from('workouts')
      .select('id,title,started_at,duration_s,volume_kg,sets_done')
      .not('ended_at', 'is', null)
      .order('started_at', ascending: false)
      .limit(limit);

  // ---- community --------------------------------------------------------------

  static Future<List<FeedPost>> feed({String scope = 'all', DateTime? before}) async {
    final rows = await _db.rpc(
      'community_feed',
      params: {'scope': scope, 'before': (before ?? DateTime.now().add(const Duration(minutes: 1))).toUtc().toIso8601String(), 'page_size': 20},
    ) as List;
    return rows.map((r) => FeedPost.fromRow((r as Map).cast<String, dynamic>())).toList();
  }

  static Future<void> cheer(String postId, bool on) =>
      on ? _db.from('cheers').upsert({'post_id': postId, 'user_id': _uid}) : _db.from('cheers').delete().eq('post_id', postId).eq('user_id', _uid);

  static Future<void> follow(String userId, bool on) => on
      ? _db.from('follows').upsert({'follower_id': _uid, 'following_id': userId})
      : _db.from('follows').delete().eq('follower_id', _uid).eq('following_id', userId);

  static Future<List<Athlete>> topStreaks() async {
    final rows = await _db.rpc('top_streaks', params: {'n': 10}) as List;
    return [for (final r in rows) Athlete(r['user_id'] as String, r['name'] as String, (r['streak'] as num).toInt())];
  }

  static Future<List<Athlete>> searchAthletes(String q) async {
    final rows = await _db.rpc('search_athletes', params: {'q': q}) as List;
    return [
      for (final r in rows)
        Athlete(r['user_id'] as String, r['name'] as String, (r['streak'] as num).toInt(), goal: r['goal'] as String?, isFollowing: r['is_following'] as bool),
    ];
  }

  static Future<Map<String, dynamic>?> athleteProfile(String userId) async {
    final r = await _db.rpc('athlete_profile', params: {'uid': userId});
    return r == null ? null : (r as Map).cast<String, dynamic>();
  }

  static Future<void> createPost({required String title, String body = '', List<Map<String, String>> stats = const [], String? workoutId}) =>
      _db.from('posts').insert({'title': title, 'body': body, 'stats': stats, 'workout_id': workoutId});

  static Future<void> deletePost(String id) => _db.from('posts').delete().eq('id', id);

  // ---- notifications ------------------------------------------------------------

  static Future<List<Map<String, dynamic>>> notifications({DateTime? before}) async {
    final rows = await _db.rpc(
      'my_notifications',
      params: {'before': (before ?? DateTime.now().add(const Duration(minutes: 1))).toUtc().toIso8601String(), 'page_size': 50},
    ) as List;
    return rows.map((r) => (r as Map).cast<String, dynamic>()).toList();
  }

  static Future<int> unreadCount() async {
    final res = await _db.from('notifications').select('id').isFilter('read_at', null).count(CountOption.exact);
    return res.count;
  }

  static Future<void> markAllRead() => _db.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).isFilter('read_at', null);

  static Future<void> deleteNotification(String id) => _db.from('notifications').delete().eq('id', id);

  // ---- weight & progress photos ------------------------------------------------

  /// All weigh-ins, oldest first.
  static Future<List<(String date, double kg)>> weights() async {
    final rows = await _db.from('weight_logs').select('logged_on,weight_kg').order('logged_on');
    return [for (final r in rows) (r['logged_on'] as String, (r['weight_kg'] as num).toDouble())];
  }

  static Future<void> logWeight(String date, double kg) =>
      _db.from('weight_logs').upsert({'user_id': _uid, 'logged_on': date, 'weight_kg': double.parse(kg.toStringAsFixed(1))});

  static Future<void> deleteWeight(String date) => _db.from('weight_logs').delete().eq('logged_on', date);

  static const _photos = 'progress-photos';

  /// Progress photos, newest first, each with a signed link valid for an hour.
  static Future<List<({String id, String date, String path, String url})>> photos() async {
    final rows = await _db.from('progress_photos').select('id,taken_on,path').order('taken_on', ascending: false).order('created_at', ascending: false);
    if (rows.isEmpty) return [];
    final signed = await _db.storage.from(_photos).createSignedUrlsResult([for (final r in rows) r['path'] as String], 3600);
    // A record whose file is missing is skipped rather than shown broken.
    final urls = {
      for (final s in signed)
        if (s is SignedUrlSuccess) s.path: s.signedUrl,
    };
    return [
      for (final r in rows)
        if (urls[r['path']] != null) (id: r['id'] as String, date: r['taken_on'] as String, path: r['path'] as String, url: urls[r['path']]!),
    ];
  }

  static Future<void> addPhoto(Uint8List bytes, String date, {String contentType = 'image/jpeg'}) async {
    final ext = contentType == 'image/png'
        ? 'png'
        : contentType == 'image/webp'
        ? 'webp'
        : 'jpg';
    final path = '$_uid/$date-${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _db.storage.from(_photos).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: contentType));
    try {
      await _db.from('progress_photos').insert({'taken_on': date, 'path': path});
    } catch (_) {
      await _db.storage.from(_photos).remove([path]);
      rethrow;
    }
  }

  static Future<void> deletePhoto(String id, String path) async {
    await _db.storage.from(_photos).remove([path]);
    await _db.from('progress_photos').delete().eq('id', id);
  }

  /// Sets logged per exercise since [since] (for the muscle map).
  static Future<Map<String, int>> setCountsSince(DateTime since) async {
    final rows = await _db.from('workout_sets').select('exercise_id').gte('created_at', since.toUtc().toIso8601String()).limit(5000);
    final out = <String, int>{};
    for (final r in rows) {
      final id = r['exercise_id'] as String;
      out[id] = (out[id] ?? 0) + 1;
    }
    return out;
  }

  // ---- ranks, XP, quests, medals, leaderboards ---------------------------------

  /// Total XP, XP in the last 24 hours, and overall strength score (null until a ranked lift).
  static Future<({int xp, int xpToday, int? overall})> myStats() async {
    final r = (await _db.rpc('my_stats') as Map).cast<String, dynamic>();
    return (xp: (r['xp'] as num).toInt(), xpToday: (r['xp_today'] as num).toInt(), overall: (r['overall'] as num?)?.toInt());
  }

  /// Best score per exercise, highest first.
  static Future<List<({String exerciseId, int score, double weightKg, int reps})>> liftScores() async {
    final rows = await _db.from('lift_scores').select('exercise_id,best_score,best_weight_kg,best_reps').order('best_score', ascending: false);
    return [
      for (final r in rows)
        (
          exerciseId: r['exercise_id'] as String,
          score: (r['best_score'] as num).toInt(),
          weightKg: (r['best_weight_kg'] as num).toDouble(),
          reps: (r['best_reps'] as num).toInt(),
        ),
    ];
  }

  static Future<List<({String id, String title, int target, int progress, int xp, bool claimed})>> quests(String day, String tz) async {
    final rows = await _db.rpc('my_quests', params: {'p_day': day, 'p_tz': tz}) as List;
    return [
      for (final r in rows.cast<Map>())
        (
          id: r['id'] as String,
          title: r['title'] as String,
          target: (r['target'] as num).toInt(),
          progress: (r['progress'] as num).toInt(),
          xp: (r['xp'] as num).toInt(),
          claimed: r['claimed'] as bool,
        ),
    ];
  }

  static Future<int> claimQuest(String day, String tz, String quest) async =>
      (await _db.rpc('claim_quest', params: {'p_day': day, 'p_tz': tz, 'p_quest': quest}) as num).toInt();

  /// Checks for newly earned medals (awarding them) and returns every medal with progress.
  static Future<List<({String id, String title, String description, int goal, int progress, DateTime? earnedAt})>> medals() async {
    final rows = await _db.rpc('check_medals') as List;
    return [
      for (final r in rows.cast<Map>())
        (
          id: r['id'] as String,
          title: r['title'] as String,
          description: r['description'] as String,
          goal: (r['goal'] as num).toInt(),
          progress: (r['progress'] as num).toInt(),
          earnedAt: r['earned_at'] == null ? null : DateTime.parse(r['earned_at'] as String),
        ),
    ];
  }

  /// metric: strength | xp | streak; scope: friends | country | world.
  static Future<List<({int rank, String userId, String name, String? country, int value, bool isMe})>> leaderboard(
    String metric,
    String scope, {
    String? exercise,
  }) async {
    final rows = await _db.rpc('leaderboard', params: {'metric': metric, 'scope': scope, 'exercise': exercise, 'lim': 50}) as List;
    return [
      for (final r in rows.cast<Map>())
        (
          rank: (r['rank'] as num).toInt(),
          userId: r['user_id'] as String,
          name: r['name'] as String,
          country: r['country'] as String?,
          value: (r['value'] as num).toInt(),
          isMe: r['is_me'] as bool,
        ),
    ];
  }

  // ---- weekly challenges -----------------------------------------------------------

  static Future<List<Challenge>> weekChallenges() async {
    final rows = await _db.rpc('week_challenges') as List;
    return [for (final r in rows.cast<Map>()) Challenge.fromRow(r.cast<String, dynamic>())];
  }

  static Future<void> joinChallenge(String id, bool join) => _db.rpc('join_challenge', params: {'p_challenge': id, 'p_join': join});

  static Future<List<({int rank, String userId, String name, String? country, int value, bool isMe})>> challengeBoard(String id) async {
    final rows = await _db.rpc('challenge_board', params: {'p_challenge': id, 'lim': 50}) as List;
    return [
      for (final r in rows.cast<Map>())
        (
          rank: (r['rank'] as num).toInt(),
          userId: r['user_id'] as String,
          name: r['name'] as String,
          country: r['country'] as String?,
          value: (r['progress'] as num).toInt(),
          isMe: r['is_me'] as bool,
        ),
    ];
  }

  // ---- push -------------------------------------------------------------------

  static Future<void> registerDevice(String token, String platform) => _db.rpc('register_device', params: {'p_token': token, 'p_platform': platform});

  static Future<void> unregisterDevice(String token) => _db.rpc('unregister_device', params: {'p_token': token});

  // ---- invites ------------------------------------------------------------------

  static Future<({String code, int joined, String? invitedBy, bool canRedeem})> myInvite() async {
    final r = (await _db.rpc('my_invite') as Map).cast<String, dynamic>();
    return (
      code: r['code'] as String,
      joined: (r['joined'] as num).toInt(),
      invitedBy: r['invited_by'] as String?,
      canRedeem: (r['can_redeem'] as bool?) ?? false,
    );
  }

  /// Returns the inviter's name.
  static Future<String> redeemInvite(String code) async => await _db.rpc('redeem_invite', params: {'p_code': code}) as String;

  // ---- account ----------------------------------------------------------------

  static Future<void> deleteAccount() async {
    // Storage files are not removed by the database cascade, so delete them first.
    final files = await _db.storage.from(_photos).list(path: _uid, searchOptions: const SearchOptions(limit: 1000));
    if (files.isNotEmpty) await _db.storage.from(_photos).remove([for (final f in files) '$_uid/${f.name}']);
    await _db.rpc('delete_my_account');
    await Reminders.cancelAll();
    await _db.auth.signOut();
  }
}
