// Domain models for CardioConnect.
//
// Plain Dart only (no Flutter imports) so that all clinical logic can be unit
// tested without a device.

import 'dart:convert';

// ---------------------------------------------------------------------------
// Enumerations
// ---------------------------------------------------------------------------

enum UserRole { patient, caregiver, clinician }

enum AppLanguage {
  en('en', 'English', 'English'),
  hi('hi', 'हिन्दी', 'Hindi'),
  gbm('gbm', 'गढ़वळि', 'Garhwali'),
  kfy('kfy', 'कुमाऊँनी', 'Kumaoni');

  const AppLanguage(this.code, this.nativeName, this.englishName);
  final String code;
  final String nativeName;
  final String englishName;

  static AppLanguage fromCode(String? code) => AppLanguage.values
      .firstWhere((l) => l.code == code, orElse: () => AppLanguage.en);

  /// Garhwali and Kumaoni use Devanagari script.
  bool get usesDevanagari => this != AppLanguage.en;
}

/// Procedure categories A–I from the specification.
enum ProcedureType {
  mechanicalValveReplacement('A', 'Mechanical valve replacement'),
  biologicalValveReplacement('B', 'Biological valve replacement'),
  mitralValveRepair('C', 'Mitral valve repair'),
  aorticValveRepair('D', 'Aortic valve repair'),
  tricuspidValveSurgery('E', 'Tricuspid valve surgery'),
  cabg('F', 'CABG'),
  combinedValveCabg('G', 'Combined valve surgery and CABG'),
  aorticSurgery('H', 'Aortic surgery'),
  otherCardiacSurgery('I', 'Other cardiac surgery');

  const ProcedureType(this.letter, this.englishLabel);
  final String letter;
  final String englishLabel;

  static ProcedureType fromName(String? n) => ProcedureType.values
      .firstWhere((p) => p.name == n, orElse: () => otherCardiacSurgery);
}

enum ValvePosition { aortic, mitral, tricuspid, pulmonary, multiple, notApplicable }

enum ProsthesisKind { mechanical, biological, repairRing, none }

enum AfStatus { none, paroxysmal, persistent, permanent, unknown }

/// Whether the clinical team has decided that anticoagulation is indicated.
/// Never derived automatically from the procedure type.
enum AnticoagulationDecision { indicated, notIndicated, undecided }

enum ReviewStatus { pending, verified, rejected }

T enumByName<T extends Enum>(List<T> values, String? name, T fallback) =>
    values.firstWhere((v) => v.name == name, orElse: () => fallback);

// ---------------------------------------------------------------------------
// Date helpers (stored as ISO-8601 strings in SQLite)
// ---------------------------------------------------------------------------

String? isoOrNull(DateTime? d) => d?.toIso8601String();
DateTime? parseOrNull(Object? s) =>
    s == null || (s is String && s.isEmpty) ? null : DateTime.tryParse(s as String);
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

// ---------------------------------------------------------------------------
// People
// ---------------------------------------------------------------------------

class AppUser {
  AppUser({
    this.id,
    required this.role,
    required this.loginId,
    required this.displayName,
    required this.pinHash,
    required this.salt,
    this.patientId,
    this.failedAttempts = 0,
    this.lockedUntil,
    this.isActive = true,
  });

  final int? id;
  final UserRole role;
  final String loginId; // mobile number for patients, staff ID for clinicians
  final String displayName;
  final String pinHash;
  final String salt;
  final int? patientId; // set for patient and caregiver accounts
  final int failedAttempts;
  final DateTime? lockedUntil;
  final bool isActive;

  Map<String, Object?> toMap() => {
        'id': id,
        'role': role.name,
        'login_id': loginId,
        'display_name': displayName,
        'pin_hash': pinHash,
        'salt': salt,
        'patient_id': patientId,
        'failed_attempts': failedAttempts,
        'locked_until': isoOrNull(lockedUntil),
        'is_active': isActive ? 1 : 0,
      };

  factory AppUser.fromMap(Map<String, Object?> m) => AppUser(
        id: m['id'] as int?,
        role: enumByName(UserRole.values, m['role'] as String?, UserRole.patient),
        loginId: m['login_id'] as String,
        displayName: m['display_name'] as String,
        pinHash: m['pin_hash'] as String,
        salt: m['salt'] as String,
        patientId: m['patient_id'] as int?,
        failedAttempts: (m['failed_attempts'] as int?) ?? 0,
        lockedUntil: parseOrNull(m['locked_until']),
        isActive: (m['is_active'] as int? ?? 1) == 1,
      );
}

class Patient {
  Patient({
    this.id,
    required this.name,
    required this.dateOfBirth,
    required this.sex,
    required this.mobile,
    required this.district,
    required this.pinCode,
    required this.language,
    required this.emergencyContactName,
    required this.emergencyContactPhone,
    this.caregiverName = '',
    this.caregiverPhone = '',
    this.caregiverAuthorised = false,
    required this.hospitalRef,
    this.isSynthetic = false,
    this.createdAt,
  });

  final int? id;
  final String name;
  final DateTime dateOfBirth;
  final String sex; // 'female' | 'male' | 'other'
  final String mobile;
  final String district;
  final String pinCode;
  final AppLanguage language;
  final String emergencyContactName;
  final String emergencyContactPhone;
  final String caregiverName;
  final String caregiverPhone;
  final bool caregiverAuthorised;
  final String hospitalRef;
  final bool isSynthetic;
  final DateTime? createdAt;

  int ageOn(DateTime now) {
    var age = now.year - dateOfBirth.year;
    if (now.month < dateOfBirth.month ||
        (now.month == dateOfBirth.month && now.day < dateOfBirth.day)) {
      age--;
    }
    return age;
  }

  Patient copyWith({AppLanguage? language, bool? caregiverAuthorised}) => Patient(
        id: id,
        name: name,
        dateOfBirth: dateOfBirth,
        sex: sex,
        mobile: mobile,
        district: district,
        pinCode: pinCode,
        language: language ?? this.language,
        emergencyContactName: emergencyContactName,
        emergencyContactPhone: emergencyContactPhone,
        caregiverName: caregiverName,
        caregiverPhone: caregiverPhone,
        caregiverAuthorised: caregiverAuthorised ?? this.caregiverAuthorised,
        hospitalRef: hospitalRef,
        isSynthetic: isSynthetic,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'dob': isoOrNull(dateOfBirth),
        'sex': sex,
        'mobile': mobile,
        'district': district,
        'pin_code': pinCode,
        'language': language.code,
        'emergency_contact_name': emergencyContactName,
        'emergency_contact_phone': emergencyContactPhone,
        'caregiver_name': caregiverName,
        'caregiver_phone': caregiverPhone,
        'caregiver_authorised': caregiverAuthorised ? 1 : 0,
        'hospital_ref': hospitalRef,
        'is_synthetic': isSynthetic ? 1 : 0,
        'created_at': isoOrNull(createdAt ?? DateTime.now()),
      };

  factory Patient.fromMap(Map<String, Object?> m) => Patient(
        id: m['id'] as int?,
        name: m['name'] as String,
        dateOfBirth: parseOrNull(m['dob'])!,
        sex: m['sex'] as String,
        mobile: m['mobile'] as String,
        district: (m['district'] as String?) ?? '',
        pinCode: (m['pin_code'] as String?) ?? '',
        language: AppLanguage.fromCode(m['language'] as String?),
        emergencyContactName: (m['emergency_contact_name'] as String?) ?? '',
        emergencyContactPhone: (m['emergency_contact_phone'] as String?) ?? '',
        caregiverName: (m['caregiver_name'] as String?) ?? '',
        caregiverPhone: (m['caregiver_phone'] as String?) ?? '',
        caregiverAuthorised: (m['caregiver_authorised'] as int? ?? 0) == 1,
        hospitalRef: (m['hospital_ref'] as String?) ?? '',
        isSynthetic: (m['is_synthetic'] as int? ?? 0) == 1,
        createdAt: parseOrNull(m['created_at']),
      );
}

class SurgicalProfile {
  SurgicalProfile({
    this.id,
    required this.patientId,
    required this.surgeryDate,
    this.dischargeDate,
    required this.primaryDiagnosis,
    required this.procedure,
    this.procedureDetails = '',
    this.valvePosition = ValvePosition.notApplicable,
    this.prosthesisKind = ProsthesisKind.none,
    this.prosthesisModel = '',
    this.additionalRiskFactors = '',
    this.afStatus = AfStatus.none,
    this.previousThromboembolism = false,
    this.otherAnticoagIndication = '',
    this.anticoagulationDecision = AnticoagulationDecision.undecided,
    required this.treatingClinician,
  });

  final int? id;
  final int patientId;
  final DateTime surgeryDate;
  final DateTime? dischargeDate;
  final String primaryDiagnosis;
  final ProcedureType procedure;
  final String procedureDetails;
  final ValvePosition valvePosition;
  final ProsthesisKind prosthesisKind;
  final String prosthesisModel;
  final String additionalRiskFactors;
  final AfStatus afStatus;
  final bool previousThromboembolism;
  final String otherAnticoagIndication;
  final AnticoagulationDecision anticoagulationDecision;
  final String treatingClinician;

  bool get hasValve =>
      valvePosition != ValvePosition.notApplicable &&
      prosthesisKind != ProsthesisKind.none;

  Map<String, Object?> toMap() => {
        'id': id,
        'patient_id': patientId,
        'surgery_date': isoOrNull(surgeryDate),
        'discharge_date': isoOrNull(dischargeDate),
        'primary_diagnosis': primaryDiagnosis,
        'procedure': procedure.name,
        'procedure_details': procedureDetails,
        'valve_position': valvePosition.name,
        'prosthesis_kind': prosthesisKind.name,
        'prosthesis_model': prosthesisModel,
        'risk_factors': additionalRiskFactors,
        'af_status': afStatus.name,
        'previous_te': previousThromboembolism ? 1 : 0,
        'other_anticoag_indication': otherAnticoagIndication,
        'anticoag_decision': anticoagulationDecision.name,
        'treating_clinician': treatingClinician,
      };

  factory SurgicalProfile.fromMap(Map<String, Object?> m) => SurgicalProfile(
        id: m['id'] as int?,
        patientId: m['patient_id'] as int,
        surgeryDate: parseOrNull(m['surgery_date'])!,
        dischargeDate: parseOrNull(m['discharge_date']),
        primaryDiagnosis: (m['primary_diagnosis'] as String?) ?? '',
        procedure: ProcedureType.fromName(m['procedure'] as String?),
        procedureDetails: (m['procedure_details'] as String?) ?? '',
        valvePosition: enumByName(ValvePosition.values,
            m['valve_position'] as String?, ValvePosition.notApplicable),
        prosthesisKind: enumByName(ProsthesisKind.values,
            m['prosthesis_kind'] as String?, ProsthesisKind.none),
        prosthesisModel: (m['prosthesis_model'] as String?) ?? '',
        additionalRiskFactors: (m['risk_factors'] as String?) ?? '',
        afStatus:
            enumByName(AfStatus.values, m['af_status'] as String?, AfStatus.unknown),
        previousThromboembolism: (m['previous_te'] as int? ?? 0) == 1,
        otherAnticoagIndication: (m['other_anticoag_indication'] as String?) ?? '',
        anticoagulationDecision: enumByName(AnticoagulationDecision.values,
            m['anticoag_decision'] as String?, AnticoagulationDecision.undecided),
        treatingClinician: (m['treating_clinician'] as String?) ?? '',
      );
}

// ---------------------------------------------------------------------------
// INR plan (clinician-approved) and results
// ---------------------------------------------------------------------------

class InrPlan {
  InrPlan({
    this.id,
    required this.patientId,
    required this.anticoagulant,
    required this.targetInr,
    required this.lowerLimit,
    required this.upperLimit,
    this.criticalLow,
    this.criticalHigh,
    required this.repeatTestingInstructions,
    this.nextTestDate,
    required this.guidelineReference,
    required this.protocolVersion,
    required this.approvedBy,
    required this.approvalDate,
    required this.effectiveFrom,
    this.patientInstructions = '',
    this.isActive = true,
    this.createdAt,
  });

  final int? id;
  final int patientId;
  final String anticoagulant; // e.g. "Warfarin" or "Acenocoumarol"
  final double targetInr;
  final double lowerLimit;
  final double upperLimit;
  final double? criticalLow; // optional, per approved protocol
  final double? criticalHigh; // optional, per approved protocol
  final String repeatTestingInstructions;
  final DateTime? nextTestDate;
  final String guidelineReference;
  final String protocolVersion;
  final String approvedBy;
  final DateTime? approvalDate;
  final DateTime effectiveFrom;
  final String patientInstructions; // free text written by clinician
  final bool isActive;
  final DateTime? createdAt;

  /// Structural validity. Returns a list of problems (empty = valid).
  /// This checks consistency only; it never judges whether a target is
  /// clinically appropriate. That is the approving clinician's responsibility.
  List<String> validate() {
    final p = <String>[];
    if (anticoagulant.trim().isEmpty) p.add('Anticoagulant drug is required.');
    if (lowerLimit <= 0 || upperLimit <= 0 || targetInr <= 0) {
      p.add('INR values must be positive.');
    }
    if (lowerLimit >= upperLimit) {
      p.add('Lower limit must be below upper limit.');
    }
    if (targetInr < lowerLimit || targetInr > upperLimit) {
      p.add('Target INR must lie within the therapeutic range.');
    }
    if (criticalLow != null && criticalLow! >= lowerLimit) {
      p.add('Critical low threshold must be below the lower limit.');
    }
    if (criticalHigh != null && criticalHigh! <= upperLimit) {
      p.add('Critical high threshold must be above the upper limit.');
    }
    if (approvedBy.trim().isEmpty) p.add('Approving clinician is required.');
    if (approvalDate == null) p.add('Approval date is required.');
    if (guidelineReference.trim().isEmpty) p.add('Guideline reference is required.');
    if (protocolVersion.trim().isEmpty) p.add('Protocol version is required.');
    if (repeatTestingInstructions.trim().isEmpty) {
      p.add('Repeat-testing instructions are required.');
    }
    return p;
  }

  bool get isApprovedAndValid => isActive && validate().isEmpty;

  Map<String, Object?> toMap() => {
        'id': id,
        'patient_id': patientId,
        'anticoagulant': anticoagulant,
        'target_inr': targetInr,
        'lower_limit': lowerLimit,
        'upper_limit': upperLimit,
        'critical_low': criticalLow,
        'critical_high': criticalHigh,
        'repeat_instructions': repeatTestingInstructions,
        'next_test_date': isoOrNull(nextTestDate),
        'guideline_ref': guidelineReference,
        'protocol_version': protocolVersion,
        'approved_by': approvedBy,
        'approval_date': isoOrNull(approvalDate),
        'effective_from': isoOrNull(effectiveFrom),
        'patient_instructions': patientInstructions,
        'is_active': isActive ? 1 : 0,
        'created_at': isoOrNull(createdAt ?? DateTime.now()),
      };

  factory InrPlan.fromMap(Map<String, Object?> m) => InrPlan(
        id: m['id'] as int?,
        patientId: m['patient_id'] as int,
        anticoagulant: (m['anticoagulant'] as String?) ?? '',
        targetInr: (m['target_inr'] as num).toDouble(),
        lowerLimit: (m['lower_limit'] as num).toDouble(),
        upperLimit: (m['upper_limit'] as num).toDouble(),
        criticalLow: (m['critical_low'] as num?)?.toDouble(),
        criticalHigh: (m['critical_high'] as num?)?.toDouble(),
        repeatTestingInstructions: (m['repeat_instructions'] as String?) ?? '',
        nextTestDate: parseOrNull(m['next_test_date']),
        guidelineReference: (m['guideline_ref'] as String?) ?? '',
        protocolVersion: (m['protocol_version'] as String?) ?? '',
        approvedBy: (m['approved_by'] as String?) ?? '',
        approvalDate: parseOrNull(m['approval_date']),
        effectiveFrom: parseOrNull(m['effective_from']) ?? DateTime.now(),
        patientInstructions: (m['patient_instructions'] as String?) ?? '',
        isActive: (m['is_active'] as int? ?? 1) == 1,
        createdAt: parseOrNull(m['created_at']),
      );
}

class InrResult {
  InrResult({
    this.id,
    required this.patientId,
    required this.value,
    required this.sampleDate,
    this.labName = '',
    required this.enteredByUserId,
    required this.enteredByRole,
    required this.enteredAt,
    this.attachmentPath,
    required this.classification,
    this.planId,
    this.planLower,
    this.planUpper,
    this.reviewStatus = ReviewStatus.pending,
    this.reviewedBy,
    this.reviewedAt,
    this.reviewNote = '',
  });

  final int? id;
  final int patientId;
  final double value;
  final DateTime sampleDate;
  final String labName;
  final int enteredByUserId;
  final UserRole enteredByRole;
  final DateTime enteredAt;
  final String? attachmentPath;
  final String classification; // InrClassification.name, frozen at submission
  final int? planId; // plan used for interpretation (snapshot)
  final double? planLower;
  final double? planUpper;
  final ReviewStatus reviewStatus;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final String reviewNote;

  Map<String, Object?> toMap() => {
        'id': id,
        'patient_id': patientId,
        'value': value,
        'sample_date': isoOrNull(sampleDate),
        'lab_name': labName,
        'entered_by_user_id': enteredByUserId,
        'entered_by_role': enteredByRole.name,
        'entered_at': isoOrNull(enteredAt),
        'attachment_path': attachmentPath,
        'classification': classification,
        'plan_id': planId,
        'plan_lower': planLower,
        'plan_upper': planUpper,
        'review_status': reviewStatus.name,
        'reviewed_by': reviewedBy,
        'reviewed_at': isoOrNull(reviewedAt),
        'review_note': reviewNote,
      };

  factory InrResult.fromMap(Map<String, Object?> m) => InrResult(
        id: m['id'] as int?,
        patientId: m['patient_id'] as int,
        value: (m['value'] as num).toDouble(),
        sampleDate: parseOrNull(m['sample_date'])!,
        labName: (m['lab_name'] as String?) ?? '',
        enteredByUserId: (m['entered_by_user_id'] as int?) ?? 0,
        enteredByRole: enumByName(
            UserRole.values, m['entered_by_role'] as String?, UserRole.patient),
        enteredAt: parseOrNull(m['entered_at']) ?? DateTime.now(),
        attachmentPath: m['attachment_path'] as String?,
        classification: (m['classification'] as String?) ?? 'noApprovedPlan',
        planId: m['plan_id'] as int?,
        planLower: (m['plan_lower'] as num?)?.toDouble(),
        planUpper: (m['plan_upper'] as num?)?.toDouble(),
        reviewStatus: enumByName(ReviewStatus.values,
            m['review_status'] as String?, ReviewStatus.pending),
        reviewedBy: m['reviewed_by'] as String?,
        reviewedAt: parseOrNull(m['reviewed_at']),
        reviewNote: (m['review_note'] as String?) ?? '',
      );
}

// ---------------------------------------------------------------------------
// Anticoagulant prescription (entered by clinician only)
// ---------------------------------------------------------------------------

class AnticoagPrescription {
  AnticoagPrescription({
    this.id,
    required this.patientId,
    required this.drug,
    required this.tabletStrength,
    required this.weeklyDoseMg,
    required this.effectiveFrom,
    this.nextInrDate,
    this.instructions = '',
    required this.prescribedBy,
    this.createdAt,
    this.isActive = true,
  });

  final int? id;
  final int patientId;
  final String drug;
  final String tabletStrength; // free text e.g. "5 mg tablet"
  /// Monday..Sunday doses in mg, exactly as prescribed by the clinician.
  final List<double> weeklyDoseMg;
  final DateTime effectiveFrom;
  final DateTime? nextInrDate;
  final String instructions;
  final String prescribedBy;
  final DateTime? createdAt;
  final bool isActive;

  double get weeklyTotal => weeklyDoseMg.fold(0.0, (a, b) => a + b);

  /// DateTime.weekday: Monday = 1 ... Sunday = 7
  double doseFor(DateTime day) => weeklyDoseMg[day.weekday - 1];

  Map<String, Object?> toMap() => {
        'id': id,
        'patient_id': patientId,
        'drug': drug,
        'tablet_strength': tabletStrength,
        'weekly_dose_json': jsonEncode(weeklyDoseMg),
        'effective_from': isoOrNull(effectiveFrom),
        'next_inr_date': isoOrNull(nextInrDate),
        'instructions': instructions,
        'prescribed_by': prescribedBy,
        'created_at': isoOrNull(createdAt ?? DateTime.now()),
        'is_active': isActive ? 1 : 0,
      };

  factory AnticoagPrescription.fromMap(Map<String, Object?> m) =>
      AnticoagPrescription(
        id: m['id'] as int?,
        patientId: m['patient_id'] as int,
        drug: m['drug'] as String,
        tabletStrength: (m['tablet_strength'] as String?) ?? '',
        weeklyDoseMg: (jsonDecode(m['weekly_dose_json'] as String) as List)
            .map((e) => (e as num).toDouble())
            .toList(),
        effectiveFrom: parseOrNull(m['effective_from'])!,
        nextInrDate: parseOrNull(m['next_inr_date']),
        instructions: (m['instructions'] as String?) ?? '',
        prescribedBy: (m['prescribed_by'] as String?) ?? '',
        createdAt: parseOrNull(m['created_at']),
        isActive: (m['is_active'] as int? ?? 1) == 1,
      );
}

class Medication {
  Medication({
    this.id,
    required this.patientId,
    required this.name,
    required this.dose,
    required this.frequency,
    this.timing = '',
    this.instructions = '',
    this.isAnticoagulant = false,
    this.isActive = true,
    required this.prescribedBy,
    this.reminderTimes = const [],
    this.updatedAt,
  });

  final int? id;
  final int patientId;
  final String name;
  final String dose;
  final String frequency;
  final String timing;
  final String instructions;
  final bool isAnticoagulant;
  final bool isActive;
  final String prescribedBy;
  final List<String> reminderTimes; // "HH:mm"
  final DateTime? updatedAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'patient_id': patientId,
        'name': name,
        'dose': dose,
        'frequency': frequency,
        'timing': timing,
        'instructions': instructions,
        'is_anticoagulant': isAnticoagulant ? 1 : 0,
        'is_active': isActive ? 1 : 0,
        'prescribed_by': prescribedBy,
        'reminder_times': reminderTimes.join(','),
        'updated_at': isoOrNull(updatedAt ?? DateTime.now()),
      };

  factory Medication.fromMap(Map<String, Object?> m) => Medication(
        id: m['id'] as int?,
        patientId: m['patient_id'] as int,
        name: m['name'] as String,
        dose: (m['dose'] as String?) ?? '',
        frequency: (m['frequency'] as String?) ?? '',
        timing: (m['timing'] as String?) ?? '',
        instructions: (m['instructions'] as String?) ?? '',
        isAnticoagulant: (m['is_anticoagulant'] as int? ?? 0) == 1,
        isActive: (m['is_active'] as int? ?? 1) == 1,
        prescribedBy: (m['prescribed_by'] as String?) ?? '',
        reminderTimes: ((m['reminder_times'] as String?) ?? '')
            .split(',')
            .where((s) => s.trim().isNotEmpty)
            .toList(),
        updatedAt: parseOrNull(m['updated_at']),
      );
}

class DoseLog {
  DoseLog({
    this.id,
    required this.patientId,
    required this.medicationId,
    required this.date,
    required this.taken,
    this.note = '',
    required this.recordedAt,
  });

  final int? id;
  final int patientId;
  final int medicationId;
  final DateTime date;
  final bool taken;
  final String note;
  final DateTime recordedAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'patient_id': patientId,
        'medication_id': medicationId,
        'date': isoOrNull(dateOnly(date)),
        'taken': taken ? 1 : 0,
        'note': note,
        'recorded_at': isoOrNull(recordedAt),
      };

  factory DoseLog.fromMap(Map<String, Object?> m) => DoseLog(
        id: m['id'] as int?,
        patientId: m['patient_id'] as int,
        medicationId: m['medication_id'] as int,
        date: parseOrNull(m['date'])!,
        taken: (m['taken'] as int? ?? 0) == 1,
        note: (m['note'] as String?) ?? '',
        recordedAt: parseOrNull(m['recorded_at']) ?? DateTime.now(),
      );
}

// ---------------------------------------------------------------------------
// Reports, symptoms, messages, appointments
// ---------------------------------------------------------------------------

enum ReportType {
  ecgImage,
  ecgPdf,
  echo,
  cbc,
  haemoglobin,
  platelets,
  creatinine,
  electrolytes,
  lft,
  inrReport,
  otherLab,
  otherDocument,
}

class MedicalReport {
  MedicalReport({
    this.id,
    required this.patientId,
    required this.type,
    required this.investigationDate,
    required this.uploadedAt,
    required this.filePath,
    required this.mimeType,
    this.notes = '',
    this.reviewStatus = ReviewStatus.pending,
    this.clinicianComment = '',
    this.reviewedBy,
    this.reviewedAt,
  });

  final int? id;
  final int patientId;
  final ReportType type;
  final DateTime investigationDate;
  final DateTime uploadedAt;
  final String filePath;
  final String mimeType;
  final String notes;
  final ReviewStatus reviewStatus;
  final String clinicianComment;
  final String? reviewedBy;
  final DateTime? reviewedAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'patient_id': patientId,
        'type': type.name,
        'investigation_date': isoOrNull(investigationDate),
        'uploaded_at': isoOrNull(uploadedAt),
        'file_path': filePath,
        'mime_type': mimeType,
        'notes': notes,
        'review_status': reviewStatus.name,
        'clinician_comment': clinicianComment,
        'reviewed_by': reviewedBy,
        'reviewed_at': isoOrNull(reviewedAt),
      };

  factory MedicalReport.fromMap(Map<String, Object?> m) => MedicalReport(
        id: m['id'] as int?,
        patientId: m['patient_id'] as int,
        type: enumByName(ReportType.values, m['type'] as String?,
            ReportType.otherDocument),
        investigationDate: parseOrNull(m['investigation_date'])!,
        uploadedAt: parseOrNull(m['uploaded_at'])!,
        filePath: m['file_path'] as String,
        mimeType: (m['mime_type'] as String?) ?? '',
        notes: (m['notes'] as String?) ?? '',
        reviewStatus: enumByName(ReviewStatus.values,
            m['review_status'] as String?, ReviewStatus.pending),
        clinicianComment: (m['clinician_comment'] as String?) ?? '',
        reviewedBy: m['reviewed_by'] as String?,
        reviewedAt: parseOrNull(m['reviewed_at']),
      );
}

class SymptomReportRecord {
  SymptomReportRecord({
    this.id,
    required this.patientId,
    required this.answersJson,
    required this.level,
    required this.triggeredRules,
    required this.rulesetVersion,
    this.freeText = '',
    this.freeTextLanguage = '',
    required this.submittedAt,
    this.reviewStatus = ReviewStatus.pending,
    this.clinicianNote = '',
    this.reviewedBy,
  });

  final int? id;
  final int patientId;
  final String answersJson;
  final String level; // SymptomLevel.name
  final List<String> triggeredRules;
  final String rulesetVersion;
  final String freeText; // preserved verbatim, never interpreted
  final String freeTextLanguage;
  final DateTime submittedAt;
  final ReviewStatus reviewStatus;
  final String clinicianNote;
  final String? reviewedBy;

  Map<String, Object?> toMap() => {
        'id': id,
        'patient_id': patientId,
        'answers_json': answersJson,
        'level': level,
        'triggered_rules': triggeredRules.join(','),
        'ruleset_version': rulesetVersion,
        'free_text': freeText,
        'free_text_language': freeTextLanguage,
        'submitted_at': isoOrNull(submittedAt),
        'review_status': reviewStatus.name,
        'clinician_note': clinicianNote,
        'reviewed_by': reviewedBy,
      };

  factory SymptomReportRecord.fromMap(Map<String, Object?> m) =>
      SymptomReportRecord(
        id: m['id'] as int?,
        patientId: m['patient_id'] as int,
        answersJson: (m['answers_json'] as String?) ?? '{}',
        level: (m['level'] as String?) ?? 'none',
        triggeredRules: ((m['triggered_rules'] as String?) ?? '')
            .split(',')
            .where((s) => s.isNotEmpty)
            .toList(),
        rulesetVersion: (m['ruleset_version'] as String?) ?? '',
        freeText: (m['free_text'] as String?) ?? '',
        freeTextLanguage: (m['free_text_language'] as String?) ?? '',
        submittedAt: parseOrNull(m['submitted_at']) ?? DateTime.now(),
        reviewStatus: enumByName(ReviewStatus.values,
            m['review_status'] as String?, ReviewStatus.pending),
        clinicianNote: (m['clinician_note'] as String?) ?? '',
        reviewedBy: m['reviewed_by'] as String?,
      );
}

class CareMessage {
  CareMessage({
    this.id,
    required this.patientId,
    required this.text,
    required this.language,
    required this.createdAt,
    this.reply = '',
    this.repliedBy,
    this.repliedAt,
  });

  final int? id;
  final int patientId;
  final String text; // original text, preserved exactly
  final AppLanguage language; // language the patient confirmed
  final DateTime createdAt;
  final String reply;
  final String? repliedBy;
  final DateTime? repliedAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'patient_id': patientId,
        'text': text,
        'language': language.code,
        'created_at': isoOrNull(createdAt),
        'reply': reply,
        'replied_by': repliedBy,
        'replied_at': isoOrNull(repliedAt),
      };

  factory CareMessage.fromMap(Map<String, Object?> m) => CareMessage(
        id: m['id'] as int?,
        patientId: m['patient_id'] as int,
        text: m['text'] as String,
        language: AppLanguage.fromCode(m['language'] as String?),
        createdAt: parseOrNull(m['created_at'])!,
        reply: (m['reply'] as String?) ?? '',
        repliedBy: m['replied_by'] as String?,
        repliedAt: parseOrNull(m['replied_at']),
      );
}

class Appointment {
  Appointment({
    this.id,
    required this.patientId,
    required this.dateTime,
    required this.place,
    required this.purpose,
    required this.createdBy,
  });

  final int? id;
  final int patientId;
  final DateTime dateTime;
  final String place;
  final String purpose;
  final String createdBy;

  Map<String, Object?> toMap() => {
        'id': id,
        'patient_id': patientId,
        'date_time': isoOrNull(dateTime),
        'place': place,
        'purpose': purpose,
        'created_by': createdBy,
      };

  factory Appointment.fromMap(Map<String, Object?> m) => Appointment(
        id: m['id'] as int?,
        patientId: m['patient_id'] as int,
        dateTime: parseOrNull(m['date_time'])!,
        place: (m['place'] as String?) ?? '',
        purpose: (m['purpose'] as String?) ?? '',
        createdBy: (m['created_by'] as String?) ?? '',
      );
}

class ClinicalNote {
  ClinicalNote({
    this.id,
    required this.patientId,
    required this.author,
    required this.text,
    required this.createdAt,
  });

  final int? id;
  final int patientId;
  final String author;
  final String text;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'patient_id': patientId,
        'author': author,
        'text': text,
        'created_at': isoOrNull(createdAt),
      };

  factory ClinicalNote.fromMap(Map<String, Object?> m) => ClinicalNote(
        id: m['id'] as int?,
        patientId: m['patient_id'] as int,
        author: (m['author'] as String?) ?? '',
        text: (m['text'] as String?) ?? '',
        createdAt: parseOrNull(m['created_at'])!,
      );
}

// ---------------------------------------------------------------------------
// Privacy (DPDP) records
// ---------------------------------------------------------------------------

/// Purpose-specific consents. Each one can be withdrawn independently.
enum ConsentPurpose {
  coreCare, // storing health data for follow-up (required to use the app)
  reminders, // local notifications
  caregiverAccess, // allow named caregiver to view/enter data
  deidentifiedQuality, // de-identified data for service quality audit
}

class ConsentRecord {
  ConsentRecord({
    this.id,
    required this.patientId,
    required this.purpose,
    required this.granted,
    required this.noticeVersion,
    required this.timestamp,
  });

  final int? id;
  final int patientId;
  final ConsentPurpose purpose;
  final bool granted;
  final String noticeVersion;
  final DateTime timestamp;

  Map<String, Object?> toMap() => {
        'id': id,
        'patient_id': patientId,
        'purpose': purpose.name,
        'granted': granted ? 1 : 0,
        'notice_version': noticeVersion,
        'timestamp': isoOrNull(timestamp),
      };

  factory ConsentRecord.fromMap(Map<String, Object?> m) => ConsentRecord(
        id: m['id'] as int?,
        patientId: m['patient_id'] as int,
        purpose: enumByName(ConsentPurpose.values, m['purpose'] as String?,
            ConsentPurpose.coreCare),
        granted: (m['granted'] as int? ?? 0) == 1,
        noticeVersion: (m['notice_version'] as String?) ?? '',
        timestamp: parseOrNull(m['timestamp'])!,
      );
}

enum PrivacyRequestType { access, correction, erasure, grievance, nomination }

enum PrivacyRequestStatus { open, inProgress, completed, declined }

class PrivacyRequest {
  PrivacyRequest({
    this.id,
    required this.patientId,
    required this.type,
    required this.details,
    this.status = PrivacyRequestStatus.open,
    required this.createdAt,
    this.resolution = '',
    this.resolvedAt,
  });

  final int? id;
  final int patientId;
  final PrivacyRequestType type;
  final String details;
  final PrivacyRequestStatus status;
  final DateTime createdAt;
  final String resolution;
  final DateTime? resolvedAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'patient_id': patientId,
        'type': type.name,
        'details': details,
        'status': status.name,
        'created_at': isoOrNull(createdAt),
        'resolution': resolution,
        'resolved_at': isoOrNull(resolvedAt),
      };

  factory PrivacyRequest.fromMap(Map<String, Object?> m) => PrivacyRequest(
        id: m['id'] as int?,
        patientId: m['patient_id'] as int,
        type: enumByName(PrivacyRequestType.values, m['type'] as String?,
            PrivacyRequestType.access),
        details: (m['details'] as String?) ?? '',
        status: enumByName(PrivacyRequestStatus.values, m['status'] as String?,
            PrivacyRequestStatus.open),
        createdAt: parseOrNull(m['created_at'])!,
        resolution: (m['resolution'] as String?) ?? '',
        resolvedAt: parseOrNull(m['resolved_at']),
      );
}

class SecurityIncident {
  SecurityIncident({
    this.id,
    required this.reportedBy,
    required this.detectedAt,
    required this.description,
    required this.severity,
    this.actionsTaken = '',
    this.status = 'open',
  });

  final int? id;
  final String reportedBy;
  final DateTime detectedAt;
  final String description;
  final String severity; // low | medium | high
  final String actionsTaken;
  final String status;

  Map<String, Object?> toMap() => {
        'id': id,
        'reported_by': reportedBy,
        'detected_at': isoOrNull(detectedAt),
        'description': description,
        'severity': severity,
        'actions_taken': actionsTaken,
        'status': status,
      };

  factory SecurityIncident.fromMap(Map<String, Object?> m) => SecurityIncident(
        id: m['id'] as int?,
        reportedBy: (m['reported_by'] as String?) ?? '',
        detectedAt: parseOrNull(m['detected_at'])!,
        description: (m['description'] as String?) ?? '',
        severity: (m['severity'] as String?) ?? 'low',
        actionsTaken: (m['actions_taken'] as String?) ?? '',
        status: (m['status'] as String?) ?? 'open',
      );
}

class AuditEntry {
  AuditEntry({
    this.id,
    required this.timestamp,
    required this.actorUserId,
    required this.actorRole,
    required this.action,
    required this.entity,
    this.entityId,
    this.patientId,
    this.details = '',
    required this.prevHash,
    required this.hash,
  });

  final int? id;
  final DateTime timestamp;
  final int actorUserId;
  final String actorRole;
  final String action;
  final String entity;
  final int? entityId;
  final int? patientId;
  final String details;
  final String prevHash;
  final String hash;

  Map<String, Object?> toMap() => {
        'id': id,
        'timestamp': isoOrNull(timestamp),
        'actor_user_id': actorUserId,
        'actor_role': actorRole,
        'action': action,
        'entity': entity,
        'entity_id': entityId,
        'patient_id': patientId,
        'details': details,
        'prev_hash': prevHash,
        'hash': hash,
      };

  factory AuditEntry.fromMap(Map<String, Object?> m) => AuditEntry(
        id: m['id'] as int?,
        timestamp: parseOrNull(m['timestamp'])!,
        actorUserId: (m['actor_user_id'] as int?) ?? 0,
        actorRole: (m['actor_role'] as String?) ?? '',
        action: (m['action'] as String?) ?? '',
        entity: (m['entity'] as String?) ?? '',
        entityId: m['entity_id'] as int?,
        patientId: m['patient_id'] as int?,
        details: (m['details'] as String?) ?? '',
        prevHash: (m['prev_hash'] as String?) ?? '',
        hash: (m['hash'] as String?) ?? '',
      );
}

/// Institution-specific note attached to a reference procedure category.
class ProtocolNote {
  ProtocolNote({
    this.id,
    required this.category,
    required this.note,
    required this.version,
    required this.editedBy,
    required this.editedAt,
  });

  final int? id;
  final String category;
  final String note;
  final String version;
  final String editedBy;
  final DateTime editedAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'category': category,
        'note': note,
        'version': version,
        'edited_by': editedBy,
        'edited_at': isoOrNull(editedAt),
      };

  factory ProtocolNote.fromMap(Map<String, Object?> m) => ProtocolNote(
        id: m['id'] as int?,
        category: m['category'] as String,
        note: (m['note'] as String?) ?? '',
        version: (m['version'] as String?) ?? '',
        editedBy: (m['edited_by'] as String?) ?? '',
        editedAt: parseOrNull(m['edited_at'])!,
      );
}
