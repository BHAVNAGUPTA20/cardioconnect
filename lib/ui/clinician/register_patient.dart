import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../domain/models.dart';
import '../common/widgets.dart';

/// Shared form for the surgical profile (registration and later edits).
class _ProfileForm {
  DateTime surgeryDate = DateTime.now().subtract(const Duration(days: 7));
  DateTime? dischargeDate;
  final diagnosis = TextEditingController();
  ProcedureType procedure = ProcedureType.cabg;
  final details = TextEditingController();
  ValvePosition valve = ValvePosition.notApplicable;
  ProsthesisKind kind = ProsthesisKind.none;
  final model = TextEditingController();
  final risks = TextEditingController();
  AfStatus af = AfStatus.none;
  bool previousTe = false;
  final otherIndication = TextEditingController();
  AnticoagulationDecision decision = AnticoagulationDecision.undecided;
  final clinician = TextEditingController();

  void loadFrom(SurgicalProfile p) {
    surgeryDate = p.surgeryDate;
    dischargeDate = p.dischargeDate;
    diagnosis.text = p.primaryDiagnosis;
    procedure = p.procedure;
    details.text = p.procedureDetails;
    valve = p.valvePosition;
    kind = p.prosthesisKind;
    model.text = p.prosthesisModel;
    risks.text = p.additionalRiskFactors;
    af = p.afStatus;
    previousTe = p.previousThromboembolism;
    otherIndication.text = p.otherAnticoagIndication;
    decision = p.anticoagulationDecision;
    clinician.text = p.treatingClinician;
  }

  SurgicalProfile build(int patientId) => SurgicalProfile(
        patientId: patientId,
        surgeryDate: surgeryDate,
        dischargeDate: dischargeDate,
        primaryDiagnosis: diagnosis.text.trim(),
        procedure: procedure,
        procedureDetails: details.text.trim(),
        valvePosition: valve,
        prosthesisKind: kind,
        prosthesisModel: model.text.trim(),
        additionalRiskFactors: risks.text.trim(),
        afStatus: af,
        previousThromboembolism: previousTe,
        otherAnticoagIndication: otherIndication.text.trim(),
        anticoagulationDecision: decision,
        treatingClinician: clinician.text.trim(),
      );

  List<Widget> fields(BuildContext context, void Function(VoidCallback) set) => [
        DropdownButtonFormField<ProcedureType>(
          value: procedure,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Procedure category'),
          items: ProcedureType.values
              .map((p) =>
                  DropdownMenuItem(value: p, child: Text('${p.letter}. ${p.englishLabel}')))
              .toList(),
          onChanged: (v) => set(() => procedure = v ?? procedure),
        ),
        const SizedBox(height: 10),
        TextField(
            controller: details,
            decoration: const InputDecoration(labelText: 'Procedure details (optional)')),
        const SizedBox(height: 10),
        TextField(
            controller: diagnosis, decoration: const InputDecoration(labelText: 'Primary diagnosis')),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () async {
              final d = await pickDate(context, initial: surgeryDate, last: DateTime.now());
              if (d != null) set(() => surgeryDate = d);
            },
            child: Text('Surgery: ${fmtDate(surgeryDate)}'),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () async {
              final d = await pickDate(context,
                  initial: dischargeDate ?? DateTime.now(), first: surgeryDate, last: DateTime.now());
              if (d != null) set(() => dischargeDate = d);
            },
            child: Text('Discharge: ${fmtDate(dischargeDate)}'),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<ValvePosition>(
              value: valve,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Valve position'),
              items: ValvePosition.values
                  .map((v) => DropdownMenuItem(value: v, child: Text(v.name)))
                  .toList(),
              onChanged: (v) => set(() => valve = v ?? valve),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonFormField<ProsthesisKind>(
              value: kind,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Prosthesis'),
              items: ProsthesisKind.values
                  .map((v) => DropdownMenuItem(value: v, child: Text(v.name)))
                  .toList(),
              onChanged: (v) => set(() => kind = v ?? kind),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        TextField(
            controller: model,
            decoration: const InputDecoration(labelText: 'Prosthesis manufacturer/model (if known)')),
        const SizedBox(height: 10),
        DropdownButtonFormField<AfStatus>(
          value: af,
          decoration: const InputDecoration(labelText: 'Atrial fibrillation'),
          items: AfStatus.values.map((v) => DropdownMenuItem(value: v, child: Text(v.name))).toList(),
          onChanged: (v) => set(() => af = v ?? af),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: previousTe,
          onChanged: (v) => set(() => previousTe = v),
          title: const Text('Previous thromboembolism'),
        ),
        TextField(
            controller: risks,
            decoration:
                const InputDecoration(labelText: 'Additional thromboembolic risk factors')),
        const SizedBox(height: 10),
        TextField(
            controller: otherIndication,
            decoration: const InputDecoration(labelText: 'Other anticoagulation indications')),
        const SizedBox(height: 10),
        DropdownButtonFormField<AnticoagulationDecision>(
          value: decision,
          decoration: const InputDecoration(
              labelText: 'Anticoagulation decision (clinician)',
              helperText: 'Never inferred automatically from the procedure.'),
          items: AnticoagulationDecision.values
              .map((v) => DropdownMenuItem(value: v, child: Text(v.name)))
              .toList(),
          onChanged: (v) => set(() => decision = v ?? decision),
        ),
        const SizedBox(height: 10),
        TextField(
            controller: clinician, decoration: const InputDecoration(labelText: 'Treating clinician')),
      ];
}

class SurgicalProfileEditor extends StatefulWidget {
  const SurgicalProfileEditor({super.key, required this.patientId, this.existing});
  final int patientId;
  final SurgicalProfile? existing;
  @override
  State<SurgicalProfileEditor> createState() => _SurgicalProfileEditorState();
}

class _SurgicalProfileEditorState extends State<SurgicalProfileEditor> {
  final form = _ProfileForm();

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) form.loadFrom(widget.existing!);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Surgical profile')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        ...form.fields(context, setState),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () async {
            try {
              await s.repo.updateProfile(s.session!, form.build(widget.patientId));
              if (context.mounted) Navigator.pop(context, true);
            } on AccessDenied catch (e) {
              if (context.mounted) showSnack(context, e.reason, error: true);
            }
          },
          child: const Text('Save profile'),
        ),
      ]),
    );
  }
}

class RegisterPatientScreen extends StatefulWidget {
  const RegisterPatientScreen({super.key});
  @override
  State<RegisterPatientScreen> createState() => _RegisterPatientScreenState();
}

class _RegisterPatientScreenState extends State<RegisterPatientScreen> {
  final name = TextEditingController();
  final mobile = TextEditingController();
  final district = TextEditingController();
  final pinCode = TextEditingController();
  final emName = TextEditingController();
  final emPhone = TextEditingController();
  final cgName = TextEditingController();
  final cgPhone = TextEditingController();
  final hospRef = TextEditingController();
  final appPin = TextEditingController();
  DateTime dob = DateTime(1965, 1, 1);
  String sex = 'female';
  AppLanguage lang = AppLanguage.hi;
  final form = _ProfileForm();
  final consents = <ConsentPurpose, bool>{
    ConsentPurpose.coreCare: false,
    ConsentPurpose.reminders: false,
    ConsentPurpose.caregiverAccess: false,
    ConsentPurpose.deidentifiedQuality: false,
  };
  bool busy = false;

  @override
  void initState() {
    super.initState();
    form.clinician.text = AppScope.read(context).session!.actorName;
  }

  Future<void> _save() async {
    final s = AppScope.read(context);
    setState(() => busy = true);
    try {
      final id = await s.repo.registerPatient(
        s.session!,
        patient: Patient(
          name: name.text.trim(),
          dateOfBirth: dob,
          sex: sex,
          mobile: mobile.text.trim(),
          district: district.text.trim(),
          pinCode: pinCode.text.trim(),
          language: lang,
          emergencyContactName: emName.text.trim(),
          emergencyContactPhone: emPhone.text.trim(),
          caregiverName: cgName.text.trim(),
          caregiverPhone: cgPhone.text.trim(),
          hospitalRef: hospRef.text.trim(),
        ),
        profile: form.build(0),
        patientPin: appPin.text,
        consents: consents,
      );
      if (mounted) Navigator.pop(context, id);
    } on ValidationFailed catch (e) {
      if (mounted) showSnack(context, e.problems.join('\n'), error: true);
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _tf(TextEditingController c, String label,
          {TextInputType? kb, int? maxLength, bool obscure = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType: kb,
          maxLength: maxLength,
          obscureText: obscure,
          decoration: InputDecoration(labelText: label),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Register patient')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Collect only what is needed. Do not record Aadhaar or location.',
            style: TextStyle(color: CC.muted)),
        const SizedBox(height: 10),
        SectionCard(
          title: 'Patient details',
          child: Column(children: [
            _tf(name, 'Full name'),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                  onPressed: () async {
                    final d = await pickDate(context,
                        initial: dob, first: DateTime(1920), last: DateTime.now());
                    if (d != null) setState(() => dob = d);
                  },
                  child: Text('DOB: ${fmtDate(dob)}'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: sex,
                  decoration: const InputDecoration(labelText: 'Sex'),
                  items: const [
                    DropdownMenuItem(value: 'female', child: Text('Female')),
                    DropdownMenuItem(value: 'male', child: Text('Male')),
                    DropdownMenuItem(value: 'other', child: Text('Other')),
                  ],
                  onChanged: (v) => setState(() => sex = v ?? sex),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            _tf(mobile, 'Mobile (10 digits) - used as login', kb: TextInputType.phone, maxLength: 10),
            Row(children: [
              Expanded(child: _tf(district, 'District')),
              const SizedBox(width: 8),
              Expanded(
                  child: _tf(pinCode, 'PIN code', kb: TextInputType.number, maxLength: 6)),
            ]),
            DropdownButtonFormField<AppLanguage>(
              value: lang,
              decoration: const InputDecoration(labelText: 'Preferred language'),
              items: AppLanguage.values
                  .map((l) => DropdownMenuItem(value: l, child: Text('${l.nativeName} (${l.englishName})')))
                  .toList(),
              onChanged: (v) => setState(() => lang = v ?? lang),
            ),
            const SizedBox(height: 10),
            _tf(hospRef, 'Hospital registration number'),
            _tf(emName, 'Emergency contact name'),
            _tf(emPhone, 'Emergency contact phone', kb: TextInputType.phone),
            _tf(cgName, 'Caregiver name (only if patient authorises)'),
            _tf(cgPhone, 'Caregiver mobile', kb: TextInputType.phone),
            _tf(appPin, 'Patient app PIN (4-6 digits; give to patient privately)',
                kb: TextInputType.number, maxLength: 6, obscure: true),
          ]),
        ),
        SectionCard(
          title: 'Surgical profile',
          child: Column(children: form.fields(context, setState)),
        ),
        SectionCard(
          title: 'Consent (read the privacy notice to the patient in their language)',
          child: Column(
            children: ConsentPurpose.values
                .map((p) => CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: consents[p],
                      onChanged: (v) => setState(() => consents[p] = v ?? false),
                      title: Text(I18nEn.title(p)),
                      subtitle: Text(I18nEn.body(p)),
                    ))
                .toList(),
          ),
        ),
        FilledButton(onPressed: busy ? null : _save, child: const Text('Register')),
      ]),
    );
  }
}

/// English consent texts for the clinician registration form.
class I18nEn {
  static String title(ConsentPurpose p) => switch (p) {
        ConsentPurpose.coreCare => 'Follow-up care (required)',
        ConsentPurpose.reminders => 'Reminders on the phone',
        ConsentPurpose.caregiverAccess => 'Caregiver access',
        ConsentPurpose.deidentifiedQuality => 'De-identified quality audit',
      };
  static String body(ConsentPurpose p) => switch (p) {
        ConsentPurpose.coreCare =>
          'Store INR results, symptoms, reports and medicines for follow-up by the treating team.',
        ConsentPurpose.reminders => 'Local reminders for medicines, INR tests and visits.',
        ConsentPurpose.caregiverAccess =>
          'Named caregiver may view information and enter results.',
        ConsentPurpose.deidentifiedQuality =>
          'Use data with identifiers removed for service quality review.',
      };
}
