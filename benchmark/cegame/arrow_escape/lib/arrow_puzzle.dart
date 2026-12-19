import 'dart:math' as math;

enum ArrowDirection { up, down, left, right }

enum ArrowBudget { moves, hearts }

enum ArrowPhase { playing, won, lost }

class ArrowDefinition {
  const ArrowDefinition({
    required this.id,
    required this.column,
    required this.row,
    required this.direction,
    this.requires = const [],
    this.color = 0xFF56D9F4,
  });
  final String id;
  final int column;
  final int row;
  final ArrowDirection direction;
  final List<String> requires;
  final int color;
}

class ArrowLevel {
  const ArrowLevel({
    required this.id,
    required this.title,
    required this.budget,
    required this.initialBudget,
    required this.arrows,
  });
  final String id;
  final String title;
  final ArrowBudget budget;
  final int initialBudget;
  final List<ArrowDefinition> arrows;
}

class ArrowState {
  ArrowState(this.definition)
    : x = 270 + definition.column * 82,
      y = 247 + definition.row * 60;
  final ArrowDefinition definition;
  double x;
  double y;
  bool moving = false;
  bool removed = false;
  bool blocked = false;
  double blockedFor = 0;
  bool hinted = false;
}

class ArrowPuzzle {
  static const boardColumns = 9;
  static const boardRows = 7;
  static const levels = <ArrowLevel>[
    ArrowLevel(
      id: 'tutorial',
      title: 'TUTORIAL',
      budget: ArrowBudget.moves,
      initialBudget: 7,
      arrows: [
        ArrowDefinition(
          id: 'north',
          column: 4,
          row: 1,
          direction: ArrowDirection.up,
          color: 0xFF56D9F4,
        ),
        ArrowDefinition(
          id: 'east',
          column: 2,
          row: 2,
          direction: ArrowDirection.right,
          color: 0xFFFFC857,
        ),
        ArrowDefinition(
          id: 'south',
          column: 6,
          row: 1,
          direction: ArrowDirection.down,
          color: 0xFF9B8CFF,
        ),
        ArrowDefinition(
          id: 'west',
          column: 7,
          row: 5,
          direction: ArrowDirection.left,
          color: 0xFFFF7495,
        ),
        ArrowDefinition(
          id: 'blocked',
          column: 1,
          row: 4,
          direction: ArrowDirection.right,
          color: 0xFF72E0A2,
        ),
        ArrowDefinition(
          id: 'stopper',
          column: 4,
          row: 4,
          direction: ArrowDirection.up,
          color: 0xFFFF8C69,
        ),
      ],
    ),
    ArrowLevel(
      id: 'modes_and_hint',
      title: 'MODES + HINT',
      budget: ArrowBudget.hearts,
      initialBudget: 3,
      arrows: [
        ArrowDefinition(
          id: 'and_key_left',
          column: 1,
          row: 1,
          direction: ArrowDirection.left,
          color: 0xFF56D9F4,
        ),
        ArrowDefinition(
          id: 'and_key_right',
          column: 1,
          row: 5,
          direction: ArrowDirection.left,
          color: 0xFFFFC857,
        ),
        ArrowDefinition(
          id: 'and_lock',
          column: 6,
          row: 3,
          direction: ArrowDirection.right,
          requires: ['and_key_left', 'and_key_right'],
          color: 0xFF9B8CFF,
        ),
        ArrowDefinition(
          id: 'blocker',
          column: 5,
          row: 2,
          direction: ArrowDirection.down,
          color: 0xFFFF7495,
        ),
        ArrowDefinition(
          id: 'blocked',
          column: 5,
          row: 0,
          direction: ArrowDirection.down,
          color: 0xFF72E0A2,
        ),
      ],
    ),
    ArrowLevel(
      id: 'prerequisite_chain',
      title: 'KEY CHAIN',
      budget: ArrowBudget.moves,
      initialBudget: 3,
      arrows: [
        ArrowDefinition(
          id: 'key_a',
          column: 1,
          row: 1,
          direction: ArrowDirection.left,
          color: 0xFF56D9F4,
        ),
        ArrowDefinition(
          id: 'lock_b',
          column: 4,
          row: 3,
          direction: ArrowDirection.right,
          requires: ['key_a'],
          color: 0xFFFFC857,
        ),
        ArrowDefinition(
          id: 'lock_c',
          column: 7,
          row: 5,
          direction: ArrowDirection.down,
          requires: ['lock_b'],
          color: 0xFFFF7495,
        ),
      ],
    ),
  ];

  int levelIndex = 0;
  int remaining = 0;
  ArrowPhase phase = ArrowPhase.playing;
  String? hintedId;
  String? feedback;
  double feedbackFor = 0;
  double hintFor = 0;
  late List<ArrowState> arrows;
  bool _lastClearInFlight = false;
  ArrowLevel get level => levels[levelIndex];

  ArrowPuzzle() {
    restart();
  }

  void restart() {
    phase = ArrowPhase.playing;
    remaining = level.initialBudget;
    hintedId = null;
    feedback = null;
    hintFor = feedbackFor = 0;
    _lastClearInFlight = false;
    arrows = level.arrows.map(ArrowState.new).toList();
  }

  void nextLevel() {
    levelIndex = (levelIndex + 1) % levels.length;
    restart();
  }

  bool isUnlocked(ArrowState arrow) => arrow.definition.requires.every(
    (id) => arrows.any((a) => a.definition.id == id && a.removed),
  );

  bool isKey(ArrowState arrow) =>
      !arrow.removed &&
      arrows.any(
        (other) =>
            !other.removed &&
            other.definition.requires.contains(arrow.definition.id),
      );

  bool pathIsClear(ArrowState arrow) {
    final (dx, dy) = _vector(arrow.definition.direction);
    final startCol = ((arrow.x - 270) / 82).round();
    final startRow = ((arrow.y - 247) / 60).round();
    for (final other in arrows) {
      if (identical(other, arrow) || other.removed || other.moving) continue;
      final col = ((other.x - 270) / 82).round();
      final row = ((other.y - 247) / 60).round();
      if (dx != 0 && row == startRow && (col - startCol) * dx > 0) return false;
      if (dy != 0 && col == startCol && (row - startRow) * dy > 0) return false;
    }
    return true;
  }

  ArrowState? legalHint() {
    for (final arrow in arrows) {
      if (!arrow.removed &&
          !arrow.moving &&
          isUnlocked(arrow) &&
          pathIsClear(arrow))
        return arrow;
    }
    return null;
  }

  void requestHint() {
    if (phase != ArrowPhase.playing) return;
    for (final arrow in arrows) {
      arrow.hinted = false;
    }
    final target = legalHint();
    hintedId = target?.definition.id;
    if (target != null) {
      target.hinted = true;
      hintFor = .9;
    }
  }

  void tapAt(double x, double y) {
    if (_inside(x, y, 1130, 626, 108, 48)) {
      restart();
      return;
    }
    if (_inside(x, y, 1010, 566, 228, 44)) {
      nextLevel();
      return;
    }
    if (phase != ArrowPhase.playing) return;
    if (_inside(x, y, 1010, 626, 108, 48)) {
      requestHint();
      return;
    }
    final arrow = arrows.where((a) {
      return !a.removed &&
          !a.moving &&
          (x - a.x).abs() <= 37 &&
          (y - a.y).abs() <= 24;
    }).firstOrNull;
    if (arrow != null) _attempt(arrow);
  }

  void _attempt(ArrowState arrow) {
    if (level.budget == ArrowBudget.moves)
      remaining = math.max(0, remaining - 1);
    if (!isUnlocked(arrow)) {
      _failedAttempt(arrow, 'LOCKED');
      return;
    }
    if (!pathIsClear(arrow)) {
      _failedAttempt(arrow, 'BLOCKED');
      return;
    }
    arrow.hinted = false;
    if (hintedId == arrow.definition.id) hintedId = null;
    arrow.moving = true;
    feedback = null;
    _lastClearInFlight = arrows.where((a) => !a.removed).length == 1;
    if (level.budget == ArrowBudget.moves &&
        remaining == 0 &&
        !_lastClearInFlight)
      phase = ArrowPhase.lost;
  }

  void _failedAttempt(ArrowState arrow, String message) {
    arrow.blocked = true;
    arrow.blockedFor = .32;
    feedback = message;
    feedbackFor = .7;
    if (level.budget == ArrowBudget.hearts)
      remaining = math.max(0, remaining - 1);
    if (remaining == 0) phase = ArrowPhase.lost;
  }

  void update(double dt) {
    if (feedbackFor > 0) {
      feedbackFor = math.max(0, feedbackFor - dt);
      if (feedbackFor == 0) feedback = null;
    }
    if (hintFor > 0) {
      hintFor = math.max(0, hintFor - dt);
      if (hintFor == 0) {
        hintedId = null;
        for (final arrow in arrows) {
          arrow.hinted = false;
        }
      }
    }
    for (final arrow in arrows) {
      if (arrow.blockedFor > 0) {
        arrow.blockedFor = math.max(0, arrow.blockedFor - dt);
        if (arrow.blockedFor == 0) arrow.blocked = false;
      }
      if (!arrow.moving) continue;
      final (dx, dy) = _vector(arrow.definition.direction);
      arrow.x += dx * 560 * dt;
      arrow.y += dy * 560 * dt;
      if (arrow.x < 190 || arrow.x > 1090 || arrow.y < 190 || arrow.y > 595) {
        arrow.moving = false;
        arrow.removed = true;
        if (arrows.every((a) => a.removed)) {
          phase = ArrowPhase.won;
        } else if (level.budget == ArrowBudget.moves && remaining == 0) {
          phase = ArrowPhase.lost;
        }
      }
    }
  }

  Map<String, Object?> snapshot() => {
    'level': level.id,
    'mode': level.budget.name,
    'phase': phase.name,
    'remaining': remaining,
    'arrows': [
      for (final a in arrows)
        {
          'id': a.definition.id,
          'column': ((a.x - 270) / 82).round(),
          'row': ((a.y - 247) / 60).round(),
          'direction': a.definition.direction.name,
          'moving': a.moving,
          'removed': a.removed,
          'unlocked': isUnlocked(a),
          'key': isKey(a),
          'hinted': a.hinted,
        },
    ],
  };

  static (int, int) _vector(ArrowDirection direction) => switch (direction) {
    ArrowDirection.up => (0, -1),
    ArrowDirection.down => (0, 1),
    ArrowDirection.left => (-1, 0),
    ArrowDirection.right => (1, 0),
  };
  static bool _inside(
    double x,
    double y,
    double left,
    double top,
    double w,
    double h,
  ) => x >= left && x <= left + w && y >= top && y <= top + h;
}
