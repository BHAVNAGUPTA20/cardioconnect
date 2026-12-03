import 'package:cardioconnect/domain/symptom_engine.dart';
import 'package:flutter_test/flutter_test.dart';

Map<SymptomId, SymptomAnswer> ans(Map<SymptomId, (bool, bool)> m) => {
      for (final id in SymptomId.values)
        id: SymptomAnswer(present: m[id]?.$1 ?? false, followUp: m[id]?.$2 ?? false),
    };

void main() {
  const e = SymptomEngine();

  test('no symptoms -> none', () {
    final a = e.assess(ans({}));
    expect(a.level, SymptomLevel.none);
    expect(a.rules, isEmpty);
  });

  group('emergency rules', () {
    final cases = <String, Map<SymptomId, (bool, bool)>>{
      'severe chest pain': {SymptomId.chestPain: (true, true)},
      'severe breathlessness': {SymptomId.breathless: (true, true)},
      'syncope': {SymptomId.fainted: (true, false)},
      'stroke-like symptoms': {SymptomId.neuro: (true, false)},
      'significant bleeding': {SymptomId.bleeding: (true, true)},
      'palpitations + dizziness': {
        SymptomId.palpitations: (true, false),
        SymptomId.dizziness: (true, false)
      },
      'black stool + dizziness': {
        SymptomId.blackStoolOrBloodUrine: (true, false),
        SymptomId.dizziness: (true, false)
      },
    };
    cases.forEach((name, m) {
      test(name, () {
        final a = e.assess(ans(m));
        expect(a.level, SymptomLevel.emergency);
        expect(a.messageKeys, containsAll(['sym.callAmbulance', 'sym.doNotWaitForApp']));
      });
    });
  });

  group('same-day rules', () {
    for (final id in [
      SymptomId.chestPain,
      SymptomId.breathless,
      SymptomId.palpitations,
      SymptomId.dizziness,
      SymptomId.bleeding,
      SymptomId.blackStoolOrBloodUrine,
      SymptomId.fever,
      SymptomId.woundProblem,
    ]) {
      test(id.name, () {
        final a = e.assess(ans({id: (true, false)}));
        expect(a.level, SymptomLevel.sameDay);
        expect(a.messageKeys, contains('sym.doNotWaitForApp'));
      });
    }
    test('one-leg swelling', () {
      expect(e.assess(ans({SymptomId.legSwelling: (true, true)})).level, SymptomLevel.sameDay);
    });
  });

  test('bilateral leg swelling alone -> soon', () {
    expect(e.assess(ans({SymptomId.legSwelling: (true, false)})).level, SymptomLevel.soon);
  });

  test('highest level wins and duplicate symptom messages are suppressed', () {
    final a = e.assess(ans({
      SymptomId.chestPain: (true, true),
      SymptomId.fever: (true, false),
    }));
    expect(a.level, SymptomLevel.emergency);
    final ids = a.rules.map((r) => r.id).toList();
    expect(ids, contains('E1'));
    expect(ids, isNot(contains('S1'))); // same symptom, lower level suppressed
    expect(ids, contains('S7')); // different symptom still reported
  });

  test('follow-up answer is ignored when main answer is No', () {
    final a = e.assess(ans({SymptomId.chestPain: (false, true)}));
    expect(a.level, SymptomLevel.none);
  });

  test('answers serialise for audit', () {
    final json = SymptomEngine.encodeAnswers(ans({SymptomId.fever: (true, false)}));
    expect(json, contains('"fever":{"present":true'));
  });
}
