// Opens the encrypted on-device database.
//
// The SQLCipher key is a random 256-bit value generated on first launch and
// kept in Android Keystore-backed secure storage. It never leaves the device.
//
// If SQLCipher fails to build in your environment, see README section
// "Troubleshooting: SQLCipher". The fallback is to swap the import below for
// `package:sqflite/sqflite.dart` and drop the `password` argument. That
// removes database-file encryption, so record it in the gap checklist.

import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;

import 'schema.dart';

const _kDbKeyName = 'cc_db_key_v1';
const kDatabaseFileName = 'cardioconnect.db';

const secureStorage = FlutterSecureStorage(
  aOptions: AndroidOptions(encryptedSharedPreferences: true),
);

Future<String> _getOrCreateDbKey() async {
  final existing = await secureStorage.read(key: _kDbKeyName);
  if (existing != null && existing.isNotEmpty) return existing;
  final rnd = Random.secure();
  final bytes = List<int>.generate(32, (_) => rnd.nextInt(256));
  final key = base64UrlEncode(bytes);
  await secureStorage.write(key: _kDbKeyName, value: key);
  return key;
}

Future<cipher.Database> openAppDatabase() async {
  final dir = await cipher.getDatabasesPath();
  final path = p.join(dir, kDatabaseFileName);
  final key = await _getOrCreateDbKey();
  return cipher.openDatabase(
    path,
    password: key,
    version: kSchemaVersion,
    onConfigure: (db) async {
      await db.execute('PRAGMA foreign_keys = ON');
    },
    onCreate: (db, version) async {
      await runMigrations(db, 0, version);
    },
    onUpgrade: (db, oldV, newV) async {
      await runMigrations(db, oldV, newV);
    },
  );
}

Future<String> databaseFilePath() async =>
    p.join(await cipher.getDatabasesPath(), kDatabaseFileName);
