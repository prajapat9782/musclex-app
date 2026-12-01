enum Slot { breakfast, lunch, snack, dinner }

extension SlotX on Slot {
  String get label => const {Slot.breakfast: 'Breakfast', Slot.lunch: 'Lunch', Slot.snack: 'Snacks', Slot.dinner: 'Dinner'}[this]!;

  static Slot parse(String? s) => Slot.values.asNameMap()[s] ?? Slot.snack;
}

const kNewsTopics = ['Training', 'Nutrition', 'Research', 'Recovery', 'Supplements', 'Events', 'Gear', 'Mindset'];

class Profile {
  Profile({
    this.name = '',
    this.sex = 'male',
    this.age = 26,
    this.heightCm = 178,
    this.weightKg = 72,
    this.targetKg = 68,
    this.goal = 'muscle',
    this.activity = 'moderate',
    this.level = 'intermediate',
    this.daysPerWeek = 4,
    this.units = 'metric',
    List<String>? newsTopics,
    this.isPublic = true,
    this.country,
  }) : newsTopics = newsTopics ?? [...kNewsTopics];

  String name, sex, goal, activity, level, units;
  int age, daysPerWeek;
  double heightCm, weightKg, targetKg;
  List<String> newsTopics;
  bool isPublic;

  /// ISO country code for country leaderboards, e.g. 'IN'.
  String? country;

  Profile copy() => Profile.fromJson(toJson());

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
    name: (j['name'] as String?) ?? '',
    sex: (j['sex'] as String?) ?? 'male',
    age: (j['age'] as num?)?.toInt() ?? 26,
    heightCm: (j['height_cm'] as num?)?.toDouble() ?? 178,
    weightKg: (j['weight_kg'] as num?)?.toDouble() ?? 72,
    targetKg: (j['target_kg'] as num?)?.toDouble() ?? 68,
    goal: (j['goal'] as String?) ?? 'muscle',
    activity: (j['activity'] as String?) ?? 'moderate',
    level: (j['level'] as String?) ?? 'intermediate',
    daysPerWeek: (j['days_per_week'] as num?)?.toInt() ?? 4,
    units: (j['units'] as String?) ?? 'metric',
    newsTopics: ((j['news_topics'] as List?) ?? kNewsTopics).cast<String>().toList(),
    isPublic: (j['is_public'] as bool?) ?? true,
    country: j['country'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'name': name.trim(),
    'sex': sex,
    'age': age,
    'height_cm': double.parse(heightCm.toStringAsFixed(1)),
    'weight_kg': double.parse(weightKg.toStringAsFixed(1)),
    'target_kg': double.parse(targetKg.toStringAsFixed(1)),
    'goal': goal,
    'activity': activity,
    'level': level,
    'days_per_week': daysPerWeek,
    'units': units,
    'news_topics': newsTopics,
    'is_public': isPublic,
    'country': country,
  };
}

/// A food with nutrition for ONE serving, plus how many servings.
class Food {
  const Food({
    required this.source,
    this.ref,
    required this.name,
    required this.serving,
    required this.kcal,
    required this.protein,
    required this.carbs,
    required this.fat,
    this.quantity = 1,
  });

  final String source; // local | off | usda | custom
  final String? ref;
  final String name, serving;
  final double kcal, protein, carbs, fat, quantity;

  Food withQty(double q) => Food(source: source, ref: ref, name: name, serving: serving, kcal: kcal, protein: protein, carbs: carbs, fat: fat, quantity: q);

  factory Food.fromJson(Map<String, dynamic> j) => Food(
    source: (j['source'] as String?) ?? 'custom',
    ref: j['ref'] as String?,
    name: j['name'] as String,
    serving: (j['serving'] as String?) ?? '1 serving',
    kcal: (j['kcal'] as num).toDouble(),
    protein: (j['protein'] as num?)?.toDouble() ?? 0,
    carbs: (j['carbs'] as num?)?.toDouble() ?? 0,
    fat: (j['fat'] as num?)?.toDouble() ?? 0,
    quantity: (j['quantity'] as num?)?.toDouble() ?? 1,
  );

  Map<String, dynamic> toJson() => {
    'source': source,
    'ref': ref,
    'name': name,
    'serving': serving,
    'kcal': kcal,
    'protein': protein,
    'carbs': carbs,
    'fat': fat,
    'quantity': quantity,
  };
}

class FoodEntry extends Food {
  const FoodEntry({
    required this.id,
    required this.date,
    required this.slot,
    required super.source,
    super.ref,
    required super.name,
    required super.serving,
    required super.kcal,
    required super.protein,
    required super.carbs,
    required super.fat,
    super.quantity,
  });

  final String id, date;
  final Slot slot;

  factory FoodEntry.fromRow(Map<String, dynamic> r) {
    final f = Food.fromJson(r);
    return FoodEntry(
      id: r['id'] as String,
      date: r['eaten_on'] as String,
      slot: SlotX.parse(r['slot'] as String?),
      source: f.source,
      ref: f.ref,
      name: f.name,
      serving: f.serving,
      kcal: f.kcal,
      protein: f.protein,
      carbs: f.carbs,
      fat: f.fat,
      quantity: f.quantity,
    );
  }

  Food get food => Food(source: source, ref: ref, name: name, serving: serving, kcal: kcal, protein: protein, carbs: carbs, fat: fat, quantity: quantity);
}

class Totals {
  const Totals(this.kcal, this.protein, this.carbs, this.fat);
  final double kcal, protein, carbs, fat;

  static Totals of(Iterable<Food> items) {
    var k = 0.0, p = 0.0, c = 0.0, f = 0.0;
    for (final e in items) {
      k += e.kcal * e.quantity;
      p += e.protein * e.quantity;
      c += e.carbs * e.quantity;
      f += e.fat * e.quantity;
    }
    return Totals(k, p, c, f);
  }
}

class SavedMeal {
  SavedMeal(this.id, this.name, this.items);
  final String id, name;
  final List<Food> items;
}

class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    required this.group,
    required this.equipment,
    required this.level,
    required this.muscles,
    required this.steps,
    this.ranked = false,
  });

  final String id, name, group, equipment, level;
  final List<String> muscles, steps;

  /// True when the lift has a strength standard and earns a 1–1000 score.
  final bool ranked;

  factory Exercise.fromRow(Map<String, dynamic> r) => Exercise(
    id: r['id'] as String,
    name: r['name'] as String,
    group: r['muscle_group'] as String,
    equipment: r['equipment'] as String,
    level: r['level'] as String,
    muscles: ((r['muscles'] as List?) ?? []).cast<String>(),
    steps: ((r['steps'] as List?) ?? []).cast<String>(),
    ranked: r['elite_m'] != null,
  );
}

class FeedPost {
  FeedPost({
    required this.id,
    required this.userId,
    required this.authorName,
    required this.authorGoal,
    required this.streak,
    required this.title,
    required this.body,
    required this.stats,
    required this.createdAt,
    required this.cheers,
    required this.cheered,
    required this.isMine,
  });

  final String id, userId, authorName, authorGoal, title, body;
  final int streak;
  final List<Map<String, dynamic>> stats;
  final DateTime createdAt;
  int cheers;
  bool cheered;
  final bool isMine;

  factory FeedPost.fromRow(Map<String, dynamic> r) => FeedPost(
    id: r['id'] as String,
    userId: r['user_id'] as String,
    authorName: r['author_name'] as String,
    authorGoal: (r['author_goal'] as String?) ?? 'muscle',
    streak: (r['streak'] as num?)?.toInt() ?? 0,
    title: r['title'] as String,
    body: (r['body'] as String?) ?? '',
    stats: ((r['stats'] as List?) ?? []).cast<Map<String, dynamic>>(),
    createdAt: DateTime.parse(r['created_at'] as String),
    cheers: (r['cheers'] as num?)?.toInt() ?? 0,
    cheered: (r['cheered'] as bool?) ?? false,
    isMine: (r['is_mine'] as bool?) ?? false,
  );
}

class Athlete {
  Athlete(this.id, this.name, this.streak, {this.goal, this.isFollowing = false});
  final String id, name;
  final String? goal;
  final int streak;
  bool isFollowing;
}

class Challenge {
  Challenge({
    required this.id,
    required this.title,
    required this.description,
    required this.target,
    required this.xp,
    required this.endsAt,
    required this.joined,
    required this.progress,
    required this.participants,
    required this.completed,
  });

  final String id, title, description;
  final int target, xp, progress;
  final DateTime endsAt;
  bool joined, completed;
  int participants;

  factory Challenge.fromRow(Map<String, dynamic> r) => Challenge(
    id: r['id'] as String,
    title: r['title'] as String,
    description: r['description'] as String,
    target: (r['target'] as num).toInt(),
    xp: (r['xp'] as num).toInt(),
    endsAt: DateTime.parse(r['ends_at'] as String).toLocal(),
    joined: r['joined'] as bool,
    progress: (r['progress'] as num).toInt(),
    participants: (r['participants'] as num).toInt(),
    completed: r['completed'] as bool,
  );
}
