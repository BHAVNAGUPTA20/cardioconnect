# Clinical safety notes and initial hazard log (draft)

The clinical safety officer must review this log and take ownership of it. Severity and
likelihood ratings are placeholders.

| ID | Hazard | Cause | Control in prototype | Residual action |
|---|---|---|---|---|
| H1 | Patient changes warfarin dose based on app | App wording implies dose advice | No dose calculation anywhere; every message says not to change, skip or double the dose; prescription is read-only for patients | Usability test the wording |
| H2 | Wrong target applied | Universal range or target inferred from procedure | Per-patient approved plan only; editor starts blank; attestation checkbox; versioned and audited | Second-clinician check for plan entry |
| H3 | High INR not escalated | Result unverified or patient ignores message | Guidance shown immediately even when unverified; dashboard critical list | Defined response time; call-back SOP; this is not real-time without a backend |
| H4 | Typing error (e.g. 25 instead of 2.5) | Data entry | Entry window 0.5–20; re-confirmation outside 0.8–8; optional report photo; clinician verification | — |
| H5 | Emergency delayed waiting for app reply | Patient expects chat reply | Emergency text on home, help, symptom result and messages screens; 108/112 one-tap | Pilot observation |
| H6 | Mistranslation of safety message | Draft dialects | Hindi companion text for all safety keys while unvalidated; translation worksheet with safety flag | Professional and native validation; back-translation |
| H7 | Patient sees no interpretation when plan missing | Plan not entered | Explicit "range not set by clinic" message; dashboard "missing INR plan" list | Registration SOP: plan entered before discharge |
| H8 | Free-text symptom missed | App does not interpret free text | Free text stored verbatim and shown to clinician; structured questions drive rules | Clinician review SOP |
| H9 | Data loss | Phone lost or reset | Backup export | Backend sync before production |
| H10 | Missed reminder | OEM battery optimisation | Local reminders; next INR date on home screen with overdue in red | Patient education; whitelist guidance |
| H11 | Overdue INR not noticed | No result after due date | Dashboard overdue list (uses clinician-set date only) | Requires the clinician device to receive data, which needs the backend |
