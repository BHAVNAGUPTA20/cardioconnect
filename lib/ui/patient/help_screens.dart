import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../domain/inr_engine.dart';
import '../../domain/language_detect.dart';
import '../../domain/models.dart';
import '../../domain/symptom_engine.dart';
import '../../domain/timeline.dart';
import '../common/widgets.dart';

// ---------------------------------------------------------------------------
// Get Help
// ---------------------------------------------------------------------------

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    return Scaffold(
      appBar: AppBar(title: Text(t.get('help.title'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          color: CC.redSoft,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.get('help.emergencyTitle'),
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w800, color: CC.red)),
              const SizedBox(height: 10),
              SafetyMessages(const ['help.sign1', 'help.sign2', 'help.sign3', 'help.sign4', 'help.sign5'],
                  t,
                  color: CC.red),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: CC.red),
                onPressed: () => dial('108'),
                icon: const Icon(Icons.call_rounded),
                label: Text(t.get('home.call108')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: CC.red),
                onPressed: () => dial('112'),
                icon: const Icon(Icons.call_rounded),
                label: Text(t.get('home.call112')),
              ),
              const SizedBox(height: 10),
              Text(t.get('help.dontWait'), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: CC.teal),
          onPressed: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => const SymptomCheckScreen())),
          icon: const Icon(Icons.health_and_safety_rounded),
          label: Text(t.get('help.symptomCheck')),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => const MessagesScreen())),
          icon: const Icon(Icons.chat_rounded),
          label: Text(t.get('help.askTeam')),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Symptom questionnaire (deterministic rules)
// ---------------------------------------------------------------------------

class SymptomCheckScreen extends StatefulWidget {
  const SymptomCheckScreen({super.key});
  @override
  State<SymptomCheckScreen> createState() => _SymptomCheckScreenState();
}

class _SymptomCheckScreenState extends State<SymptomCheckScreen> {
  final Map<SymptomId, bool?> present = {for (final s in SymptomId.values) s: null};
  final Map<SymptomId, bool?> followUp = {};
  final freeCtl = TextEditingController();
  bool busy = false;

  bool get complete =>
      present.values.every((v) => v != null) &&
      kFollowUpKey.keys.every((k) => present[k] != true || followUp[k] != null);

  Future<void> _submit() async {
    final s = AppScope.read(context);
    final t = s.t;
    final answers = {
      for (final id in SymptomId.values)
        id: SymptomAnswer(present: present[id] == true, followUp: followUp[id] == true),
    };
    setState(() => busy = true);
    try {
      final (assessment, _) = await s.repo.submitSymptoms(
        s.session!,
        s.session!.patientId!,
        answers,
        freeText: freeCtl.text.trim(),
        freeTextLanguage: s.language,
      );
      if (!mounted) return;
      await Navigator.pushReplacement(context,
          MaterialPageRoute(builder: (_) => SymptomResultScreen(assessment: assessment)));
    } on ConsentRequired {
      // Even without consent to store, show the safety guidance.
      final a = const SymptomEngine().assess(answers);
      if (!mounted) return;
      showSnack(context, t.get('onboard.privacy.mustAgree'), error: true);
      await Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => SymptomResultScreen(assessment: a)));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _yesNo(bool? value, ValueChanged<bool> onChanged) {
    final t = AppScope.of(context).t;
    return Row(children: [
      Expanded(
        child: _choice(t.get('common.yes'), value == true, () => onChanged(true), CC.red),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _choice(t.get('common.no'), value == false, () => onChanged(false), CC.okGreen),
      ),
    ]);
  }

  Widget _choice(String label, bool selected, VoidCallback onTap, Color color) {
    return Material(
      color: selected ? color.withValues(alpha: 0.12) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: selected ? color : const Color(0xFFDCD5C6), width: selected ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Center(
            child: Text(label,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: selected ? color : CC.ink)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    return Scaffold(
      appBar: AppBar(title: Text(t.get('sym.title'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(t.get('sym.intro'), style: const TextStyle(color: CC.muted)),
        const SizedBox(height: 6),
        Text(t.get('help.dontWait'), style: const TextStyle(fontWeight: FontWeight.w700, color: CC.red)),
        const SizedBox(height: 8),
        for (final id in SymptomId.values)
          SectionCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.get('sym.q.${id.name}'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              _yesNo(present[id], (v) => setState(() => present[id] = v)),
              if (present[id] == true && kFollowUpKey.containsKey(id)) ...[
                const SizedBox(height: 14),
                Text(t.get(kFollowUpKey[id]!),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                _yesNo(followUp[id], (v) => setState(() => followUp[id] = v)),
              ],
            ]),
          ),
        const SizedBox(height: 8),
        TextField(
          controller: freeCtl,
          maxLines: 3,
          decoration: InputDecoration(labelText: t.get('sym.freeText')),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: complete && !busy ? _submit : null,
          child: Text(t.get('sym.submit')),
        ),
      ]),
    );
  }
}

class SymptomResultScreen extends StatelessWidget {
  const SymptomResultScreen({super.key, required this.assessment});
  final SymptomAssessment assessment;

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    final alert = switch (assessment.level) {
      SymptomLevel.emergency => AlertLevel.urgent,
      SymptomLevel.sameDay => AlertLevel.contactToday,
      SymptomLevel.soon => AlertLevel.info,
      SymptomLevel.none => AlertLevel.ok,
    };
    final (fg, bg, icon) = CC.forAlert(alert);
    return Scaffold(
      appBar: AppBar(title: Text(t.get('sym.result.title'))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            Icon(icon, color: fg, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Text(t.get('sym.level.${assessment.level.name}'),
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: fg)),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        DraftLanguageNotice(t),
        SafetyMessages(assessment.messageKeys.skip(1).toList(), t, color: fg),
        if (assessment.level == SymptomLevel.emergency) ...[
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: CC.red),
            onPressed: () => dial('108'),
            icon: const Icon(Icons.call_rounded),
            label: Text(t.get('home.call108')),
          ),
          const SizedBox(height: 8),
        ],
        Text(t.get('sym.saved'), style: const TextStyle(color: CC.muted)),
        const SizedBox(height: 12),
        OutlinedButton(
            onPressed: () => Navigator.pop(context), child: Text(t.get('common.done'))),
      ]),
    );
  }
}

class SymptomHistoryScreen extends StatelessWidget {
  const SymptomHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = s.t;
    return Scaffold(
      appBar: AppBar(title: Text(t.get('profile.symptomHistory'))),
      body: AsyncBuilder<List<SymptomReportRecord>>(
        future: s.repo.listSymptomReports(s.session!, s.session!.patientId!),
        builder: (context, list) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (list.isEmpty) Center(child: Text(t.get('msg.empty'))),
            for (final r in list)
              Card(
                child: ListTile(
                  title: Text(t.get('sym.level.${r.level}')),
                  subtitle: Text([
                    fmtDateTime(r.submittedAt),
                    if (r.clinicianNote.isNotEmpty)
                      '${t.get('inr.clinicNote')}: ${r.clinicianNote}',
                  ].join('\n')),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Messages to the care team
// ---------------------------------------------------------------------------

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});
  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  late Future<List<CareMessage>> future;
  final ctl = TextEditingController();
  late AppLanguage msgLang;

  @override
  void initState() {
    super.initState();
    final s = AppScope.read(context);
    msgLang = s.language;
    _load();
  }

  void _load() {
    final s = AppScope.read(context);
    future = s.repo.listMessages(s.session!, s.session!.patientId!);
  }

  Future<void> _send() async {
    final s = AppScope.read(context);
    final t = s.t;
    final text = ctl.text.trim();
    if (text.isEmpty) return;
    var lang = msgLang;
    if (checkLanguage(text, msgLang) == LanguageCheck.askToConfirm) {
      final chosen = await showDialog<AppLanguage>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text(t.get('msg.confirmLang.title')),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(t.get('msg.confirmLang.body')),
            ),
            for (final l in AppLanguage.values)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, l),
                child: Text(l.nativeName, style: const TextStyle(fontSize: 18)),
              ),
          ],
        ),
      );
      if (chosen == null) return;
      lang = chosen;
    }
    try {
      await s.repo.sendMessage(s.session!, s.session!.patientId!, text, lang);
      ctl.clear();
      if (!mounted) return;
      showSnack(context, t.get('msg.sent'));
      setState(_load);
    } on ConsentRequired {
      if (mounted) showSnack(context, t.get('onboard.privacy.mustAgree'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    return Scaffold(
      appBar: AppBar(title: Text(t.get('msg.title'))),
      body: Column(children: [
        Expanded(
          child: AsyncBuilder<List<CareMessage>>(
            future: future,
            builder: (context, list) => ListView(padding: const EdgeInsets.all(16), children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration:
                    BoxDecoration(color: CC.amberSoft, borderRadius: BorderRadius.circular(14)),
                child: Text(t.get('msg.intro')),
              ),
              const SizedBox(height: 8),
              if (list.isEmpty)
                Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(child: Text(t.get('msg.empty')))),
              for (final m in list)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(m.text, style: const TextStyle(fontSize: 17)),
                      Text('${fmtDateTime(m.createdAt)} - ${m.language.nativeName}',
                          style: const TextStyle(fontSize: 12, color: CC.muted)),
                      const Divider(),
                      if (m.reply.isEmpty)
                        Text(t.get('msg.awaiting'), style: const TextStyle(color: CC.grey))
                      else ...[
                        Text(t.get('msg.reply', {'name': m.repliedBy ?? ''}),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, color: CC.teal)),
                        Text(m.reply, style: const TextStyle(fontSize: 17)),
                      ],
                    ]),
                  ),
                ),
            ]),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Column(children: [
              Row(children: [
                Text('${t.get('msg.language')}: '),
                DropdownButton<AppLanguage>(
                  value: msgLang,
                  items: AppLanguage.values
                      .map((l) => DropdownMenuItem(value: l, child: Text(l.nativeName)))
                      .toList(),
                  onChanged: (l) => setState(() => msgLang = l ?? msgLang),
                ),
              ]),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: ctl,
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(hintText: t.get('msg.hint')),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _send,
                  icon: const Icon(Icons.send_rounded),
                  iconSize: 28,
                ),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// 90-day timeline
// ---------------------------------------------------------------------------

class TimelineScreen extends StatelessWidget {
  const TimelineScreen({super.key, required this.profile});
  final SurgicalProfile profile;

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    final st = timelineFor(profile, DateTime.now());
    final next = st.next;
    return Scaffold(
      appBar: AppBar(title: Text(t.get('tl.title'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(t.get('home.dayAfterDischarge', {'n': '${st.dayNumber}'}),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: CC.navy)),
        const SizedBox(height: 12),
        for (final m in kMilestones)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Column(children: [
              Icon(
                st.isPast(m) ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                color: st.isPast(m) ? CC.okGreen : (m == next ? CC.saffron : CC.grey),
                size: 28,
              ),
              if (m != kMilestones.last)
                Container(width: 2, height: 70, color: const Color(0xFFDCD5C6)),
            ]),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${t.get(m.titleKey)}  ·  ${t.date(st.dateOf(m))}',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: m == next ? CC.saffron : CC.navy)),
                  if (m == next)
                    Text(t.get('tl.next'),
                        style: const TextStyle(color: CC.saffron, fontWeight: FontWeight.w600)),
                  Text(t.get(m.bodyKey)),
                ]),
              ),
            ),
          ]),
      ]),
    );
  }
}
