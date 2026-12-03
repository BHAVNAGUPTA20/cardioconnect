import 'dart:convert';
import 'dart:io';

import 'package:cardioconnect/core/i18n.dart';
import 'package:cardioconnect/domain/inr_engine.dart';
import 'package:cardioconnect/domain/language_detect.dart';
import 'package:cardioconnect/domain/models.dart';
import 'package:cardioconnect/domain/symptom_engine.dart';
import 'package:cardioconnect/domain/timeline.dart';
import 'package:cardioconnect/ui/common/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> readLang(String code) =>
    jsonDecode(File('assets/i18n/$code.json').readAsStringSync()) as Map<String, dynamic>;

List<String> placeholders(String s) =>
    RegExp(r'\{(\w+)\}').allMatches(s).map((m) => m.group(1)!).toList()..sort();

void main() {
  final en = readLang('en');

  setUpAll(() {
    I18n.loadFromStrings({
      for (final l in AppLanguage.values)
        l: File('assets/i18n/${l.code}.json').readAsStringSync(),
    });
  });

  for (final code in ['hi', 'gbm', 'kfy']) {
    test('$code has exactly the same keys as English', () {
      final other = readLang(code);
      expect(other.keys.toSet(), en.keys.toSet());
    });
    test('$code keeps all {placeholders}', () {
      final other = readLang(code);
      for (final k in en.keys.where((k) => k != '_meta')) {
        expect(placeholders(other[k] as String), placeholders(en[k] as String), reason: k);
      }
    });
    test('$code has no empty strings', () {
      final other = readLang(code);
      for (final e in other.entries.where((e) => e.key != '_meta')) {
        expect((e.value as String).trim(), isNotEmpty, reason: e.key);
      }
    });
  }

  test('Garhwali and Kumaoni are flagged as not validated', () {
    for (final code in ['gbm', 'kfy']) {
      final meta = readLang(code)['_meta'] as Map<String, dynamic>;
      expect(meta['validated'], isFalse);
      expect(meta['status'] as String, contains('NOT validated'));
    }
  });

  test('every key the engines can emit exists in every language', () {
    final keys = <String>{
      for (final c in InrClassification.values) 'inr.class.${c.name}',
      for (final e in InrEntryError.values) 'inr.err.${e.name}',
      for (final r in ReviewStatus.values) 'inr.review.${r.name}',
      for (final l in SymptomLevel.values) 'sym.level.${l.name}',
      for (final s in SymptomId.values) 'sym.q.${s.name}',
      ...kFollowUpKey.values,
      for (final p in ProcedureType.values) 'procedure.${p.name}',
      for (final v in ValvePosition.values) 'valve.${v.name}',
      for (final k in ProsthesisKind.values) 'prosthesis.${k.name}',
      for (final r in ReportType.values) 'reports.type.${r.name}',
      for (final c in ConsentPurpose.values) ...['consent.${c.name}.title', 'consent.${c.name}.body'],
      for (final p in PrivacyRequestType.values) 'privacy.req.${p.name}',
      for (final p in PrivacyRequestStatus.values) 'privacy.status.${p.name}',
      for (final m in kMilestones) ...[m.titleKey, m.bodyKey],
      'inr.msg.pendingVerification',
    };
    // Message keys produced by the engines
    const engine = InrEngine();
    final plan = InrPlan(
      patientId: 1,
      anticoagulant: 'W',
      targetInr: 2.5,
      lowerLimit: 2,
      upperLimit: 3,
      criticalLow: 1.5,
      criticalHigh: 5,
      repeatTestingInstructions: 'x',
      guidelineReference: 'x',
      protocolVersion: 'x',
      approvedBy: 'x',
      approvalDate: DateTime(2026),
      effectiveFrom: DateTime(2026),
    );
    for (final v in [1.0, 1.8, 2.5, 3.5, 6.0]) {
      keys.addAll(engine.evaluate(v, plan).messageKeys);
    }
    keys.addAll(engine.evaluate(2.5, null).messageKeys);
    final all = {
      for (final id in SymptomId.values) id: const SymptomAnswer(present: true, followUp: true)
    };
    keys.addAll(const SymptomEngine().assess(all).messageKeys);
    final noFollow = {
      for (final id in SymptomId.values) id: const SymptomAnswer(present: true)
    };
    keys.addAll(const SymptomEngine().assess(noFollow).rules.map((r) => r.messageKey));
    keys.add('sym.rule.legSwelling');

    for (final code in ['en', 'hi', 'gbm', 'kfy']) {
      final m = readLang(code);
      for (final k in keys) {
        expect(m.containsKey(k), isTrue, reason: '$code missing $k');
      }
    }
  });

  test('Hindi selection gives Hindi output (no English leakage)', () {
    final t = I18n.of(AppLanguage.hi);
    expect(t.get('inr.msg.above'), contains('INR'));
    expect(detectScript(t.get('inr.msg.above')), ScriptGuess.devanagari);
    expect(detectScript(t.get('sym.level.emergency')), ScriptGuess.devanagari);
  });

  test('English selection gives English output', () {
    final t = I18n.of(AppLanguage.en);
    expect(t.get('inr.msg.below'), startsWith('Your INR is below'));
  });

  test('draft dialects add a Hindi companion for safety-critical messages only', () {
    final g = I18n.of(AppLanguage.gbm);
    expect(g.isDraftDialect, isTrue);
    expect(g.safetyCompanion('inr.msg.above'), I18n.of(AppLanguage.hi).get('inr.msg.above'));
    expect(g.safetyCompanion('nav.home'), isNull);
    expect(I18n.of(AppLanguage.hi).safetyCompanion('inr.msg.above'), isNull);
    expect(I18n.of(AppLanguage.en).safetyCompanion('inr.msg.above'), isNull);
  });

  test('parameters substitute', () {
    expect(I18n.of(AppLanguage.en).get('home.greeting', {'name': 'Asha'}), 'Namaste, Asha');
    expect(I18n.of(AppLanguage.hi).get('inr.range', {'lo': '2.0', 'hi': '3.0'}), '2.0 से 3.0');
  });

  group('free-text language check', () {
    test('Latin + English is consistent', () {
      expect(checkLanguage('I had a nosebleed', AppLanguage.en), LanguageCheck.consistent);
    });
    test('Devanagari + Hindi/Garhwali/Kumaoni is consistent', () {
      for (final l in [AppLanguage.hi, AppLanguage.gbm, AppLanguage.kfy]) {
        expect(checkLanguage('मेरी नाक से खून आया', l), LanguageCheck.consistent);
      }
    });
    test('romanised Hindi with Hindi selected asks to confirm', () {
      expect(checkLanguage('meri naak se khoon aaya', AppLanguage.hi), LanguageCheck.askToConfirm);
    });
    test('Devanagari with English selected asks to confirm', () {
      expect(checkLanguage('मेरी नाक से खून आया', AppLanguage.en), LanguageCheck.askToConfirm);
    });
    test('too short asks to confirm', () {
      expect(checkLanguage('ok', AppLanguage.en), LanguageCheck.askToConfirm);
    });
  });

  testWidgets('SafetyMessages renders Hindi text for Hindi patients', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SafetyMessages(const ['inr.msg.above'], I18n.of(AppLanguage.hi)))));
    expect(find.text(I18n.of(AppLanguage.hi).get('inr.msg.above')), findsOneWidget);
    expect(find.textContaining('Your INR'), findsNothing);
  });

  testWidgets('SafetyMessages shows Kumaoni plus Hindi companion', (tester) async {
    final k = I18n.of(AppLanguage.kfy);
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: SafetyMessages(const ['inr.msg.above'], k))));
    expect(find.text(k.get('inr.msg.above')), findsOneWidget);
    expect(find.textContaining(I18n.of(AppLanguage.hi).get('inr.msg.above')), findsOneWidget);
  });
}
