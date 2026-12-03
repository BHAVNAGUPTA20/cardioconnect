// Integration tests of the data layer against a real SQLite engine (FFI).
// Requires libsqlite3 on the host (Linux CI: `sudo apt-get install libsqlite3-dev`).

import 'package:cardioconnect/data/repository.dart';
import 'package:cardioconnect/data/schema.dart';
import 'package:cardioconnect/data/seed.dart';
import 'package:cardioconnect/domain/inr_engine.dart';
import 'package:cardioconnect/domain/models.dart';
import 'package:cardioconnect/domain/symptom_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Repository> freshRepo() async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: kSchemaVersion,
      singleInstance: false,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, v) => runMigrations(db, 0, v),
    ),
  );
  return Repository(db);
}

Future<Session> loginPatient(Repository r, String mobile) async =>
    (await r.login(UserRole.patient, mobile, kDemoPatientPin)).session!;

Future<int> pidOf(Repository r, String mobile) async =>
    (await r.db.query('patients', where: 'mobile = ?', whereArgs: [mobile])).first['id'] as int;

void main() {
  late Repository repo;
  late Session dr;

  setUp(() async {
    repo = await freshRepo();
    await seedDemoData(repo);
    dr = (await repo.login(UserRole.clinician, kDemoClinicianId, kDemoClinicianPin)).session!;
  });

  test('demo data covers the 8 synthetic profiles', () async {
    final patients = await repo.listPatients(dr);
    expect(patients, hasLength(8));
    expect(patients.every((p) => p.isSynthetic), isTrue);
    final procs = <ProcedureType>{};
    for (final p in patients) {
      procs.add((await repo.getProfile(dr, p.id!))!.procedure);
    }
    expect(procs, containsAll([
      ProcedureType.mechanicalValveReplacement,
      ProcedureType.biologicalValveReplacement,
      ProcedureType.mitralValveRepair,
      ProcedureType.cabg,
      ProcedureType.combinedValveCabg,
      ProcedureType.aorticSurgery,
    ]));
  });

  group('authentication', () {
    test('wrong PIN counts down then locks', () async {
      for (var i = 1; i < 5; i++) {
        final r = await repo.login(UserRole.patient, '9000000001', '0000');
        expect(r.error, LoginError.wrongPin);
        expect(r.remainingAttempts, 5 - i);
      }
      final locked = await repo.login(UserRole.patient, '9000000001', '0000');
      expect(locked.error, LoginError.locked);
      final evenCorrect = await repo.login(UserRole.patient, '9000000001', kDemoPatientPin);
      expect(evenCorrect.error, LoginError.locked);
    });
    test('unknown user', () async {
      expect((await repo.login(UserRole.patient, '9999999999', '4826')).error,
          LoginError.unknownUser);
    });
  });

  group('access control', () {
    test('a patient cannot read another patient', () async {
      final p1 = await loginPatient(repo, '9000000001');
      final other = await pidOf(repo, '9000000002');
      await expectLater(() => repo.getPatient(p1, other), throwsA(isA<AccessDenied>()));
      await expectLater(() => repo.listInrResults(p1, other), throwsA(isA<AccessDenied>()));
      await expectLater(() => repo.listReports(p1, other), throwsA(isA<AccessDenied>()));
      await expectLater(() => repo.listPatients(p1), throwsA(isA<AccessDenied>()));
      await expectLater(() => repo.dashboard(p1), throwsA(isA<AccessDenied>()));
    });

    test('a patient cannot modify the clinician INR plan or prescription', () async {
      final p1 = await loginPatient(repo, '9000000001');
      final pid = p1.patientId!;
      final plan = (await repo.getActivePlan(p1, pid))!;
      final hacked = InrPlan.fromMap({...plan.toMap(), 'upper_limit': 9.0, 'id': null});
      await expectLater(() => repo.savePlan(p1, hacked), throwsA(isA<AccessDenied>()));
      await expectLater(() => repo.deactivatePlan(p1, pid, 'x'), throwsA(isA<AccessDenied>()));
      await expectLater(() => repo.setNextInrDate(p1, pid, DateTime.now()), throwsA(isA<AccessDenied>()));
      final rx = (await repo.getActivePrescription(p1, pid))!;
      await expectLater(() => repo.savePrescription(p1, rx), throwsA(isA<AccessDenied>()));
      await expectLater(
          () => repo.saveMedication(
              p1, Medication(patientId: pid, name: 'X', dose: '', frequency: '', prescribedBy: '')),
          throwsA(isA<AccessDenied>()));
      // Plan is unchanged.
      expect((await repo.getActivePlan(dr, pid))!.upperLimit, plan.upperLimit);
    });

    test('access denials are audited', () async {
      final p1 = await loginPatient(repo, '9000000001');
      try {
        await repo.listPatients(p1);
      } catch (_) {}
      final audit = await repo.listAudit(dr);
      expect(audit.any((e) => e.action == 'access_denied' && e.actorUserId == p1.userId), isTrue);
    });

    test('caregiver: only linked patient, only while authorised', () async {
      final cg = (await repo.login(UserRole.caregiver, kDemoCaregiverMobile, kDemoCaregiverPin))
          .session!;
      final p2 = await pidOf(repo, '9000000002');
      final p1 = await pidOf(repo, '9000000001');
      expect((await repo.getPatient(cg, p2)).id, p2);
      await expectLater(() => repo.getPatient(cg, p1), throwsA(isA<AccessDenied>()));
      // Patient revokes access
      final ps = await loginPatient(repo, '9000000002');
      await repo.setCaregiverAuthorisation(ps, p2, false);
      await expectLater(() => repo.getPatient(cg, p2), throwsA(isA<AccessDenied>()));
      final relogin =
          await repo.login(UserRole.caregiver, kDemoCaregiverMobile, kDemoCaregiverPin);
      expect(relogin.error, LoginError.caregiverNotAuthorised);
      // Caregiver cannot authorise itself
      await expectLater(() => repo.setCaregiverAuthorisation(cg, p2, true), throwsA(isA<AccessDenied>()));
    });
  });

  group('INR submission', () {
    test('within / below / above / critical against individual plan', () async {
      final s = await loginPatient(repo, '9000000006'); // plan 2.0-3.0, critHigh 5.0
      final pid = s.patientId!;
      final today = DateTime.now();
      Future<SubmitInrOutcome> sub(String v, int daysAgo) => repo.submitInr(s, pid,
          rawValue: v, sampleDate: today.subtract(Duration(days: daysAgo)), confirmed: true);
      expect((await sub('2.4', 20)).evaluation!.classification, InrClassification.withinRange);
      expect((await sub('1.6', 21)).evaluation!.classification, InrClassification.belowRange);
      expect((await sub('3.6', 22)).evaluation!.classification, InrClassification.aboveRange);
      final crit = await sub('6.2', 23);
      expect(crit.evaluation!.classification, InrClassification.criticalHigh);
      expect(crit.saved!.reviewStatus, ReviewStatus.pending); // outcome E
      expect(crit.saved!.planLower, 2.0);
    });

    test('missing therapeutic range -> noApprovedPlan, still stored', () async {
      final s = await loginPatient(repo, '9000000004');
      final out = await repo.submitInr(s, s.patientId!,
          rawValue: '2.5', sampleDate: DateTime.now(), confirmed: true);
      expect(out.evaluation!.classification, InrClassification.noApprovedPlan);
      expect(out.saved, isNotNull);
    });

    test('invalid and duplicate submissions are rejected and not stored', () async {
      final s = await loginPatient(repo, '9000000006');
      final pid = s.patientId!;
      final before = (await repo.listInrResults(s, pid)).length;
      final bad = await repo.submitInr(s, pid, rawValue: 'two', sampleDate: DateTime.now());
      expect(bad.check.error, InrEntryError.notANumber);
      final d = DateTime.now().subtract(const Duration(days: 30));
      await repo.submitInr(s, pid, rawValue: '2.2', sampleDate: d);
      final dup = await repo.submitInr(s, pid, rawValue: '2.2', sampleDate: d);
      expect(dup.check.error, InrEntryError.duplicate);
      expect((await repo.listInrResults(s, pid)).length, before + 1);
    });

    test('unusual value needs explicit confirmation', () async {
      final s = await loginPatient(repo, '9000000006');
      final out = await repo.submitInr(s, s.patientId!,
          rawValue: '9.1', sampleDate: DateTime.now().subtract(const Duration(days: 40)));
      expect(out.requiresConfirmation, isTrue);
      expect(out.saved, isNull);
    });

    test('clinician verification updates status', () async {
      final s = await loginPatient(repo, '9000000006');
      final out = await repo.submitInr(s, s.patientId!,
          rawValue: '2.6', sampleDate: DateTime.now().subtract(const Duration(days: 50)));
      await repo.reviewInr(dr, out.saved!.id!, ReviewStatus.verified, 'ok');
      final list = await repo.listInrResults(s, s.patientId!);
      expect(list.firstWhere((r) => r.id == out.saved!.id).reviewStatus, ReviewStatus.verified);
      await expectLater(() => repo.reviewInr(s, out.saved!.id!, ReviewStatus.verified, ''),
          throwsA(isA<AccessDenied>()));
    });

    test('withdrawn core consent blocks new submissions', () async {
      final s = await loginPatient(repo, '9000000001');
      await repo.setConsent(s, s.patientId!, ConsentPurpose.coreCare, false);
      await expectLater(
          () => repo.submitInr(s, s.patientId!, rawValue: '2.5', sampleDate: DateTime.now()),
          throwsA(isA<ConsentRequired>()));
      // Patient can still read their own data.
      expect(await repo.listInrResults(s, s.patientId!), isNotEmpty);
    });
  });

  test('symptom submission stores ruleset and level', () async {
    final s = await loginPatient(repo, '9000000005');
    final (a, id) = await repo.submitSymptoms(s, s.patientId!, {
      SymptomId.fainted: const SymptomAnswer(present: true),
    }, freeText: 'मुझे चक्कर आया', freeTextLanguage: AppLanguage.hi);
    expect(a.level, SymptomLevel.emergency);
    final rec = (await repo.listSymptomReports(s, s.patientId!)).firstWhere((r) => r.id == id);
    expect(rec.rulesetVersion, kSymptomRulesetVersion);
    expect(rec.freeText, 'मुझे चक्कर आया'); // preserved verbatim
  });

  test('dashboard flags demo scenarios', () async {
    final d = await repo.dashboard(dr);
    final names = (List<Flagged> l) => l.map((f) => f.patientName).toSet();
    expect(names(d.critical), contains('Kamla Devi Bisht'));
    expect(names(d.aboveRange), contains('Ramesh Singh Negi'));
    expect(names(d.belowRange), contains('Deepa Rana'));
    expect(names(d.missingPlan), {'Pushpa Joshi'});
    expect(names(d.overdueInr), contains('Harish Chandra Pant'));
    expect(names(d.symptomsAttention), contains('Ramesh Singh Negi'));
    expect(names(d.openMessages), contains('Kamla Devi Bisht'));
    expect(d.mechanicalValve, hasLength(3));
  });

  test('plan versions: saving supersedes, never overwrites', () async {
    final pid = await pidOf(repo, '9000000001');
    final old = (await repo.getActivePlan(dr, pid))!;
    await repo.savePlan(
        dr, InrPlan.fromMap({...old.toMap(), 'id': null, 'protocol_version': 'DEMO-1'}));
    final plans = await repo.listPlans(dr, pid);
    expect(plans.where((p) => p.isActive), hasLength(1));
    expect(plans.length, greaterThanOrEqualTo(2));
    expect((await repo.getActivePlan(dr, pid))!.protocolVersion, 'DEMO-1');
  });

  test('invalid plan is refused', () async {
    final pid = await pidOf(repo, '9000000004');
    final bad = InrPlan(
      patientId: pid,
      anticoagulant: 'Warfarin',
      targetInr: 4.0,
      lowerLimit: 2.0,
      upperLimit: 3.0,
      repeatTestingInstructions: '',
      guidelineReference: '',
      protocolVersion: '',
      approvedBy: '',
      approvalDate: null,
      effectiveFrom: DateTime.now(),
    );
    await expectLater(() => repo.savePlan(dr, bad), throwsA(isA<ValidationFailed>()));
  });

  group('audit', () {
    test('hash chain verifies and detects tampering', () async {
      expect(await repo.verifyAuditChain(dr), isNull);
      final victim = (await repo.db.query('audit_log', orderBy: 'id', limit: 1, offset: 5)).first;
      await repo.db.update('audit_log', {'details': 'tampered'},
          where: 'id = ?', whereArgs: [victim['id']]);
      expect(await repo.verifyAuditChain(dr), victim['id']);
    });
    test('every plan change is audited', () async {
      final audit = await repo.listAudit(dr);
      expect(audit.where((e) => e.action == 'save_inr_plan'), hasLength(4));
    });
  });

  group('privacy', () {
    test('patient export contains only own data and no credentials', () async {
      final s = await loginPatient(repo, '9000000001');
      final data = await repo.exportPatientData(s, s.patientId!);
      expect(data.containsKey('users'), isFalse);
      final results = data['inr_results'] as List;
      expect(results.every((r) => (r as Map)['patient_id'] == s.patientId), isTrue);
    });

    test('full erasure removes the patient but keeps the audit trail', () async {
      final pid = await pidOf(repo, '9000000008');
      await repo.erasePatient(dr, pid, retainClinicalRecord: false, reason: 'test');
      expect(await repo.db.query('patients', where: 'id = ?', whereArgs: [pid]), isEmpty);
      expect(await repo.db.query('users', where: 'patient_id = ?', whereArgs: [pid]), isEmpty);
      final audit = await repo.listAudit(dr, patientId: pid);
      expect(audit.any((e) => e.action == 'erase_patient'), isTrue);
      expect(await repo.verifyAuditChain(dr), isNull);
    });

    test('retention-mode erasure removes identifiers but keeps INR values', () async {
      final pid = await pidOf(repo, '9000000001');
      await repo.erasePatient(dr, pid, retainClinicalRecord: true, reason: 'test');
      final p = await repo.getPatient(dr, pid);
      expect(p.mobile, isEmpty);
      expect(p.name, startsWith('Erased record'));
      expect(await repo.listInrResults(dr, pid), isNotEmpty);
      expect((await repo.login(UserRole.patient, '9000000001', kDemoPatientPin)).error,
          LoginError.unknownUser);
    });
  });

  test('backup round-trip restores all data', () async {
    final backup = await repo.exportAll(dr);
    final countBefore = (await repo.db.query('inr_results')).length;
    final other = await freshRepo();
    await other.createClinician(null, loginId: 'TMP', name: 'Tmp', pin: '8264');
    final tmp = (await other.login(UserRole.clinician, 'TMP', '8264')).session!;
    await other.restoreAll(tmp, backup);
    expect((await other.db.query('inr_results')).length, countBefore);
    final dr2 = (await other.login(UserRole.clinician, kDemoClinicianId, kDemoClinicianPin)).session!;
    expect(await other.listPatients(dr2), hasLength(8));
    expect(await other.verifyAuditChain(dr2), isNull);
  });
}
