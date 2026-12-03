// Clinician interface (English; hospital staff facing).

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../domain/inr_engine.dart';
import '../../domain/models.dart';
import '../../domain/symptom_engine.dart';
import '../common/widgets.dart';
import 'admin_screens.dart';
import 'patient_detail.dart';
import 'register_patient.dart';

class ClinicianShell extends StatefulWidget {
  const ClinicianShell({super.key});
  @override
  State<ClinicianShell> createState() => _ClinicianShellState();
}

class _ClinicianShellState extends State<ClinicianShell> {
  int index = 0;
  int version = 0;

  @override
  Widget build(BuildContext context) {
    final k = ValueKey('$index-$version');
    final Widget page = switch (index) {
      0 => DashboardScreen(key: k),
      1 => PatientListScreen(key: k),
      2 => ReferenceScreen(key: k),
      _ => AdminScreen(key: k),
    };
    return Scaffold(
      body: SafeArea(child: page),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() {
          index = i;
          version++;
        }),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_rounded), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.people_alt_rounded), label: 'Patients'),
          NavigationDestination(icon: Icon(Icons.menu_book_rounded), label: 'Reference'),
          NavigationDestination(icon: Icon(Icons.admin_panel_settings_rounded), label: 'Admin'),
        ],
      ),
    );
  }
}

Future<void> openPatient(BuildContext context, int patientId) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => PatientDetailScreen(patientId: patientId)));

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<DashboardData> future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final s = AppScope.read(context);
    future = s.repo.dashboard(s.session!);
  }

  Future<void> _open(int pid) async {
    await openPatient(context, pid);
    if (mounted) setState(_load);
  }

  Widget _tile(String label, int n, Color color, IconData icon) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: n > 0 ? color.withValues(alpha: 0.12) : CC.greySoft,
            borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: n > 0 ? color : CC.grey),
          const Spacer(),
          Text('$n',
              style: TextStyle(
                  fontSize: 28, fontWeight: FontWeight.w800, color: n > 0 ? color : CC.grey)),
          Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        ]),
      );

  Widget _section<T>(String title, IconData icon, Color color, List<Flagged<T>> items,
      String Function(Flagged<T>) subtitle,
      {bool initiallyExpanded = false}) {
    return Card(
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded && items.isNotEmpty,
        leading: Icon(icon, color: items.isEmpty ? CC.grey : color),
        title: Text('$title (${items.length})',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        children: items.isEmpty
            ? [const ListTile(title: Text('None'))]
            : items
                .map((f) => ListTile(
                      title: Text(f.patientName),
                      subtitle: Text(subtitle(f)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _open(f.patientId),
                    ))
                .toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Clinic dashboard'),
        actions: [
          IconButton(onPressed: () => setState(_load), icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: AsyncBuilder<DashboardData>(
        future: future,
        builder: (context, d) => RefreshIndicator(
          onRefresh: () async {
            setState(_load);
            await future;
          },
          child: ListView(padding: const EdgeInsets.all(12), children: [
            Text('Signed in as ${s.session!.actorName}',
                style: const TextStyle(color: CC.muted)),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.95,
              children: [
                _tile('Critical INR', d.critical.length, CC.red, Icons.warning_rounded),
                _tile('Above range', d.aboveRange.length, CC.amber, Icons.arrow_upward_rounded),
                _tile('Below range', d.belowRange.length, CC.amber, Icons.arrow_downward_rounded),
                _tile('Symptoms', d.symptomsAttention.length, CC.red, Icons.health_and_safety_rounded),
                _tile('Overdue INR', d.overdueInr.length, CC.amber, Icons.event_busy_rounded),
                _tile('No INR plan', d.missingPlan.length, CC.saffron, Icons.rule_rounded),
                _tile('To verify', d.awaitingVerification.length, CC.teal, Icons.fact_check_rounded),
                _tile('Reports', d.pendingReports.length, CC.teal, Icons.description_rounded),
                _tile('Messages', d.openMessages.length, CC.teal, Icons.chat_rounded),
              ],
            ),
            const SizedBox(height: 8),
            _section<InrResult>('Critical INR alerts', Icons.warning_rounded, CC.red, d.critical,
                (f) => 'INR ${f.item.value} on ${fmtDate(f.item.sampleDate)} - ${f.item.classification}',
                initiallyExpanded: true),
            _section<SymptomReportRecord>('Symptoms needing attention',
                Icons.health_and_safety_rounded, CC.red, d.symptomsAttention,
                (f) => '${f.item.level} - rules ${f.item.triggeredRules.join(", ")} - ${fmtDateTime(f.item.submittedAt)}',
                initiallyExpanded: true),
            _section<InrResult>('Above-range INR', Icons.arrow_upward_rounded, CC.amber,
                d.aboveRange, (f) => 'INR ${f.item.value} on ${fmtDate(f.item.sampleDate)}'),
            _section<InrResult>('Below-range INR', Icons.arrow_downward_rounded, CC.amber,
                d.belowRange, (f) => 'INR ${f.item.value} on ${fmtDate(f.item.sampleDate)}'),
            _section<DateTime>('Overdue INR tests', Icons.event_busy_rounded, CC.amber,
                d.overdueInr, (f) => 'Due ${fmtDate(f.item)}'),
            _section<SurgicalProfile?>('Missing INR plan', Icons.rule_rounded, CC.saffron,
                d.missingPlan,
                (f) => '${f.item?.procedure.englishLabel ?? 'No surgical profile'} - '
                    'decision: ${f.item?.anticoagulationDecision.name ?? 'undecided'}'),
            _section<InrResult>('All INR awaiting verification', Icons.fact_check_rounded,
                CC.teal, d.awaitingVerification,
                (f) => 'INR ${f.item.value} on ${fmtDate(f.item.sampleDate)} - ${f.item.classification}'),
            _section<MedicalReport>('Pending report reviews', Icons.description_rounded, CC.teal,
                d.pendingReports,
                (f) => '${f.item.type.name} - ${fmtDate(f.item.investigationDate)}'),
            _section<CareMessage>('Unanswered messages', Icons.chat_rounded, CC.teal,
                d.openMessages, (f) => f.item.text),
            _section<Appointment>('Upcoming follow-ups (14 days)', Icons.event_rounded, CC.navy,
                d.upcoming, (f) => '${fmtDateTime(f.item.dateTime)} - ${f.item.purpose}'),
            _section<PrivacyRequest>('Open privacy requests', Icons.privacy_tip_rounded,
                CC.navy, d.openPrivacyRequests,
                (f) => '${f.item.type.name} - ${fmtDate(f.item.createdAt)}'),
            _section<SurgicalProfile>('Mechanical valve patients', Icons.settings_rounded,
                CC.navy, d.mechanicalValve,
                (f) => '${f.item.valvePosition.name} - ${f.item.prosthesisModel}'),
            Card(
              child: ExpansionTile(
                leading: const Icon(Icons.pie_chart_rounded, color: CC.navy),
                title: Text('Patients by procedure (${d.totalPatients} total)',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                children: ProcedureType.values
                    .map((p) => ListTile(
                          dense: true,
                          title: Text('${p.letter}. ${p.englishLabel}'),
                          trailing: Text('${d.byProcedure[p] ?? 0}',
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                        ))
                    .toList(),
              ),
            ),
            const SizedBox(height: 8),
            Text('Rulesets: $kInrRulesetVersion, $kSymptomRulesetVersion',
                style: const TextStyle(fontSize: 12, color: CC.muted)),
          ]),
        ),
      ),
    );
  }
}

class PatientListScreen extends StatefulWidget {
  const PatientListScreen({super.key});
  @override
  State<PatientListScreen> createState() => _PatientListScreenState();
}

class _PatientListScreenState extends State<PatientListScreen> {
  late Future<List<Patient>> future;
  String query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final s = AppScope.read(context);
    future = s.repo.listPatients(s.session!);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Patients')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final id = await Navigator.push<int>(
              context, MaterialPageRoute(builder: (_) => const RegisterPatientScreen()));
          if (!mounted) return;
          setState(_load);
          if (id != null) await openPatient(context, id);
        },
        icon: const Icon(Icons.person_add_rounded),
        label: const Text('Register patient'),
      ),
      body: AsyncBuilder<List<Patient>>(
        future: future,
        builder: (context, list) {
          final q = query.toLowerCase();
          final filtered = list
              .where((p) =>
                  q.isEmpty ||
                  p.name.toLowerCase().contains(q) ||
                  p.mobile.contains(q) ||
                  p.hospitalRef.toLowerCase().contains(q))
              .toList();
          return ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 96), children: [
            TextField(
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search), hintText: 'Name, mobile or hospital no.'),
              onChanged: (v) => setState(() => query = v),
            ),
            const SizedBox(height: 8),
            for (final p in filtered)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                      backgroundColor: CC.tealSoft,
                      child: Text(p.name.isEmpty ? '?' : p.name[0],
                          style: const TextStyle(color: CC.teal))),
                  title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                      '${p.mobile} · ${p.district} · ${p.language.englishName}${p.isSynthetic ? ' · SYNTHETIC' : ''}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await openPatient(context, p.id!);
                    if (mounted) setState(_load);
                  },
                ),
              ),
          ]);
        },
      ),
    );
  }
}
