// Clinician-only reference information per procedure category.
//
// DESIGN RULES
//  * Written in our own words as orientation only. It is NOT a copy of any
//    guideline table.
//  * Contains NO numeric INR targets. Targets are entered per patient by an
//    authorised clinician after consulting the current guideline text and the
//    institutional protocol. The app never infers a target from this module.
//  * Every entry is marked "verify against source" and carries a content
//    version. Institutions add their own protocol notes (stored in the DB and
//    audited) through the reference screen.

const String kReferenceContentVersion = 'REF-2026.12-draft';
const String kReferenceReviewedNote =
    'Content drafted Dec 2026 for prototype use. Not yet reviewed by the '
    'clinical governance committee. Verify every statement against the '
    'primary guideline before use.';

class GuidelineSource {
  const GuidelineSource(this.short, this.citation);
  final String short;
  final String citation;
}

const esc2025 = GuidelineSource(
  'ESC/EACTS 2025 VHD',
  'Praz F, Borger MA, Lanz J, et al. 2025 ESC/EACTS Guidelines for the '
      'management of valvular heart disease. Eur Heart J 2025; '
      'doi:10.1093/eurheartj/ehaf194 (also Eur J Cardiothorac Surg 2025; '
      'doi:10.1093/ejcts/ezaf276).',
);
const esc2021 = GuidelineSource(
  'ESC/EACTS 2021 VHD',
  'Vahanian A, Beyersdorf F, Praz F, et al. 2021 ESC/EACTS Guidelines for '
      'the management of valvular heart disease. Eur Heart J 2022;43:561-632. '
      '(Superseded by the 2025 guideline; listed for historical comparison.)',
);
const acc2020 = GuidelineSource(
  'ACC/AHA 2020 VHD',
  'Otto CM, Nishimura RA, Bonow RO, et al. 2020 ACC/AHA Guideline for the '
      'Management of Patients With Valvular Heart Disease. Circulation '
      '2021;143:e72-e227.',
);
const institutional = GuidelineSource(
  'Institutional protocol',
  'Local anticoagulation protocol of the treating institution. Enter its '
      'title, version and approval date in the institutional note.',
);

class ProcedureReference {
  const ProcedureReference({
    required this.key,
    required this.title,
    required this.routineAnticoagulation,
    required this.possibleIndications,
    required this.targetModifiers,
    required this.individualPrescriptionRequired,
    required this.notes,
    required this.sources,
  });

  final String key;
  final String title;
  final String routineAnticoagulation;
  final List<String> possibleIndications;
  final List<String> targetModifiers;
  final bool individualPrescriptionRequired;
  final String notes;
  final List<GuidelineSource> sources;
}

const List<String> _commonModifiers = [
  'Valve position (mitral and tricuspid carry higher thrombotic risk than aortic)',
  'Prosthesis model and its thrombogenicity (check the guideline table and the manufacturer labelling)',
  'Atrial fibrillation',
  'Previous thromboembolism',
  'Left ventricular systolic dysfunction',
  'Mitral stenosis of any degree',
  'Hypercoagulable state',
  'Bleeding risk, age, renal and hepatic function, drug interactions',
  'Pregnancy or planned pregnancy (needs a specialist plan)',
  'Reliability of INR monitoring access (remote residence)',
];

const List<ProcedureReference> kProcedureReferences = [
  ProcedureReference(
    key: 'mech_aortic',
    title: 'Mechanical aortic valve',
    routineAnticoagulation:
        'Yes. Lifelong vitamin K antagonist (VKA). DOACs are contraindicated '
        'with mechanical valves.',
    possibleIndications: [
      'Mechanical prosthesis itself (lifelong)',
      'Concomitant AF or other thromboembolic indication',
    ],
    targetModifiers: _commonModifiers,
    individualPrescriptionRequired: true,
    notes:
        'The guidelines set the target by prosthesis thrombogenicity and by '
        'patient risk factors. Some newer prostheses have trial- or '
        'label-based lower targets in some guidelines. Look up the current '
        'table and enter the target explicitly. The app will not suggest one.',
    sources: [esc2025, acc2020, institutional],
  ),
  ProcedureReference(
    key: 'mech_mitral',
    title: 'Mechanical mitral valve',
    routineAnticoagulation:
        'Yes. Lifelong VKA. DOACs are contraindicated.',
    possibleIndications: [
      'Mechanical prosthesis (lifelong)',
      'AF and left atrial enlargement, which are common in this group',
    ],
    targetModifiers: _commonModifiers,
    individualPrescriptionRequired: true,
    notes:
        'The mitral position is generally treated as higher thrombotic risk '
        'than aortic, so guideline targets are usually higher. Confirm the '
        'exact value from the current source and the institutional protocol.',
    sources: [esc2025, acc2020, institutional],
  ),
  ProcedureReference(
    key: 'mech_tricuspid',
    title: 'Mechanical tricuspid valve',
    routineAnticoagulation:
        'Yes. Lifelong VKA. Mechanical tricuspid prostheses are uncommon and '
        'carry a high thrombosis risk.',
    possibleIndications: ['Mechanical prosthesis (lifelong)'],
    targetModifiers: _commonModifiers,
    individualPrescriptionRequired: true,
    notes:
        'Evidence is limited. Needs a specialist-defined individual plan.',
    sources: [esc2025, acc2020, institutional],
  ),
  ProcedureReference(
    key: 'bio_valve',
    title: 'Biological (bioprosthetic) valve replacement',
    routineAnticoagulation:
        'No lifelong anticoagulation for the prosthesis alone. Early '
        'postoperative antithrombotic therapy (VKA, other OAC or '
        'antiplatelet) is individualised and depends on position and '
        'patient factors.',
    possibleIndications: [
      'Early postoperative period (often the first ~3 months; position-dependent)',
      'Atrial fibrillation (DOAC may be considered after the early period where guidelines allow)',
      'Other independent OAC indication (VTE, LV thrombus)',
    ],
    targetModifiers: _commonModifiers,
    individualPrescriptionRequired: true,
    notes:
        'The 2021 ESC/EACTS guideline suggested considering a VKA for the '
        'first 3 months after a surgical mitral or tricuspid bioprosthesis. '
        'For an aortic bioprosthesis it suggested low-dose aspirin or a VKA. '
        'The 2025 update emphasises individualisation. Check the current text '
        'before setting a plan, and record the planned stop date.',
    sources: [esc2025, esc2021, acc2020, institutional],
  ),
  ProcedureReference(
    key: 'repair',
    title: 'Valve repair (mitral / aortic / tricuspid)',
    routineAnticoagulation:
        'Not routinely lifelong. Short-term early postoperative therapy after '
        'mitral repair with an annuloplasty ring/band is practice-dependent '
        '(VKA or antiplatelet).',
    possibleIndications: [
      'Early postoperative period after ring annuloplasty (institution-dependent)',
      'Atrial fibrillation',
      'Other independent OAC indication',
    ],
    targetModifiers: _commonModifiers,
    individualPrescriptionRequired: true,
    notes:
        'Earlier ESC/EACTS editions suggested considering OAC for the first '
        '3 months after mitral repair. Practice varies. Confirm the current '
        'recommendation and the institutional protocol.',
    sources: [esc2025, esc2021, institutional],
  ),
  ProcedureReference(
    key: 'cabg',
    title: 'CABG',
    routineAnticoagulation:
        'No. Antiplatelet therapy is the standard. Anticoagulation only for '
        'a separate indication.',
    possibleIndications: [
      'Postoperative atrial fibrillation',
      'LV thrombus',
      'Venous thromboembolism',
    ],
    targetModifiers: [
      'Combined antiplatelet + anticoagulant bleeding risk',
      'Indication-specific guideline (AF / VTE)',
    ],
    individualPrescriptionRequired: true,
    notes:
        'Do not create an INR plan unless an anticoagulation indication has '
        'been documented. Refer to the current revascularisation and AF '
        'guidelines.',
    sources: [institutional],
  ),
  ProcedureReference(
    key: 'combined',
    title: 'Combined valve surgery + CABG / multiple valves',
    routineAnticoagulation:
        'Determined by the valve component(s) and any other indication. A '
        'mechanical valve in any position means lifelong VKA.',
    possibleIndications: [
      'Mechanical prosthesis',
      'Early period after bioprosthesis or repair',
      'AF',
    ],
    targetModifiers: _commonModifiers,
    individualPrescriptionRequired: true,
    notes:
        'With multiple prostheses the highest-risk position usually drives '
        'the target. Plan antiplatelet co-therapy explicitly.',
    sources: [esc2025, acc2020, institutional],
  ),
  ProcedureReference(
    key: 'aortic_surgery',
    title: 'Aortic surgery',
    routineAnticoagulation:
        'No, unless a mechanical valved conduit is used (e.g. Bentall with a '
        'mechanical valve, which is managed as a mechanical aortic valve) or '
        'there is another indication.',
    possibleIndications: ['Mechanical valved conduit', 'AF', 'Other'],
    targetModifiers: _commonModifiers,
    individualPrescriptionRequired: true,
    notes: 'Document the conduit type in the surgical profile.',
    sources: [esc2025, institutional],
  ),
  ProcedureReference(
    key: 'af',
    title: 'Atrial fibrillation with anticoagulation (any surgery)',
    routineAnticoagulation:
        'Per the AF guideline and the valve status. A VKA is required if a '
        'mechanical valve is present. After a bioprosthesis, a DOAC may be '
        'considered where guidelines allow.',
    possibleIndications: ['AF stroke-risk score per current AF guideline'],
    targetModifiers: _commonModifiers,
    individualPrescriptionRequired: true,
    notes:
        'An INR plan applies only if a VKA is chosen. If a DOAC is '
        'prescribed, record it under medicines. No INR plan is needed.',
    sources: [esc2025, institutional],
  ),
];
