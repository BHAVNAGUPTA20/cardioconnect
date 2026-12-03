import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../domain/inr_engine.dart';
import '../../domain/models.dart';
import '../common/widgets.dart';

class _MedsData {
  _MedsData(this.rx, this.meds, this.logs);
  final AnticoagPrescription? rx;
  final List<Medication> meds;
  final List<DoseLog> logs;
}

String fmtMg(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '');

class MedicinesScreen extends StatefulWidget {
  const MedicinesScreen({super.key});
  @override
  State<MedicinesScreen> createState() => _MedicinesScreenState();
}

class _MedicinesScreenState extends State<MedicinesScreen> {
  late Future<_MedsData> future;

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
      final rx = await s.repo.getActivePrescription(session, pid);
      final meds = await s.repo.listMedications(session, pid);
      final logs = await s.repo.listDoseLogs(session, pid,
          since: DateTime.now().subtract(const Duration(days: 6)));
      return _MedsData(rx, meds, logs);
    })();
  }

  Future<void> _log(Medication m, bool taken) async {
    final s = AppScope.read(context);
    try {
      await s.repo.logDose(s.session!, s.session!.patientId!, m.id!, DateTime.now(), taken);
      if (!mounted) return;
      showSnack(context, s.t.get('meds.recorded'));
      if (!taken) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            content: SafetyMessages(const ['meds.missedHelp'], s.t),
            actions: [
              FilledButton(
                  onPressed: () => Navigator.pop(ctx), child: Text(s.t.get('common.ok')))
            ],
          ),
        );
      }
      if (mounted) setState(_load);
    } on ConsentRequired {
      if (mounted) showSnack(context, s.t.get('onboard.privacy.mustAgree'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    return Scaffold(
      appBar: AppBar(title: Text(t.get('meds.title'))),
      body: AsyncBuilder<_MedsData>(
        future: future,
        builder: (context, d) {
          final today = dateOnly(DateTime.now());
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            _AnticoagCard(rx: d.rx, t: t),
            SectionCard(
              icon: Icons.medication_rounded,
              title: t.get('meds.list'),
              child: d.meds.isEmpty
                  ? Text(t.get('meds.empty'))
                  : Column(
                      children: d.meds.map((m) {
                        final todayLog = d.logs
                            .where((l) => l.medicationId == m.id && sameDay(l.date, today))
                            .toList();
                        final week = d.logs.where((l) => l.medicationId == m.id).toList();
                        final taken = week.where((l) => l.taken).length;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Icon(
                                  m.isAnticoagulant
                                      ? Icons.water_drop_rounded
                                      : Icons.medication_liquid_rounded,
                                  color: m.isAnticoagulant ? CC.red : CC.teal),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text('${m.name}  ${m.dose}',
                                    style: const TextStyle(
                                        fontSize: 18, fontWeight: FontWeight.w700)),
                              ),
                            ]),
                            Text('${m.frequency}${m.timing.isEmpty ? '' : ' - ${m.timing}'}'),
                            if (m.instructions.isNotEmpty)
                              Text(m.instructions, style: const TextStyle(color: CC.muted)),
                            if (m.reminderTimes.isNotEmpty)
                              Text(t.get('meds.reminderAt', {'times': m.reminderTimes.join(', ')}),
                                  style: const TextStyle(fontSize: 13, color: CC.muted)),
                            const SizedBox(height: 6),
                            if (todayLog.isNotEmpty)
                              StatusChip(
                                  todayLog.first.taken ? AlertLevel.ok : AlertLevel.contactToday,
                                  todayLog.first.taken ? t.get('meds.taken') : t.get('meds.missed'))
                            else ...[
                              Text(t.get('meds.todayQuestion'),
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                              const SizedBox(height: 6),
                              Row(children: [
                                Expanded(
                                  child: FilledButton(
                                    style: FilledButton.styleFrom(
                                        backgroundColor: CC.okGreen,
                                        minimumSize: const Size.fromHeight(48)),
                                    onPressed: () => _log(m, true),
                                    child: Text(t.get('meds.taken')),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                        minimumSize: const Size.fromHeight(48)),
                                    onPressed: () => _log(m, false),
                                    child: Text(t.get('meds.missed')),
                                  ),
                                ),
                              ]),
                            ],
                            if (week.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                    t.get('meds.adherence7',
                                        {'taken': '$taken', 'total': '${week.length}'}),
                                    style: const TextStyle(fontSize: 13, color: CC.muted)),
                              ),
                            const Divider(),
                          ]),
                        );
                      }).toList(),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: SafetyMessages(const ['meds.missedHelp'], t),
            ),
          ]);
        },
      ),
    );
  }
}

class _AnticoagCard extends StatelessWidget {
  const _AnticoagCard({required this.rx, required this.t});
  final AnticoagPrescription? rx;
  final Strings t;

  @override
  Widget build(BuildContext context) {
    final r = rx;
    if (r == null) {
      return SectionCard(
        icon: Icons.water_drop_rounded,
        title: t.get('meds.anticoag.title'),
        child: Text(t.get('meds.anticoag.none')),
      );
    }
    final todayIdx = DateTime.now().weekday; // 1..7
    return SectionCard(
      icon: Icons.water_drop_rounded,
      title: '${t.get('meds.anticoag.title')}: ${r.drug}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration:
              BoxDecoration(color: CC.saffronSoft, borderRadius: BorderRadius.circular(14)),
          child: Text(t.get('meds.todaysDose', {'mg': fmtMg(r.doseFor(DateTime.now()))}),
              style: const TextStyle(
                  fontSize: 24, fontWeight: FontWeight.w800, color: CC.navyDeep)),
        ),
        const SizedBox(height: 10),
        Text(t.get('meds.anticoag.weekly'), style: const TextStyle(color: CC.muted)),
        const SizedBox(height: 6),
        Row(
          children: List.generate(7, (i) {
            final isToday = i + 1 == todayIdx;
            return Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: isToday ? CC.navy : CC.greySoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(children: [
                  Text(t.get('meds.day.${i + 1}'),
                      style: TextStyle(
                          fontSize: 12, color: isToday ? Colors.white : CC.muted)),
                  Text(fmtMg(r.weeklyDoseMg[i]),
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: isToday ? Colors.white : CC.ink)),
                ]),
              ),
            );
          }),
        ),
        const SizedBox(height: 10),
        if (r.tabletStrength.isNotEmpty) Text(r.tabletStrength),
        Text(t.get('meds.anticoag.effective', {'date': t.date(r.effectiveFrom)})),
        Text(t.get('meds.anticoag.by', {'name': r.prescribedBy}),
            style: const TextStyle(color: CC.muted)),
        if (r.instructions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(r.instructions, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: CC.redSoft, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            const Icon(Icons.lock_rounded, color: CC.red, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(t.get('meds.doNotChange'))),
          ]),
        ),
      ]),
    );
  }
}
