# Production-readiness checklist

## Known limitations of this release
1. **Not yet compiled or run.** It was produced in an environment without Flutter or the
   Android SDK. Expect a few compile fixes on the first build.
2. **Single-device, offline.** There is no sync between the patient's phone and the
   clinic. The clinician module on the same device demonstrates the workflow only. A real
   service needs a backend; the repository interface is designed so that one can be
   swapped in.
3. **Drafts awaiting review:**
   * symptom rules (`SYM-RULES-0.1.0-DRAFT`)
   * reference module text (`REF-2026.12-draft`)
   * all translations; Garhwali and Kumaoni are only partially translated (256 keys per
     dialect still use Hindi placeholders)
4. The demo INR plans are placeholders.
5. Clinician screens are in English only.
6. Report attachments are not encrypted at app level and are not included in backups.
7. Backups are unencrypted JSON.
8. PIN-only authentication, with no OTP. PIN reset needs clinic staff.
9. Reminders use inexact alarms and may be a few minutes late. Some phone brands kill
   background alarms (battery optimisation), so patients may need to whitelist the app.
10. The time zone is fixed to Asia/Kolkata.
11. Proportion-in-range is a simple proportion, not Rosendaal time-in-therapeutic-range
    (TTR).
12. No accessibility audit (TalkBack) has been done. Large-text mode exists.
13. No acenocoumarol-specific content beyond a free-text drug name. Many Indian patients
    take acenocoumarol, so the clinic must set the plan accordingly.

## Clinical governance (before any real patient)
- [ ] Clinical safety officer named; hazard log (`docs/CLINICAL_SAFETY.md`) reviewed and owned
- [ ] Symptom rules reviewed and signed off by CTVS + cardiology; version bumped from DRAFT
- [ ] Patient INR messages reviewed for clinical accuracy and tone
- [ ] Reference module checked line-by-line against the 2025 ESC/EACTS VHD guideline,
      ACC/AHA guidance and the institutional anticoagulation SOP; institutional notes entered
- [ ] Policy on critical INR thresholds agreed; who responds, within what time, out of hours
- [ ] Escalation pathway when the app flags urgent: phone tree, out-of-hours cover
- [ ] Usability testing with elderly and low-literacy patients in each language
      (think-aloud, at least 5 per language)
- [ ] Hindi professionally translated; Garhwali and Kumaoni completed and validated by native
      speakers **and** clinicians; back-translation of all safety-critical keys; then
      `_meta.validated = true`
- [ ] Pilot protocol with ethics committee approval (and CTRI registration if run as a study)

## Regulatory
- [ ] Get regulatory advice on whether CardioConnect is Software as a Medical Device under
      the Medical Devices Rules 2017 (CDSCO) and on its risk class. Rule-based INR
      classification that drives patient action is likely to be in scope.
- [ ] Quality management system (ISO 13485) and software lifecycle (IEC 62304); risk
      management (ISO 14971); usability (IEC 62366-1), as applicable
- [ ] DPDP: complete every ❌/🟡 item in `PRIVACY_SECURITY_GAP_CHECKLIST.md`; legal review;
      DPO/grievance officer named
- [ ] Do not claim regulatory approval or clinical validation in any material until obtained

## Engineering
- [ ] Green CI: analyze, all tests, APK + AAB
- [ ] Release keystore created and stored safely (it cannot be recovered if lost)
- [ ] Backend: FastAPI + PostgreSQL, hosted in India; TLS; server-side RBAC; append-only audit
- [ ] Authentication: OTP login, device binding, staff password + 2FA, PIN reset flow
- [ ] App-level encryption of attachments; EXIF stripping
- [ ] Encrypted backups with key management; tested restore drill
- [ ] Crash reporting without personal data (self-hosted, or none)
- [ ] Penetration test (OWASP MASVS) and dependency audit
- [ ] TalkBack accessibility pass; minimum touch target 48 dp verified
- [ ] Test on low-end Android 8–10 phones with 2–3 GB RAM and on intermittent networks

## Play Store (only after the above)
- [ ] Play Console: Health apps declaration, Data safety form, privacy policy URL
- [ ] Target the current required API level
- [ ] Store listing in English and Hindi; no medical claims beyond what is cleared
