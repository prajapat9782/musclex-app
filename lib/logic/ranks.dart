import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// Strength tiers for a 1–1000 score.
class Tier {
  const Tier(this.name, this.min, this.color);
  final String name;
  final int min;
  final Color color;
}

const tiers = [
  Tier('Rookie', 0, Color(0xFF9AA0A6)),
  Tier('Bronze', 100, Color(0xFFC07A45)),
  Tier('Silver', 250, Color(0xFFB8C2CC)),
  Tier('Gold', 400, Color(0xFFE8B931)),
  Tier('Platinum', 550, Color(0xFF5EEAD4)),
  Tier('Diamond', 700, Color(0xFF7CC8FF)),
  Tier('Titan', 850, Color(0xFFE9B8FF)),
  Tier('Legend', 950, Color(0xFFFF8A4C)),
];

Tier tierFor(int score) => tiers.lastWhere((t) => score >= t.min);

Tier? nextTier(int score) {
  final i = tiers.indexOf(tierFor(score));
  return i + 1 < tiers.length ? tiers[i + 1] : null;
}

/// 0–1 progress from the current tier to the next one (1 at Legend).
double tierProgress(int score) {
  final t = tierFor(score), n = nextTier(score);
  if (n == null) return 1;
  return ((score - t.min) / (n.min - t.min)).clamp(0, 1).toDouble();
}

/// Levels: reaching level L takes 50·L·(L−1) XP in total
/// (level 2 at 100, level 3 at 300, level 10 at 4,500).
int xpForLevel(int level) => 50 * level * (level - 1);

({int level, int into, int needed}) levelFor(int xp) {
  final l = ((1 + sqrt(1 + 8 * max(0, xp) / 100)) / 2).floor();
  return (level: l, into: xp - xpForLevel(l), needed: xpForLevel(l + 1) - xpForLevel(l));
}

const countries = [
  ('AE', 'United Arab Emirates'),
  ('AR', 'Argentina'),
  ('AU', 'Australia'),
  ('BD', 'Bangladesh'),
  ('BR', 'Brazil'),
  ('CA', 'Canada'),
  ('CH', 'Switzerland'),
  ('CN', 'China'),
  ('DE', 'Germany'),
  ('EG', 'Egypt'),
  ('ES', 'Spain'),
  ('FR', 'France'),
  ('GB', 'United Kingdom'),
  ('ID', 'Indonesia'),
  ('IE', 'Ireland'),
  ('IN', 'India'),
  ('IT', 'Italy'),
  ('JP', 'Japan'),
  ('KE', 'Kenya'),
  ('KR', 'South Korea'),
  ('LK', 'Sri Lanka'),
  ('MX', 'Mexico'),
  ('MY', 'Malaysia'),
  ('NG', 'Nigeria'),
  ('NL', 'Netherlands'),
  ('NP', 'Nepal'),
  ('NZ', 'New Zealand'),
  ('PH', 'Philippines'),
  ('PK', 'Pakistan'),
  ('PL', 'Poland'),
  ('PT', 'Portugal'),
  ('QA', 'Qatar'),
  ('RU', 'Russia'),
  ('SA', 'Saudi Arabia'),
  ('SE', 'Sweden'),
  ('SG', 'Singapore'),
  ('TH', 'Thailand'),
  ('TR', 'Türkiye'),
  ('UA', 'Ukraine'),
  ('US', 'United States'),
  ('VN', 'Vietnam'),
  ('ZA', 'South Africa'),
];

String countryName(String? code) => countries.firstWhere((c) => c.$1 == code, orElse: () => (code ?? '', code ?? '')).$2;
