import 'package:cardioconnect/domain/inr_engine.dart';
import 'package:cardioconnect/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

InrPlan plan({
  double target = 2.5,
  double lo = 2.0,
  double hi = 3.0,
  double? critLow,
  double? critHigh,
  String approvedBy = 'Dr Test',
  DateTime? approvalDate,
  bool active = true,
}) =>
    InrPlan(
      id: 1,
      patientId: 1,
      anticoagulant: 'Warfarin',
      targetInr: target,
      lowerLimit: lo,
      upperLimit: hi,
      criticalLow: critLow,
      criticalHigh: critHigh,
      repeatTestingInstructions: 'Repeat as advised',
      guidelineReference: 'TEST',
      protocolVersion: 'T1',
      approvedBy: approvedBy,
      approvalDate: approvalDate ?? DateTime(2026, 11, 1),
      effectiveFrom: DateTime(2026, 11, 1),
      isActive: active,
    );

InrResult existing(double v, DateTime d) => InrResult(
      patientId: 1,
      value: v,
      sampleDate: d,
      enteredByUserId: 1,
      enteredByRole: UserRole.patient,
      enteredAt: d,
      classification: 'withinRange',
    );

void main() {
  const engine = InrEngine();
  final now = DateTime(2026, 12, 3, 10);

  group('classification against approved plan', () {
    test('below range', () {
      final e = engine.evaluate(1.7, plan());
      expect(e.classification, InrClassification.belowRange);
      expect(e.alert, AlertLevel.contactToday);
      expect(e.messageKeys, contains('inr.msg.below'));
      expect(e.messageKeys, contains('inr.msg.noDoubleDose'));
    });

    test('within range (inclusive bounds)', () {
      for (final v in [2.0, 2.5, 3.0]) {
        final e = engine.evaluate(v, plan());
        expect(e.classification, InrClassification.withinRange, reason: 'v=$v');
        expect(e.alert, AlertLevel.ok);
      }
    });

    test('above range', () {
      final e = engine.evaluate(3.4, plan());
      expect(e.classification, InrClassification.aboveRange);
      expect(e.messageKeys, containsAll(['inr.msg.above', 'inr.msg.noDoseChange', 'inr.msg.emergencySigns']));
    });

    test('critical high uses plan threshold only', () {
      expect(engine.evaluate(5.0, plan(critHigh: 5.0)).classification,
          InrClassification.criticalHigh);
      expect(engine.evaluate(4.9, plan(critHigh: 5.0)).classification,
          InrClassification.aboveRange);
      // Without a configured threshold there is no built-in critical value.
      expect(engine.evaluate(9.0, plan()).classification, InrClassification.aboveRange);
    });

    test('critical low', () {
      final e = engine.evaluate(1.4, plan(target: 3.0, lo: 2.5, hi: 3.5, critLow: 1.5));
      expect(e.classification, InrClassification.criticalLow);
      expect(e.alert, AlertLevel.urgent);
      expect(e.messageKeys, contains('inr.msg.strokeSigns'));
    });

    test('target ranges are per patient, not universal', () {
      final aortic = plan(target: 2.5, lo: 2.0, hi: 3.0);
      final mitral = plan(target: 3.0, lo: 2.5, hi: 3.5);
      expect(engine.evaluate(3.3, aortic).classification, InrClassification.aboveRange);
      expect(engine.evaluate(3.3, mitral).classification, InrClassification.withinRange);
    });
  });

  group('no approved plan -> no therapeutic interpretation', () {
    test('null plan', () {
      final e = engine.evaluate(2.5, null);
      expect(e.classification, InrClassification.noApprovedPlan);
      expect(e.lower, isNull);
      expect(e.messageKeys.first, 'inr.msg.noPlan');
      expect(e.messageKeys, isNot(contains('inr.msg.within')));
    });
    test('unapproved plan (no approver)', () {
      expect(engine.evaluate(2.5, plan(approvedBy: '')).classification,
          InrClassification.noApprovedPlan);
    });
    test('inactive plan', () {
      expect(engine.evaluate(2.5, plan(active: false)).classification,
          InrClassification.noApprovedPlan);
    });
    test('inconsistent plan (target outside range)', () {
      expect(engine.evaluate(2.5, plan(target: 4.0)).classification,
          InrClassification.noApprovedPlan);
    });
  });

  group('entry validation', () {
    test('invalid text', () {
      final c = engine.checkEntry(raw: 'abc', sampleDate: now, now: now, existing: []);
      expect(c.error, InrEntryError.notANumber);
    });
    test('implausible number', () {
      expect(engine.checkEntry(raw: '25', sampleDate: now, now: now, existing: []).error,
          InrEntryError.outOfEntryRange);
      expect(engine.checkEntry(raw: '0.2', sampleDate: now, now: now, existing: []).error,
          InrEntryError.outOfEntryRange);
    });
    test('Devanagari digits and comma decimal are accepted', () {
      expect(engine.checkEntry(raw: '२.५', sampleDate: now, now: now, existing: []).value, 2.5);
      expect(engine.checkEntry(raw: ' 2,8 ', sampleDate: now, now: now, existing: []).value, 2.8);
    });
    test('future date rejected', () {
      expect(
          engine
              .checkEntry(
                  raw: '2.5',
                  sampleDate: now.add(const Duration(days: 1)),
                  now: now,
                  existing: [])
              .error,
          InrEntryError.futureDate);
    });
    test('duplicate submission rejected', () {
      final c = engine.checkEntry(
          raw: '2.5', sampleDate: now, now: now, existing: [existing(2.5, now)]);
      expect(c.error, InrEntryError.duplicate);
      // Different value on the same day is not a duplicate.
      expect(
          engine.checkEntry(raw: '2.9', sampleDate: now, now: now, existing: [existing(2.5, now)])
              .isValid,
          isTrue);
    });
    test('unusual values require re-confirmation', () {
      expect(engine.checkEntry(raw: '9.5', sampleDate: now, now: now, existing: []).needsConfirmation,
          isTrue);
      expect(engine.checkEntry(raw: '2.5', sampleDate: now, now: now, existing: []).needsConfirmation,
          isFalse);
    });
  });

  group('verification and scheduling', () {
    test('patient entries start unverified; clinician entries verified', () {
      expect(engine.initialReviewStatus(UserRole.patient), ReviewStatus.pending);
      expect(engine.initialReviewStatus(UserRole.caregiver), ReviewStatus.pending);
      expect(engine.initialReviewStatus(UserRole.clinician), ReviewStatus.verified);
    });
    test('overdue only after the clinician-set date', () {
      expect(isInrOverdue(DateTime(2026, 12, 3), now), isFalse);
      expect(isInrOverdue(DateTime(2026, 12, 2), now), isTrue);
      expect(isInrOverdue(null, now), isFalse);
    });
  });

  test('plan validation catches structural errors', () {
    expect(plan(lo: 3.0, hi: 2.0).validate(), isNotEmpty);
    expect(plan(critHigh: 2.8).validate(), isNotEmpty);
    expect(plan(critLow: 2.1).validate(), isNotEmpty);
    expect(plan().validate(), isEmpty);
  });
}
