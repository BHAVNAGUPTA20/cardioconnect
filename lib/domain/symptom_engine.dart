// Deterministic symptom triage rules.
//
// DRAFT RULESET: these rules are conservative defaults written for the
// prototype. They MUST be reviewed and approved by the treating cardiac
// surgery / cardiology team before clinical use. The ruleset version is stored
// with every submission so that each decision can be traced.
//
// The engine never diagnoses. It only maps structured yes/no answers to one
// of four action levels and pre-written, translated instructions.

import 'dart:convert';

const String kSymptomRulesetVersion = 'SYM-RULES-0.1.0-DRAFT';

enum SymptomId {
  chestPain,
  breathless,
  palpitations,
  dizziness,
  fainted,
  legSwelling,
  fever,
  woundProblem,
  bleeding,
  blackStoolOrBloodUrine,
  neuro,
}

/// Follow-up questions shown only when the main answer is "yes".
const Map<SymptomId, String> kFollowUpKey = {
  SymptomId.chestPain: 'sym.chestPain.followUp',
  SymptomId.breathless: 'sym.breathless.followUp',
  SymptomId.bleeding: 'sym.bleeding.followUp',
  SymptomId.legSwelling: 'sym.legSwelling.followUp',
};

/// Ordered from most to least urgent.
enum SymptomLevel { emergency, sameDay, soon, none }

class SymptomAnswer {
  const SymptomAnswer({this.present = false, this.followUp = false});
  final bool present;
  final bool followUp; // meaning depends on the question (see kFollowUpKey)

  Map<String, bool> toJson() => {'present': present, 'followUp': followUp};
}

class TriggeredRule {
  const TriggeredRule(this.id, this.level, this.messageKey);
  final String id;
  final SymptomLevel level;
  final String messageKey;
}

class SymptomAssessment {
  const SymptomAssessment(this.level, this.rules);
  final SymptomLevel level;
  final List<TriggeredRule> rules;

  /// Header + rule messages + standing instructions, as translation keys.
  List<String> get messageKeys {
    final keys = <String>['sym.level.${level.name}'];
    for (final r in rules) {
      if (!keys.contains(r.messageKey)) keys.add(r.messageKey);
    }
    if (level == SymptomLevel.emergency) {
      keys.add('sym.callAmbulance');
      keys.add('sym.doNotWaitForApp');
    } else if (level == SymptomLevel.sameDay) {
      keys.add('sym.ifCannotReach');
      keys.add('sym.doNotWaitForApp');
    }
    return keys;
  }
}

class _Rule {
  const _Rule(this.id, this.level, this.messageKey, this.when);
  final String id;
  final SymptomLevel level;
  final String messageKey;
  final bool Function(Map<SymptomId, SymptomAnswer> a) when;
}

bool _p(Map<SymptomId, SymptomAnswer> a, SymptomId id) => a[id]?.present ?? false;
bool _f(Map<SymptomId, SymptomAnswer> a, SymptomId id) =>
    (a[id]?.present ?? false) && (a[id]?.followUp ?? false);

final List<_Rule> _rules = [
  // ---- Emergency ----
  _Rule('E1', SymptomLevel.emergency, 'sym.rule.severeChestPain',
      (a) => _f(a, SymptomId.chestPain)),
  _Rule('E2', SymptomLevel.emergency, 'sym.rule.severeBreathless',
      (a) => _f(a, SymptomId.breathless)),
  _Rule('E3', SymptomLevel.emergency, 'sym.rule.fainted',
      (a) => _p(a, SymptomId.fainted)),
  _Rule('E4', SymptomLevel.emergency, 'sym.rule.neuro',
      (a) => _p(a, SymptomId.neuro)),
  _Rule('E5', SymptomLevel.emergency, 'sym.rule.heavyBleeding',
      (a) => _f(a, SymptomId.bleeding)),
  _Rule('E6', SymptomLevel.emergency, 'sym.rule.palpitationsWithWarning',
      (a) =>
          _p(a, SymptomId.palpitations) &&
          (_p(a, SymptomId.dizziness) || _p(a, SymptomId.chestPain))),
  _Rule('E7', SymptomLevel.emergency, 'sym.rule.blackStoolWithDizziness',
      (a) => _p(a, SymptomId.blackStoolOrBloodUrine) && _p(a, SymptomId.dizziness)),
  // ---- Same day ----
  _Rule('S1', SymptomLevel.sameDay, 'sym.rule.chestPain',
      (a) => _p(a, SymptomId.chestPain)),
  _Rule('S2', SymptomLevel.sameDay, 'sym.rule.breathless',
      (a) => _p(a, SymptomId.breathless)),
  _Rule('S3', SymptomLevel.sameDay, 'sym.rule.palpitations',
      (a) => _p(a, SymptomId.palpitations)),
  _Rule('S4', SymptomLevel.sameDay, 'sym.rule.dizziness',
      (a) => _p(a, SymptomId.dizziness)),
  _Rule('S5', SymptomLevel.sameDay, 'sym.rule.minorBleeding',
      (a) => _p(a, SymptomId.bleeding)),
  _Rule('S6', SymptomLevel.sameDay, 'sym.rule.blackStool',
      (a) => _p(a, SymptomId.blackStoolOrBloodUrine)),
  _Rule('S7', SymptomLevel.sameDay, 'sym.rule.fever',
      (a) => _p(a, SymptomId.fever)),
  _Rule('S8', SymptomLevel.sameDay, 'sym.rule.wound',
      (a) => _p(a, SymptomId.woundProblem)),
  _Rule('S9', SymptomLevel.sameDay, 'sym.rule.oneLegSwelling',
      (a) => _f(a, SymptomId.legSwelling)),
  // ---- Soon (next 1–2 days) ----
  _Rule('N1', SymptomLevel.soon, 'sym.rule.legSwelling',
      (a) => _p(a, SymptomId.legSwelling)),
];

class SymptomEngine {
  const SymptomEngine();

  SymptomAssessment assess(Map<SymptomId, SymptomAnswer> answers) {
    final fired = _rules.where((r) => r.when(answers)).toList();
    if (fired.isEmpty) return const SymptomAssessment(SymptomLevel.none, []);
    // enum index: lower = more urgent
    final top = fired
        .map((r) => r.level)
        .reduce((a, b) => a.index <= b.index ? a : b);
    // Once an emergency rule fires, the lower-level messages for the same
    // symptom would only add noise. Show only rules at the top level, plus
    // the other symptom rules whose symptom was not already covered.
    final shown = <TriggeredRule>[];
    for (final r in fired) {
      if (r.level == top ||
          !fired.any((o) => o.level.index < r.level.index && _sameSymptom(o, r))) {
        shown.add(TriggeredRule(r.id, r.level, r.messageKey));
      }
    }
    return SymptomAssessment(top, shown);
  }

  static bool _sameSymptom(_Rule a, _Rule b) {
    const groups = {
      'E1': 'chest', 'S1': 'chest',
      'E2': 'breath', 'S2': 'breath',
      'E5': 'bleed', 'S5': 'bleed',
      'E6': 'palp', 'S3': 'palp',
      'E7': 'stool', 'S6': 'stool',
      'S9': 'leg', 'N1': 'leg',
    };
    final ga = groups[a.id];
    return ga != null && ga == groups[b.id];
  }

  static String encodeAnswers(Map<SymptomId, SymptomAnswer> answers) =>
      jsonEncode({for (final e in answers.entries) e.key.name: e.value.toJson()});
}
