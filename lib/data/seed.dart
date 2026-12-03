// Synthetic demonstration data. ALL people, numbers and plans below are
// fictitious. INR plan values are DEMO placeholders labelled as such; they are
// not clinical recommendations and must never be copied into a real plan.

import '../domain/models.dart';
import '../domain/symptom_engine.dart';
import 'repository.dart';

const String kDemoClinicianId = 'DEMO-DR1';
const String kDemoClinicianPin = '7391';
const String kDemoPatientPin = '4826';
const String kDemoCaregiverMobile = '9100000002';
const String kDemoCaregiverPin = '5173';
const String kDemoPlanRef =
    'SYNTHETIC DEMO VALUES - not a clinical protocol. Replace with the '
    'guideline/institutional reference.';

class DemoPatientSpec {
  const DemoPatientSpec(this.mobile, this.label);
  final String mobile;
  final String label;
}

const List<DemoPatientSpec> kDemoPatients = [
  DemoPatientSpec('9000000001', 'Mechanical aortic valve (Garhwali)'),
  DemoPatientSpec('9000000002', 'Mechanical mitral valve, critical INR (Kumaoni)'),
  DemoPatientSpec('9000000003', 'Biological aortic valve, no OAC (Hindi)'),
  DemoPatientSpec('9000000004', 'Mitral repair, INR plan missing (Hindi)'),
  DemoPatientSpec('9000000005', 'CABG, no OAC (Hindi)'),
  DemoPatientSpec('9000000006', 'Mechanical AVR + CABG, low INR (English)'),
  DemoPatientSpec('9000000007', 'Bioprosthetic mitral + AF on warfarin, overdue (Kumaoni)'),
  DemoPatientSpec('9000000008', 'Aortic surgery, no anticoagulation (English)'),
];

Future<bool> isDatabaseEmpty(Repository repo) async {
  final rows = await repo.db.rawQuery('SELECT COUNT(*) AS n FROM users');
  return ((rows.first['n'] as num?)?.toInt() ?? 0) == 0;
}

Future<void> seedDemoData(Repository repo) async {
  if (!await isDatabaseEmpty(repo)) return;
  final now = repo.now();
  DateTime daysAgo(int d) => dateOnly(now).subtract(Duration(days: d));
  DateTime daysAhead(int d) => dateOnly(now).add(Duration(days: d));

  await repo.createClinician(null,
      loginId: kDemoClinicianId,
      name: 'Dr Demo Clinician (synthetic)',
      pin: kDemoClinicianPin);
  final login = await repo.login(UserRole.clinician, kDemoClinicianId, kDemoClinicianPin);
  final dr = login.session!;

  const allConsents = {
    ConsentPurpose.coreCare: true,
    ConsentPurpose.reminders: true,
    ConsentPurpose.caregiverAccess: false,
    ConsentPurpose.deidentifiedQuality: false,
  };

  Future<int> reg(Patient p, SurgicalProfile prof,
      {Map<ConsentPurpose, bool> consents = allConsents}) {
    return repo.registerPatient(dr,
        patient: p, profile: prof, patientPin: kDemoPatientPin, consents: consents);
  }

  Patient mk(String name, int age, String sex, String mobile, String district,
          String pin, AppLanguage lang, {bool caregiver = false}) =>
      Patient(
        name: name,
        dateOfBirth: DateTime(now.year - age, 3, 15),
        sex: sex,
        mobile: mobile,
        district: district,
        pinCode: pin,
        language: lang,
        emergencyContactName: 'Family member (synthetic)',
        emergencyContactPhone: '98${mobile.substring(2)}',
        caregiverName: caregiver ? 'Caregiver (synthetic)' : '',
        caregiverPhone: caregiver ? kDemoCaregiverMobile : '',
        hospitalRef: 'DEMO-${mobile.substring(6)}',
        isSynthetic: true,
      );

  InrPlan plan(int pid, double target, double lo, double hi,
          {double? critLow, double? critHigh, DateTime? next, String drug = 'Warfarin'}) =>
      InrPlan(
        patientId: pid,
        anticoagulant: drug,
        targetInr: target,
        lowerLimit: lo,
        upperLimit: hi,
        criticalLow: critLow,
        criticalHigh: critHigh,
        repeatTestingInstructions: 'DEMO: repeat INR on the date shown by the clinic.',
        nextTestDate: next,
        guidelineReference: kDemoPlanRef,
        protocolVersion: 'DEMO-0',
        approvedBy: 'Dr Demo Clinician (synthetic)',
        approvalDate: daysAgo(40),
        effectiveFrom: daysAgo(40),
        patientInstructions: '',
      );

  Future<void> inrSeries(int pid, List<(int, double)> verified,
      {(int, double)? pendingLatest}) async {
    for (final (d, v) in verified) {
      await repo.submitInr(dr, pid,
          rawValue: v.toString(),
          sampleDate: daysAgo(d),
          labName: 'Demo Lab',
          confirmed: true);
    }
    if (pendingLatest != null) {
      final u = await repo.db.query('users',
          where: 'patient_id = ? AND role = ?', whereArgs: [pid, 'patient']);
      final ps = Session(AppUser.fromMap(u.first));
      await repo.submitInr(ps, pid,
          rawValue: pendingLatest.$2.toString(),
          sampleDate: daysAgo(pendingLatest.$1),
          labName: 'Local lab (demo)',
          confirmed: true);
    }
  }

  Future<void> warfarinRx(int pid, List<double> week, DateTime? next) async {
    await repo.savePrescription(
        dr,
        AnticoagPrescription(
          patientId: pid,
          drug: 'Warfarin',
          tabletStrength: '5 mg tablet (demo)',
          weeklyDoseMg: week,
          effectiveFrom: daysAgo(14),
          nextInrDate: next,
          instructions: 'DEMO prescription. Take at the same time each evening.',
          prescribedBy: 'Dr Demo Clinician (synthetic)',
        ));
    await repo.saveMedication(
        dr,
        Medication(
          patientId: pid,
          name: 'Warfarin',
          dose: 'As per INR card',
          frequency: 'Once daily',
          timing: 'Evening',
          isAnticoagulant: true,
          prescribedBy: 'Dr Demo Clinician (synthetic)',
          reminderTimes: const ['18:00'],
        ));
  }

  Future<void> med(int pid, String name, String dose, String freq, String timing,
      List<String> times) async {
    await repo.saveMedication(
        dr,
        Medication(
          patientId: pid,
          name: name,
          dose: dose,
          frequency: freq,
          timing: timing,
          prescribedBy: 'Dr Demo Clinician (synthetic)',
          reminderTimes: times,
        ));
  }

  // 1. Mechanical aortic valve
  final p1 = await reg(
      mk('Ramesh Singh Negi', 58, 'male', '9000000001', 'Pauri Garhwal', '246001',
          AppLanguage.gbm),
      SurgicalProfile(
        patientId: 0,
        surgeryDate: daysAgo(45),
        dischargeDate: daysAgo(38),
        primaryDiagnosis: 'Severe aortic stenosis (bicuspid)',
        procedure: ProcedureType.mechanicalValveReplacement,
        valvePosition: ValvePosition.aortic,
        prosthesisKind: ProsthesisKind.mechanical,
        prosthesisModel: 'Bileaflet mechanical (demo)',
        afStatus: AfStatus.none,
        anticoagulationDecision: AnticoagulationDecision.indicated,
        treatingClinician: 'Dr Demo Clinician (synthetic)',
      ));
  await repo.savePlan(dr, plan(p1, 2.5, 2.0, 3.0, critHigh: 5.0, next: daysAhead(5)));
  await warfarinRx(p1, [5, 5, 2.5, 5, 5, 2.5, 5], daysAhead(5));
  await med(p1, 'Metoprolol', '25 mg', 'Twice daily', 'Morning and night',
      ['08:00', '20:00']);
  await inrSeries(p1, [(35, 1.6), (28, 2.1), (21, 2.6), (14, 2.4), (7, 2.8)],
      pendingLatest: (1, 3.4));
  final p1User = await repo.db.query('users', where: 'patient_id = ?', whereArgs: [p1]);
  final p1s = Session(AppUser.fromMap(p1User.first));
  await repo.submitSymptoms(p1s, p1, {
    SymptomId.fever: const SymptomAnswer(present: true),
  });

  // 2. Mechanical mitral valve, with caregiver
  final p2 = await reg(
      mk('Kamla Devi Bisht', 62, 'female', '9000000002', 'Almora', '263601',
          AppLanguage.kfy,
          caregiver: true),
      SurgicalProfile(
        patientId: 0,
        surgeryDate: daysAgo(70),
        dischargeDate: daysAgo(60),
        primaryDiagnosis: 'Rheumatic mitral stenosis',
        procedure: ProcedureType.mechanicalValveReplacement,
        valvePosition: ValvePosition.mitral,
        prosthesisKind: ProsthesisKind.mechanical,
        prosthesisModel: 'Bileaflet mechanical (demo)',
        afStatus: AfStatus.permanent,
        additionalRiskFactors: 'Atrial fibrillation; left atrial enlargement',
        anticoagulationDecision: AnticoagulationDecision.indicated,
        treatingClinician: 'Dr Demo Clinician (synthetic)',
      ),
      consents: const {
        ConsentPurpose.coreCare: true,
        ConsentPurpose.reminders: true,
        ConsentPurpose.caregiverAccess: true,
        ConsentPurpose.deidentifiedQuality: false,
      });
  await repo.createCaregiverAccount(dr, p2,
      name: 'Caregiver (synthetic)', mobile: kDemoCaregiverMobile, pin: kDemoCaregiverPin);
  await repo.savePlan(
      dr, plan(p2, 3.0, 2.5, 3.5, critLow: 1.5, critHigh: 5.0, next: daysAhead(2)));
  await warfarinRx(p2, [5, 5, 5, 5, 5, 5, 5], daysAhead(2));
  await med(p2, 'Digoxin', '0.25 mg', 'Once daily', 'Morning', ['08:00']);
  await med(p2, 'Furosemide', '20 mg', 'Once daily', 'Morning', ['08:00']);
  await inrSeries(p2, [(50, 2.2), (40, 2.9), (30, 3.2), (20, 3.6), (10, 3.1)],
      pendingLatest: (0, 5.6));
  final p2User = await repo.db.query('users',
      where: 'patient_id = ? AND role = ?', whereArgs: [p2, 'patient']);
  await repo.sendMessage(Session(AppUser.fromMap(p2User.first)), p2,
      'मेरी नाक बै ब्याव कै खून ऐगो छि, अब बंद छ। के करूँ?', AppLanguage.kfy);

  // 3. Biological aortic valve - no anticoagulation (aspirin)
  final p3 = await reg(
      mk('Suresh Rawat', 71, 'male', '9000000003', 'Dehradun', '248001', AppLanguage.hi),
      SurgicalProfile(
        patientId: 0,
        surgeryDate: daysAgo(30),
        dischargeDate: daysAgo(24),
        primaryDiagnosis: 'Severe aortic stenosis',
        procedure: ProcedureType.biologicalValveReplacement,
        valvePosition: ValvePosition.aortic,
        prosthesisKind: ProsthesisKind.biological,
        prosthesisModel: 'Bovine pericardial (demo)',
        afStatus: AfStatus.none,
        anticoagulationDecision: AnticoagulationDecision.notIndicated,
        treatingClinician: 'Dr Demo Clinician (synthetic)',
      ));
  await med(p3, 'Aspirin', '75 mg', 'Once daily', 'After lunch', ['13:30']);
  await med(p3, 'Atorvastatin', '40 mg', 'Once daily', 'Night', ['21:00']);

  // 4. Mitral repair - anticoagulation indicated, but NO plan yet (demo alert)
  await reg(
      mk('Pushpa Joshi', 49, 'female', '9000000004', 'Nainital', '263001', AppLanguage.hi),
      SurgicalProfile(
        patientId: 0,
        surgeryDate: daysAgo(12),
        dischargeDate: daysAgo(5),
        primaryDiagnosis: 'Degenerative mitral regurgitation',
        procedure: ProcedureType.mitralValveRepair,
        valvePosition: ValvePosition.mitral,
        prosthesisKind: ProsthesisKind.repairRing,
        prosthesisModel: 'Annuloplasty ring (demo)',
        anticoagulationDecision: AnticoagulationDecision.indicated,
        treatingClinician: 'Dr Demo Clinician (synthetic)',
      ));

  // 5. CABG
  final p5 = await reg(
      mk('Mohan Lal Sharma', 64, 'male', '9000000005', 'Haridwar', '249401', AppLanguage.hi),
      SurgicalProfile(
        patientId: 0,
        surgeryDate: daysAgo(20),
        dischargeDate: daysAgo(14),
        primaryDiagnosis: 'Triple vessel coronary artery disease',
        procedure: ProcedureType.cabg,
        anticoagulationDecision: AnticoagulationDecision.notIndicated,
        treatingClinician: 'Dr Demo Clinician (synthetic)',
      ));
  await med(p5, 'Aspirin', '75 mg', 'Once daily', 'After lunch', ['13:30']);
  await med(p5, 'Atorvastatin', '80 mg', 'Once daily', 'Night', ['21:00']);
  await repo.saveAppointment(
      dr,
      Appointment(
          patientId: p5,
          dateTime: daysAhead(6).add(const Duration(hours: 10)),
          place: 'CTVS OPD (demo)',
          purpose: 'Wound check and review',
          createdBy: dr.actorName));

  // 6. Combined: mechanical AVR + CABG, below range
  final p6 = await reg(
      mk('Deepa Rana', 55, 'female', '9000000006', 'Tehri Garhwal', '249001',
          AppLanguage.en),
      SurgicalProfile(
        patientId: 0,
        surgeryDate: daysAgo(25),
        dischargeDate: daysAgo(17),
        primaryDiagnosis: 'Aortic stenosis with coronary artery disease',
        procedure: ProcedureType.combinedValveCabg,
        valvePosition: ValvePosition.aortic,
        prosthesisKind: ProsthesisKind.mechanical,
        prosthesisModel: 'Bileaflet mechanical (demo)',
        anticoagulationDecision: AnticoagulationDecision.indicated,
        treatingClinician: 'Dr Demo Clinician (synthetic)',
      ));
  await repo.savePlan(dr, plan(p6, 2.5, 2.0, 3.0, critHigh: 5.0, next: daysAhead(3)));
  await warfarinRx(p6, [5, 5, 5, 5, 5, 5, 5], daysAhead(3));
  await med(p6, 'Aspirin', '75 mg', 'Once daily', 'After lunch', ['13:30']);
  await inrSeries(p6, [(14, 1.9), (7, 2.2)], pendingLatest: (2, 1.7));
  await repo.saveAppointment(
      dr,
      Appointment(
          patientId: p6,
          dateTime: daysAhead(10).add(const Duration(hours: 9, minutes: 30)),
          place: 'Cardiac surgery OPD (demo)',
          purpose: '30-day review',
          createdBy: dr.actorName));

  // 7. Bioprosthetic mitral + AF on warfarin, INR test overdue
  final p7 = await reg(
      mk('Harish Chandra Pant', 67, 'male', '9000000007', 'Pithoragarh', '262501',
          AppLanguage.kfy),
      SurgicalProfile(
        patientId: 0,
        surgeryDate: daysAgo(80),
        dischargeDate: daysAgo(72),
        primaryDiagnosis: 'Mitral regurgitation with atrial fibrillation',
        procedure: ProcedureType.biologicalValveReplacement,
        valvePosition: ValvePosition.mitral,
        prosthesisKind: ProsthesisKind.biological,
        afStatus: AfStatus.persistent,
        otherAnticoagIndication: 'Atrial fibrillation',
        anticoagulationDecision: AnticoagulationDecision.indicated,
        treatingClinician: 'Dr Demo Clinician (synthetic)',
      ));
  await repo.savePlan(dr, plan(p7, 2.5, 2.0, 3.0, critHigh: 5.0, next: daysAgo(4)));
  await warfarinRx(p7, [2.5, 5, 2.5, 5, 2.5, 5, 2.5], daysAgo(4));
  await inrSeries(p7, [(40, 2.3), (25, 2.7), (12, 2.4)]);

  // 8. Aortic surgery without valve - no anticoagulation
  await reg(
      mk('Anil Kumar', 46, 'male', '9000000008', 'Rishikesh', '249201', AppLanguage.en),
      SurgicalProfile(
        patientId: 0,
        surgeryDate: daysAgo(18),
        dischargeDate: daysAgo(10),
        primaryDiagnosis: 'Ascending aortic aneurysm',
        procedure: ProcedureType.aorticSurgery,
        procedureDetails: 'Supracoronary tube graft (valve-sparing)',
        anticoagulationDecision: AnticoagulationDecision.notIndicated,
        treatingClinician: 'Dr Demo Clinician (synthetic)',
      ));

  await repo.logout(dr);
}
