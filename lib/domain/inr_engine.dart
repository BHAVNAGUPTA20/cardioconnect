// Deterministic INR rules engine.
//
// SAFETY CONTRACT
//  * Never prescribes, adjusts, skips or doubles a dose. It only classifies a
//    value against the clinician-approved plan and selects pre-written,
//    translated messages.
//  * Never invents a target. If there is no active, complete, approved plan,
//    the result is recorded and classified as `noApprovedPlan`. No therapeutic
//    interpretation is given.
//  * Critical thresholds come only from the approved plan. There are no
//    built-in critical values.
//  * Every patient-entered result starts with ReviewStatus.pending ("awaiting
//    verification", outcome E). Range guidance is still shown immediately,
//    because withholding a high-INR warning until a clinician verifies it
//    would be unsafe.

import 'models.dart';

const String kInrRulesetVersion = 'INR-RULES-1.0.0';

/// Data-entry plausibility window. It catches typing errors only and is not a
/// clinical threshold. Values outside it are rejected as invalid entries.
const double kInrEntryMin = 0.5;
const double kInrEntryMax = 20.0;

/// Values outside this window are accepted but the user is asked to
/// re-confirm the number they typed. This is not a clinical threshold.
const double kInrConfirmBelow = 0.8;
const double kInrConfirmAbove = 8.0;

/// Outcome codes A–F from the specification.
/// A belowRange, B withinRange, C aboveRange, D criticalLow/criticalHigh,
/// E = ReviewStatus.pending (shown as a badge alongside A–D/F),
/// F noApprovedPlan.
enum InrClassification {
  belowRange,
  withinRange,
  aboveRange,
  criticalLow,
  criticalHigh,
  noApprovedPlan,
}

enum AlertLevel { ok, contactToday, urgent, info }

enum InrEntryError { notANumber, outOfEntryRange, futureDate, dateTooEarly, duplicate }

class InrEntryCheck {
  const InrEntryCheck._(this.value, this.error, this.needsConfirmation);
  final double? value;
  final InrEntryError? error;
  final bool needsConfirmation;
  bool get isValid => error == null;
}

class InrEvaluation {
  const InrEvaluation({
    required this.classification,
    required this.alert,
    required this.messageKeys,
    this.planId,
    this.lower,
    this.upper,
  });

  final InrClassification classification;
  final AlertLevel alert;

  /// Ordered list of translation keys to render for the patient.
  final List<String> messageKeys;
  final int? planId;
  final double? lower;
  final double? upper;
}

class InrEngine {
  const InrEngine();

  /// Normalises user input: Devanagari digits, comma decimal separator,
  /// surrounding whitespace.
  static String normalise(String raw) {
    const deva = '०१२३४५६७८९';
    final b = StringBuffer();
    for (final ch in raw.trim().split('')) {
      final i = deva.indexOf(ch);
      if (i >= 0) {
        b.write(i);
      } else if (ch == ',' || ch == '٫') {
        b.write('.');
      } else {
        b.write(ch);
      }
    }
    return b.toString();
  }

  /// Validates a raw entry before it is stored.
  InrEntryCheck checkEntry({
    required String raw,
    required DateTime sampleDate,
    required DateTime now,
    required List<InrResult> existing,
  }) {
    final v = double.tryParse(normalise(raw));
    if (v == null || v.isNaN || v.isInfinite) {
      return const InrEntryCheck._(null, InrEntryError.notANumber, false);
    }
    if (v < kInrEntryMin || v > kInrEntryMax) {
      return InrEntryCheck._(v, InrEntryError.outOfEntryRange, false);
    }
    if (dateOnly(sampleDate).isAfter(dateOnly(now))) {
      return InrEntryCheck._(v, InrEntryError.futureDate, false);
    }
    if (sampleDate.isBefore(DateTime(2000))) {
      return InrEntryCheck._(v, InrEntryError.dateTooEarly, false);
    }
    final dup = existing.any((r) =>
        sameDay(r.sampleDate, sampleDate) && (r.value - v).abs() < 0.05);
    if (dup) {
      return InrEntryCheck._(v, InrEntryError.duplicate, false);
    }
    final confirm = v < kInrConfirmBelow || v > kInrConfirmAbove;
    return InrEntryCheck._(v, null, confirm);
  }

  /// Classifies a validated value against the patient's plan.
  InrEvaluation evaluate(double value, InrPlan? plan) {
    if (plan == null || !plan.isApprovedAndValid) {
      return const InrEvaluation(
        classification: InrClassification.noApprovedPlan,
        alert: AlertLevel.info,
        messageKeys: [
          'inr.msg.noPlan',
          'inr.msg.noDoseChange',
          'inr.msg.emergencySigns',
        ],
      );
    }

    InrClassification c;
    if (plan.criticalHigh != null && value >= plan.criticalHigh!) {
      c = InrClassification.criticalHigh;
    } else if (plan.criticalLow != null && value <= plan.criticalLow!) {
      c = InrClassification.criticalLow;
    } else if (value < plan.lowerLimit) {
      c = InrClassification.belowRange;
    } else if (value > plan.upperLimit) {
      c = InrClassification.aboveRange;
    } else {
      c = InrClassification.withinRange;
    }

    final keys = <String>[];
    var alert = AlertLevel.info;
    switch (c) {
      case InrClassification.withinRange:
        alert = AlertLevel.ok;
        keys.addAll(['inr.msg.within', 'inr.msg.continueAsPrescribed']);
        break;
      case InrClassification.belowRange:
        alert = AlertLevel.contactToday;
        keys.addAll(['inr.msg.below', 'inr.msg.contactToday', 'inr.msg.noDoubleDose']);
        break;
      case InrClassification.aboveRange:
        alert = AlertLevel.contactToday;
        keys.addAll([
          'inr.msg.above',
          'inr.msg.contactToday',
          'inr.msg.noDoseChange',
          'inr.msg.emergencySigns',
        ]);
        break;
      case InrClassification.criticalHigh:
        alert = AlertLevel.urgent;
        keys.addAll([
          'inr.msg.criticalHigh',
          'inr.msg.contactNow',
          'inr.msg.askAboutTodaysDose',
          'inr.msg.emergencySigns',
        ]);
        break;
      case InrClassification.criticalLow:
        alert = AlertLevel.urgent;
        keys.addAll([
          'inr.msg.criticalLow',
          'inr.msg.contactNow',
          'inr.msg.noDoubleDose',
          'inr.msg.strokeSigns',
        ]);
        break;
      case InrClassification.noApprovedPlan:
        // Handled above; kept for exhaustiveness.
        alert = AlertLevel.info;
        break;
    }
    return InrEvaluation(
      classification: c,
      alert: alert,
      messageKeys: keys,
      planId: plan.id,
      lower: plan.lowerLimit,
      upper: plan.upperLimit,
    );
  }

  /// Patient-entered results always need clinician verification.
  ReviewStatus initialReviewStatus(UserRole enteredBy) =>
      enteredBy == UserRole.clinician ? ReviewStatus.verified : ReviewStatus.pending;
}

/// Is an INR test overdue? Uses only the clinician-set next test date.
bool isInrOverdue(DateTime? nextTestDate, DateTime now) =>
    nextTestDate != null && dateOnly(now).isAfter(dateOnly(nextTestDate));

/// Fraction of results within range (simple proportion, not Rosendaal TTR).
/// Clinician display only. Returns null when there are no interpretable results.
double? proportionInRange(List<InrResult> results) {
  final interpretable = results.where((r) =>
      r.classification != InrClassification.noApprovedPlan.name &&
      r.reviewStatus != ReviewStatus.rejected);
  if (interpretable.isEmpty) return null;
  final inRange = interpretable
      .where((r) => r.classification == InrClassification.withinRange.name)
      .length;
  return inRange / interpretable.length;
}
