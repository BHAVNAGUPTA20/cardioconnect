import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../domain/inr_engine.dart';
import '../../domain/models.dart';
import '../../domain/procedure_reference.dart';
import '../common/widgets.dart';
import 'register_patient.dart';

class PatientDetailScreen extends StatefulWidget {
  const PatientDetailScreen({super.key, required this.patientId});
  final int patientId;
  @override
  State<PatientDetailScreen> createState() => _PatientDetailScreenState();
}

class _PatientDetailScreenState extends State<PatientDetailScreen> {
  int version = 0;
  void reload() => setState(() => version++);

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return AsyncBuilder<Patient>(
      key: ValueKey(version),
      future: s.repo.getPatient(s.session!, widget.patientId),
      builder: (context, p) => DefaultTabController(
        length: 8,
        child: Scaffold(
          appBar: AppBar(
            title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name),
              Text('${p.ageOn(DateTime.now())} y · ${p.sex} · ${p.hospitalRef}',
                  style: const TextStyle(fontSize: 13, color: CC.muted)),
            ]),
            bottom: const TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'INR'),
              Tab(text: 'Medicines'),
              Tab(text: 'Reports'),
              Tab(text: 'Symptoms'),
              Tab(text: 'Messages'),
              Tab(text: 'Visits'),
              Tab(text: 'Audit'),
            ]),
          ),
          body: TabBarView(children: [
            _OverviewTab(patient: p, onChanged: reload, key: ValueKey('o$version')),
            _InrTab(patientId: p.id!, onChanged: reload, key: ValueKey('i$version')),
            _MedsTab(patientId: p.id!, onChanged: reload, key: ValueKey('m$version')),
            _ReportsTab(patientId: p.id!, onChanged: reload, key: ValueKey('r$version')),
            _SymptomsTab(patientId: p.id!, onChanged: reload, key: ValueKey('s$version')),
            _MessagesTab(patientId: p.id!, onChanged: reload, key: ValueKey('g$version')),
            _VisitsTab(patientId: p.id!, onChanged: reload, key: ValueKey('v$version')),
            _AuditTab(patientId: p.id!, key: ValueKey('a$version')),
          ]),
        ),
      ),
    );
  }
}

Future<String?> promptText(BuildContext context, String title,
    {String initial = '', String hint = '', int maxLines = 3}) async {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
          controller: ctl,
          maxLines: maxLines,
          autofocus: true,
          decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 48)),
            onPressed: () => Navigator.pop(ctx, ctl.text),
            child: const Text('Save')),
      ],
    ),
  );
}

Future<void> runGuarded(BuildContext context, Future<void> Function() action,
    {String? success}) async {
  try {
    await action();
    if (success != null && context.mounted) showSnack(context, success);
  } on ValidationFailed catch (e) {
    if (context.mounted) showSnack(context, e.problems.join('\n'), error: true);
  } on AccessDenied catch (e) {
    if (context.mounted) showSnack(context, e.reason, error: true);
  } catch (e) {
    if (context.mounted) showSnack(context, '$e', error: true);
  }
}

// ---------------------------------------------------------------------------
// Overview
// ---------------------------------------------------------------------------

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({super.key, required this.patient, required this.onChanged});
  final Patient patient;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = patient;
    return AsyncBuilder<(SurgicalProfile?, List<ClinicalNote>)>(
      future: (() async => (
            await s.repo.getProfile(s.session!, p.id!),
            await s.repo.listClinicalNotes(s.session!, p.id!),
          ))(),
      builder: (context, d) {
        final (prof, notes) = d;
        return ListView(padding: const EdgeInsets.all(12), children: [
          if (p.isSynthetic)
            const Card(
                color: CC.saffronSoft,
                child: ListTile(title: Text('SYNTHETIC DEMONSTRATION PATIENT'))),
          SectionCard(
            title: 'Patient',
            icon: Icons.person_rounded,
            child: Column(children: [
              LabelValue('Mobile', p.mobile),
              LabelValue('DOB', fmtDate(p.dateOfBirth)),
              LabelValue('District / PIN', '${p.district} ${p.pinCode}'),
              LabelValue('Language', p.language.englishName),
              LabelValue('Emergency contact', '${p.emergencyContactName} ${p.emergencyContactPhone}'),
              LabelValue('Caregiver',
                  p.caregiverName.isEmpty ? '-' : '${p.caregiverName} ${p.caregiverPhone}'),
              LabelValue('Caregiver authorised', p.caregiverAuthorised ? 'Yes (by patient)' : 'No'),
            ]),
          ),
          if (p.caregiverAuthorised)
            OutlinedButton.icon(
              icon: const Icon(Icons.person_add_alt_rounded),
              label: const Text('Create caregiver login'),
              onPressed: () async {
                final pin = await promptText(context, 'Caregiver PIN (4-6 digits)', maxLines: 1);
                if (pin == null || !context.mounted) return;
                await runGuarded(
                    context,
                    () => s.repo.createCaregiverAccount(s.session!, p.id!,
                        name: p.caregiverName, mobile: p.caregiverPhone, pin: pin),
                    success: 'Caregiver login created');
              },
            ),
          SectionCard(
            title: 'Surgical profile',
            icon: Icons.favorite_rounded,
            trailing: IconButton(
              icon: const Icon(Icons.edit_rounded),
              onPressed: () async {
                final changed = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                        builder: (_) => SurgicalProfileEditor(patientId: p.id!, existing: prof)));
                if (changed == true) onChanged();
              },
            ),
            child: prof == null
                ? const Text('No surgical profile recorded.')
                : Column(children: [
                    LabelValue('Procedure', '${prof.procedure.letter}. ${prof.procedure.englishLabel}'),
                    if (prof.procedureDetails.isNotEmpty) LabelValue('Details', prof.procedureDetails),
                    LabelValue('Diagnosis', prof.primaryDiagnosis),
                    LabelValue('Surgery / discharge',
                        '${fmtDate(prof.surgeryDate)} / ${fmtDate(prof.dischargeDate)}'),
                    LabelValue('Valve', '${prof.valvePosition.name} · ${prof.prosthesisKind.name}'),
                    LabelValue('Prosthesis model', prof.prosthesisModel.isEmpty ? '-' : prof.prosthesisModel),
                    LabelValue('AF', prof.afStatus.name),
                    LabelValue('Previous thromboembolism', prof.previousThromboembolism ? 'Yes' : 'No'),
                    LabelValue('Other risk factors',
                        prof.additionalRiskFactors.isEmpty ? '-' : prof.additionalRiskFactors),
                    LabelValue('Other OAC indication',
                        prof.otherAnticoagIndication.isEmpty ? '-' : prof.otherAnticoagIndication),
                    LabelValue('Anticoagulation decision', prof.anticoagulationDecision.name,
                        valueColor: prof.anticoagulationDecision == AnticoagulationDecision.undecided
                            ? CC.amber
                            : null),
                    LabelValue('Treating clinician', prof.treatingClinician),
                  ]),
          ),
          SectionCard(
            title: 'Clinical notes / assessments',
            icon: Icons.note_alt_rounded,
            trailing: IconButton(
              icon: const Icon(Icons.add_rounded),
              onPressed: () async {
                final txt = await promptText(context, 'Record assessment', maxLines: 6);
                if (txt == null || !context.mounted) return;
                await runGuarded(context, () => s.repo.addClinicalNote(s.session!, p.id!, txt));
                onChanged();
              },
            ),
            child: notes.isEmpty
                ? const Text('No notes yet.')
                : Column(
                    children: notes
                        .map((n) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(n.text),
                              subtitle: Text('${n.author} · ${fmtDateTime(n.createdAt)}'),
                            ))
                        .toList()),
          ),
        ]);
      },
    );
  }
}

// ---------------------------------------------------------------------------
// INR tab
// ---------------------------------------------------------------------------

class _InrTab extends StatelessWidget {
  const _InrTab({super.key, required this.patientId, required this.onChanged});
  final int patientId;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = s.t;
    return AsyncBuilder<(InrPlan?, List<InrPlan>, List<InrResult>, SurgicalProfile?)>(
      future: (() async => (
            await s.repo.getActivePlan(s.session!, patientId),
            await s.repo.listPlans(s.session!, patientId),
            await s.repo.listInrResults(s.session!, patientId),
            await s.repo.getProfile(s.session!, patientId),
          ))(),
      builder: (context, d) {
        final (plan, history, results, prof) = d;
        final pir = proportionInRange(results);
        return ListView(padding: const EdgeInsets.all(12), children: [
          SectionCard(
            title: 'Approved INR plan',
            icon: Icons.rule_rounded,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (plan == null) ...[
                Text(
                    prof?.anticoagulationDecision == AnticoagulationDecision.notIndicated
                        ? 'Anticoagulation documented as NOT indicated. No INR plan required.'
                        : 'NO ACTIVE PLAN. The patient app will not interpret INR values until a plan is approved.',
                    style: const TextStyle(color: CC.amber, fontWeight: FontWeight.w700)),
              ] else ...[
                LabelValue('Drug', plan.anticoagulant),
                LabelValue('Target INR', plan.targetInr.toString()),
                LabelValue('Therapeutic range', '${plan.lowerLimit} - ${plan.upperLimit}'),
                LabelValue('Critical low', plan.criticalLow?.toString() ?? 'not set'),
                LabelValue('Critical high', plan.criticalHigh?.toString() ?? 'not set'),
                LabelValue('Next test', fmtDate(plan.nextTestDate),
                    valueColor: isInrOverdue(plan.nextTestDate, DateTime.now()) ? CC.red : null),
                LabelValue('Repeat-testing', plan.repeatTestingInstructions),
                LabelValue('Guideline ref', plan.guidelineReference),
                LabelValue('Protocol version', plan.protocolVersion),
                LabelValue('Approved by', '${plan.approvedBy} on ${fmtDate(plan.approvalDate)}'),
                LabelValue('Effective from', fmtDate(plan.effectiveFrom)),
                if (plan.patientInstructions.isNotEmpty)
                  LabelValue('Patient instructions', plan.patientInstructions),
                LabelValue('Plan versions', '${history.length}'),
              ],
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  icon: const Icon(Icons.edit_rounded),
                  label: Text(plan == null ? 'Create plan' : 'New plan version'),
                  onPressed: () async {
                    final ok = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => PlanEditorScreen(
                                patientId: patientId, previous: plan, profile: prof)));
                    if (ok == true) onChanged();
                  },
                ),
                if (plan != null)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                    icon: const Icon(Icons.event_rounded),
                    label: const Text('Set next INR date'),
                    onPressed: () async {
                      final dt = await pickDate(context,
                          initial: DateTime.now().add(const Duration(days: 7)),
                          first: DateTime.now().subtract(const Duration(days: 1)));
                      if (dt == null || !context.mounted) return;
                      await runGuarded(
                          context, () => s.repo.setNextInrDate(s.session!, patientId, dt));
                      onChanged();
                    },
                  ),
                if (plan != null)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48), foregroundColor: CC.red),
                    icon: const Icon(Icons.stop_circle_rounded),
                    label: const Text('Stop plan'),
                    onPressed: () async {
                      final reason = await promptText(context, 'Reason for stopping the INR plan');
                      if (reason == null || reason.trim().isEmpty || !context.mounted) return;
                      await runGuarded(
                          context, () => s.repo.deactivatePlan(s.session!, patientId, reason));
                      onChanged();
                    },
                  ),
              ]),
            ]),
          ),
          SectionCard(
            title: 'INR trend',
            icon: Icons.show_chart_rounded,
            trailing: Text(pir == null ? '' : 'In range: ${(pir * 100).round()}%',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            child: InrChart(
                results: results.take(30).toList(),
                lower: plan?.lowerLimit,
                upper: plan?.upperLimit,
                t: t),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.add_rounded),
            label: const Text('Enter INR result (clinic-verified)'),
            onPressed: () async {
              final v = await promptText(context, 'INR value (sample date = today)', maxLines: 1);
              if (v == null || !context.mounted) return;
              await runGuarded(context, () async {
                final out = await s.repo.submitInr(s.session!, patientId,
                    rawValue: v, sampleDate: DateTime.now(), labName: 'Clinic', confirmed: true);
                if (!out.check.isValid) {
                  throw ValidationFailed(['Entry rejected: ${out.check.error!.name}']);
                }
              }, success: 'Saved');
              onChanged();
            },
          ),
          const SizedBox(height: 8),
          for (final r in results)
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: CC.forAlert(CC.alertForClassification(r.classification)).$2,
                  child: Text(r.value.toStringAsFixed(1),
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: CC.forAlert(CC.alertForClassification(r.classification)).$1)),
                ),
                title: Text('${fmtDate(r.sampleDate)} · ${r.classification}'),
                subtitle: Text([
                  'Entered by ${r.enteredByRole.name} ${fmtDateTime(r.enteredAt)}',
                  if (r.planLower != null) 'Range at entry ${r.planLower}-${r.planUpper}',
                  if (r.labName.isNotEmpty) 'Lab: ${r.labName}',
                  'Review: ${r.reviewStatus.name}${r.reviewedBy == null ? '' : ' by ${r.reviewedBy}'}',
                  if (r.reviewNote.isNotEmpty) 'Note: ${r.reviewNote}',
                ].join('\n')),
                isThreeLine: true,
                trailing: PopupMenuButton<String>(
                  onSelected: (a) async {
                    if (a == 'file') {
                      await openAttachment(context, r.attachmentPath!, t);
                      return;
                    }
                    final note = await promptText(context,
                        a == 'verify' ? 'Verify result - note to patient (optional)' : 'Reason for rejecting');
                    if (note == null || !context.mounted) return;
                    await runGuarded(
                        context,
                        () => s.repo.reviewInr(s.session!, r.id!,
                            a == 'verify' ? ReviewStatus.verified : ReviewStatus.rejected, note));
                    onChanged();
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'verify', child: Text('Verify')),
                    const PopupMenuItem(value: 'reject', child: Text('Reject (data error)')),
                    if (r.attachmentPath != null)
                      const PopupMenuItem(value: 'file', child: Text('Open attached report')),
                  ],
                ),
              ),
            ),
        ]);
      },
    );
  }
}

class PlanEditorScreen extends StatefulWidget {
  const PlanEditorScreen({super.key, required this.patientId, this.previous, this.profile});
  final int patientId;
  final InrPlan? previous;
  final SurgicalProfile? profile;
  @override
  State<PlanEditorScreen> createState() => _PlanEditorScreenState();
}

class _PlanEditorScreenState extends State<PlanEditorScreen> {
  late final TextEditingController drug, target, lower, upper, critLow, critHigh, repeat,
      guideline, version, approvedBy, instructions;
  DateTime approvalDate = DateTime.now();
  DateTime effectiveFrom = DateTime.now();
  DateTime? nextTest;
  bool attested = false;

  @override
  void initState() {
    super.initState();
    final p = widget.previous;
    final me = AppScope.read(context).session!.actorName;
    drug = TextEditingController(text: p?.anticoagulant ?? 'Warfarin');
    // Values are NEVER pre-filled from the procedure type.
    target = TextEditingController(text: p?.targetInr.toString() ?? '');
    lower = TextEditingController(text: p?.lowerLimit.toString() ?? '');
    upper = TextEditingController(text: p?.upperLimit.toString() ?? '');
    critLow = TextEditingController(text: p?.criticalLow?.toString() ?? '');
    critHigh = TextEditingController(text: p?.criticalHigh?.toString() ?? '');
    repeat = TextEditingController(text: p?.repeatTestingInstructions ?? '');
    guideline = TextEditingController(text: p?.guidelineReference ?? '');
    version = TextEditingController(text: p?.protocolVersion ?? '');
    approvedBy = TextEditingController(text: me);
    instructions = TextEditingController(text: p?.patientInstructions ?? '');
    nextTest = p?.nextTestDate;
  }

  double? _num(TextEditingController c) =>
      c.text.trim().isEmpty ? null : double.tryParse(InrEngine.normalise(c.text));

  Future<void> _save() async {
    final s = AppScope.read(context);
    final tv = _num(target), lv = _num(lower), uv = _num(upper);
    if (tv == null || lv == null || uv == null) {
      showSnack(context, 'Target, lower and upper limits are required numbers.', error: true);
      return;
    }
    if (!attested) {
      showSnack(context, 'Please confirm the attestation.', error: true);
      return;
    }
    final plan = InrPlan(
      patientId: widget.patientId,
      anticoagulant: drug.text.trim(),
      targetInr: tv,
      lowerLimit: lv,
      upperLimit: uv,
      criticalLow: _num(critLow),
      criticalHigh: _num(critHigh),
      repeatTestingInstructions: repeat.text.trim(),
      nextTestDate: nextTest,
      guidelineReference: guideline.text.trim(),
      protocolVersion: version.text.trim(),
      approvedBy: approvedBy.text.trim(),
      approvalDate: approvalDate,
      effectiveFrom: effectiveFrom,
      patientInstructions: instructions.text.trim(),
    );
    await runGuarded(context, () async {
      await s.repo.savePlan(s.session!, plan);
      if (mounted) Navigator.pop(context, true);
    }, success: 'Plan saved (new version, audited)');
  }

  Widget _f(TextEditingController c, String label,
          {bool number = false, int lines = 1, String? helper}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          maxLines: lines,
          keyboardType:
              number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
          decoration: InputDecoration(labelText: label, helperText: helper, helperMaxLines: 3),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final prof = widget.profile;
    ProcedureReference? ref;
    if (prof != null) {
      final key = switch (prof.procedure) {
        ProcedureType.mechanicalValveReplacement => switch (prof.valvePosition) {
            ValvePosition.mitral => 'mech_mitral',
            ValvePosition.tricuspid => 'mech_tricuspid',
            _ => 'mech_aortic',
          },
        ProcedureType.biologicalValveReplacement => 'bio_valve',
        ProcedureType.mitralValveRepair || ProcedureType.aorticValveRepair => 'repair',
        ProcedureType.tricuspidValveSurgery => 'repair',
        ProcedureType.cabg => 'cabg',
        ProcedureType.combinedValveCabg => 'combined',
        ProcedureType.aorticSurgery => 'aortic_surgery',
        ProcedureType.otherCardiacSurgery => null,
      };
      ref = kProcedureReferences.where((r) => r.key == key).firstOrNull;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('INR plan')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: CC.amberSoft, borderRadius: BorderRadius.circular(12)),
          child: const Text(
              'Enter the individual target from the current guideline and institutional '
              'protocol. The app does not suggest or infer targets from the procedure type. '
              'Saving creates a new audited plan version and supersedes the previous one.'),
        ),
        if (ref != null)
          ExpansionTile(
            title: Text('Reference: ${ref.title}'),
            children: [
              ListTile(title: const Text('Routine anticoagulation'), subtitle: Text(ref.routineAnticoagulation)),
              ListTile(title: const Text('Notes'), subtitle: Text(ref.notes)),
              ListTile(
                  title: const Text('Factors that modify the target'),
                  subtitle: Text(ref.targetModifiers.map((m) => '• $m').join('\n'))),
            ],
          ),
        const SizedBox(height: 12),
        _f(drug, 'Anticoagulant (e.g. Warfarin / Acenocoumarol)'),
        Row(children: [
          Expanded(child: _f(lower, 'Lower limit', number: true)),
          const SizedBox(width: 8),
          Expanded(child: _f(target, 'Target', number: true)),
          const SizedBox(width: 8),
          Expanded(child: _f(upper, 'Upper limit', number: true)),
        ]),
        Row(children: [
          Expanded(
              child: _f(critLow, 'Critical low (optional)',
                  number: true, helper: 'Per approved protocol only')),
          const SizedBox(width: 8),
          Expanded(
              child: _f(critHigh, 'Critical high (optional)',
                  number: true, helper: 'Per approved protocol only')),
        ]),
        _f(repeat, 'Repeat-testing instructions', lines: 2),
        _f(guideline, 'Guideline reference (e.g. ESC/EACTS 2025 Table X; institutional SOP)',
            lines: 2),
        _f(version, 'Protocol version'),
        _f(approvedBy, 'Approving clinician'),
        _f(instructions,
            'Patient-specific instructions (shown to patient; write in patient\'s language)',
            lines: 3),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () async {
              final d = await pickDate(context, initial: approvalDate, last: DateTime.now());
              if (d != null) setState(() => approvalDate = d);
            },
            child: Text('Approval date: ${fmtDate(approvalDate)}'),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () async {
              final d = await pickDate(context, initial: effectiveFrom);
              if (d != null) setState(() => effectiveFrom = d);
            },
            child: Text('Effective from: ${fmtDate(effectiveFrom)}'),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () async {
              final d = await pickDate(context,
                  initial: nextTest ?? DateTime.now().add(const Duration(days: 7)));
              if (d != null) setState(() => nextTest = d);
            },
            child: Text('Next INR test: ${fmtDate(nextTest)}'),
          ),
        ]),
        CheckboxListTile(
          value: attested,
          onChanged: (v) => setState(() => attested = v ?? false),
          title: const Text(
              'I confirm these values were set by an authorised clinician from the cited '
              'guideline/protocol for this individual patient.'),
          controlAffinity: ListTileControlAffinity.leading,
        ),
        FilledButton(onPressed: _save, child: const Text('Approve and save plan')),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Medicines tab + prescription editor
// ---------------------------------------------------------------------------

class _MedsTab extends StatelessWidget {
  const _MedsTab({super.key, required this.patientId, required this.onChanged});
  final int patientId;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return AsyncBuilder<(List<AnticoagPrescription>, List<Medication>, List<DoseLog>)>(
      future: (() async => (
            await s.repo.listPrescriptions(s.session!, patientId),
            await s.repo.listMedications(s.session!, patientId, activeOnly: false),
            await s.repo.listDoseLogs(s.session!, patientId,
                since: DateTime.now().subtract(const Duration(days: 13))),
          ))(),
      builder: (context, d) {
        final (rxs, meds, logs) = d;
        final active = rxs.where((r) => r.isActive).firstOrNull;
        final missed = logs.where((l) => !l.taken).toList();
        return ListView(padding: const EdgeInsets.all(12), children: [
          SectionCard(
            title: 'Anticoagulant prescription',
            icon: Icons.water_drop_rounded,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (active == null)
                const Text('No active anticoagulant prescription.')
              else ...[
                LabelValue('Drug', '${active.drug} (${active.tabletStrength})'),
                LabelValue('Mon..Sun mg', active.weeklyDoseMg.join(' / ')),
                LabelValue('Weekly total', '${active.weeklyTotal} mg'),
                LabelValue('Effective from', fmtDate(active.effectiveFrom)),
                LabelValue('Next INR', fmtDate(active.nextInrDate)),
                LabelValue('Prescribed by', active.prescribedBy),
                if (active.instructions.isNotEmpty) LabelValue('Instructions', active.instructions),
              ],
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                icon: const Icon(Icons.edit_note_rounded),
                label: const Text('Enter authorised prescription'),
                onPressed: () async {
                  final ok = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              PrescriptionEditorScreen(patientId: patientId, previous: active)));
                  if (ok == true) onChanged();
                },
              ),
              if (rxs.length > 1)
                ExpansionTile(
                  title: Text('Previous prescriptions (${rxs.length - 1})'),
                  children: rxs
                      .where((r) => !r.isActive)
                      .map((r) => ListTile(
                            dense: true,
                            title: Text('${r.drug}: ${r.weeklyDoseMg.join("/")} mg'),
                            subtitle: Text('From ${fmtDate(r.effectiveFrom)} by ${r.prescribedBy}'),
                          ))
                      .toList(),
                ),
            ]),
          ),
          SectionCard(
            title: 'Patient-reported adherence (14 days)',
            icon: Icons.fact_check_rounded,
            child: Text(logs.isEmpty
                ? 'No adherence entries.'
                : '${logs.length - missed.length} taken, ${missed.length} missed.\n'
                    '${missed.map((l) => 'Missed: ${fmtDate(l.date)} (${meds.where((m) => m.id == l.medicationId).firstOrNull?.name ?? '?'})').join('\n')}'),
          ),
          SectionCard(
            title: 'Medication schedule',
            icon: Icons.medication_rounded,
            trailing: IconButton(
              icon: const Icon(Icons.add_rounded),
              onPressed: () async {
                final ok = await showMedicationEditor(context, patientId, null);
                if (ok) onChanged();
              },
            ),
            child: Column(
              children: meds
                  .map((m) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${m.name} ${m.dose}',
                            style: TextStyle(
                                decoration: m.isActive ? null : TextDecoration.lineThrough)),
                        subtitle: Text(
                            '${m.frequency} ${m.timing}\nReminders: ${m.reminderTimes.join(", ")}'),
                        trailing: const Icon(Icons.edit_rounded),
                        onTap: () async {
                          final ok = await showMedicationEditor(context, patientId, m);
                          if (ok) onChanged();
                        },
                      ))
                  .toList(),
            ),
          ),
        ]);
      },
    );
  }
}

Future<bool> showMedicationEditor(BuildContext context, int patientId, Medication? m) async {
  final s = AppScope.read(context);
  final name = TextEditingController(text: m?.name ?? '');
  final dose = TextEditingController(text: m?.dose ?? '');
  final freq = TextEditingController(text: m?.frequency ?? '');
  final timing = TextEditingController(text: m?.timing ?? '');
  final instr = TextEditingController(text: m?.instructions ?? '');
  final times = TextEditingController(text: m?.reminderTimes.join(',') ?? '');
  var anticoag = m?.isAnticoagulant ?? false;
  var active = m?.isActive ?? true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(m == null ? 'Add medicine' : 'Edit medicine'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
            const SizedBox(height: 8),
            TextField(controller: dose, decoration: const InputDecoration(labelText: 'Dose')),
            const SizedBox(height: 8),
            TextField(controller: freq, decoration: const InputDecoration(labelText: 'Frequency')),
            const SizedBox(height: 8),
            TextField(controller: timing, decoration: const InputDecoration(labelText: 'Timing')),
            const SizedBox(height: 8),
            TextField(
                controller: instr, decoration: const InputDecoration(labelText: 'Instructions')),
            const SizedBox(height: 8),
            TextField(
                controller: times,
                decoration: const InputDecoration(
                    labelText: 'Reminder times (HH:mm, comma separated)')),
            SwitchListTile(
                value: anticoag,
                onChanged: (v) => set(() => anticoag = v),
                title: const Text('Anticoagulant')),
            SwitchListTile(
                value: active, onChanged: (v) => set(() => active = v), title: const Text('Active')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(100, 48)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save')),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return false;
  var saved = false;
  await runGuarded(context, () async {
    await s.repo.saveMedication(
        s.session!,
        Medication(
          id: m?.id,
          patientId: patientId,
          name: name.text.trim(),
          dose: dose.text.trim(),
          frequency: freq.text.trim(),
          timing: timing.text.trim(),
          instructions: instr.text.trim(),
          isAnticoagulant: anticoag,
          isActive: active,
          prescribedBy: s.session!.actorName,
          reminderTimes:
              times.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
        ));
    saved = true;
  }, success: 'Medicine saved');
  return saved;
}

class PrescriptionEditorScreen extends StatefulWidget {
  const PrescriptionEditorScreen({super.key, required this.patientId, this.previous});
  final int patientId;
  final AnticoagPrescription? previous;
  @override
  State<PrescriptionEditorScreen> createState() => _PrescriptionEditorScreenState();
}

class _PrescriptionEditorScreenState extends State<PrescriptionEditorScreen> {
  late final TextEditingController drug, strength, instructions, prescriber;
  late final List<TextEditingController> days;
  DateTime effective = DateTime.now();
  DateTime? nextInr;
  bool attested = false;
  static const dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  void initState() {
    super.initState();
    final p = widget.previous;
    drug = TextEditingController(text: p?.drug ?? 'Warfarin');
    strength = TextEditingController(text: p?.tabletStrength ?? '');
    instructions = TextEditingController(text: p?.instructions ?? '');
    prescriber = TextEditingController(text: AppScope.read(context).session!.actorName);
    // Start blank: the clinician must enter each daily dose explicitly.
    days = List.generate(7, (_) => TextEditingController());
    nextInr = p?.nextInrDate;
  }

  Future<void> _save() async {
    final s = AppScope.read(context);
    final doses = days.map((c) => double.tryParse(InrEngine.normalise(c.text))).toList();
    if (doses.any((d) => d == null)) {
      showSnack(context, 'Enter a dose (mg) for every day. Use 0 for no dose.', error: true);
      return;
    }
    if (!attested) {
      showSnack(context, 'Please confirm the attestation.', error: true);
      return;
    }
    await runGuarded(context, () async {
      await s.repo.savePrescription(
          s.session!,
          AnticoagPrescription(
            patientId: widget.patientId,
            drug: drug.text.trim(),
            tabletStrength: strength.text.trim(),
            weeklyDoseMg: doses.map((d) => d!).toList(),
            effectiveFrom: effective,
            nextInrDate: nextInr,
            instructions: instructions.text.trim(),
            prescribedBy: prescriber.text.trim(),
          ));
      if (mounted) Navigator.pop(context, true);
    }, success: 'Prescription saved (audited)');
  }

  @override
  Widget build(BuildContext context) {
    final prev = widget.previous;
    return Scaffold(
      appBar: AppBar(title: const Text('Anticoagulant prescription')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: CC.amberSoft, borderRadius: BorderRadius.circular(12)),
          child: const Text(
              'Record a dose decided by the treating clinician. CardioConnect does not '
              'calculate or suggest doses. The patient sees this prescription read-only.'),
        ),
        if (prev != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Current: ${prev.weeklyDoseMg.join(" / ")} mg (Mon..Sun)',
                style: const TextStyle(color: CC.muted)),
          ),
        const SizedBox(height: 12),
        TextField(controller: drug, decoration: const InputDecoration(labelText: 'Drug')),
        const SizedBox(height: 10),
        TextField(
            controller: strength,
            decoration: const InputDecoration(labelText: 'Tablet strength (e.g. 5 mg)')),
        const SizedBox(height: 12),
        const Text('Daily dose in mg', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: List.generate(
              7,
              (i) => SizedBox(
                    width: 86,
                    child: TextField(
                      controller: days[i],
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: dayNames[i]),
                    ),
                  )),
        ),
        const SizedBox(height: 12),
        TextField(
            controller: instructions,
            maxLines: 3,
            decoration: const InputDecoration(
                labelText: 'Instructions to patient (patient\'s language)')),
        const SizedBox(height: 10),
        TextField(
            controller: prescriber, decoration: const InputDecoration(labelText: 'Prescriber')),
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () async {
              final d = await pickDate(context, initial: effective);
              if (d != null) setState(() => effective = d);
            },
            child: Text('Effective: ${fmtDate(effective)}'),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () async {
              final d = await pickDate(context,
                  initial: nextInr ?? DateTime.now().add(const Duration(days: 7)));
              if (d != null) setState(() => nextInr = d);
            },
            child: Text('Next INR: ${fmtDate(nextInr)}'),
          ),
        ]),
        CheckboxListTile(
          value: attested,
          onChanged: (v) => setState(() => attested = v ?? false),
          title: const Text('I am authorised to prescribe and this dose was decided clinically.'),
          controlAffinity: ListTileControlAffinity.leading,
        ),
        FilledButton(onPressed: _save, child: const Text('Save prescription')),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Reports, symptoms, messages, visits, audit
// ---------------------------------------------------------------------------

class _ReportsTab extends StatelessWidget {
  const _ReportsTab({super.key, required this.patientId, required this.onChanged});
  final int patientId;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return AsyncBuilder<List<MedicalReport>>(
      future: s.repo.listReports(s.session!, patientId),
      builder: (context, list) => ListView(padding: const EdgeInsets.all(12), children: [
        const Text('Reports are displayed only. No automatic interpretation.',
            style: TextStyle(color: CC.muted)),
        if (list.isEmpty) const ListTile(title: Text('No reports.')),
        for (final r in list)
          Card(
            child: ListTile(
              title: Text('${r.type.name} · ${fmtDate(r.investigationDate)}'),
              subtitle: Text([
                'Uploaded ${fmtDateTime(r.uploadedAt)}',
                if (r.notes.isNotEmpty) 'Patient note: ${r.notes}',
                'Status: ${r.reviewStatus.name}${r.reviewedBy == null ? '' : ' by ${r.reviewedBy}'}',
                if (r.clinicianComment.isNotEmpty) 'Comment: ${r.clinicianComment}',
              ].join('\n')),
              isThreeLine: true,
              onTap: () => openAttachment(context, r.filePath, s.t),
              trailing: IconButton(
                icon: const Icon(Icons.rate_review_rounded),
                onPressed: () async {
                  final c = await promptText(context, 'Review comment (visible to patient)',
                      initial: r.clinicianComment);
                  if (c == null || !context.mounted) return;
                  await runGuarded(context, () => s.repo.reviewReport(s.session!, r.id!, c));
                  onChanged();
                },
              ),
            ),
          ),
      ]),
    );
  }
}

class _SymptomsTab extends StatelessWidget {
  const _SymptomsTab({super.key, required this.patientId, required this.onChanged});
  final int patientId;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return AsyncBuilder<List<SymptomReportRecord>>(
      future: s.repo.listSymptomReports(s.session!, patientId),
      builder: (context, list) => ListView(padding: const EdgeInsets.all(12), children: [
        if (list.isEmpty) const ListTile(title: Text('No symptom reports.')),
        for (final r in list)
          Card(
            color: r.level == 'emergency' && r.reviewStatus == ReviewStatus.pending
                ? CC.redSoft
                : null,
            child: ExpansionTile(
              title: Text('${r.level.toUpperCase()} · ${fmtDateTime(r.submittedAt)}'),
              subtitle: Text('Rules: ${r.triggeredRules.join(", ")} · ${r.reviewStatus.name}'),
              children: [
                ListTile(
                  title: const Text('Positive answers'),
                  subtitle: Text(_positives(r.answersJson)),
                ),
                if (r.freeText.isNotEmpty)
                  ListTile(
                      title: Text('Patient text (${r.freeTextLanguage}, verbatim)'),
                      subtitle: Text(r.freeText)),
                ListTile(title: const Text('Ruleset'), subtitle: Text(r.rulesetVersion)),
                if (r.clinicianNote.isNotEmpty)
                  ListTile(title: const Text('Clinician note'), subtitle: Text(r.clinicianNote)),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                    onPressed: () async {
                      final note = await promptText(context, 'Review note (visible to patient)');
                      if (note == null || !context.mounted) return;
                      await runGuarded(context, () => s.repo.reviewSymptoms(s.session!, r.id!, note));
                      onChanged();
                    },
                    child: const Text('Mark reviewed'),
                  ),
                ),
              ],
            ),
          ),
      ]),
    );
  }

  static String _positives(String json) {
    try {
      final m = jsonDecode(json) as Map<String, dynamic>;
      final out = <String>[];
      m.forEach((k, v) {
        final mv = v as Map<String, dynamic>;
        if (mv['present'] == true) out.add('$k${mv['followUp'] == true ? ' (severe/follow-up YES)' : ''}');
      });
      return out.isEmpty ? 'None' : out.join(', ');
    } catch (_) {
      return json;
    }
  }
}

class _MessagesTab extends StatelessWidget {
  const _MessagesTab({super.key, required this.patientId, required this.onChanged});
  final int patientId;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return AsyncBuilder<List<CareMessage>>(
      future: s.repo.listMessages(s.session!, patientId),
      builder: (context, list) => ListView(padding: const EdgeInsets.all(12), children: [
        const Text('Reply in the patient\'s chosen language. Messages are not an emergency channel.',
            style: TextStyle(color: CC.muted)),
        if (list.isEmpty) const ListTile(title: Text('No messages.')),
        for (final m in list)
          Card(
            child: ListTile(
              title: Text(m.text),
              subtitle: Text('${m.language.englishName} · ${fmtDateTime(m.createdAt)}'
                  '${m.reply.isEmpty ? '\nNo reply yet' : '\nReply (${m.repliedBy}): ${m.reply}'}'),
              isThreeLine: true,
              trailing: IconButton(
                icon: const Icon(Icons.reply_rounded),
                onPressed: () async {
                  final r = await promptText(context, 'Reply in ${m.language.englishName}',
                      initial: m.reply, maxLines: 5);
                  if (r == null || !context.mounted) return;
                  await runGuarded(context, () => s.repo.replyMessage(s.session!, m.id!, r));
                  onChanged();
                },
              ),
            ),
          ),
      ]),
    );
  }
}

class _VisitsTab extends StatelessWidget {
  const _VisitsTab({super.key, required this.patientId, required this.onChanged});
  final int patientId;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return AsyncBuilder<List<Appointment>>(
      future: s.repo.listAppointments(s.session!, patientId),
      builder: (context, list) => ListView(padding: const EdgeInsets.all(12), children: [
        FilledButton.icon(
          icon: const Icon(Icons.event_available_rounded),
          label: const Text('Schedule follow-up'),
          onPressed: () async {
            final d = await pickDate(context, first: DateTime.now());
            if (d == null || !context.mounted) return;
            final tm = await showTimePicker(
                context: context, initialTime: const TimeOfDay(hour: 10, minute: 0));
            if (tm == null || !context.mounted) return;
            final place = await promptText(context, 'Place', initial: 'Cardiac surgery OPD', maxLines: 1);
            if (place == null || !context.mounted) return;
            final purpose = await promptText(context, 'Purpose', initial: 'Follow-up review', maxLines: 1);
            if (purpose == null || !context.mounted) return;
            await runGuarded(
                context,
                () => s.repo.saveAppointment(
                    s.session!,
                    Appointment(
                        patientId: patientId,
                        dateTime: DateTime(d.year, d.month, d.day, tm.hour, tm.minute),
                        place: place,
                        purpose: purpose,
                        createdBy: s.session!.actorName)),
                success: 'Follow-up scheduled');
            onChanged();
          },
        ),
        const SizedBox(height: 8),
        for (final a in list)
          Card(
            child: ListTile(
              title: Text(fmtDateTime(a.dateTime)),
              subtitle: Text('${a.place} · ${a.purpose} · by ${a.createdBy}'),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () async {
                  await runGuarded(context, () => s.repo.deleteAppointment(s.session!, a.id!));
                  onChanged();
                },
              ),
            ),
          ),
      ]),
    );
  }
}

class _AuditTab extends StatelessWidget {
  const _AuditTab({super.key, required this.patientId});
  final int patientId;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return AsyncBuilder<List<AuditEntry>>(
      future: s.repo.listAudit(s.session!, patientId: patientId),
      builder: (context, list) => ListView(
        padding: const EdgeInsets.all(12),
        children: list
            .map((e) => ListTile(
                  dense: true,
                  title: Text('${e.action} · ${e.entity}${e.entityId == null ? '' : ' #${e.entityId}'}'),
                  subtitle: Text('${fmtDateTime(e.timestamp)} · ${e.actorRole} #${e.actorUserId}'
                      '${e.details.isEmpty ? '' : '\n${e.details}'}'),
                ))
            .toList(),
      ),
    );
  }
}
