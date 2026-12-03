import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../domain/inr_engine.dart';
import '../../domain/models.dart';
import '../../domain/timeline.dart';
import '../../services/notification_service.dart';
import '../common/widgets.dart';
import 'help_screens.dart';
import 'inr_screens.dart';
import 'medicines_screen.dart';
import 'profile_screens.dart';
import 'reports_screen.dart';

class PatientShell extends StatefulWidget {
  const PatientShell({super.key});
  @override
  State<PatientShell> createState() => _PatientShellState();
}

class _PatientShellState extends State<PatientShell> {
  int index = 0;
  int version = 0; // forces a fresh data load each time a tab is opened

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleReminders());
  }

  Future<void> _scheduleReminders() async {
    final s = AppScope.read(context);
    final session = s.session;
    if (session == null) return;
    final pid = session.patientId!;
    try {
      final consent = await s.repo.hasConsent(pid, ConsentPurpose.reminders);
      final meds = await s.repo.listMedications(session, pid);
      final summary = await s.repo.getSummary(session, pid);
      final appts = await s.repo.listAppointments(session, pid, upcomingOnly: true);
      if (consent) await NotificationService.instance.requestPermission();
      await NotificationService.instance.rescheduleForPatient(
        t: s.t,
        medications: meds,
        nextInrDate: summary.nextInrDate,
        appointments: appts,
        remindersConsented: consent,
      );
    } catch (_) {
      // Reminder scheduling must never block the patient from using the app.
    }
  }

  void goTo(int i) => setState(() {
        index = i;
        version++;
      });

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    final k = ValueKey('$index-$version');
    final Widget page = switch (index) {
      0 => PatientHomeScreen(key: k, onOpenTab: goTo),
      1 => InrScreen(key: k),
      2 => ReportsScreen(key: k),
      3 => MedicinesScreen(key: k),
      _ => ProfileScreen(key: k),
    };
    return Scaffold(
      body: SafeArea(child: page),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: goTo,
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home_rounded),
              label: t.get('nav.home')),
          NavigationDestination(
              icon: const Icon(Icons.water_drop_outlined),
              selectedIcon: const Icon(Icons.water_drop_rounded),
              label: t.get('nav.inr')),
          NavigationDestination(
              icon: const Icon(Icons.description_outlined),
              selectedIcon: const Icon(Icons.description_rounded),
              label: t.get('nav.reports')),
          NavigationDestination(
              icon: const Icon(Icons.medication_outlined),
              selectedIcon: const Icon(Icons.medication_rounded),
              label: t.get('nav.medicines')),
          NavigationDestination(
              icon: const Icon(Icons.person_outline_rounded),
              selectedIcon: const Icon(Icons.person_rounded),
              label: t.get('nav.profile')),
        ],
      ),
    );
  }
}

/// Status of the patient's latest INR for display.
(AlertLevel, String) inrStatus(PatientSummary sm, Strings t) {
  if (sm.profile?.anticoagulationDecision == AnticoagulationDecision.notIndicated &&
      sm.plan == null) {
    return (AlertLevel.ok, t.get('home.noInrNeeded'));
  }
  if (sm.plan == null) return (AlertLevel.info, t.get('home.inrPlanPending'));
  final r = sm.latestInr;
  if (r == null) return (AlertLevel.info, t.get('status.noResult'));
  return (CC.alertForClassification(r.classification), t.get('inr.class.${r.classification}'));
}

class PatientHomeScreen extends StatefulWidget {
  const PatientHomeScreen({super.key, required this.onOpenTab});
  final ValueChanged<int> onOpenTab;
  @override
  State<PatientHomeScreen> createState() => _PatientHomeScreenState();
}

class _PatientHomeScreenState extends State<PatientHomeScreen> {
  late Future<PatientSummary> future;
  AppLanguage? _lang;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = AppScope.of(context);
    if (_lang != s.language) {
      _lang = s.language;
      _load();
    }
  }

  void _load() {
    final s = AppScope.read(context);
    final session = s.session!;
    future = s.repo.getSummary(session, session.patientId!);
  }

  Future<void> _refresh() async {
    setState(_load);
    await future;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = s.t;
    return AsyncBuilder<PatientSummary>(
      future: future,
      builder: (context, sm) {
        final p = sm.patient;
        final prof = sm.profile;
        final (alert, statusText) = inrStatus(sm, t);
        final next = sm.nextInrDate;
        final overdue = isInrOverdue(next, DateTime.now());
        final tl = prof == null ? null : timelineFor(prof, DateTime.now());
        final instructions = [
          if ((sm.plan?.patientInstructions ?? '').trim().isNotEmpty)
            sm.plan!.patientInstructions.trim(),
          if ((sm.prescription?.instructions ?? '').trim().isNotEmpty)
            sm.prescription!.instructions.trim(),
        ];
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
            if (p.isSynthetic) ...[SyntheticBanner(t), const SizedBox(height: 8)],
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.get('home.greeting', {'name': p.name.split(' ').first}),
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          color: CC.navy, fontWeight: FontWeight.w800)),
                  if (s.session!.role == UserRole.caregiver)
                    Text(t.get('login.caregiver'),
                        style: const TextStyle(color: CC.teal)),
                ]),
              ),
              const Icon(Icons.favorite_rounded, color: CC.saffron, size: 34),
            ]),
            const SizedBox(height: 12),
            DraftLanguageNotice(t),

            // ---- INR status: one tap to My INR ----
            Card(
              color: CC.navy,
              child: InkWell(
                onTap: () => widget.onOpenTab(1),
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text(t.get('nav.inr'),
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 16, fontWeight: FontWeight.w600)),
                      const Spacer(),
                      const Icon(Icons.chevron_right_rounded, color: Colors.white),
                    ]),
                    const SizedBox(height: 4),
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(sm.latestInr == null ? '--' : t.inr(sm.latestInr!.value),
                          style: const TextStyle(
                              color: Colors.white, fontSize: 52, fontWeight: FontWeight.w800)),
                      const SizedBox(width: 12),
                      if (sm.latestInr != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(t.date(sm.latestInr!.sampleDate),
                              style: const TextStyle(color: Colors.white70, fontSize: 15)),
                        ),
                    ]),
                    StatusChip(alert, statusText, large: true),
                    const SizedBox(height: 12),
                    if (sm.plan != null)
                      Text(
                          '${t.get('home.inrTarget')}: '
                          '${t.get('inr.range', {'lo': t.inr(sm.plan!.lowerLimit), 'hi': t.inr(sm.plan!.upperLimit)})}',
                          style: const TextStyle(color: Colors.white, fontSize: 17)),
                    if (next != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${t.get('home.nextInr')}: ${t.date(next)}'
                          '${overdue ? '  (${t.get('inr.overdue')})' : ''}',
                          style: TextStyle(
                              color: overdue ? CC.saffron : Colors.white,
                              fontSize: 17,
                              fontWeight: overdue ? FontWeight.w800 : FontWeight.w400),
                        ),
                      ),
                  ]),
                ),
              ),
            ),

            // ---- Surgery ----
            if (prof != null)
              SectionCard(
                icon: Icons.favorite_border_rounded,
                title: t.get('home.mySurgery'),
                child: Column(children: [
                  LabelValue(t.get('profile.diagnosis'),
                      t.get('procedure.${prof.procedure.name}')),
                  LabelValue(t.get('home.surgeryDate'), t.date(prof.surgeryDate)),
                  if (prof.hasValve)
                    LabelValue(t.get('home.valve'),
                        '${t.get('valve.${prof.valvePosition.name}')} - ${t.get('prosthesis.${prof.prosthesisKind.name}')}'),
                  if (tl != null && tl.within90Days)
                    LabelValue(t.get('home.status'),
                        t.get('home.dayAfterDischarge', {'n': '${tl.dayNumber}'})),
                ]),
              ),

            // ---- Doctor's instructions ----
            if (instructions.isNotEmpty)
              SectionCard(
                icon: Icons.assignment_rounded,
                title: t.get('home.instructions'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: instructions
                      .map((i) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(i, style: const TextStyle(fontSize: 17)),
                          ))
                      .toList(),
                ),
              ),

            // ---- Next visit ----
            SectionCard(
              icon: Icons.event_rounded,
              title: t.get('home.nextVisit'),
              child: sm.nextAppointment == null
                  ? Text(t.get('home.noVisit'), style: const TextStyle(color: CC.muted))
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                          '${t.date(sm.nextAppointment!.dateTime)}  '
                          '${sm.nextAppointment!.dateTime.hour.toString().padLeft(2, '0')}:'
                          '${sm.nextAppointment!.dateTime.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      Text('${sm.nextAppointment!.place} - ${sm.nextAppointment!.purpose}'),
                    ]),
            ),

            // ---- Quick actions ----
            const SizedBox(height: 6),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: CC.teal),
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const SymptomCheckScreen())),
              icon: const Icon(Icons.health_and_safety_rounded),
              label: Text(t.get('home.checkSymptoms')),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const MessagesScreen())),
              icon: const Icon(Icons.chat_rounded),
              label: Text(t.get('home.askTeam')),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: prof == null
                  ? null
                  : () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => TimelineScreen(profile: prof))),
              icon: const Icon(Icons.timeline_rounded),
              label: Text(t.get('home.timeline')),
            ),
            const SizedBox(height: 12),

            // ---- Emergency ----
            EmergencyCard(t,
                contactName: p.emergencyContactName, contactPhone: p.emergencyContactPhone),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const HelpScreen())),
              icon: const Icon(Icons.support_rounded),
              label: Text(t.get('home.getHelp')),
            ),
          ]),
        );
      },
    );
  }
}
