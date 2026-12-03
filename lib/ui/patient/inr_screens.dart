import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../domain/inr_engine.dart';
import '../../domain/models.dart';
import '../../services/file_service.dart';
import '../common/widgets.dart';

class _InrData {
  _InrData(this.summary, this.results);
  final PatientSummary summary;
  final List<InrResult> results;
}

class InrScreen extends StatefulWidget {
  const InrScreen({super.key});
  @override
  State<InrScreen> createState() => _InrScreenState();
}

class _InrScreenState extends State<InrScreen> {
  late Future<_InrData> future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final s = AppScope.read(context);
    final session = s.session!;
    final pid = session.patientId!;
    future = (() async {
      final sm = await s.repo.getSummary(session, pid);
      final rs = await s.repo.listInrResults(session, pid);
      return _InrData(sm, rs);
    })();
  }

  Future<void> _add() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const AddInrScreen()));
    if (mounted) setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    return Scaffold(
      appBar: AppBar(title: Text(t.get('inr.title'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        backgroundColor: CC.saffron,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: Text(t.get('inr.add'), style: const TextStyle(fontSize: 16)),
      ),
      body: AsyncBuilder<_InrData>(
        future: future,
        builder: (context, d) {
          final plan = d.summary.plan;
          final latest = d.results.isEmpty ? null : d.results.first;
          final next = d.summary.nextInrDate;
          final overdue = isInrOverdue(next, DateTime.now());
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 96), children: [
            DraftLanguageNotice(t),
            SectionCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.get('inr.latest'), style: const TextStyle(color: CC.muted)),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(latest == null ? '--' : t.inr(latest.value),
                      style: const TextStyle(
                          fontSize: 48, fontWeight: FontWeight.w800, color: CC.navy)),
                  const SizedBox(width: 10),
                  if (latest != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(t.date(latest.sampleDate),
                          style: const TextStyle(color: CC.muted)),
                    ),
                ]),
                if (latest != null) ...[
                  StatusChip(CC.alertForClassification(latest.classification),
                      t.get('inr.class.${latest.classification}'),
                      large: true),
                  const SizedBox(height: 6),
                  ReviewBadge(latest.reviewStatus, t),
                ],
                const Divider(height: 24),
                if (plan != null) ...[
                  LabelValue(t.get('home.inrTarget'),
                      t.get('inr.range', {'lo': t.inr(plan.lowerLimit), 'hi': t.inr(plan.upperLimit)})),
                  LabelValue('', t.get('inr.target', {'t': t.inr(plan.targetInr)})),
                  Text(t.get('inr.planBy', {'name': plan.approvedBy, 'date': t.date(plan.approvalDate)}),
                      style: const TextStyle(fontSize: 13, color: CC.muted)),
                ] else
                  Text(
                      d.summary.profile?.anticoagulationDecision ==
                              AnticoagulationDecision.notIndicated
                          ? t.get('home.noInrNeeded')
                          : t.get('home.inrPlanPending'),
                      style: const TextStyle(fontSize: 16)),
                if (next != null)
                  LabelValue(t.get('inr.nextTest'),
                      '${t.date(next)}${overdue ? ' - ${t.get('inr.overdue')}' : ''}',
                      valueColor: overdue ? CC.red : null),
                if (plan != null && plan.repeatTestingInstructions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(plan.repeatTestingInstructions,
                        style: const TextStyle(color: CC.muted)),
                  ),
                if (plan != null && plan.patientInstructions.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(plan.patientInstructions,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
              ]),
            ),
            SectionCard(
              icon: Icons.show_chart_rounded,
              title: t.get('inr.trend'),
              child: InrChart(
                  results: d.results.take(20).toList(),
                  lower: plan?.lowerLimit,
                  upper: plan?.upperLimit,
                  t: t),
            ),
            SectionCard(
              icon: Icons.history_rounded,
              title: t.get('inr.history'),
              child: d.results.isEmpty
                  ? Text(t.get('inr.noResults'))
                  : Column(
                      children: d.results.map((r) => _ResultTile(r: r, t: t)).toList()),
            ),
          ]);
        },
      ),
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({required this.r, required this.t});
  final InrResult r;
  final Strings t;

  @override
  Widget build(BuildContext context) {
    final alert = CC.alertForClassification(r.classification);
    final (fg, bg, _) = CC.forAlert(alert);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 62,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
          child: Text(t.inr(r.value),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: fg)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.date(r.sampleDate), style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(t.get('inr.class.${r.classification}'), style: TextStyle(color: fg)),
            ReviewBadge(r.reviewStatus, t),
            if (r.labName.isNotEmpty)
              Text(r.labName, style: const TextStyle(fontSize: 13, color: CC.muted)),
            if (r.reviewNote.isNotEmpty)
              Text('${t.get('inr.clinicNote')}: ${r.reviewNote}',
                  style: const TextStyle(fontSize: 14, fontStyle: FontStyle.italic)),
          ]),
        ),
        if (r.attachmentPath != null)
          IconButton(
            icon: const Icon(Icons.attach_file_rounded),
            onPressed: () => openAttachment(context, r.attachmentPath!, t),
          ),
      ]),
    );
  }
}

class AddInrScreen extends StatefulWidget {
  const AddInrScreen({super.key});
  @override
  State<AddInrScreen> createState() => _AddInrScreenState();
}

class _AddInrScreenState extends State<AddInrScreen> {
  final valueCtl = TextEditingController();
  final labCtl = TextEditingController();
  DateTime sampleDate = dateOnly(DateTime.now());
  PickedFile? attachment;
  String? error;
  bool busy = false;

  Future<void> _attach(bool camera) async {
    final t = AppScope.read(context).t;
    try {
      final f = camera ? await captureWithCamera() : await pickDocument();
      if (f != null) setState(() => attachment = f);
    } on FileRejected catch (e) {
      if (mounted) showSnack(context, t.get(e.reasonKey), error: true);
    }
  }

  Future<void> _submit({bool confirmed = false}) async {
    final s = AppScope.read(context);
    final t = s.t;
    final session = s.session!;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final out = await s.repo.submitInr(session, session.patientId!,
          rawValue: valueCtl.text,
          sampleDate: sampleDate,
          labName: labCtl.text,
          attachmentPath: attachment?.path,
          confirmed: confirmed);
      if (!mounted) return;
      if (!out.check.isValid) {
        setState(() => error = t.get('inr.err.${out.check.error!.name}'));
        return;
      }
      if (out.requiresConfirmation) {
        final ok = await confirmDialog(context,
            title: t.get('inr.confirmTitle'),
            body: t.get('inr.confirmBody', {'v': InrEngine.normalise(valueCtl.text)}),
            yes: t.get('common.yes'),
            no: t.get('common.no'));
        if (ok && mounted) await _submit(confirmed: true);
        return;
      }
      await Navigator.pushReplacement(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  InrResultScreen(result: out.saved!, evaluation: out.evaluation!)));
    } on ConsentRequired {
      if (mounted) setState(() => error = t.get('onboard.privacy.mustAgree'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    return Scaffold(
      appBar: AppBar(title: Text(t.get('inr.add'))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(t.get('inr.value'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(
          controller: valueCtl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: CC.navy),
          textAlign: TextAlign.center,
          decoration: InputDecoration(hintText: t.get('inr.valueHint')),
        ),
        const SizedBox(height: 18),
        Text(t.get('inr.sampleDate'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.calendar_month_rounded),
          label: Text(t.date(sampleDate)),
          onPressed: () async {
            final d = await pickDate(context,
                initial: sampleDate, first: DateTime(2000), last: DateTime.now());
            if (d != null) setState(() => sampleDate = dateOnly(d));
          },
        ),
        const SizedBox(height: 18),
        TextField(
            controller: labCtl,
            decoration: InputDecoration(labelText: t.get('inr.labName'))),
        const SizedBox(height: 18),
        Text(t.get('inr.attach'), style: const TextStyle(color: CC.muted)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
                onPressed: () => _attach(true),
                icon: const Icon(Icons.photo_camera_rounded),
                label: Text(t.get('reports.takePhoto'))),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
                onPressed: () => _attach(false),
                icon: const Icon(Icons.upload_file_rounded),
                label: Text(t.get('reports.pickFile'))),
          ),
        ]),
        if (attachment != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              const Icon(Icons.check_circle_rounded, color: CC.okGreen),
              const SizedBox(width: 6),
              Text(t.get('inr.attached')),
            ]),
          ),
        const SizedBox(height: 18),
        if (error != null)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration:
                BoxDecoration(color: CC.redSoft, borderRadius: BorderRadius.circular(12)),
            child: Text(error!, style: const TextStyle(color: CC.red, fontSize: 16)),
          ),
        FilledButton(
          onPressed: busy ? null : () => _submit(),
          child: Text(t.get('inr.submit')),
        ),
      ]),
    );
  }
}

class InrResultScreen extends StatelessWidget {
  const InrResultScreen({super.key, required this.result, required this.evaluation});
  final InrResult result;
  final InrEvaluation evaluation;

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    final (fg, bg, icon) = CC.forAlert(evaluation.alert);
    final keys = [
      ...evaluation.messageKeys,
      if (result.reviewStatus == ReviewStatus.pending) 'inr.msg.pendingVerification',
    ];
    return Scaffold(
      appBar: AppBar(title: Text(t.get('inr.resultTitle'))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
          child: Column(children: [
            Icon(icon, color: fg, size: 48),
            const SizedBox(height: 8),
            Text('INR ${t.inr(result.value)}',
                style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: fg)),
            Text(t.get('inr.class.${result.classification}'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: fg)),
            if (evaluation.lower != null && evaluation.upper != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                    '${t.get('home.inrTarget')}: ${t.get('inr.range', {'lo': t.inr(evaluation.lower!), 'hi': t.inr(evaluation.upper!)})}',
                    style: const TextStyle(fontSize: 16)),
              ),
            const SizedBox(height: 8),
            ReviewBadge(result.reviewStatus, t),
          ]),
        ),
        const SizedBox(height: 16),
        DraftLanguageNotice(t),
        SafetyMessages(keys, t, color: fg),
        const SizedBox(height: 8),
        if (evaluation.alert == AlertLevel.urgent ||
            evaluation.alert == AlertLevel.contactToday) ...[
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: CC.red),
            onPressed: () => dial('108'),
            icon: const Icon(Icons.call_rounded),
            label: Text(t.get('home.call108')),
          ),
          const SizedBox(height: 10),
        ],
        OutlinedButton(
            onPressed: () => Navigator.pop(context), child: Text(t.get('common.done'))),
      ]),
    );
  }
}
