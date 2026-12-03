import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/security.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../domain/models.dart';
import '../../services/backup_service.dart';
import '../common/widgets.dart';
import '../onboarding/onboarding.dart';
import 'help_screens.dart';

class _ProfileData {
  _ProfileData(this.patient, this.profile);
  final Patient patient;
  final SurgicalProfile? profile;
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<_ProfileData> future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final s = AppScope.read(context);
    final session = s.session!;
    future = (() async => _ProfileData(
          await s.repo.getPatient(session, session.patientId!),
          await s.repo.getProfile(session, session.patientId!),
        ))();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = s.t;
    final isPatient = s.session?.role == UserRole.patient;
    return Scaffold(
      appBar: AppBar(title: Text(t.get('profile.title'))),
      body: AsyncBuilder<_ProfileData>(
        future: future,
        builder: (context, d) {
          final p = d.patient;
          final prof = d.profile;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            SectionCard(
              icon: Icons.person_rounded,
              title: t.get('profile.personal'),
              child: Column(children: [
                LabelValue(t.get('login.patient'), p.name),
                LabelValue(t.get('profile.age'), '${p.ageOn(DateTime.now())}'),
                LabelValue(t.get('login.mobile'), p.mobile),
                LabelValue(t.get('profile.district'), '${p.district} ${p.pinCode}'),
                LabelValue(t.get('profile.hospitalRef'), p.hospitalRef),
                LabelValue(t.get('profile.emergencyContact'),
                    '${p.emergencyContactName} ${p.emergencyContactPhone}'),
                const SizedBox(height: 6),
                Text(t.get('profile.correctionNote'),
                    style: const TextStyle(fontSize: 13, color: CC.muted)),
              ]),
            ),
            if (prof != null)
              SectionCard(
                icon: Icons.favorite_rounded,
                title: t.get('profile.surgery'),
                child: Column(children: [
                  LabelValue(t.get('home.mySurgery'), t.get('procedure.${prof.procedure.name}')),
                  LabelValue(t.get('profile.diagnosis'), prof.primaryDiagnosis),
                  LabelValue(t.get('home.surgeryDate'), t.date(prof.surgeryDate)),
                  LabelValue(t.get('profile.discharge'), t.date(prof.dischargeDate)),
                  if (prof.hasValve)
                    LabelValue(t.get('home.valve'),
                        '${t.get('valve.${prof.valvePosition.name}')} - ${t.get('prosthesis.${prof.prosthesisKind.name}')}'
                        '${prof.prosthesisModel.isEmpty ? '' : ' (${prof.prosthesisModel})'}'),
                  LabelValue(t.get('profile.doctor'), prof.treatingClinician),
                ]),
              ),
            SectionCard(
              icon: Icons.translate_rounded,
              title: t.get('profile.language'),
              child: LanguagePicker(selected: s.language, onSelect: (l) => s.setLanguage(l)),
            ),
            SectionCard(
              icon: Icons.text_fields_rounded,
              title: t.get('profile.textSize'),
              child: SegmentedButton<double>(
                segments: [
                  ButtonSegment(value: 1.0, label: Text(t.get('profile.textSize.normal'))),
                  ButtonSegment(value: 1.2, label: Text(t.get('profile.textSize.large'))),
                  ButtonSegment(value: 1.4, label: Text(t.get('profile.textSize.extraLarge'))),
                ],
                selected: {s.textScale},
                onSelectionChanged: (v) => s.setTextScale(v.first),
              ),
            ),
            if (p.caregiverName.isNotEmpty)
              SectionCard(
                icon: Icons.family_restroom_rounded,
                title: t.get('profile.caregiver'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.get('profile.caregiverName', {'name': p.caregiverName})),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: p.caregiverAuthorised,
                    title: Text(t.get('consent.caregiverAccess.body')),
                    onChanged: isPatient
                        ? (v) async {
                            await s.repo.setCaregiverAuthorisation(s.session!, p.id!, v);
                            if (mounted) setState(_load);
                          }
                        : null,
                  ),
                ]),
              ),
            Card(
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.chat_rounded, color: CC.teal),
                  title: Text(t.get('profile.messages')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const MessagesScreen())),
                ),
                ListTile(
                  leading: const Icon(Icons.health_and_safety_rounded, color: CC.teal),
                  title: Text(t.get('profile.symptomHistory')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const SymptomHistoryScreen())),
                ),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_rounded, color: CC.teal),
                  title: Text(t.get('profile.privacy')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const PrivacyScreen())),
                ),
                ListTile(
                  leading: const Icon(Icons.password_rounded, color: CC.teal),
                  title: Text(t.get('profile.changePin')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const ChangePinScreen())),
                ),
                ListTile(
                  leading: const Icon(Icons.logout_rounded, color: CC.red),
                  title: Text(t.get('profile.logout'),
                      style: const TextStyle(color: CC.red, fontWeight: FontWeight.w700)),
                  onTap: () => s.signOut(),
                ),
              ]),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text('CardioConnect 0.1.0 - prototype, not a certified medical device',
                  style: TextStyle(fontSize: 12, color: CC.muted.withValues(alpha: 0.8))),
            ),
          ]);
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Privacy centre (DPDP rights)
// ---------------------------------------------------------------------------

class _PrivacyData {
  _PrivacyData(this.consents, this.requests);
  final Map<ConsentPurpose, ConsentRecord?> consents;
  final List<PrivacyRequest> requests;
}

class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});
  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  late Future<_PrivacyData> future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final s = AppScope.read(context);
    final session = s.session!;
    final pid = session.patientId!;
    future = (() async => _PrivacyData(
          await s.repo.getConsents(session, pid),
          await s.repo.listPrivacyRequests(session, patientId: pid),
        ))();
  }

  Future<void> _toggle(ConsentPurpose p, bool grant) async {
    final s = AppScope.read(context);
    final t = s.t;
    if (!grant && p == ConsentPurpose.coreCare) {
      final ok = await confirmDialog(context,
          title: t.get('privacy.withdraw'),
          body: t.get('privacy.withdrawCoreWarning'),
          yes: t.get('privacy.withdraw'),
          no: t.get('common.cancel'));
      if (!ok) return;
    }
    try {
      await s.repo.setConsent(s.session!, s.session!.patientId!, p, grant);
    } on AccessDenied {
      if (mounted) showSnack(context, t.get('common.error'), error: true);
    }
    if (mounted) setState(_load);
  }

  Future<void> _newRequest(PrivacyRequestType type) async {
    final s = AppScope.read(context);
    final t = s.t;
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.get('privacy.req.${type.name}')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (type == PrivacyRequestType.erasure)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(t.get('privacy.retentionNote'),
                  style: const TextStyle(color: CC.muted)),
            ),
          TextField(
              controller: ctl,
              maxLines: 4,
              decoration: InputDecoration(hintText: t.get('privacy.req.details'))),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: Text(t.get('common.cancel'))),
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(100, 48)),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t.get('common.submit'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await s.repo.createPrivacyRequest(s.session!, s.session!.patientId!, type, ctl.text);
      if (mounted) showSnack(context, t.get('privacy.req.sent'));
    } on AccessDenied {
      if (mounted) showSnack(context, t.get('common.error'), error: true);
    }
    if (mounted) setState(_load);
  }

  Future<void> _export() async {
    final s = AppScope.read(context);
    final t = s.t;
    final ok = await confirmDialog(context,
        title: t.get('privacy.exportMine'),
        body: t.get('privacy.exportWarning'),
        yes: t.get('common.ok'),
        no: t.get('common.cancel'));
    if (!ok) return;
    try {
      await exportMyData(s.repo, s.session!, s.session!.patientId!);
    } catch (e) {
      if (mounted) showSnack(context, t.get('common.error'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = s.t;
    final isPatient = s.session?.role == UserRole.patient;
    return Scaffold(
      appBar: AppBar(title: Text(t.get('privacy.title'))),
      body: AsyncBuilder<_PrivacyData>(
        future: future,
        builder: (context, d) => ListView(padding: const EdgeInsets.all(16), children: [
          SectionCard(
            icon: Icons.lock_rounded,
            title: t.get('privacy.notice'),
            child: Text(t.get('onboard.privacy.body')),
          ),
          SectionCard(
            icon: Icons.fact_check_rounded,
            title: t.get('privacy.consents'),
            child: Column(
              children: ConsentPurpose.values.map((p) {
                final rec = d.consents[p];
                final granted = rec?.granted ?? false;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(
                          child: Text(t.get('consent.${p.name}.title'),
                              style: const TextStyle(fontWeight: FontWeight.w700))),
                      Text(granted ? t.get('privacy.granted') : t.get('privacy.withdrawn'),
                          style: TextStyle(
                              color: granted ? CC.okGreen : CC.grey,
                              fontWeight: FontWeight.w600)),
                    ]),
                    Text(t.get('consent.${p.name}.body'),
                        style: const TextStyle(fontSize: 14, color: CC.muted)),
                    if (rec != null)
                      Text(fmtDateTime(rec.timestamp),
                          style: const TextStyle(fontSize: 12, color: CC.muted)),
                    if (isPatient)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => _toggle(p, !granted),
                          child: Text(granted ? t.get('privacy.withdraw') : t.get('privacy.grant')),
                        ),
                      ),
                    const Divider(),
                  ]),
                );
              }).toList(),
            ),
          ),
          SectionCard(
            icon: Icons.assignment_ind_rounded,
            title: t.get('privacy.requests'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (isPatient) ...[
                for (final type in PrivacyRequestType.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton(
                        onPressed: () => _newRequest(type),
                        child: Text(t.get('privacy.req.${type.name}'))),
                  ),
                FilledButton.icon(
                  onPressed: _export,
                  icon: const Icon(Icons.download_rounded),
                  label: Text(t.get('privacy.exportMine')),
                ),
              ] else
                OutlinedButton(
                    onPressed: () => _newRequest(PrivacyRequestType.grievance),
                    child: Text(t.get('privacy.req.grievance'))),
              const SizedBox(height: 12),
              for (final r in d.requests)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.get('privacy.req.${r.type.name}')),
                  subtitle: Text('${fmtDateTime(r.createdAt)}\n${r.resolution}'),
                  trailing: Text(t.get('privacy.status.${r.status.name}'),
                      style: const TextStyle(fontWeight: FontWeight.w700, color: CC.teal)),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Change PIN (all roles)
// ---------------------------------------------------------------------------

class ChangePinScreen extends StatefulWidget {
  const ChangePinScreen({super.key});
  @override
  State<ChangePinScreen> createState() => _ChangePinScreenState();
}

class _ChangePinScreenState extends State<ChangePinScreen> {
  final oldCtl = TextEditingController();
  final newCtl = TextEditingController();
  String? error;

  Future<void> _save() async {
    final s = AppScope.read(context);
    final t = s.t;
    if (!isAcceptablePin(newCtl.text)) {
      setState(() => error = t.get('pin.err.weak'));
      return;
    }
    try {
      await s.repo.changePin(s.session!, oldCtl.text, newCtl.text);
      if (!mounted) return;
      showSnack(context, t.get('pin.changed'));
      Navigator.pop(context);
    } on ValidationFailed catch (e) {
      setState(() => error = e.problems.join(' '));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    return Scaffold(
      appBar: AppBar(title: Text(t.get('profile.changePin'))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        TextField(
            controller: oldCtl,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: InputDecoration(labelText: t.get('pin.old'))),
        TextField(
            controller: newCtl,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: InputDecoration(labelText: t.get('pin.new'))),
        if (error != null) Text(error!, style: const TextStyle(color: CC.red)),
        const SizedBox(height: 12),
        FilledButton(onPressed: _save, child: Text(t.get('common.save'))),
      ]),
    );
  }
}
