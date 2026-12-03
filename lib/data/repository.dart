// Repository: the only gateway to the database.
//
// Every public method takes a Session and enforces role-based access BEFORE
// touching data:
//   * clinician  - all patients
//   * patient    - own record only; cannot change clinical plans/prescriptions
//   * caregiver  - only the linked patient, only while the patient has
//                  authorised caregiver access AND the consent is active
// Every clinical modification writes a hash-chained audit entry inside the
// same transaction as the change.

import 'package:sqflite_common/sqlite_api.dart';

import '../core/security.dart';
import '../domain/inr_engine.dart';
import '../domain/models.dart';
import '../domain/symptom_engine.dart';
import 'schema.dart';

const String kPrivacyNoticeVersion = 'PN-1.0-draft';

int _count(List<Map<String, Object?>> rows) =>
    rows.isEmpty ? 0 : ((rows.first['n'] as num?)?.toInt() ?? 0);

class AccessDenied implements Exception {
  AccessDenied(this.reason);
  final String reason;
  @override
  String toString() => 'AccessDenied: $reason';
}

class ConsentRequired implements Exception {
  @override
  String toString() => 'ConsentRequired: core-care consent is not active';
}

class ValidationFailed implements Exception {
  ValidationFailed(this.problems);
  final List<String> problems;
  @override
  String toString() => 'ValidationFailed: ${problems.join(' ')}';
}

class Session {
  Session(this.user) : startedAt = DateTime.now();
  final AppUser user;
  final DateTime startedAt;
  UserRole get role => user.role;
  int get userId => user.id!;
  String get actorName => user.displayName;
  bool get isClinician => role == UserRole.clinician;
  int? get patientId => user.patientId;
}

enum LoginError { unknownUser, wrongPin, locked, inactive, caregiverNotAuthorised }

class LoginResult {
  LoginResult.ok(this.session)
      : error = null,
        lockedUntil = null,
        remainingAttempts = null;
  LoginResult.fail(this.error, {this.lockedUntil, this.remainingAttempts})
      : session = null;
  final Session? session;
  final LoginError? error;
  final DateTime? lockedUntil;
  final int? remainingAttempts;
}

class SubmitInrOutcome {
  SubmitInrOutcome({
    required this.check,
    this.requiresConfirmation = false,
    this.saved,
    this.evaluation,
  });
  final InrEntryCheck check;
  final bool requiresConfirmation;
  final InrResult? saved;
  final InrEvaluation? evaluation;
}

class PatientSummary {
  PatientSummary({
    required this.patient,
    this.profile,
    this.plan,
    this.latestInr,
    this.prescription,
    this.nextAppointment,
  });
  final Patient patient;
  final SurgicalProfile? profile;
  final InrPlan? plan;
  final InrResult? latestInr;
  final AnticoagPrescription? prescription;
  final Appointment? nextAppointment;

  DateTime? get nextInrDate => plan?.nextTestDate ?? prescription?.nextInrDate;
}

class Flagged<T> {
  Flagged(this.item, this.patientId, this.patientName);
  final T item;
  final int patientId;
  final String patientName;
}

class DashboardData {
  DashboardData({
    required this.totalPatients,
    required this.byProcedure,
    required this.mechanicalValve,
    required this.missingPlan,
    required this.belowRange,
    required this.aboveRange,
    required this.critical,
    required this.awaitingVerification,
    required this.pendingReports,
    required this.symptomsAttention,
    required this.overdueInr,
    required this.upcoming,
    required this.openMessages,
    required this.openPrivacyRequests,
  });
  final int totalPatients;
  final Map<ProcedureType, int> byProcedure;
  final List<Flagged<SurgicalProfile>> mechanicalValve;
  final List<Flagged<SurgicalProfile?>> missingPlan;
  final List<Flagged<InrResult>> belowRange;
  final List<Flagged<InrResult>> aboveRange;
  final List<Flagged<InrResult>> critical;
  final List<Flagged<InrResult>> awaitingVerification;
  final List<Flagged<MedicalReport>> pendingReports;
  final List<Flagged<SymptomReportRecord>> symptomsAttention;
  final List<Flagged<DateTime>> overdueInr;
  final List<Flagged<Appointment>> upcoming;
  final List<Flagged<CareMessage>> openMessages;
  final List<Flagged<PrivacyRequest>> openPrivacyRequests;
}

class Repository {
  Repository(this.db, {DateTime Function()? clock}) : _now = clock ?? DateTime.now;

  final Database db;
  final DateTime Function() _now;
  final InrEngine inrEngine = const InrEngine();
  final SymptomEngine symptomEngine = const SymptomEngine();

  DateTime now() => _now();

  // =========================================================================
  // Audit
  // =========================================================================

  Future<void> _audit(
    DatabaseExecutor ex, {
    required int actorUserId,
    required String actorRole,
    required String action,
    required String entity,
    int? entityId,
    int? patientId,
    String details = '',
  }) async {
    // Outside a transaction, open one so that read-last-hash + insert is
    // atomic and concurrent writers cannot fork the hash chain.
    if (ex is Database) {
      return ex.transaction((txn) => _audit(txn,
          actorUserId: actorUserId,
          actorRole: actorRole,
          action: action,
          entity: entity,
          entityId: entityId,
          patientId: patientId,
          details: details));
    }
    final last =
        await ex.rawQuery('SELECT hash FROM audit_log ORDER BY id DESC LIMIT 1');
    final prev =
        last.isEmpty ? kAuditGenesisHash : last.first['hash'] as String;
    final ts = _now().toIso8601String();
    final h = auditHash(
      prevHash: prev,
      timestamp: ts,
      actorUserId: actorUserId,
      actorRole: actorRole,
      action: action,
      entity: entity,
      entityId: entityId,
      patientId: patientId,
      details: details,
    );
    await ex.insert('audit_log', {
      'timestamp': ts,
      'actor_user_id': actorUserId,
      'actor_role': actorRole,
      'action': action,
      'entity': entity,
      'entity_id': entityId,
      'patient_id': patientId,
      'details': details,
      'prev_hash': prev,
      'hash': h,
    });
  }

  Future<void> _auditS(DatabaseExecutor ex, Session s, String action,
          String entity,
          {int? entityId, int? patientId, String details = ''}) =>
      _audit(ex,
          actorUserId: s.userId,
          actorRole: s.role.name,
          action: action,
          entity: entity,
          entityId: entityId,
          patientId: patientId,
          details: details);

  /// Returns null if the chain is intact, otherwise the id of the first
  /// entry that fails verification.
  Future<int?> verifyAuditChain(Session s) async {
    await _requireClinician(s);
    final rows = await db.query('audit_log', orderBy: 'id ASC');
    var prev = kAuditGenesisHash;
    for (final r in rows) {
      final e = AuditEntry.fromMap(r);
      final expected = auditHash(
        prevHash: prev,
        timestamp: r['timestamp'] as String,
        actorUserId: e.actorUserId,
        actorRole: e.actorRole,
        action: e.action,
        entity: e.entity,
        entityId: e.entityId,
        patientId: e.patientId,
        details: e.details,
      );
      if (e.prevHash != prev || e.hash != expected) return e.id;
      prev = e.hash;
    }
    return null;
  }

  Future<List<AuditEntry>> listAudit(Session s, {int? patientId, int limit = 500}) async {
    await _requireClinician(s);
    final rows = await db.query('audit_log',
        where: patientId == null ? null : 'patient_id = ?',
        whereArgs: patientId == null ? null : [patientId],
        orderBy: 'id DESC',
        limit: limit);
    return rows.map(AuditEntry.fromMap).toList();
  }

  // =========================================================================
  // Access control
  // =========================================================================

  Future<Never> _deny(Session s, String reason, {int? patientId}) async {
    await _auditS(db, s, 'access_denied', 'session',
        patientId: patientId, details: reason);
    throw AccessDenied(reason);
  }

  Future<void> _requireClinician(Session s) async {
    if (s.role != UserRole.clinician) {
      await _deny(s, 'clinician role required');
    }
  }

  Future<bool> hasConsent(int patientId, ConsentPurpose purpose) async {
    final rows = await db.query('consents',
        where: 'patient_id = ? AND purpose = ?',
        whereArgs: [patientId, purpose.name],
        orderBy: 'id DESC',
        limit: 1);
    return rows.isNotEmpty && (rows.first['granted'] as int) == 1;
  }

  Future<void> _requirePatientAccess(Session s, int patientId,
      {bool write = false}) async {
    switch (s.role) {
      case UserRole.clinician:
        return;
      case UserRole.patient:
        if (s.patientId != patientId) {
          await _deny(s, 'patient may only access own record', patientId: patientId);
        }
        break;
      case UserRole.caregiver:
        if (s.patientId != patientId) {
          await _deny(s, 'caregiver not linked to this patient', patientId: patientId);
        }
        final rows = await db.query('patients',
            columns: ['caregiver_authorised'], where: 'id = ?', whereArgs: [patientId]);
        final authorised =
            rows.isNotEmpty && (rows.first['caregiver_authorised'] as int) == 1;
        if (!authorised ||
            !await hasConsent(patientId, ConsentPurpose.caregiverAccess)) {
          await _deny(s, 'caregiver access not authorised by patient',
              patientId: patientId);
        }
        break;
    }
    if (write && !await hasConsent(patientId, ConsentPurpose.coreCare)) {
      throw ConsentRequired();
    }
  }

  // =========================================================================
  // Authentication
  // =========================================================================

  Future<LoginResult> login(UserRole role, String loginId, String pin) async {
    final rows = await db.query('users',
        where: 'role = ? AND login_id = ?', whereArgs: [role.name, loginId.trim()]);
    if (rows.isEmpty) {
      hashPin(pin, 'timing-equaliser'); // keep response time similar
      return LoginResult.fail(LoginError.unknownUser);
    }
    final u = AppUser.fromMap(rows.first);
    if (!u.isActive) return LoginResult.fail(LoginError.inactive);
    final t = _now();
    if (u.lockedUntil != null && t.isBefore(u.lockedUntil!)) {
      return LoginResult.fail(LoginError.locked, lockedUntil: u.lockedUntil);
    }
    final ok = constantTimeEquals(hashPin(pin, u.salt), u.pinHash);
    if (!ok) {
      final attempts = u.failedAttempts + 1;
      final lock = attempts >= kMaxFailedAttempts ? t.add(kLockoutDuration) : null;
      await db.transaction((txn) async {
        await txn.update(
            'users',
            {
              'failed_attempts': lock == null ? attempts : 0,
              'locked_until': lock?.toIso8601String(),
            },
            where: 'id = ?',
            whereArgs: [u.id]);
        await _audit(txn,
            actorUserId: u.id!,
            actorRole: u.role.name,
            action: lock == null ? 'login_failed' : 'account_locked',
            entity: 'user',
            entityId: u.id,
            patientId: u.patientId);
      });
      if (lock != null) {
        return LoginResult.fail(LoginError.locked, lockedUntil: lock);
      }
      return LoginResult.fail(LoginError.wrongPin,
          remainingAttempts: kMaxFailedAttempts - attempts);
    }
    final session = Session(u);
    if (u.role == UserRole.caregiver) {
      final pid = u.patientId!;
      final p = await db.query('patients',
          columns: ['caregiver_authorised'], where: 'id = ?', whereArgs: [pid]);
      final authorised = p.isNotEmpty && (p.first['caregiver_authorised'] as int) == 1;
      if (!authorised || !await hasConsent(pid, ConsentPurpose.caregiverAccess)) {
        await _audit(db,
            actorUserId: u.id!,
            actorRole: 'caregiver',
            action: 'login_denied',
            entity: 'user',
            entityId: u.id,
            patientId: pid,
            details: 'caregiver access not authorised');
        return LoginResult.fail(LoginError.caregiverNotAuthorised);
      }
    }
    await db.transaction((txn) async {
      await txn.update('users', {'failed_attempts': 0, 'locked_until': null},
          where: 'id = ?', whereArgs: [u.id]);
      await _audit(txn,
          actorUserId: u.id!,
          actorRole: u.role.name,
          action: 'login',
          entity: 'user',
          entityId: u.id,
          patientId: u.patientId);
    });
    return LoginResult.ok(session);
  }

  Future<void> logout(Session s) => _auditS(db, s, 'logout', 'user',
      entityId: s.userId, patientId: s.patientId);

  Future<void> changePin(Session s, String oldPin, String newPin) async {
    if (!isAcceptablePin(newPin)) {
      throw ValidationFailed(['PIN must be 4-6 digits and not trivially guessable.']);
    }
    final rows = await db.query('users', where: 'id = ?', whereArgs: [s.userId]);
    final u = AppUser.fromMap(rows.first);
    if (!constantTimeEquals(hashPin(oldPin, u.salt), u.pinHash)) {
      throw ValidationFailed(['Current PIN is incorrect.']);
    }
    final salt = newSalt();
    await db.transaction((txn) async {
      await txn.update('users', {'pin_hash': hashPin(newPin, salt), 'salt': salt},
          where: 'id = ?', whereArgs: [s.userId]);
      await _auditS(txn, s, 'pin_changed', 'user', entityId: s.userId);
    });
  }

  /// Creates a staff account. Bootstrap: allowed without a session only when
  /// no clinician exists yet (first-run setup / demo seeding).
  Future<int> createClinician(Session? s,
      {required String loginId, required String name, required String pin}) async {
    final existing = _count(await db.rawQuery(
        "SELECT COUNT(*) AS n FROM users WHERE role = 'clinician'"));
    if (existing > 0) {
      if (s == null) throw AccessDenied('clinician session required');
      await _requireClinician(s);
    }
    if (!isAcceptablePin(pin)) throw ValidationFailed(['Unacceptable PIN.']);
    final salt = newSalt();
    return db.transaction((txn) async {
      final id = await txn.insert(
          'users',
          AppUser(
            role: UserRole.clinician,
            loginId: loginId.trim(),
            displayName: name,
            pinHash: hashPin(pin, salt),
            salt: salt,
          ).toMap()
            ..remove('id'));
      await _audit(txn,
          actorUserId: s?.userId ?? id,
          actorRole: 'clinician',
          action: 'create_clinician',
          entity: 'user',
          entityId: id);
      return id;
    });
  }

  // =========================================================================
  // Patients and surgical profile
  // =========================================================================

  Future<int> registerPatient(
    Session s, {
    required Patient patient,
    required SurgicalProfile profile,
    required String patientPin,
    required Map<ConsentPurpose, bool> consents,
  }) async {
    await _requireClinician(s);
    final problems = <String>[];
    if (patient.name.trim().isEmpty) problems.add('Name is required.');
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(patient.mobile)) {
      problems.add('Mobile must be a 10-digit Indian mobile number.');
    }
    if (patient.pinCode.isNotEmpty && !RegExp(r'^\d{6}$').hasMatch(patient.pinCode)) {
      problems.add('PIN code must have 6 digits.');
    }
    if (!isAcceptablePin(patientPin)) {
      problems.add('App PIN must be 4-6 digits and not trivially guessable.');
    }
    if (profile.dischargeDate != null &&
        profile.dischargeDate!.isBefore(profile.surgeryDate)) {
      problems.add('Discharge date cannot be before surgery date.');
    }
    if (consents[ConsentPurpose.coreCare] != true) {
      problems.add('Core-care consent is required to register.');
    }
    if (problems.isNotEmpty) throw ValidationFailed(problems);

    final salt = newSalt();
    return db.transaction((txn) async {
      final pm = patient.toMap();
      pm.remove('id');
      pm['caregiver_authorised'] =
          consents[ConsentPurpose.caregiverAccess] == true ? 1 : 0;
      final pid = await txn.insert('patients', pm);
      final prof = SurgicalProfile.fromMap({...profile.toMap(), 'patient_id': pid})
          .toMap()
        ..remove('id');
      await txn.insert('surgical_profiles', prof);
      final uid = await txn.insert(
          'users',
          AppUser(
            role: UserRole.patient,
            loginId: patient.mobile,
            displayName: patient.name,
            pinHash: hashPin(patientPin, salt),
            salt: salt,
            patientId: pid,
          ).toMap()
            ..remove('id'));
      for (final e in consents.entries) {
        await txn.insert(
            'consents',
            ConsentRecord(
              patientId: pid,
              purpose: e.key,
              granted: e.value,
              noticeVersion: kPrivacyNoticeVersion,
              timestamp: _now(),
            ).toMap()
              ..remove('id'));
      }
      await _auditS(txn, s, 'register_patient', 'patient',
          entityId: pid,
          patientId: pid,
          details: 'procedure=${profile.procedure.name} user=$uid '
              'consents=${consents.entries.map((e) => '${e.key.name}:${e.value}').join(';')}');
      return pid;
    });
  }

  Future<List<Patient>> listPatients(Session s) async {
    await _requireClinician(s);
    final rows = await db.query('patients', orderBy: 'name COLLATE NOCASE');
    return rows.map(Patient.fromMap).toList();
  }

  Future<Patient> getPatient(Session s, int patientId) async {
    await _requirePatientAccess(s, patientId);
    final rows = await db.query('patients', where: 'id = ?', whereArgs: [patientId]);
    if (rows.isEmpty) throw StateError('Patient $patientId not found');
    return Patient.fromMap(rows.first);
  }

  Future<SurgicalProfile?> getProfile(Session s, int patientId) async {
    await _requirePatientAccess(s, patientId);
    final rows = await db.query('surgical_profiles',
        where: 'patient_id = ?', whereArgs: [patientId]);
    return rows.isEmpty ? null : SurgicalProfile.fromMap(rows.first);
  }

  Future<void> updateProfile(Session s, SurgicalProfile p) async {
    await _requireClinician(s);
    await db.transaction((txn) async {
      final m = p.toMap()..remove('id');
      final n = await txn.update('surgical_profiles', m,
          where: 'patient_id = ?', whereArgs: [p.patientId]);
      if (n == 0) await txn.insert('surgical_profiles', m);
      await _auditS(txn, s, 'update_surgical_profile', 'surgical_profile',
          patientId: p.patientId,
          details: 'procedure=${p.procedure.name} decision=${p.anticoagulationDecision.name}');
    });
  }

  /// Language is a preference. Patients and caregivers may change it.
  Future<void> setLanguage(Session s, int patientId, AppLanguage lang) async {
    await _requirePatientAccess(s, patientId);
    await db.transaction((txn) async {
      await txn.update('patients', {'language': lang.code},
          where: 'id = ?', whereArgs: [patientId]);
      await _auditS(txn, s, 'set_language', 'patient',
          entityId: patientId, patientId: patientId, details: lang.code);
    });
  }

  /// Only the patient can authorise or revoke caregiver access.
  Future<void> setCaregiverAuthorisation(Session s, int patientId, bool allow) async {
    if (s.role != UserRole.patient) {
      await _deny(s, 'only the patient can authorise a caregiver', patientId: patientId);
    }
    await _requirePatientAccess(s, patientId);
    await db.transaction((txn) async {
      await txn.update('patients', {'caregiver_authorised': allow ? 1 : 0},
          where: 'id = ?', whereArgs: [patientId]);
      await txn.insert(
          'consents',
          ConsentRecord(
            patientId: patientId,
            purpose: ConsentPurpose.caregiverAccess,
            granted: allow,
            noticeVersion: kPrivacyNoticeVersion,
            timestamp: _now(),
          ).toMap()
            ..remove('id'));
      await _auditS(txn, s, allow ? 'caregiver_authorised' : 'caregiver_revoked',
          'patient',
          entityId: patientId, patientId: patientId);
    });
  }

  Future<int> createCaregiverAccount(Session s, int patientId,
      {required String name, required String mobile, required String pin}) async {
    await _requireClinician(s);
    if (!isAcceptablePin(pin)) throw ValidationFailed(['Unacceptable PIN.']);
    final salt = newSalt();
    return db.transaction((txn) async {
      final id = await txn.insert(
          'users',
          AppUser(
            role: UserRole.caregiver,
            loginId: mobile,
            displayName: name,
            pinHash: hashPin(pin, salt),
            salt: salt,
            patientId: patientId,
          ).toMap()
            ..remove('id'));
      await _auditS(txn, s, 'create_caregiver_account', 'user',
          entityId: id, patientId: patientId);
      return id;
    });
  }

  Future<PatientSummary> getSummary(Session s, int patientId) async {
    final patient = await getPatient(s, patientId);
    final profile = await getProfile(s, patientId);
    final plan = await getActivePlan(s, patientId);
    final results = await listInrResults(s, patientId, limit: 1);
    final rx = await getActivePrescription(s, patientId);
    final appts = await listAppointments(s, patientId, upcomingOnly: true);
    return PatientSummary(
      patient: patient,
      profile: profile,
      plan: plan,
      latestInr: results.isEmpty ? null : results.first,
      prescription: rx,
      nextAppointment: appts.isEmpty ? null : appts.first,
    );
  }

  // =========================================================================
  // INR plan (clinician only; versioned, never edited in place)
  // =========================================================================

  Future<InrPlan?> getActivePlan(Session s, int patientId) async {
    await _requirePatientAccess(s, patientId);
    final rows = await db.query('inr_plans',
        where: 'patient_id = ? AND is_active = 1',
        whereArgs: [patientId],
        orderBy: 'id DESC',
        limit: 1);
    return rows.isEmpty ? null : InrPlan.fromMap(rows.first);
  }

  Future<List<InrPlan>> listPlans(Session s, int patientId) async {
    await _requireClinician(s);
    final rows = await db.query('inr_plans',
        where: 'patient_id = ?', whereArgs: [patientId], orderBy: 'id DESC');
    return rows.map(InrPlan.fromMap).toList();
  }

  Future<int> savePlan(Session s, InrPlan plan) async {
    await _requireClinician(s);
    final problems = plan.validate();
    if (problems.isNotEmpty) throw ValidationFailed(problems);
    return db.transaction((txn) async {
      await txn.update('inr_plans', {'is_active': 0},
          where: 'patient_id = ? AND is_active = 1', whereArgs: [plan.patientId]);
      final m = plan.toMap();
      m.remove('id');
      m['is_active'] = 1;
      m['created_at'] = _now().toIso8601String();
      final id = await txn.insert('inr_plans', m);
      await _auditS(txn, s, 'save_inr_plan', 'inr_plan',
          entityId: id,
          patientId: plan.patientId,
          details: 'target=${plan.targetInr} range=${plan.lowerLimit}-${plan.upperLimit} '
              'critLow=${plan.criticalLow} critHigh=${plan.criticalHigh} '
              'protocol=${plan.protocolVersion} approvedBy=${plan.approvedBy}');
      return id;
    });
  }

  Future<void> deactivatePlan(Session s, int patientId, String reason) async {
    await _requireClinician(s);
    await db.transaction((txn) async {
      await txn.update('inr_plans', {'is_active': 0},
          where: 'patient_id = ? AND is_active = 1', whereArgs: [patientId]);
      await _auditS(txn, s, 'deactivate_inr_plan', 'inr_plan',
          patientId: patientId, details: reason);
    });
  }

  Future<void> setNextInrDate(Session s, int patientId, DateTime date) async {
    await _requireClinician(s);
    await db.transaction((txn) async {
      final n = await txn.update('inr_plans', {'next_test_date': date.toIso8601String()},
          where: 'patient_id = ? AND is_active = 1', whereArgs: [patientId]);
      await txn.update(
          'anticoag_prescriptions', {'next_inr_date': date.toIso8601String()},
          where: 'patient_id = ? AND is_active = 1', whereArgs: [patientId]);
      await _auditS(txn, s, 'set_next_inr_date', 'inr_plan',
          patientId: patientId, details: '${date.toIso8601String()} plansUpdated=$n');
    });
  }

  // =========================================================================
  // INR results
  // =========================================================================

  Future<List<InrResult>> listInrResults(Session s, int patientId, {int? limit}) async {
    await _requirePatientAccess(s, patientId);
    final rows = await db.query('inr_results',
        where: 'patient_id = ? AND review_status != ?',
        whereArgs: [patientId, ReviewStatus.rejected.name],
        orderBy: 'sample_date DESC, id DESC',
        limit: limit);
    return rows.map(InrResult.fromMap).toList();
  }

  Future<SubmitInrOutcome> submitInr(
    Session s,
    int patientId, {
    required String rawValue,
    required DateTime sampleDate,
    String labName = '',
    String? attachmentPath,
    bool confirmed = false,
  }) async {
    await _requirePatientAccess(s, patientId, write: true);
    final existing = await listInrResults(s, patientId);
    final check = inrEngine.checkEntry(
        raw: rawValue, sampleDate: sampleDate, now: _now(), existing: existing);
    if (!check.isValid) return SubmitInrOutcome(check: check);
    if (check.needsConfirmation && !confirmed) {
      return SubmitInrOutcome(check: check, requiresConfirmation: true);
    }
    final plan = await getActivePlan(s, patientId);
    final ev = inrEngine.evaluate(check.value!, plan);
    final result = InrResult(
      patientId: patientId,
      value: check.value!,
      sampleDate: sampleDate,
      labName: labName.trim(),
      enteredByUserId: s.userId,
      enteredByRole: s.role,
      enteredAt: _now(),
      attachmentPath: attachmentPath,
      classification: ev.classification.name,
      planId: ev.planId,
      planLower: ev.lower,
      planUpper: ev.upper,
      reviewStatus: inrEngine.initialReviewStatus(s.role),
      reviewedBy: s.isClinician ? s.actorName : null,
      reviewedAt: s.isClinician ? _now() : null,
    );
    final id = await db.transaction((txn) async {
      final id = await txn.insert('inr_results', result.toMap()..remove('id'));
      await _auditS(txn, s, 'submit_inr', 'inr_result',
          entityId: id,
          patientId: patientId,
          details: 'value=${check.value} class=${ev.classification.name} '
              'plan=${ev.planId} ruleset=$kInrRulesetVersion');
      return id;
    });
    final saved = InrResult.fromMap({...result.toMap(), 'id': id});
    return SubmitInrOutcome(check: check, saved: saved, evaluation: ev);
  }

  Future<void> reviewInr(Session s, int resultId, ReviewStatus status, String note) async {
    await _requireClinician(s);
    await db.transaction((txn) async {
      final rows = await txn.query('inr_results', where: 'id = ?', whereArgs: [resultId]);
      if (rows.isEmpty) throw StateError('INR result not found');
      final pid = rows.first['patient_id'] as int;
      await txn.update(
          'inr_results',
          {
            'review_status': status.name,
            'reviewed_by': s.actorName,
            'reviewed_at': _now().toIso8601String(),
            'review_note': note,
          },
          where: 'id = ?',
          whereArgs: [resultId]);
      await _auditS(txn, s, 'review_inr', 'inr_result',
          entityId: resultId, patientId: pid, details: status.name);
    });
  }

  // =========================================================================
  // Anticoagulant prescription (clinician only)
  // =========================================================================

  Future<AnticoagPrescription?> getActivePrescription(Session s, int patientId) async {
    await _requirePatientAccess(s, patientId);
    final rows = await db.query('anticoag_prescriptions',
        where: 'patient_id = ? AND is_active = 1',
        whereArgs: [patientId],
        orderBy: 'id DESC',
        limit: 1);
    return rows.isEmpty ? null : AnticoagPrescription.fromMap(rows.first);
  }

  Future<List<AnticoagPrescription>> listPrescriptions(Session s, int patientId) async {
    await _requirePatientAccess(s, patientId);
    final rows = await db.query('anticoag_prescriptions',
        where: 'patient_id = ?', whereArgs: [patientId], orderBy: 'id DESC');
    return rows.map(AnticoagPrescription.fromMap).toList();
  }

  Future<int> savePrescription(Session s, AnticoagPrescription rx) async {
    await _requireClinician(s);
    final problems = <String>[];
    if (rx.drug.trim().isEmpty) problems.add('Drug name is required.');
    if (rx.weeklyDoseMg.length != 7) problems.add('Seven daily doses are required.');
    if (rx.weeklyDoseMg.any((d) => d < 0 || d > 30)) {
      problems.add('Each daily dose must be between 0 and 30 mg.');
    }
    if (rx.prescribedBy.trim().isEmpty) problems.add('Prescriber is required.');
    if (problems.isNotEmpty) throw ValidationFailed(problems);
    return db.transaction((txn) async {
      await txn.update('anticoag_prescriptions', {'is_active': 0},
          where: 'patient_id = ? AND is_active = 1', whereArgs: [rx.patientId]);
      final rxMap = rx.toMap();
      rxMap.remove('id');
      rxMap['is_active'] = 1;
      rxMap['created_at'] = _now().toIso8601String();
      final id = await txn.insert('anticoag_prescriptions', rxMap);
      if (rx.nextInrDate != null) {
        await txn.update('inr_plans', {'next_test_date': rx.nextInrDate!.toIso8601String()},
            where: 'patient_id = ? AND is_active = 1', whereArgs: [rx.patientId]);
      }
      await _auditS(txn, s, 'save_prescription', 'anticoag_prescription',
          entityId: id,
          patientId: rx.patientId,
          details: '${rx.drug} weekly=${rx.weeklyDoseMg.join("/")} '
              'from=${rx.effectiveFrom.toIso8601String()} by=${rx.prescribedBy}');
      return id;
    });
  }

  // =========================================================================
  // Medicines and adherence
  // =========================================================================

  Future<List<Medication>> listMedications(Session s, int patientId,
      {bool activeOnly = true}) async {
    await _requirePatientAccess(s, patientId);
    final rows = await db.query('medications',
        where: activeOnly ? 'patient_id = ? AND is_active = 1' : 'patient_id = ?',
        whereArgs: [patientId],
        orderBy: 'is_anticoagulant DESC, name COLLATE NOCASE');
    return rows.map(Medication.fromMap).toList();
  }

  Future<int> saveMedication(Session s, Medication m) async {
    await _requireClinician(s);
    if (m.name.trim().isEmpty) throw ValidationFailed(['Medicine name is required.']);
    for (final t in m.reminderTimes) {
      if (!RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(t)) {
        throw ValidationFailed(['Reminder time "$t" must be HH:mm.']);
      }
    }
    return db.transaction((txn) async {
      final map = m.toMap();
      map['updated_at'] = _now().toIso8601String();
      int id;
      if (m.id == null) {
        id = await txn.insert('medications', map..remove('id'));
      } else {
        id = m.id!;
        await txn.update('medications', map..remove('id'),
            where: 'id = ? AND patient_id = ?', whereArgs: [id, m.patientId]);
      }
      await _auditS(txn, s, m.id == null ? 'add_medication' : 'update_medication',
          'medication',
          entityId: id,
          patientId: m.patientId,
          details: '${m.name} ${m.dose} ${m.frequency} active=${m.isActive}');
      return id;
    });
  }

  Future<void> logDose(Session s, int patientId, int medicationId, DateTime day,
      bool taken, {String note = ''}) async {
    if (s.isClinician) {
      await _deny(s, 'adherence is patient-reported', patientId: patientId);
    }
    await _requirePatientAccess(s, patientId, write: true);
    final med = await db.query('medications',
        where: 'id = ? AND patient_id = ?', whereArgs: [medicationId, patientId]);
    if (med.isEmpty) {
      await _deny(s, 'medication does not belong to patient', patientId: patientId);
    }
    await db.transaction((txn) async {
      final log = DoseLog(
        patientId: patientId,
        medicationId: medicationId,
        date: day,
        taken: taken,
        note: note,
        recordedAt: _now(),
      ).toMap()
        ..remove('id');
      await txn.insert('dose_logs', log, conflictAlgorithm: ConflictAlgorithm.replace);
      await _auditS(txn, s, 'log_dose', 'dose_log',
          entityId: medicationId,
          patientId: patientId,
          details: '${dateOnly(day).toIso8601String()} taken=$taken');
    });
  }

  Future<List<DoseLog>> listDoseLogs(Session s, int patientId, {DateTime? since}) async {
    await _requirePatientAccess(s, patientId);
    final rows = await db.query('dose_logs',
        where: since == null ? 'patient_id = ?' : 'patient_id = ? AND date >= ?',
        whereArgs: since == null
            ? [patientId]
            : [patientId, dateOnly(since).toIso8601String()],
        orderBy: 'date DESC');
    return rows.map(DoseLog.fromMap).toList();
  }

  // =========================================================================
  // Reports
  // =========================================================================

  Future<int> addReport(Session s, MedicalReport r) async {
    await _requirePatientAccess(s, r.patientId, write: true);
    return db.transaction((txn) async {
      final id = await txn.insert('reports', r.toMap()..remove('id'));
      await _auditS(txn, s, 'upload_report', 'report',
          entityId: id, patientId: r.patientId, details: r.type.name);
      return id;
    });
  }

  Future<List<MedicalReport>> listReports(Session s, int patientId) async {
    await _requirePatientAccess(s, patientId);
    final rows = await db.query('reports',
        where: 'patient_id = ?',
        whereArgs: [patientId],
        orderBy: 'investigation_date DESC, id DESC');
    return rows.map(MedicalReport.fromMap).toList();
  }

  Future<void> reviewReport(Session s, int reportId, String comment) async {
    await _requireClinician(s);
    await db.transaction((txn) async {
      final rows = await txn.query('reports', where: 'id = ?', whereArgs: [reportId]);
      if (rows.isEmpty) throw StateError('Report not found');
      await txn.update(
          'reports',
          {
            'review_status': ReviewStatus.verified.name,
            'clinician_comment': comment,
            'reviewed_by': s.actorName,
            'reviewed_at': _now().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [reportId]);
      await _auditS(txn, s, 'review_report', 'report',
          entityId: reportId, patientId: rows.first['patient_id'] as int);
    });
  }

  // =========================================================================
  // Symptoms
  // =========================================================================

  Future<(SymptomAssessment, int)> submitSymptoms(
    Session s,
    int patientId,
    Map<SymptomId, SymptomAnswer> answers, {
    String freeText = '',
    AppLanguage? freeTextLanguage,
  }) async {
    await _requirePatientAccess(s, patientId, write: true);
    final a = symptomEngine.assess(answers);
    final rec = SymptomReportRecord(
      patientId: patientId,
      answersJson: SymptomEngine.encodeAnswers(answers),
      level: a.level.name,
      triggeredRules: a.rules.map((r) => r.id).toList(),
      rulesetVersion: kSymptomRulesetVersion,
      freeText: freeText,
      freeTextLanguage: freeTextLanguage?.code ?? '',
      submittedAt: _now(),
      reviewStatus:
          a.level == SymptomLevel.none ? ReviewStatus.verified : ReviewStatus.pending,
    );
    final id = await db.transaction((txn) async {
      final id = await txn.insert('symptom_reports', rec.toMap()..remove('id'));
      await _auditS(txn, s, 'submit_symptoms', 'symptom_report',
          entityId: id,
          patientId: patientId,
          details: 'level=${a.level.name} rules=${rec.triggeredRules.join(",")} '
              'ruleset=$kSymptomRulesetVersion');
      return id;
    });
    return (a, id);
  }

  Future<List<SymptomReportRecord>> listSymptomReports(Session s, int patientId) async {
    await _requirePatientAccess(s, patientId);
    final rows = await db.query('symptom_reports',
        where: 'patient_id = ?', whereArgs: [patientId], orderBy: 'submitted_at DESC');
    return rows.map(SymptomReportRecord.fromMap).toList();
  }

  Future<void> reviewSymptoms(Session s, int id, String note) async {
    await _requireClinician(s);
    await db.transaction((txn) async {
      final rows = await txn.query('symptom_reports', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) throw StateError('Symptom report not found');
      await txn.update(
          'symptom_reports',
          {
            'review_status': ReviewStatus.verified.name,
            'clinician_note': note,
            'reviewed_by': s.actorName,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await _auditS(txn, s, 'review_symptoms', 'symptom_report',
          entityId: id, patientId: rows.first['patient_id'] as int);
    });
  }

  // =========================================================================
  // Messages to care team (free text preserved verbatim; never interpreted)
  // =========================================================================

  Future<int> sendMessage(Session s, int patientId, String text, AppLanguage lang) async {
    await _requirePatientAccess(s, patientId, write: true);
    if (text.trim().isEmpty) throw ValidationFailed(['Message is empty.']);
    return db.transaction((txn) async {
      final id = await txn.insert(
          'messages',
          CareMessage(
                  patientId: patientId,
                  text: text,
                  language: lang,
                  createdAt: _now())
              .toMap()
            ..remove('id'));
      await _auditS(txn, s, 'send_message', 'message',
          entityId: id, patientId: patientId, details: 'lang=${lang.code}');
      return id;
    });
  }

  Future<List<CareMessage>> listMessages(Session s, int patientId) async {
    await _requirePatientAccess(s, patientId);
    final rows = await db.query('messages',
        where: 'patient_id = ?', whereArgs: [patientId], orderBy: 'created_at DESC');
    return rows.map(CareMessage.fromMap).toList();
  }

  Future<void> replyMessage(Session s, int messageId, String reply) async {
    await _requireClinician(s);
    await db.transaction((txn) async {
      final rows = await txn.query('messages', where: 'id = ?', whereArgs: [messageId]);
      if (rows.isEmpty) throw StateError('Message not found');
      await txn.update(
          'messages',
          {
            'reply': reply,
            'replied_by': s.actorName,
            'replied_at': _now().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [messageId]);
      await _auditS(txn, s, 'reply_message', 'message',
          entityId: messageId, patientId: rows.first['patient_id'] as int);
    });
  }

  // =========================================================================
  // Appointments and clinical notes
  // =========================================================================

  Future<List<Appointment>> listAppointments(Session s, int patientId,
      {bool upcomingOnly = false}) async {
    await _requirePatientAccess(s, patientId);
    final rows = await db.query('appointments',
        where: upcomingOnly ? 'patient_id = ? AND date_time >= ?' : 'patient_id = ?',
        whereArgs: upcomingOnly
            ? [patientId, dateOnly(_now()).toIso8601String()]
            : [patientId],
        orderBy: 'date_time ASC');
    return rows.map(Appointment.fromMap).toList();
  }

  Future<int> saveAppointment(Session s, Appointment a) async {
    await _requireClinician(s);
    return db.transaction((txn) async {
      final id = await txn.insert('appointments', a.toMap()..remove('id'));
      await _auditS(txn, s, 'schedule_appointment', 'appointment',
          entityId: id, patientId: a.patientId, details: a.dateTime.toIso8601String());
      return id;
    });
  }

  Future<void> deleteAppointment(Session s, int id) async {
    await _requireClinician(s);
    await db.transaction((txn) async {
      final rows = await txn.query('appointments', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return;
      await txn.delete('appointments', where: 'id = ?', whereArgs: [id]);
      await _auditS(txn, s, 'cancel_appointment', 'appointment',
          entityId: id, patientId: rows.first['patient_id'] as int);
    });
  }

  Future<int> addClinicalNote(Session s, int patientId, String text) async {
    await _requireClinician(s);
    if (text.trim().isEmpty) throw ValidationFailed(['Note is empty.']);
    return db.transaction((txn) async {
      final id = await txn.insert(
          'clinical_notes',
          ClinicalNote(
                  patientId: patientId,
                  author: s.actorName,
                  text: text,
                  createdAt: _now())
              .toMap()
            ..remove('id'));
      await _auditS(txn, s, 'add_clinical_note', 'clinical_note',
          entityId: id, patientId: patientId);
      return id;
    });
  }

  Future<List<ClinicalNote>> listClinicalNotes(Session s, int patientId) async {
    await _requireClinician(s);
    final rows = await db.query('clinical_notes',
        where: 'patient_id = ?', whereArgs: [patientId], orderBy: 'created_at DESC');
    return rows.map(ClinicalNote.fromMap).toList();
  }

  // =========================================================================
  // Consent and privacy rights (DPDP)
  // =========================================================================

  Future<Map<ConsentPurpose, ConsentRecord?>> getConsents(Session s, int patientId) async {
    await _requirePatientAccess(s, patientId);
    final out = <ConsentPurpose, ConsentRecord?>{};
    for (final p in ConsentPurpose.values) {
      final rows = await db.query('consents',
          where: 'patient_id = ? AND purpose = ?',
          whereArgs: [patientId, p.name],
          orderBy: 'id DESC',
          limit: 1);
      out[p] = rows.isEmpty ? null : ConsentRecord.fromMap(rows.first);
    }
    return out;
  }

  Future<void> setConsent(
      Session s, int patientId, ConsentPurpose purpose, bool granted) async {
    if (s.role == UserRole.caregiver) {
      await _deny(s, 'caregiver cannot change consent', patientId: patientId);
    }
    if (purpose == ConsentPurpose.caregiverAccess) {
      return setCaregiverAuthorisation(s, patientId, granted);
    }
    await _requirePatientAccess(s, patientId);
    await db.transaction((txn) async {
      await txn.insert(
          'consents',
          ConsentRecord(
            patientId: patientId,
            purpose: purpose,
            granted: granted,
            noticeVersion: kPrivacyNoticeVersion,
            timestamp: _now(),
          ).toMap()
            ..remove('id'));
      await _auditS(txn, s, granted ? 'consent_granted' : 'consent_withdrawn',
          'consent',
          patientId: patientId,
          details: '${purpose.name} recordedBy=${s.role.name}');
    });
  }

  Future<int> createPrivacyRequest(
      Session s, int patientId, PrivacyRequestType type, String details) async {
    await _requirePatientAccess(s, patientId);
    if (s.role == UserRole.caregiver && type != PrivacyRequestType.grievance) {
      await _deny(s, 'privacy rights requests must come from the patient',
          patientId: patientId);
    }
    return db.transaction((txn) async {
      final id = await txn.insert(
          'privacy_requests',
          PrivacyRequest(
                  patientId: patientId,
                  type: type,
                  details: details,
                  createdAt: _now())
              .toMap()
            ..remove('id'));
      await _auditS(txn, s, 'privacy_request', 'privacy_request',
          entityId: id, patientId: patientId, details: type.name);
      return id;
    });
  }

  Future<List<PrivacyRequest>> listPrivacyRequests(Session s, {int? patientId}) async {
    if (patientId != null) {
      await _requirePatientAccess(s, patientId);
    } else {
      await _requireClinician(s);
    }
    final rows = await db.query('privacy_requests',
        where: patientId == null ? null : 'patient_id = ?',
        whereArgs: patientId == null ? null : [patientId],
        orderBy: 'created_at DESC');
    return rows.map(PrivacyRequest.fromMap).toList();
  }

  Future<void> resolvePrivacyRequest(Session s, int id,
      PrivacyRequestStatus status, String resolution) async {
    await _requireClinician(s);
    await db.transaction((txn) async {
      final rows =
          await txn.query('privacy_requests', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) throw StateError('Request not found');
      await txn.update(
          'privacy_requests',
          {
            'status': status.name,
            'resolution': resolution,
            'resolved_at': _now().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [id]);
      await _auditS(txn, s, 'resolve_privacy_request', 'privacy_request',
          entityId: id,
          patientId: rows.first['patient_id'] as int,
          details: status.name);
    });
  }

  /// Patient's own data (right of access). Excludes credentials.
  Future<Map<String, Object?>> exportPatientData(Session s, int patientId) async {
    await _requirePatientAccess(s, patientId);
    final out = <String, Object?>{
      'export_type': 'patient_data',
      'schema_version': kSchemaVersion,
      'exported_at': _now().toIso8601String(),
      'patients': await db.query('patients', where: 'id = ?', whereArgs: [patientId]),
    };
    for (final t in kPatientScopedTables) {
      if (t == 'clinical_notes' && !s.isClinician) {
        // Clinical notes are released through the clinic's records process.
        continue;
      }
      out[t] = await db.query(t, where: 'patient_id = ?', whereArgs: [patientId]);
    }
    await _auditS(db, s, 'export_patient_data', 'patient',
        entityId: patientId, patientId: patientId);
    return out;
  }

  /// Erasure. Returns file paths the caller must delete from storage.
  /// [retainClinicalRecord] = true removes identifiers and free text but keeps
  /// clinical values where a legal retention obligation applies.
  Future<List<String>> erasePatient(Session s, int patientId,
      {required bool retainClinicalRecord, required String reason}) async {
    await _requireClinician(s);
    final files = <String>[
      ...(await db.query('reports',
              columns: ['file_path'], where: 'patient_id = ?', whereArgs: [patientId]))
          .map((r) => r['file_path'] as String),
      ...(await db.query('inr_results',
              columns: ['attachment_path'],
              where: 'patient_id = ? AND attachment_path IS NOT NULL',
              whereArgs: [patientId]))
          .map((r) => r['attachment_path'] as String),
    ];
    await db.transaction((txn) async {
      if (retainClinicalRecord) {
        await txn.update(
            'patients',
            {
              'name': 'Erased record #$patientId',
              'mobile': '',
              'district': '',
              'pin_code': '',
              'emergency_contact_name': '',
              'emergency_contact_phone': '',
              'caregiver_name': '',
              'caregiver_phone': '',
              'caregiver_authorised': 0,
            },
            where: 'id = ?',
            whereArgs: [patientId]);
        await txn.delete('messages', where: 'patient_id = ?', whereArgs: [patientId]);
        await txn.update('symptom_reports', {'free_text': ''},
            where: 'patient_id = ?', whereArgs: [patientId]);
        await txn.delete('reports', where: 'patient_id = ?', whereArgs: [patientId]);
        await txn.update('inr_results', {'attachment_path': null},
            where: 'patient_id = ?', whereArgs: [patientId]);
        await txn.delete('users', where: 'patient_id = ?', whereArgs: [patientId]);
      } else {
        for (final t in kPatientScopedTables.reversed) {
          await txn.delete(t, where: 'patient_id = ?', whereArgs: [patientId]);
        }
        await txn.delete('users', where: 'patient_id = ?', whereArgs: [patientId]);
        await txn.delete('patients', where: 'id = ?', whereArgs: [patientId]);
      }
      await _auditS(txn, s, 'erase_patient', 'patient',
          entityId: patientId,
          patientId: patientId,
          details: 'retainClinical=$retainClinicalRecord reason=$reason');
    });
    return files;
  }

  // =========================================================================
  // Security incidents and protocol notes
  // =========================================================================

  Future<int> recordIncident(Session s, SecurityIncident i) async {
    await _requireClinician(s);
    return db.transaction((txn) async {
      final id = await txn.insert('security_incidents', i.toMap()..remove('id'));
      await _auditS(txn, s, 'record_incident', 'security_incident',
          entityId: id, details: i.severity);
      return id;
    });
  }

  Future<List<SecurityIncident>> listIncidents(Session s) async {
    await _requireClinician(s);
    final rows = await db.query('security_incidents', orderBy: 'detected_at DESC');
    return rows.map(SecurityIncident.fromMap).toList();
  }

  Future<ProtocolNote?> getProtocolNote(Session s, String category) async {
    await _requireClinician(s);
    final rows = await db.query('protocol_notes',
        where: 'category = ?', whereArgs: [category], orderBy: 'id DESC', limit: 1);
    return rows.isEmpty ? null : ProtocolNote.fromMap(rows.first);
  }

  Future<void> saveProtocolNote(
      Session s, String category, String note, String version) async {
    await _requireClinician(s);
    await db.transaction((txn) async {
      final id = await txn.insert(
          'protocol_notes',
          ProtocolNote(
                  category: category,
                  note: note,
                  version: version,
                  editedBy: s.actorName,
                  editedAt: _now())
              .toMap()
            ..remove('id'));
      await _auditS(txn, s, 'save_protocol_note', 'protocol_note',
          entityId: id, details: '$category v$version');
    });
  }

  // =========================================================================
  // Clinician dashboard
  // =========================================================================

  Future<DashboardData> dashboard(Session s) async {
    await _requireClinician(s);
    final patients = {
      for (final r in await db.query('patients')) r['id'] as int: Patient.fromMap(r)
    };
    String name(int id) => patients[id]?.name ?? '#$id';
    final profiles = {
      for (final r in await db.query('surgical_profiles'))
        r['patient_id'] as int: SurgicalProfile.fromMap(r)
    };
    final plans = {
      for (final r in await db.query('inr_plans', where: 'is_active = 1'))
        r['patient_id'] as int: InrPlan.fromMap(r)
    };

    final byProc = <ProcedureType, int>{};
    for (final p in profiles.values) {
      byProc[p.procedure] = (byProc[p.procedure] ?? 0) + 1;
    }

    final mech = profiles.values
        .where((p) => p.prosthesisKind == ProsthesisKind.mechanical)
        .map((p) => Flagged<SurgicalProfile>(p, p.patientId, name(p.patientId)))
        .toList();

    final missing = <Flagged<SurgicalProfile?>>[];
    for (final id in patients.keys) {
      final prof = profiles[id];
      final decision = prof?.anticoagulationDecision ?? AnticoagulationDecision.undecided;
      if (decision != AnticoagulationDecision.notIndicated && plans[id] == null) {
        missing.add(Flagged<SurgicalProfile?>(prof, id, name(id)));
      }
    }

    final pendingInr = (await db.query('inr_results',
            where: 'review_status = ?',
            whereArgs: [ReviewStatus.pending.name],
            orderBy: 'sample_date DESC'))
        .map(InrResult.fromMap)
        .toList();
    List<Flagged<InrResult>> inrWhere(bool Function(InrResult) f) => pendingInr
        .where(f)
        .map((r) => Flagged<InrResult>(r, r.patientId, name(r.patientId)))
        .toList();

    final pendingReports = (await db.query('reports',
            where: 'review_status = ?',
            whereArgs: [ReviewStatus.pending.name],
            orderBy: 'uploaded_at DESC'))
        .map(MedicalReport.fromMap)
        .map((r) => Flagged<MedicalReport>(r, r.patientId, name(r.patientId)))
        .toList();

    final sym = (await db.query('symptom_reports',
            where: 'review_status = ? AND level != ?',
            whereArgs: [ReviewStatus.pending.name, SymptomLevel.none.name],
            orderBy: 'submitted_at DESC'))
        .map(SymptomReportRecord.fromMap)
        .toList()
      ..sort((a, b) => SymptomLevel.values
          .byName(a.level)
          .index
          .compareTo(SymptomLevel.values.byName(b.level).index));

    final today = dateOnly(_now());
    final overdue = <Flagged<DateTime>>[];
    for (final plan in plans.values) {
      final due = plan.nextTestDate;
      if (due == null || !isInrOverdue(due, today)) continue;
      final after = _count(await db.rawQuery(
          'SELECT COUNT(*) AS n FROM inr_results WHERE patient_id = ? AND sample_date >= ?',
          [plan.patientId, dateOnly(due).toIso8601String()]));
      if (after == 0) {
        overdue.add(Flagged<DateTime>(due, plan.patientId, name(plan.patientId)));
      }
    }

    final upcoming = (await db.query('appointments',
            where: 'date_time >= ? AND date_time < ?',
            whereArgs: [
              today.toIso8601String(),
              today.add(const Duration(days: 15)).toIso8601String()
            ],
            orderBy: 'date_time ASC'))
        .map(Appointment.fromMap)
        .map((a) => Flagged<Appointment>(a, a.patientId, name(a.patientId)))
        .toList();

    final msgs = (await db.query('messages',
            where: "reply IS NULL OR reply = ''", orderBy: 'created_at DESC'))
        .map(CareMessage.fromMap)
        .map((m) => Flagged<CareMessage>(m, m.patientId, name(m.patientId)))
        .toList();

    final priv = (await db.query('privacy_requests',
            where: 'status IN (?, ?)',
            whereArgs: [PrivacyRequestStatus.open.name, PrivacyRequestStatus.inProgress.name],
            orderBy: 'created_at ASC'))
        .map(PrivacyRequest.fromMap)
        .map((r) => Flagged<PrivacyRequest>(r, r.patientId, name(r.patientId)))
        .toList();

    return DashboardData(
      totalPatients: patients.length,
      byProcedure: byProc,
      mechanicalValve: mech,
      missingPlan: missing,
      belowRange: inrWhere((r) => r.classification == InrClassification.belowRange.name),
      aboveRange: inrWhere((r) => r.classification == InrClassification.aboveRange.name),
      critical: inrWhere((r) =>
          r.classification == InrClassification.criticalHigh.name ||
          r.classification == InrClassification.criticalLow.name),
      awaitingVerification: inrWhere((_) => true),
      pendingReports: pendingReports,
      symptomsAttention: sym
          .map((r) => Flagged<SymptomReportRecord>(r, r.patientId, name(r.patientId)))
          .toList(),
      overdueInr: overdue,
      upcoming: upcoming,
      openMessages: msgs,
      openPrivacyRequests: priv,
    );
  }

  // =========================================================================
  // Full backup / restore (clinician only)
  // =========================================================================

  Future<Map<String, Object?>> exportAll(Session s) async {
    await _requireClinician(s);
    final out = <String, Object?>{
      'export_type': 'full_backup',
      'schema_version': kSchemaVersion,
      'exported_at': _now().toIso8601String(),
    };
    for (final t in kAllTables) {
      out[t] = await db.query(t);
    }
    await _auditS(db, s, 'export_full_backup', 'database');
    return out;
  }

  Future<void> restoreAll(Session s, Map<String, Object?> data) async {
    await _requireClinician(s);
    if (data['export_type'] != 'full_backup') {
      throw ValidationFailed(['Not a full backup file.']);
    }
    if (data['schema_version'] != kSchemaVersion) {
      throw ValidationFailed([
        'Backup schema version ${data['schema_version']} does not match app '
            'schema version $kSchemaVersion.'
      ]);
    }
    for (final t in kAllTables) {
      if (data[t] is! List) throw ValidationFailed(['Backup is missing table $t.']);
    }
    final actor = s.userId;
    await db.transaction((txn) async {
      for (final t in kAllTables.reversed) {
        await txn.delete(t);
      }
      for (final t in kAllTables) {
        for (final row in (data[t] as List)) {
          await txn.insert(t, Map<String, Object?>.from(row as Map));
        }
      }
      await _audit(txn,
          actorUserId: actor,
          actorRole: 'clinician',
          action: 'restore_full_backup',
          entity: 'database',
          details: 'exported_at=${data['exported_at']}');
    });
  }
}
