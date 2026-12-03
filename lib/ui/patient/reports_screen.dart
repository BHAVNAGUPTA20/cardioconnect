import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../domain/models.dart';
import '../../services/file_service.dart';
import '../common/widgets.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late Future<List<MedicalReport>> future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final s = AppScope.read(context);
    future = s.repo.listReports(s.session!, s.session!.patientId!);
  }

  Future<void> _add() async {
    final added = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => const AddReportScreen()));
    if (added == true && mounted) setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    return Scaffold(
      appBar: AppBar(title: Text(t.get('reports.title'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        backgroundColor: CC.saffron,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_a_photo_rounded),
        label: Text(t.get('reports.add'), style: const TextStyle(fontSize: 16)),
      ),
      body: AsyncBuilder<List<MedicalReport>>(
        future: future,
        builder: (context, list) {
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 96), children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration:
                  BoxDecoration(color: CC.tealSoft, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                const Icon(Icons.info_rounded, color: CC.teal),
                const SizedBox(width: 10),
                Expanded(child: Text(t.get('reports.noInterpretation'))),
              ]),
            ),
            const SizedBox(height: 8),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: Text(t.get('reports.empty'))),
              ),
            for (final r in list)
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  leading: CircleAvatar(
                    backgroundColor: CC.tealSoft,
                    child: Icon(
                        r.mimeType == 'application/pdf'
                            ? Icons.picture_as_pdf_rounded
                            : Icons.image_rounded,
                        color: CC.teal),
                  ),
                  title: Text(t.get('reports.type.${r.type.name}'),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.date(r.investigationDate)),
                    Text(
                      r.reviewStatus == ReviewStatus.verified
                          ? t.get('reports.review.verified')
                          : t.get('reports.review.pending'),
                      style: TextStyle(
                          color: r.reviewStatus == ReviewStatus.verified ? CC.teal : CC.grey,
                          fontWeight: FontWeight.w600),
                    ),
                    if (r.clinicianComment.isNotEmpty)
                      Text('${t.get('reports.clinicianComment')}: ${r.clinicianComment}',
                          style: const TextStyle(fontStyle: FontStyle.italic)),
                    if (r.notes.isNotEmpty)
                      Text(r.notes, style: const TextStyle(color: CC.muted)),
                  ]),
                  trailing: const Icon(Icons.open_in_new_rounded),
                  onTap: () => openAttachment(context, r.filePath, t),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

class AddReportScreen extends StatefulWidget {
  const AddReportScreen({super.key});
  @override
  State<AddReportScreen> createState() => _AddReportScreenState();
}

class _AddReportScreenState extends State<AddReportScreen> {
  ReportType type = ReportType.ecgImage;
  DateTime date = dateOnly(DateTime.now());
  final notesCtl = TextEditingController();
  PickedFile? file;
  bool busy = false;

  Future<void> _pick(bool camera) async {
    final t = AppScope.read(context).t;
    try {
      final f = camera ? await captureWithCamera() : await pickDocument();
      if (f != null) setState(() => file = f);
    } on FileRejected catch (e) {
      if (mounted) showSnack(context, t.get(e.reasonKey), error: true);
    }
  }

  Future<void> _save() async {
    final s = AppScope.read(context);
    final t = s.t;
    if (file == null) {
      showSnack(context, t.get('reports.pickFile'), error: true);
      return;
    }
    setState(() => busy = true);
    try {
      await s.repo.addReport(
          s.session!,
          MedicalReport(
            patientId: s.session!.patientId!,
            type: type,
            investigationDate: date,
            uploadedAt: DateTime.now(),
            filePath: file!.path,
            mimeType: file!.mimeType,
            notes: notesCtl.text.trim(),
          ));
      if (!mounted) return;
      showSnack(context, t.get('reports.uploaded'));
      Navigator.pop(context, true);
    } on ConsentRequired {
      if (mounted) showSnack(context, t.get('onboard.privacy.mustAgree'), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    return Scaffold(
      appBar: AppBar(title: Text(t.get('reports.add'))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        DropdownButtonFormField<ReportType>(
          value: type,
          isExpanded: true,
          decoration: InputDecoration(labelText: t.get('reports.type')),
          items: ReportType.values
              .map((r) => DropdownMenuItem(
                  value: r,
                  child: Text(t.get('reports.type.${r.name}'),
                      style: const TextStyle(fontSize: 17))))
              .toList(),
          onChanged: (v) => setState(() => type = v ?? type),
        ),
        const SizedBox(height: 16),
        Text(t.get('reports.date'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          icon: const Icon(Icons.calendar_month_rounded),
          label: Text(t.date(date)),
          onPressed: () async {
            final d = await pickDate(context, initial: date, last: DateTime.now());
            if (d != null) setState(() => date = dateOnly(d));
          },
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: CC.teal),
              onPressed: () => _pick(true),
              icon: const Icon(Icons.photo_camera_rounded),
              label: Text(t.get('reports.takePhoto')),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _pick(false),
              icon: const Icon(Icons.upload_file_rounded),
              label: Text(t.get('reports.pickFile')),
            ),
          ),
        ]),
        if (file != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(children: [
              Icon(file!.isPdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
                  color: CC.okGreen),
              const SizedBox(width: 8),
              Text(t.get('inr.attached')),
            ]),
          ),
        const SizedBox(height: 16),
        TextField(
            controller: notesCtl,
            maxLines: 3,
            decoration: InputDecoration(labelText: t.get('reports.notes'))),
        const SizedBox(height: 20),
        FilledButton(
            onPressed: busy ? null : _save, child: Text(t.get('common.save'))),
      ]),
    );
  }
}
