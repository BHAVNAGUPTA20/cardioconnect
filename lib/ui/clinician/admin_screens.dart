import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../data/schema.dart';
import '../../domain/inr_engine.dart';
import '../../domain/models.dart';
import '../../domain/procedure_reference.dart';
import '../../domain/symptom_engine.dart';
import '../../services/backup_service.dart';
import '../../services/file_service.dart';
import '../common/widgets.dart';
import '../patient/profile_screens.dart' show ChangePinScreen;
import 'patient_detail.dart' show promptText, runGuarded;

// ---------------------------------------------------------------------------
// Surgery-specific reference module (clinician only)
// ---------------------------------------------------------------------------

class ReferenceScreen extends StatelessWidget {
  const ReferenceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Anticoagulation reference')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: CC.amberSoft, borderRadius: BorderRadius.circular(12)),
          child: const Text(
              'Orientation only. No numeric INR targets are listed, and none are '
              'applied automatically. $kReferenceReviewedNote\nContent version: $kReferenceContentVersion'),
        ),
        const SizedBox(height: 8),
        for (final r in kProcedureReferences)
          Card(
            child: ExpansionTile(
              title: Text(r.title, style: const TextStyle(fontWeight: FontWeight.w700)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _h('Routine anticoagulation'),
                Text(r.routineAnticoagulation),
                _h('Potential anticoagulation indications'),
                Text(r.possibleIndications.map((e) => '• $e').join('\n')),
                _h('Factors that modify the target'),
                Text(r.targetModifiers.map((e) => '• $e').join('\n')),
                _h('Individual clinician prescription required'),
                Text(r.individualPrescriptionRequired ? 'YES' : 'No'),
                _h('Notes'),
                Text(r.notes),
                _h('Guideline references (verify against source)'),
                Text(r.sources.map((g) => '• ${g.citation}').join('\n')),
                _h('Institutional protocol note'),
                AsyncBuilder<ProtocolNote?>(
                  future: s.repo.getProtocolNote(s.session!, r.key),
                  builder: (context, n) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(n == null
                          ? 'None recorded.'
                          : '${n.note}\n(v${n.version}, ${n.editedBy}, ${fmtDate(n.editedAt)})'),
                      TextButton.icon(
                        icon: const Icon(Icons.edit_rounded),
                        label: const Text('Edit institutional note'),
                        onPressed: () async {
                          final note = await promptText(context, 'Institutional protocol note',
                              initial: n?.note ?? '', maxLines: 8);
                          if (note == null || !context.mounted) return;
                          final ver = await promptText(context, 'Protocol version',
                              initial: n?.version ?? '1.0', maxLines: 1);
                          if (ver == null || !context.mounted) return;
                          await runGuarded(
                              context, () => s.repo.saveProtocolNote(s.session!, r.key, note, ver),
                              success: 'Saved (audited)');
                          s.refresh();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ]),
    );
  }

  static Widget _h(String s) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Text(s, style: const TextStyle(fontWeight: FontWeight.w700, color: CC.navy)),
      );
}

// ---------------------------------------------------------------------------
// Admin: backup, audit, incidents, privacy requests, staff
// ---------------------------------------------------------------------------

class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final session = s.session!;
    return Scaffold(
      appBar: AppBar(title: const Text('Administration')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        SectionCard(
          title: 'Data backup and recovery',
          icon: Icons.backup_rounded,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text(
                'Backups are unencrypted JSON containing identifiable health data. '
                'Store them only in an approved, encrypted location. Report '
                'attachments (photos/PDFs) are not included.',
                style: TextStyle(color: CC.red)),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.download_rounded),
              label: const Text('Export full backup'),
              onPressed: () => runGuarded(context, () => exportFullBackup(s.repo, session)),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.restore_rounded),
              label: const Text('Restore from backup (replaces ALL data)'),
              onPressed: () async {
                final ok = await confirmDialog(context,
                    title: 'Restore backup?',
                    body: 'All current data on this device will be replaced. This cannot be undone.',
                    yes: 'Restore',
                    no: 'Cancel');
                if (!ok || !context.mounted) return;
                await runGuarded(context, () async {
                  final done = await restoreFromFile(s.repo, session);
                  if (done) await s.signOut();
                }, success: 'Restore complete. Please sign in again.');
              },
            ),
          ]),
        ),
        SectionCard(
          title: 'Audit log',
          icon: Icons.receipt_long_rounded,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.verified_user_rounded),
              label: const Text('Verify audit chain integrity'),
              onPressed: () async {
                final broken = await s.repo.verifyAuditChain(session);
                if (!context.mounted) return;
                showSnack(
                    context,
                    broken == null
                        ? 'Audit chain intact.'
                        : 'AUDIT CHAIN BROKEN at entry #$broken. Record a security incident.',
                    error: broken != null);
              },
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.list_alt_rounded),
              label: const Text('View recent audit entries'),
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const AuditLogScreen())),
            ),
          ]),
        ),
        SectionCard(
          title: 'Privacy requests (DPDP)',
          icon: Icons.privacy_tip_rounded,
          child: OutlinedButton(
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const PrivacyRequestsScreen())),
            child: const Text('Open requests'),
          ),
        ),
        SectionCard(
          title: 'Security incidents',
          icon: Icons.report_rounded,
          child: OutlinedButton(
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const IncidentsScreen())),
            child: const Text('Incident register'),
          ),
        ),
        SectionCard(
          title: 'Staff',
          icon: Icons.badge_rounded,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            OutlinedButton(
              onPressed: () async {
                final id = await promptText(context, 'New staff ID', maxLines: 1);
                if (id == null || !context.mounted) return;
                final name = await promptText(context, 'Full name', maxLines: 1);
                if (name == null || !context.mounted) return;
                final pin = await promptText(context, 'Initial PIN (4-6 digits)', maxLines: 1);
                if (pin == null || !context.mounted) return;
                await runGuarded(
                    context,
                    () => s.repo.createClinician(session, loginId: id, name: name, pin: pin),
                    success: 'Clinician account created');
              },
              child: const Text('Add clinician account'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const ChangePinScreen())),
              child: const Text('Change my PIN'),
            ),
            const SizedBox(height: 8),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: CC.red),
              onPressed: () => s.signOut(),
              child: const Text('Sign out'),
            ),
          ]),
        ),
        SectionCard(
          title: 'About this build',
          icon: Icons.info_rounded,
          child: Text(
              'CardioConnect 0.1.0 (prototype)\n'
              'Schema v$kSchemaVersion · $kInrRulesetVersion · $kSymptomRulesetVersion\n'
              'Not a certified medical device. Not clinically validated. '
              'No regulatory approval. Deterministic rules only; no AI.'),
        ),
      ]),
    );
  }
}

class AuditLogScreen extends StatelessWidget {
  const AuditLogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Audit log (latest 500)')),
      body: AsyncBuilder<List<AuditEntry>>(
        future: s.repo.listAudit(s.session!),
        builder: (context, list) => ListView.builder(
          itemCount: list.length,
          itemBuilder: (_, i) {
            final e = list[i];
            return ListTile(
              dense: true,
              title: Text('#${e.id} ${e.action} · ${e.entity}${e.entityId == null ? '' : ' #${e.entityId}'}'),
              subtitle: Text('${fmtDateTime(e.timestamp)} · ${e.actorRole} #${e.actorUserId}'
                  '${e.patientId == null ? '' : ' · patient #${e.patientId}'}'
                  '${e.details.isEmpty ? '' : '\n${e.details}'}'),
            );
          },
        ),
      ),
    );
  }
}

class PrivacyRequestsScreen extends StatefulWidget {
  const PrivacyRequestsScreen({super.key});
  @override
  State<PrivacyRequestsScreen> createState() => _PrivacyRequestsScreenState();
}

class _PrivacyRequestsScreenState extends State<PrivacyRequestsScreen> {
  int v = 0;

  Future<void> _handle(PrivacyRequest r) async {
    final s = AppScope.read(context);
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('${r.type.name} request #${r.id}'),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(r.details.isEmpty ? '(no details)' : r.details),
          ),
          SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 'progress'), child: const Text('Mark in progress')),
          SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 'complete'), child: const Text('Mark completed')),
          SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 'decline'), child: const Text('Decline (state reason)')),
          if (r.type == PrivacyRequestType.erasure) ...[
            SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, 'erase_retain'),
                child: const Text('Execute: remove identifiers, retain clinical record')),
            SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, 'erase_full'),
                child: const Text('Execute: FULL deletion',
                    style: TextStyle(color: CC.red))),
          ],
        ],
      ),
    );
    if (action == null || !mounted) return;
    final note = await promptText(context, 'Resolution note (shown to patient)');
    if (note == null || !mounted) return;
    await runGuarded(context, () async {
      if (action.startsWith('erase')) {
        final ok = await confirmDialog(context,
            title: 'Confirm erasure',
            body: 'This permanently changes patient #${r.patientId}. Confirm that retention '
                'obligations have been checked.',
            yes: 'Erase',
            no: 'Cancel');
        if (!ok) return;
        final files = await s.repo.erasePatient(s.session!, r.patientId,
            retainClinicalRecord: action == 'erase_retain', reason: note);
        await deleteFiles(files);
        if (action == 'erase_retain') {
          await s.repo.resolvePrivacyRequest(
              s.session!, r.id!, PrivacyRequestStatus.completed, note);
        }
        return;
      }
      final st = switch (action) {
        'progress' => PrivacyRequestStatus.inProgress,
        'complete' => PrivacyRequestStatus.completed,
        _ => PrivacyRequestStatus.declined,
      };
      await s.repo.resolvePrivacyRequest(s.session!, r.id!, st, note);
    }, success: 'Updated');
    if (mounted) setState(() => v++);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy requests')),
      body: AsyncBuilder<List<PrivacyRequest>>(
        key: ValueKey(v),
        future: s.repo.listPrivacyRequests(s.session!),
        builder: (context, list) => ListView(
          padding: const EdgeInsets.all(12),
          children: [
            const Text(
                'Access requests: use "Export" from the patient record or ask the patient '
                'to use "Download my data". Correction: edit the record, then complete the request.',
                style: TextStyle(color: CC.muted)),
            if (list.isEmpty) const ListTile(title: Text('No requests.')),
            for (final r in list)
              Card(
                child: ListTile(
                  title: Text('${r.type.name} · patient #${r.patientId}'),
                  subtitle: Text('${fmtDateTime(r.createdAt)} · ${r.status.name}'
                      '${r.resolution.isEmpty ? '' : '\n${r.resolution}'}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _handle(r),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class IncidentsScreen extends StatefulWidget {
  const IncidentsScreen({super.key});
  @override
  State<IncidentsScreen> createState() => _IncidentsScreenState();
}

class _IncidentsScreenState extends State<IncidentsScreen> {
  int v = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Security incidents')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('Record incident'),
        onPressed: () async {
          final desc = await promptText(context, 'What happened?', maxLines: 5);
          if (desc == null || !context.mounted) return;
          final sev = await showDialog<String>(
            context: context,
            builder: (ctx) => SimpleDialog(title: const Text('Severity'), children: [
              for (final x in ['low', 'medium', 'high'])
                SimpleDialogOption(onPressed: () => Navigator.pop(ctx, x), child: Text(x)),
            ]),
          );
          if (sev == null || !context.mounted) return;
          final actions = await promptText(context, 'Immediate actions taken', maxLines: 4);
          if (actions == null || !context.mounted) return;
          await runGuarded(
              context,
              () => s.repo.recordIncident(
                  s.session!,
                  SecurityIncident(
                      reportedBy: s.session!.actorName,
                      detectedAt: DateTime.now(),
                      description: desc,
                      severity: sev,
                      actionsTaken: actions)),
              success: 'Incident recorded');
          if (mounted) setState(() => v++);
        },
      ),
      body: AsyncBuilder<List<SecurityIncident>>(
        key: ValueKey(v),
        future: s.repo.listIncidents(s.session!),
        builder: (context, list) => ListView(padding: const EdgeInsets.all(12), children: [
          const Text(
              'A personal data breach must be reported to the Data Protection Board and to '
              'affected patients as required under the DPDP Rules. Follow the institutional '
              'breach-response SOP.',
              style: TextStyle(color: CC.muted)),
          if (list.isEmpty) const ListTile(title: Text('No incidents recorded.')),
          for (final i in list)
            Card(
              child: ListTile(
                title: Text('${i.severity.toUpperCase()} · ${fmtDateTime(i.detectedAt)}'),
                subtitle: Text('${i.description}\nActions: ${i.actionsTaken}\nBy ${i.reportedBy} · ${i.status}'),
                isThreeLine: true,
              ),
            ),
        ]),
      ),
    );
  }
}
