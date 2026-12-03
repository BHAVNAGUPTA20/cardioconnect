// Database schema and forward-only migrations.
//
// Rules:
//  * Never edit an existing migration after release. Add a new one.
//  * kSchemaVersion must equal migrations.length.

import 'package:sqflite_common/sqlite_api.dart';

typedef Migration = Future<void> Function(DatabaseExecutor db);

final List<Migration> migrations = [
  _v1Initial,
  _v2Indexes,
];

int get kSchemaVersion => migrations.length;

Future<void> runMigrations(DatabaseExecutor db, int from, int to) async {
  for (var v = from + 1; v <= to; v++) {
    await migrations[v - 1](db);
  }
}

/// Table names in dependency order (parents first). Used by backup/restore.
const List<String> kAllTables = [
  'app_meta',
  'patients',
  'users',
  'surgical_profiles',
  'inr_plans',
  'inr_results',
  'anticoag_prescriptions',
  'medications',
  'dose_logs',
  'reports',
  'symptom_reports',
  'messages',
  'appointments',
  'clinical_notes',
  'consents',
  'privacy_requests',
  'security_incidents',
  'protocol_notes',
  'audit_log',
];

/// Tables that hold rows for a single patient (have a patient_id column).
const List<String> kPatientScopedTables = [
  'surgical_profiles',
  'inr_plans',
  'inr_results',
  'anticoag_prescriptions',
  'medications',
  'dose_logs',
  'reports',
  'symptom_reports',
  'messages',
  'appointments',
  'clinical_notes',
  'consents',
  'privacy_requests',
];

Future<void> _v1Initial(DatabaseExecutor db) async {
  final stmts = <String>[
    '''CREATE TABLE app_meta (
      key TEXT PRIMARY KEY,
      value TEXT
    )''',
    '''CREATE TABLE patients (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      dob TEXT NOT NULL,
      sex TEXT NOT NULL,
      mobile TEXT NOT NULL,
      district TEXT,
      pin_code TEXT,
      language TEXT NOT NULL DEFAULT 'en',
      emergency_contact_name TEXT,
      emergency_contact_phone TEXT,
      caregiver_name TEXT,
      caregiver_phone TEXT,
      caregiver_authorised INTEGER NOT NULL DEFAULT 0,
      hospital_ref TEXT,
      is_synthetic INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE users (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      role TEXT NOT NULL CHECK (role IN ('patient','caregiver','clinician')),
      login_id TEXT NOT NULL,
      display_name TEXT NOT NULL,
      pin_hash TEXT NOT NULL,
      salt TEXT NOT NULL,
      patient_id INTEGER REFERENCES patients(id) ON DELETE CASCADE,
      failed_attempts INTEGER NOT NULL DEFAULT 0,
      locked_until TEXT,
      is_active INTEGER NOT NULL DEFAULT 1,
      UNIQUE(role, login_id)
    )''',
    '''CREATE TABLE surgical_profiles (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL UNIQUE REFERENCES patients(id) ON DELETE CASCADE,
      surgery_date TEXT NOT NULL,
      discharge_date TEXT,
      primary_diagnosis TEXT,
      procedure TEXT NOT NULL,
      procedure_details TEXT,
      valve_position TEXT,
      prosthesis_kind TEXT,
      prosthesis_model TEXT,
      risk_factors TEXT,
      af_status TEXT,
      previous_te INTEGER NOT NULL DEFAULT 0,
      other_anticoag_indication TEXT,
      anticoag_decision TEXT NOT NULL DEFAULT 'undecided',
      treating_clinician TEXT
    )''',
    '''CREATE TABLE inr_plans (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
      anticoagulant TEXT NOT NULL,
      target_inr REAL NOT NULL,
      lower_limit REAL NOT NULL,
      upper_limit REAL NOT NULL,
      critical_low REAL,
      critical_high REAL,
      repeat_instructions TEXT NOT NULL,
      next_test_date TEXT,
      guideline_ref TEXT NOT NULL,
      protocol_version TEXT NOT NULL,
      approved_by TEXT NOT NULL,
      approval_date TEXT NOT NULL,
      effective_from TEXT NOT NULL,
      patient_instructions TEXT,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      CHECK (lower_limit < upper_limit),
      CHECK (target_inr >= lower_limit AND target_inr <= upper_limit)
    )''',
    '''CREATE TABLE inr_results (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
      value REAL NOT NULL,
      sample_date TEXT NOT NULL,
      lab_name TEXT,
      entered_by_user_id INTEGER,
      entered_by_role TEXT,
      entered_at TEXT NOT NULL,
      attachment_path TEXT,
      classification TEXT NOT NULL,
      plan_id INTEGER,
      plan_lower REAL,
      plan_upper REAL,
      review_status TEXT NOT NULL DEFAULT 'pending',
      reviewed_by TEXT,
      reviewed_at TEXT,
      review_note TEXT
    )''',
    '''CREATE TABLE anticoag_prescriptions (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
      drug TEXT NOT NULL,
      tablet_strength TEXT,
      weekly_dose_json TEXT NOT NULL,
      effective_from TEXT NOT NULL,
      next_inr_date TEXT,
      instructions TEXT,
      prescribed_by TEXT NOT NULL,
      created_at TEXT NOT NULL,
      is_active INTEGER NOT NULL DEFAULT 1
    )''',
    '''CREATE TABLE medications (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
      name TEXT NOT NULL,
      dose TEXT,
      frequency TEXT,
      timing TEXT,
      instructions TEXT,
      is_anticoagulant INTEGER NOT NULL DEFAULT 0,
      is_active INTEGER NOT NULL DEFAULT 1,
      prescribed_by TEXT,
      reminder_times TEXT,
      updated_at TEXT
    )''',
    '''CREATE TABLE dose_logs (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
      medication_id INTEGER NOT NULL REFERENCES medications(id) ON DELETE CASCADE,
      date TEXT NOT NULL,
      taken INTEGER NOT NULL,
      note TEXT,
      recorded_at TEXT NOT NULL,
      UNIQUE(medication_id, date)
    )''',
    '''CREATE TABLE reports (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
      type TEXT NOT NULL,
      investigation_date TEXT NOT NULL,
      uploaded_at TEXT NOT NULL,
      file_path TEXT NOT NULL,
      mime_type TEXT,
      notes TEXT,
      review_status TEXT NOT NULL DEFAULT 'pending',
      clinician_comment TEXT,
      reviewed_by TEXT,
      reviewed_at TEXT
    )''',
    '''CREATE TABLE symptom_reports (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
      answers_json TEXT NOT NULL,
      level TEXT NOT NULL,
      triggered_rules TEXT,
      ruleset_version TEXT NOT NULL,
      free_text TEXT,
      free_text_language TEXT,
      submitted_at TEXT NOT NULL,
      review_status TEXT NOT NULL DEFAULT 'pending',
      clinician_note TEXT,
      reviewed_by TEXT
    )''',
    '''CREATE TABLE messages (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
      text TEXT NOT NULL,
      language TEXT NOT NULL,
      created_at TEXT NOT NULL,
      reply TEXT,
      replied_by TEXT,
      replied_at TEXT
    )''',
    '''CREATE TABLE appointments (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
      date_time TEXT NOT NULL,
      place TEXT,
      purpose TEXT,
      created_by TEXT
    )''',
    '''CREATE TABLE clinical_notes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
      author TEXT NOT NULL,
      text TEXT NOT NULL,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE consents (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
      purpose TEXT NOT NULL,
      granted INTEGER NOT NULL,
      notice_version TEXT NOT NULL,
      timestamp TEXT NOT NULL
    )''',
    '''CREATE TABLE privacy_requests (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
      type TEXT NOT NULL,
      details TEXT,
      status TEXT NOT NULL DEFAULT 'open',
      created_at TEXT NOT NULL,
      resolution TEXT,
      resolved_at TEXT
    )''',
    '''CREATE TABLE security_incidents (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      reported_by TEXT NOT NULL,
      detected_at TEXT NOT NULL,
      description TEXT NOT NULL,
      severity TEXT NOT NULL,
      actions_taken TEXT,
      status TEXT NOT NULL DEFAULT 'open'
    )''',
    '''CREATE TABLE protocol_notes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      category TEXT NOT NULL,
      note TEXT NOT NULL,
      version TEXT NOT NULL,
      edited_by TEXT NOT NULL,
      edited_at TEXT NOT NULL
    )''',
    // audit_log deliberately has no foreign key to patients: audit entries
    // must survive patient erasure.
    '''CREATE TABLE audit_log (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      timestamp TEXT NOT NULL,
      actor_user_id INTEGER NOT NULL,
      actor_role TEXT NOT NULL,
      action TEXT NOT NULL,
      entity TEXT NOT NULL,
      entity_id INTEGER,
      patient_id INTEGER,
      details TEXT,
      prev_hash TEXT NOT NULL,
      hash TEXT NOT NULL
    )''',
  ];
  for (final s in stmts) {
    await db.execute(s);
  }
}

Future<void> _v2Indexes(DatabaseExecutor db) async {
  const idx = [
    'CREATE INDEX idx_inr_patient ON inr_results(patient_id, sample_date)',
    'CREATE INDEX idx_inr_review ON inr_results(review_status)',
    'CREATE INDEX idx_plan_patient ON inr_plans(patient_id, is_active)',
    'CREATE INDEX idx_reports_patient ON reports(patient_id, investigation_date)',
    'CREATE INDEX idx_sym_patient ON symptom_reports(patient_id, submitted_at)',
    'CREATE INDEX idx_audit_patient ON audit_log(patient_id)',
    'CREATE INDEX idx_consent_patient ON consents(patient_id, purpose)',
  ];
  for (final s in idx) {
    await db.execute(s);
  }
}
