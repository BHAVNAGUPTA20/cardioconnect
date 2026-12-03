# Privacy and security gap checklist (DPDP Act 2023 / DPDP Rules 2025)

Having these screens does **not** make the app DPDP-compliant. Compliance depends on
organisational measures, contracts, notices in the right form, breach procedures and legal
review. The table shows what the prototype implements and what is still missing.

**Timing (verify before relying on it):** the DPDP Rules 2025 were notified on
13–14 Nov 2025, and their obligations take effect in phases. Most data-fiduciary
obligations (Rules 3, 5–16, 22, 23) apply 18 months after publication (around mid-May
2027). The Consent Manager rule applies after 12 months. Confirm the current dates with
legal counsel.

Legend: ✅ implemented in prototype · 🟡 partial · ❌ gap

| # | Requirement | Status | Implementation / gap |
|---|---|---|---|
| 1 | Clear privacy notice | 🟡 | Shown at onboarding and in Privacy, in 4 languages (drafts). **Gap:** notice must be legally reviewed. It must name the Data Fiduciary, contact details, how to withdraw and complain, and the Board complaint route, as the Rules require. Needs a hosted policy URL. |
| 2 | Purpose-specific consent | ✅/🟡 | 4 separate purposes (core care, reminders, caregiver, de-identified quality). Each is timestamped with the notice version. **Gap:** consent is recorded by clinic staff at registration and needs an authentication or witness record. Consent Manager integration (Rule 4) is not implemented. |
| 3 | Consent withdrawal | ✅ | Patient can withdraw any purpose. Withdrawing core care blocks new data entry; existing data is still readable. Withdrawing reminders cancels notifications at next login. |
| 4 | Data minimisation | ✅ | No Aadhaar, GPS, contacts or photos beyond uploaded reports. No INTERNET permission in the release build. |
| 5 | Access / correction requests | ✅/🟡 | Patient can request access or correction and download their own data (JSON). **Gap:** response deadlines are not tracked; the correction workflow is manual. |
| 6 | Erasure (subject to retention) | ✅/🟡 | Two modes: full deletion, or removing identifiers while keeping clinical values. The audit trail is kept. **Gap:** a legal retention schedule (medical records rules / institutional policy) must decide which mode applies, and erased data stays in old backups. |
| 7 | Role-based access | ✅ | Patient / caregiver / clinician, enforced in the repository layer and covered by tests. **Gap:** a single "clinician" role. Production needs finer roles (nurse, doctor, admin, DPO). |
| 8 | Encrypted local storage | 🟡 | SQLCipher database with a random 256-bit key in Android Keystore-backed secure storage. **Gap:** report images/PDFs rely on Android file-based encryption only; there is no app-level file encryption. |
| 9 | Secure file handling | ✅/🟡 | App-private storage, random file names, type and size checks, no shared storage. **Gap:** no malware or content scanning; EXIF metadata is not stripped from photos. |
| 10 | Automatic session timeout | ✅ | 15 min patient / 5 min clinician inactivity; checked again on app resume. |
| 11 | Audit logging | ✅ | Hash-chained (SHA-256) log of logins, failures, lockouts, denials and every clinical change, with a verification tool. **Gap:** the log is on the same device; production needs append-only server storage with retention rules. |
| 12 | Backup and recovery | 🟡 | Clinician export and restore (JSON). **Gap:** backups are **unencrypted** and exclude attachments. They need encryption, a key-management process, tested restores and an offsite policy. |
| 13 | Security incident documentation | ✅/🟡 | Incident register in Admin. **Gap:** a breach-notification SOP with DPB and patient notification timelines and templates is not in place. |
| 14 | Caregiver access only with authorisation | ✅ | Requires both the patient's toggle **and** an active consent. Revocation takes effect immediately and is tested. |
| 15 | Authentication strength | 🟡 | 4–6 digit PIN, trivial PINs rejected, HMAC-SHA256 ×20k with salt, 5-attempt lockout. **Gap:** no OTP or device binding; staff need stronger authentication (password + 2FA). PIN reset is manual. |
| 16 | Children's data | ❌ | Adult-only design. Patients under 18 need verifiable parental consent under DPDP; this is not implemented. |
| 17 | Data processor contracts | ❌ | Needed for any future hosting, SMS or backup vendor. |
| 18 | Cross-border transfer | ✅ | None. All data stays on the device. |
| 19 | Lock-screen privacy | ✅ | Notifications are generic and use private visibility. Android cloud backup and device transfer are disabled. |
| 20 | Screenshots | ❌ (by choice) | FLAG_SECURE is not set, because patients often share INR screenshots with doctors on WhatsApp. Decide with governance. |
| 21 | Rooted device detection | ❌ | Not implemented. |
| 22 | Penetration test / code review | ❌ | Required before production. |
| 23 | DPIA / Significant Data Fiduciary assessment | ❌ | Health data at scale may trigger SDF obligations. Get legal opinion. |
