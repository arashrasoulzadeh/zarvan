import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_gameplay/achievements.dart';

AchievementCatalog makeCatalog() => AchievementCatalog.fromJson({
  'version': 1,
  'achievements': [
    {
      'id': 'first_coin',
      'title': 'First coin',
      'description': 'Collect a coin.',
      'requirements': [
        {'metric': 'coins', 'target': 1},
      ],
    },
    {
      'id': 'collector',
      'title': 'Collector',
      'description': 'Collect three coins.',
      'requirements': [
        {'metric': 'coins', 'target': 3},
      ],
    },
    {
      'id': 'veteran',
      'title': 'Veteran',
      'description': 'Collect coins and defeat a guard.',
      'requirements': [
        {'metric': 'coins', 'target': 3},
        {'metric': 'defeats', 'target': 1},
      ],
    },
  ],
});

void main() {
  group('AchievementCatalog', () {
    test('round-trips declarative JSON and exposes immutable indexes', () {
      final source = {
        'version': 1,
        'achievements': [
          {
            'id': 'first_coin',
            'title': 'First coin',
            'description': 'Collect a coin.',
            'icon': 'coin',
            'category': 'exploration',
            'hidden': true,
            'requirements': [
              {'metric': 'coins', 'target': 1},
            ],
          },
        ],
      };
      final catalog = AchievementCatalog.fromJson(source);
      final encoded = jsonDecode(jsonEncode(catalog.toJson()));

      expect(encoded, source);
      expect(catalog.byId.keys, ['first_coin']);
      expect(catalog.metrics, {'coins'});
      expect(() => catalog.achievements.clear(), throwsUnsupportedError);
      expect(() => catalog.byId.clear(), throwsUnsupportedError);
    });

    test(
      'rejects unsupported versions, malformed entries, and excessive size',
      () {
        expect(
          () => AchievementCatalog.fromJson({'version': 2, 'achievements': []}),
          throwsFormatException,
        );
        expect(
          () => AchievementCatalog.fromJson({
            'version': 1,
            'achievements': [null],
          }),
          throwsFormatException,
        );
        expect(
          () => AchievementCatalog.fromJson({
            'version': 1,
            'achievements': [
              {
                'id': 'invalid_mode',
                'title': 'Invalid',
                'description': 'Invalid mode.',
                'mode': 'exec',
                'requirements': [
                  {'metric': 'coins', 'target': 1},
                ],
              },
            ],
          }),
          throwsFormatException,
        );
        expect(
          () => AchievementCatalog.fromJson({
            'version': 1,
            'achievements': List.filled(
              AchievementCatalog.maxAchievements + 1,
              <String, Object>{},
            ),
          }),
          throwsFormatException,
        );
      },
    );

    test(
      'rejects duplicate IDs, unsafe IDs, invalid targets, and duplicate metrics',
      () {
        const requirement = AchievementRequirement(metric: 'coins', target: 1);
        AchievementDefinition item(
          String id,
          List<AchievementRequirement> goals,
        ) => AchievementDefinition(
          id: id,
          title: 'Title',
          description: 'Description',
          requirements: goals,
        );

        expect(
          () => AchievementCatalog([
            item('one', [requirement]),
            item('one', [requirement]),
          ]),
          throwsArgumentError,
        );
        expect(
          () => AchievementCatalog([
            item('../unsafe', [requirement]),
          ]),
          throwsArgumentError,
        );
        expect(
          () => AchievementCatalog([
            item('bad_target', const [
              AchievementRequirement(metric: 'coins', target: 0),
            ]),
          ]),
          throwsArgumentError,
        );
        expect(
          () => AchievementCatalog([
            item('duplicate_metric', const [
              AchievementRequirement(metric: 'coins', target: 1),
              AchievementRequirement(metric: 'coins', target: 2),
            ]),
          ]),
          throwsArgumentError,
        );
      },
    );

    test(
      'copies definition lists so caller mutations cannot alter the catalog',
      () {
        final requirements = <AchievementRequirement>[
          const AchievementRequirement(metric: 'coins', target: 1),
        ];
        final catalog = AchievementCatalog([
          AchievementDefinition(
            id: 'first_coin',
            title: 'First coin',
            description: 'Collect one coin.',
            requirements: requirements,
          ),
        ]);
        requirements.clear();

        expect(catalog.achievements.single.requirements, hasLength(1));
      },
    );
  });

  group('AchievementTracker', () {
    test(
      'unlocks requirements as metrics arrive and emits each unlock once',
      () {
        final tracker = AchievementTracker(makeCatalog());
        final unlockedIds = <String>[];
        tracker.listen((event) => unlockedIds.add(event.achievement.id));

        expect(tracker.record('coins'), hasLength(1));
        expect(
          tracker.record('coins', amount: 2).map((e) => e.achievement.id),
          ['collector'],
        );
        expect(tracker.record('defeats').map((e) => e.achievement.id), [
          'veteran',
        ]);
        expect(tracker.record('coins'), isEmpty);
        expect(unlockedIds, ['first_coin', 'collector', 'veteran']);
        expect(tracker.unlockedCount, 3);
      },
    );

    test('requires every metric and reports per-achievement progress', () {
      final tracker = AchievementTracker(makeCatalog());
      tracker.record('coins', amount: 3);

      final progress = tracker.progress('veteran');
      expect(progress.unlocked, isFalse);
      expect(progress.values, {'coins': 3, 'defeats': 0});
      expect(progress.targets, {'coins': 3, 'defeats': 1});
      expect(progress.completion, closeTo(0.5, 0.00001));
      expect(() => progress.values.clear(), throwsUnsupportedError);

      tracker.record('defeats');
      expect(tracker.progress('veteran').unlocked, isTrue);
    });

    test('supports any-of goals and reports their best progress fraction', () {
      final catalog = AchievementCatalog.fromJson({
        'version': 1,
        'achievements': [
          {
            'id': 'versatile',
            'title': 'Versatile',
            'description': 'Reach either milestone.',
            'mode': 'any',
            'requirements': [
              {'metric': 'coins', 'target': 4},
              {'metric': 'defeats', 'target': 2},
            ],
          },
        ],
      });
      final tracker = AchievementTracker(catalog);
      tracker.record('coins', amount: 2);

      expect(tracker.progress('versatile').completion, 0.5);
      expect(tracker.record('defeats', amount: 2), hasLength(1));
      expect(tracker.progress('versatile').completion, 1);
    });

    test(
      'rejects undeclared metrics and invalid increments without changing state',
      () {
        final tracker = AchievementTracker(makeCatalog());
        for (final metric in ['unknown', '', '../coins']) {
          expect(() => tracker.record(metric), throwsArgumentError);
        }
        for (final amount in [0, -1, 9007199254740992]) {
          expect(
            () => tracker.record('coins', amount: amount),
            throwsArgumentError,
          );
        }
        expect(tracker.progress('first_coin').values['coins'], 0);
      },
    );

    test('sanitizes restored saves and does not trust forged unlock IDs', () {
      final tracker = AchievementTracker(
        makeCatalog(),
        saveData: {
          'version': 1,
          'metrics': {'coins': 999, 'unknown': 100, 'defeats': -4},
          'unlocked': ['veteran', 'forged-id'],
        },
      );

      expect(tracker.progress('first_coin').unlocked, isTrue);
      expect(tracker.progress('collector').unlocked, isTrue);
      expect(tracker.progress('veteran').unlocked, isFalse);
      expect(tracker.progress('collector').values['coins'], 3);
      expect(tracker.progress('veteran').values['defeats'], 0);
      expect(tracker.unlockedCount, 2);
    });

    test('restores JSON saves and treats unknown save versions as empty', () {
      final tracker = AchievementTracker(makeCatalog())
        ..record('coins', amount: 2);
      final jsonSave = jsonDecode(jsonEncode(tracker.toJson()));
      final restored = AchievementTracker(makeCatalog(), saveData: jsonSave);
      final unknownVersion = AchievementTracker(
        makeCatalog(),
        saveData: {
          'version': 999,
          'metrics': {'coins': 3},
          'unlocked': ['first_coin'],
        },
      );

      expect(restored.progress('first_coin').unlocked, isTrue);
      expect(restored.progress('collector').values['coins'], 2);
      expect(unknownVersion.unlockedCount, 0);
    });

    test('returns a cancellation handle for unlock listeners', () {
      final tracker = AchievementTracker(makeCatalog());
      var calls = 0;
      final cancel = tracker.listen((_) => calls++);
      cancel();

      tracker.record('coins');
      expect(calls, 0);
    });

    test('replaces a live catalog while preserving compatible progress', () {
      final tracker = AchievementTracker(makeCatalog())
        ..record('coins', amount: 2);
      final replacement = AchievementCatalog(const [
        AchievementDefinition(
          id: 'first_coin',
          title: 'First coin',
          description: 'Already earned.',
          requirements: [AchievementRequirement(metric: 'coins', target: 1)],
        ),
        AchievementDefinition(
          id: 'seasonal',
          title: 'Seasonal',
          description: 'Collect two coins.',
          category: 'seasonal',
          hidden: true,
          requirements: [AchievementRequirement(metric: 'coins', target: 2)],
        ),
      ]);

      final newlyUnlocked = tracker.replaceCatalog(replacement);
      expect(newlyUnlocked.map((event) => event.achievement.id), ['seasonal']);
      expect(tracker.catalog, same(replacement));
      expect(tracker.unlockedCount, 2);
      expect(tracker.progress('seasonal').completion, 1);
      expect(() => tracker.progress('collector'), throwsArgumentError);
    });
  });
}
