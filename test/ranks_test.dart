import 'package:flutter_test/flutter_test.dart';
import 'package:musclex/logic/ranks.dart';

void main() {
  test('tiers by score', () {
    expect(tierFor(1).name, 'Rookie');
    expect(tierFor(400).name, 'Gold');
    expect(tierFor(571).name, 'Platinum');
    expect(tierFor(1000).name, 'Legend');
    expect(nextTier(571)!.name, 'Diamond');
    expect(nextTier(990), isNull);
    expect(tierProgress(475), closeTo(0.5, 0.001));
    expect(tierProgress(1000), 1);
  });

  test('levels from XP', () {
    expect(levelFor(0), (level: 1, into: 0, needed: 100));
    expect(levelFor(99).level, 1);
    expect(levelFor(100), (level: 2, into: 0, needed: 200));
    expect(levelFor(460), (level: 3, into: 160, needed: 300));
    expect(levelFor(4500).level, 10); // matches the Level 10 medal in the database
  });

  test('country names', () {
    expect(countryName('IN'), 'India');
    expect(countryName(null), '');
  });
}
