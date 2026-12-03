# Test report

## Execution status: NOT YET RUN

The tests below were written with the code, but **none has been executed**. The build
environment had no access to Flutter, pub.dev or the Android SDK. Do not cite any result
until CI or a local `flutter test` has produced `test-report.txt`. Fill in the results
column from that file.

How to run: `flutter test --reporter expanded` (Linux needs `libsqlite3-dev`).
The device flow test runs with `flutter test integration_test/app_flow_test.dart -d <device>`.

## Coverage against the specification (§15)

| Spec requirement | Test(s) | Result |
|---|---|---|
| 8 synthetic profiles: mech aortic, mech mitral, bio aortic, mitral repair, CABG, combined, AF on OAC, no-OAC | `repository_test: demo data covers the 8 synthetic profiles`; seed | _pending_ |
| Below-range result | `inr_engine_test: below range`; `repository_test: within / below / above / critical` | _pending_ |
| Within-range result (inclusive bounds) | `inr_engine_test: within range` | _pending_ |
| Above-range result | `inr_engine_test: above range` | _pending_ |
| Critical result (plan threshold only) | `inr_engine_test: critical high…`, `critical low` | _pending_ |
| Missing therapeutic range | `inr_engine_test: no approved plan…` (4 cases); `repository_test: missing therapeutic range` | _pending_ |
| Unverified result | `repository_test`: patient entry is `pending`; `clinician verification updates status` | _pending_ |
| Invalid result | `inr_engine_test: invalid text`, `implausible number`, `future date`; `repository_test: invalid and duplicate…` | _pending_ |
| Duplicate submission | `inr_engine_test: duplicate submission rejected`; repository test | _pending_ |
| Per-patient ranges (no universal range) | `inr_engine_test: target ranges are per patient` | _pending_ |
| Every language | `i18n_test`: key parity, placeholder parity, non-empty, engine-emitted keys present in all 4 languages; Hindi-in/Hindi-out; Kumaoni + Hindi companion widget test | _pending_ |
| Emergency symptom rules | `symptom_engine_test: emergency rules` (7 cases), same-day (9), soon, precedence | _pending_ |
| No patient can access another patient | `repository_test: a patient cannot read another patient`; denials audited | _pending_ |
| Patients cannot modify INR plans | `repository_test: a patient cannot modify the clinician INR plan or prescription` | _pending_ |
| Caregiver authorisation | `repository_test: caregiver: only linked patient, only while authorised` | _pending_ |
| Consent withdrawal | `repository_test: withdrawn core consent blocks new submissions` | _pending_ |
| Audit integrity | `repository_test: hash chain verifies and detects tampering` | _pending_ |
| Erasure | `repository_test`: full and retention-mode erasure | _pending_ |
| Backup / restore | `repository_test: backup round-trip restores all data` | _pending_ |
| Lockout | `repository_test: wrong PIN counts down then locks` | _pending_ |
| End-to-end patient flow | `integration_test/app_flow_test.dart` (device) | _pending_ |

## Manual test script (clinical walk-through, after install)
1. Load demo data. Sign in as patient 1 (Garhwali): the home screen shows INR 3.4 *above
   range*, Garhwali text and Hindi companion lines.
2. Patient 4: enter INR 2.5. The result shows *Range not set by clinic*, with no high/low
   wording.
3. Patient 6 (plan 2.0–3.0, critical high 5.0): enter 9.5. The app asks for confirmation,
   then shows *Very high – urgent* with the contact-now and emergency instructions.
4. Symptom check as patient 5: *fainted = yes* gives an emergency screen with a 108 button.
5. Sign in as clinician: the dashboard shows patient 2 critical, 4 missing plan,
   7 overdue, 1 symptom. Verify and reject results. Create a plan for patient 4. Confirm
   that patient 4's next entry is now interpreted.
6. As patient 2, revoke caregiver access. The caregiver login is then refused.
7. Admin → Verify audit chain: intact.
8. Leave the app idle for 5 minutes as clinician: it signs out automatically.
