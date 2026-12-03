# CardioConnect

**Your heart. Your follow-up. In your language.**

An offline-first Android app (Flutter) for follow-up after cardiac surgery. Its focus is
**INR monitoring under clinician supervision**, for patients in India, including elderly
patients in remote Himalayan and rural areas.

> **Status: working prototype source code, not yet compiled.**
> The code, tests and Android project are complete. They have **not** been compiled or run:
> the environment that produced them could not reach the Flutter SDK, pub.dev or the
> Android SDK. The first build is still to be done, either by the included GitHub Actions
> pipeline (free) or on a local machine (steps below). Expect a small number of compile
> fixes on that first build.
> CardioConnect is **not** clinically validated, **not** a certified medical device and
> **not** approved by any regulator.

**No AI.** No LLM APIs, no cloud translation, no ECG/lab interpretation, no recurring
costs. All logic is deterministic rules and locally stored, pre-written text.

---

## 1. Release stages

| Stage | Meaning | Status |
|---|---|---|
| Working prototype | Source complete, builds, runs with synthetic data | **Source complete. First build pending** |
| Internally testable Android release | APK built and installed on test phones, all tests pass, clinical team walks through every screen | Next step |
| Production clinical application | Validated rules, professionally translated text, backend, security audit, governance, regulatory clearance | See `docs/PRODUCTION_READINESS.md` |
| Public Play Store release | Production plus Play Console health-app declarations, signed AAB, privacy policy URL | Not started |

---

## 2. Build the APK

### Option A: free cloud build (no installs)
1. Create a **private** GitHub repository and push this folder to it.
2. Open **Actions → CardioConnect CI**. The workflow runs `flutter analyze`, all tests,
   `flutter build apk --release` and `flutter build appbundle --release`.
3. Download `cardioconnect-apk`, `cardioconnect-aab` and `test-report` from the run's
   **Artifacts**.

### Option B: local build
Requirements: Flutter stable **≥ 3.27**, Android SDK (API 35), JDK 17.

```bash
flutter doctor                 # all Android items green
cd cardioconnect
flutter pub get
flutter analyze --no-fatal-infos --no-fatal-warnings
sudo apt-get install libsqlite3-dev   # Linux only, for repository tests
flutter test
flutter build apk --release    # build/app/outputs/flutter-apk/app-release.apk
flutter build appbundle --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```
`tool/build_android.sh` runs all of these steps in order.

Flutter creates `android/local.properties` and the Gradle wrapper jar automatically on the
first build.

**Signing.** Without `android/key.properties`, release builds are signed with the debug
key. That is fine for internal testing but not for distribution. For a distribution key:
```bash
keytool -genkey -v -keystore ~/cardioconnect.jks -keyalg RSA -keysize 2048 -validity 10000 -alias cardioconnect
```
Then create `android/key.properties` with `storePassword=`, `keyPassword=`,
`keyAlias=cardioconnect` and `storeFile=/full/path/cardioconnect.jks`. Never commit this file.

### Troubleshooting
* **SQLCipher build fails.** In `lib/data/db_open.dart`, replace the import with
  `package:sqflite/sqflite.dart`, remove the `password:` argument, and add `sqflite` to
  `pubspec.yaml`. This **removes database encryption**, so record it in the gap checklist.
* **AGP/Gradle version errors.** Run `flutter create --platforms=android .` in a scratch
  copy and compare its `android/settings.gradle.kts` plugin versions with ours.
* **Release crash on launch (R8).** Check `android/app/proguard-rules.pro`.

---

## 3. Demo (synthetic data only)

On first launch choose **Load demo data**. The sign-in screen then lists these accounts:

| Role | Login | PIN |
|---|---|---|
| Clinician | `DEMO-DR1` | `7391` |
| Caregiver of patient 2 | `9100000002` | `5173` |
| Patients 1–8 | `9000000001` … `9000000008` | `4826` |

| # | Scenario | Language |
|---|---|---|
| 1 | Mechanical aortic valve, latest INR above range, fever reported | Garhwali |
| 2 | Mechanical mitral valve + AF, **critical** INR, caregiver, message | Kumaoni |
| 3 | Biological aortic valve, anticoagulation not indicated | Hindi |
| 4 | Mitral repair, anticoagulation indicated but **no INR plan** | Hindi |
| 5 | CABG, no anticoagulation, upcoming visit | Hindi |
| 6 | Mechanical AVR + CABG (combined), INR **below** range | English |
| 7 | Bioprosthetic mitral + AF on warfarin, INR test **overdue** | Kumaoni |
| 8 | Aortic surgery, no anticoagulation | English |

All demo INR plans use **placeholder values labelled "SYNTHETIC DEMO"**. They are not
clinical recommendations.

---

## 4. What is implemented

**Patient** (bottom navigation: Home · My INR · My Reports · My Medicines · Profile)
* Home: name, surgery, surgery date, valve, prescribed INR range, last INR with a colour
  status, next INR date (overdue shown in red), doctor's instructions, next visit, symptom
  check, message to care team, 90-day timeline, and an emergency card with 108 / 112 /
  family call buttons.
* My INR: latest result, target and range with approving clinician and date, a trend chart
  with the target band shaded, history, and a review badge on each result.
  * Add a result: value (Devanagari digits and comma decimals accepted), sample date, lab
    name, and an optional camera photo or PDF.
  * Each result is classified immediately, with pre-written instructions in the selected
    language.
* My Reports: upload ECG, Echo, CBC, Hb, platelets, creatinine, electrolytes, LFT and other
  documents, by camera or file. Each shows its type, date, notes, review status and the
  doctor's comment. **No interpretation.**
* My Medicines: the clinician-authorised blood-thinner schedule (read-only), with today's
  dose highlighted, Taken/Missed logging, 7-day adherence and missed-dose guidance.
  Reminders are local notifications.
* Profile: details, surgery, language, text size (normal / large / extra large), caregiver
  authorisation, privacy centre, messages, symptom history, PIN change.

**Clinician** (Dashboard · Patients · Reference · Admin)
* Dashboard: counts and lists for critical / above / below range, symptoms needing
  attention, overdue INR tests, missing INR plans, results awaiting verification, pending
  reports, unanswered messages, upcoming follow-ups (14 days), open privacy requests,
  mechanical-valve patients, and patients by procedure (categories A–I).
* Patient record (8 tabs): profile editor (procedure, valve position, prosthesis type and
  model, AF, previous thromboembolism, risk factors, other indications, anticoagulation
  decision); INR plan editor; INR verify/reject; trend and proportion in range;
  prescription editor; medication schedule; adherence; report review; symptom review;
  message replies; follow-up scheduling; clinical notes; per-patient audit log.
* Reference module for 9 procedure categories, with institutional notes (audited).
* Admin: full backup export and restore, audit-chain verification, audit viewer, privacy
  request handling including erasure, security incident register, staff accounts.

---

## 5. Clinical safety design

* **No dosing.** There is no warfarin dose calculator. Only clinicians can enter a
  prescription. Patients see it read-only, and every patient message says "do not
  change/skip/double your dose".
* **No universal INR range.** Every interpretation uses that patient's **approved** plan:
  target, lower and upper limits, optional critical thresholds, repeat-testing
  instructions, guideline reference, protocol version, approving clinician and approval
  date.
  * Nothing is inferred from the procedure type, and the plan editor starts with empty
    target fields.
  * Saving a plan creates a new version; it never overwrites the old one.
* **No plan, no interpretation.** If the plan is missing or incomplete, the result is
  stored as *"Range not set by clinic"* and the patient gets no high/low judgement.
* **No built-in critical values.** Critical alerts fire only on the thresholds in the
  approved plan.
* **Outcome mapping** (spec A–F):

  | Spec | Implementation |
  |---|---|
  | A Below range | `belowRange` – contact clinic today; do not double the dose |
  | B Within range | `withinRange` – continue as prescribed |
  | C Above range | `aboveRange` – contact clinic today; bleeding warning |
  | D Critical | `criticalHigh` / `criticalLow` – contact now, hospital today if unreachable |
  | E Awaiting verification | Every patient/caregiver entry starts `pending`, shown as a badge **alongside** A–D/F. Guidance is not withheld while pending, because delaying a high-INR warning would be unsafe. |
  | F No approved target | `noApprovedPlan` |

* Values outside 0.5–20 are rejected as entry errors. Values outside 0.8–8 must be
  re-confirmed. Same-day duplicates are blocked. (These are data-entry checks, not
  clinical thresholds.)
* **Symptom rules** (`SYM-RULES-0.1.0-DRAFT`): severe chest pain, severe breathlessness,
  fainting, stroke-like symptoms, heavy bleeding, palpitations with dizziness or chest
  pain, and black stool with dizziness lead to **emergency** (call 108, do not wait for
  the app). Other positive answers lead to same-day contact. Bilateral leg swelling alone
  leads to contact within 1–2 days. The ruleset version is stored with each submission.
  **The rules need clinical sign-off before use.**
* The app never interprets free text. Messages are stored verbatim and read by staff.

---

## 6. Languages

`assets/i18n/en.json`, `hi.json`, `gbm.json` (Garhwali) and `kfy.json` (Kumaoni): 368 keys
each, with key and placeholder parity enforced by tests.

* The patient's selected language controls all generated instructions. Hindi in gives
  Hindi out.
* Free text: the selected language is shown and the original text is kept. If the script
  doesn't match the selected language (for example romanised Hindi), the patient is asked
  to choose. Hindi, Garhwali and Kumaoni share Devanagari, so the app never guesses
  between them.
* **Garhwali and Kumaoni are partial drafts and are NOT validated.** 112 keys per dialect
  are drafted, including every INR result message, the emergency text and the symptom
  questions. The other 256 still hold Hindi text and are listed in each file's
  `_meta.hindiPlaceholderKeys`. While unvalidated, every safety-critical message in these
  two languages is **also shown in Hindi** underneath.
* Hindi is a draft too and needs professional medical translation review.
* Translator worksheet: `docs/translation_worksheet.csv` (key, safety flag, EN, HI, GBM,
  KFY, placeholder flags, reviewer notes). After review, rebuild with
  `python3 tool/build_dialects.py .`.

---

## 7. Architecture

```
lib/
  domain/   pure Dart: models, inr_engine, symptom_engine, procedure_reference,
            timeline, language_detect   (no Flutter imports, fully unit-tested)
  data/     schema + migrations, encrypted DB opener, repository (RBAC + audit),
            seed (synthetic)
  services/ files (private storage), backup/export, local notifications
  core/     i18n, theme, app state (session timeout), security (PIN hashing, audit hash)
  ui/       onboarding, patient/, clinician/, common/
```

* **Repository = security boundary.** Every method takes a `Session` and checks the role
  before touching data. Denials are audited.
* **Audit.** Every clinical change writes a SHA-256 hash-chained entry in the same
  transaction. Admin → *Verify audit chain* detects tampering.
* **Backend later.** Replace the `Repository` implementation with an API client (for
  example FastAPI + PostgreSQL) behind the same method signatures; the domain and UI
  layers stay unchanged.

---

## 8. Tests

`test/inr_engine_test.dart`, `test/symptom_engine_test.dart`, `test/i18n_test.dart` and
`test/repository_test.dart` (real SQLite via FFI), plus `integration_test/app_flow_test.dart`
(needs a device). They cover every case listed in the specification. See
`docs/TEST_REPORT.md`. **The tests have not been run yet.**

---

## 9. Known limitations
See `docs/PRODUCTION_READINESS.md §Known limitations`. The most important:
* Single device, offline. The clinician module on the same phone or tablet is a
  demonstration of the clinic workflow. **Real clinic–patient data exchange needs the
  backend.**
* Report files are protected by Android file-based encryption only, not by app-level
  encryption.
* Backups are unencrypted JSON and do not include attachments.
* Clinical rules, the reference text and all translations are drafts awaiting review.
