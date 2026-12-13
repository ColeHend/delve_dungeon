import 'dart:math' as math;

import 'dungeon_generator.dart';
import 'house_rules.dart';
import 'models.dart';

/// A run of text in an [ExplainStep]; [strong] runs are the result of the
/// step and draw bold (the `<b>` in Rules.dc.html line 158).
class ExplainPart {
  const ExplainPart(this.text, {this.strong = false});

  final String text;
  final bool strong;

  @override
  bool operator ==(Object other) =>
      other is ExplainPart && text == other.text && strong == other.strong;

  @override
  int get hashCode => Object.hash(text, strong);

  @override
  String toString() => strong ? '**$text**' : text;
}

/// One numbered line of the "Check a dungeon" panel (Rules.dc.html lines
/// 150-162), e.g. title "Loot score", parts "CR 4 + 5 rooms = " and a strong
/// "9".
class ExplainStep {
  const ExplainStep(this.title, this.parts);

  /// "Loot score", "Rarity band", "Cap", "Items" or "Gold".
  final String title;
  final List<ExplainPart> parts;

  /// The parts joined as plain text: "CR 4 + 5 rooms = 9".
  String get text => parts.map((p) => p.text).join();

  @override
  String toString() => '$title: ${parts.join()}';
}

/// Runs [rules] on one setup, without a seed, as the five steps of the
/// "Check a dungeon" panel (Rules.dc.html line 158). For CR 4, 5 rooms,
/// Medium and no modifiers under the defaults:
///
/// 1. Loot score: CR 4 + 5 rooms = **9**
/// 2. Rarity band: 9 is in 9–14, so **Uncommon**
/// 3. Cap: CR 1–4 allows up to Rare, not reached
/// 4. Items: Medium rolls 3–5: 1 Uncommon, the rest Common
/// 5. Gold: 4 × 5 × 25 = **500 gp**
///
/// Every number agrees with [DungeonGenerator.previewLoot] for the same
/// [params] and rules, which assumes all [DungeonParams.rooms] fit on every
/// floor. Modifiers count as the generator counts them
/// ([DungeonParams.bossApplies], [DungeonParams.noCombatApplies]).
///
/// With several [DungeonParams.floors] the rooms are counted on every floor
/// (rooms × floors) and the items read "Large rolls 5–7 per floor × 3 =
/// 15–21". One floor reads exactly as before.
List<ExplainStep> explainLoot(HouseRules rules, DungeonParams params) {
  final cr = params.cr;
  final floors = params.floors;
  final rooms = params.rooms * floors;
  final boss = params.bossApplies;
  final noCombat = params.noCombatApplies;

  // 1. Loot score.
  final score = cr +
      rooms +
      (boss ? rules.bossBonus : 0) +
      (noCombat ? rules.noCombatBonus : 0);
  final sum = StringBuffer('CR $cr + $rooms ${rooms == 1 ? 'room' : 'rooms'}');
  if (boss) sum.write(' + boss ${rules.bossBonus}');
  if (noCombat) sum.write(' + no combat ${rules.noCombatBonus}');
  sum.write(' = ');
  final scoreStep = ExplainStep('Loot score', [
    ExplainPart('$sum'),
    ExplainPart('$score', strong: true),
  ]);

  // 2. Rarity band, picked as HouseRules.rarityForScore picks it: the band
  // with the highest minimum at or below the score (first one on a tie).
  final scoreRarity = rules.rarityForScore(score);
  ScoreBand? band;
  for (final b in rules.scoreBands) {
    if (score >= b.minScore && (band == null || b.minScore > band.minScore)) {
      band = b;
    }
  }
  final String bandText;
  if (band != null) {
    int? next;
    for (final b in rules.scoreBands) {
      if (b.minScore > band.minScore && (next == null || b.minScore < next)) {
        next = b.minScore;
      }
    }
    bandText = next == null
        ? '$score is in ${band.minScore} and up, so '
        : '$score is in ${band.minScore}–${next - 1}, so ';
  } else if (rules.scoreBands.isEmpty) {
    bandText = 'No score bands, so ';
  } else {
    final lowest = rules.scoreBands.map((b) => b.minScore).reduce(math.min);
    bandText = '$score is below $lowest, so ';
  }
  final bandStep = ExplainStep('Rarity band', [
    ExplainPart(bandText),
    ExplainPart(scoreRarity.label, strong: true),
  ]);

  // 3. Cap.
  final cap = rules.capForCr(cr);
  final List<ExplainPart> capParts;
  if (cap == null) {
    final open = rules.capRuleLabelOrOpen(cr);
    // "CR 11+" reads "CR 11 and up" here, as in the cap table.
    final label = open.endsWith('+')
        ? '${open.substring(0, open.length - 1)} and up'
        : open;
    capParts = [ExplainPart('$label has no cap')];
  } else {
    final label = rules.capRuleLabel(cr) ?? 'CR $cr';
    final head = '$label allows up to ${cap.label}, ';
    if (scoreRarity.index > cap.index) {
      capParts = [
        ExplainPart('${head}so capped at '),
        ExplainPart(cap.label, strong: true),
      ];
    } else if (scoreRarity == cap) {
      capParts = [ExplainPart('${head}just reached')];
    } else {
      capParts = [ExplainPart('${head}not reached')];
    }
  }
  final capStep = ExplainStep('Cap', capParts);
  final top = cap != null && cap.index < scoreRarity.index ? cap : scoreRarity;

  // 4. Items.
  final itemsStep = ExplainStep('Items', [
    ExplainPart(_itemsText(rules, params.size, top, params.deadEnd, floors)),
  ]);

  // 5. Gold.
  final multiplier = params.deadEnd ? rules.deadEndGoldMultiplier : 1;
  final gold = cr * rooms * rules.goldPerCrPerRoom * multiplier;
  final goldStep = ExplainStep('Gold', [
    ExplainPart('$cr × $rooms × ${rules.goldPerCrPerRoom}'
        '${params.deadEnd ? ' × ${rules.deadEndGoldMultiplier}' : ''} = '),
    ExplainPart(formatGp(gold), strong: true),
  ]);

  return [scoreStep, bandStep, capStep, itemsStep, goldStep];
}

/// "Medium rolls 3–5: 1 Uncommon, the rest Common". Walks every count the
/// size can roll and splits it the way the loot calculator does: top prizes
/// first, then runner-ups (rolled only when two or more items remain),
/// then the rest. With several [floors] the size rolls once per floor:
/// "Large rolls 5–7 per floor × 3 = 15–21: ...".
String _itemsText(HouseRules rules, DungeonSize size, Rarity top,
    bool deadEnd, int floors) {
  final band = rules.band(size);
  final oneLo = band.minItems;
  final oneHi = math.max(band.minItems, band.maxItems);
  final lo = oneLo * floors;
  final hi = oneHi * floors;
  final one = oneLo == oneHi ? '$oneLo' : '$oneLo–$oneHi';
  final rolls = floors == 1
      ? one
      : '$one per floor × $floors = ${lo == hi ? '$lo' : '$lo–$hi'}';

  var topsMin = 1 << 30, topsMax = 0;
  var runMin = 1 << 30, runMax = 0;
  var restMax = 0;
  final rLo = math.min(rules.runnerUpMin, rules.runnerUpMax);
  final rHi = math.max(rules.runnerUpMin, rules.runnerUpMax);
  for (var count = lo; count <= hi; count++) {
    final tops = math.max(0, math.min(rules.topPrizes, count));
    final afterTop = count - tops;
    final options = afterTop >= 2 ? [rLo, rHi] : [rules.runnerUpMin];
    for (final o in options) {
      final runners = math.max(0, math.min(o, afterTop));
      runMin = math.min(runMin, runners);
      runMax = math.max(runMax, runners);
      restMax = math.max(restMax, afterTop - runners);
    }
    topsMin = math.min(topsMin, tops);
    topsMax = math.max(topsMax, tops);
  }

  String range(int a, int b) => a == b ? '$a' : '$a–$b';
  // Each group: rarity, how many (null for the remainder).
  final groups = <(Rarity, String?)>[
    if (!deadEnd && topsMax > 0) (top, range(topsMin, topsMax)),
    if (runMax > 0) (top.lowered(1), range(runMin, runMax)),
    if (restMax > 0) (top.lowered(2), null),
  ];
  // Neighbours of the same rarity merge, and the last group always takes
  // whatever is left, so it reads "the rest".
  final merged = <(Rarity, String?)>[];
  for (final g in groups) {
    if (merged.isNotEmpty && merged.last.$1 == g.$1) {
      merged[merged.length - 1] = (g.$1, null);
    } else {
      merged.add(g);
    }
  }

  final head = '${size.label} rolls $rolls';
  final words = <String>[];
  for (var i = 0; i < merged.length; i++) {
    final (rarity, count) = merged[i];
    final last = i == merged.length - 1;
    if (!last) {
      words.add('$count ${rarity.label}');
    } else if (merged.length == 1 && !deadEnd) {
      words.add('all ${rarity.label}');
    } else {
      words.add('the rest ${rarity.label}');
    }
  }
  if (deadEnd) {
    return '$head. Dead end: no top prize, '
        '${words.isEmpty ? 'nothing else' : words.join(', ')}';
  }
  return words.isEmpty ? '$head: nothing' : '$head: ${words.join(', ')}';
}
