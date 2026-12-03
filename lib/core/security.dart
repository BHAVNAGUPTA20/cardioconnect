// PIN hashing and audit-chain hashing. Pure Dart.
//
// PINs are stretched with 20,000 rounds of HMAC-SHA256 and a random per-user
// salt. That is adequate for an offline prototype with lockout. For
// production, move authentication to the server, use Argon2id/PBKDF2 with
// a pepper, and add OTP-based verification (see production checklist).

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

const int kPinRounds = 20000;
const int kMaxFailedAttempts = 5;
const Duration kLockoutDuration = Duration(minutes: 15);

String newSalt() {
  final r = Random.secure();
  return base64UrlEncode(List<int>.generate(16, (_) => r.nextInt(256)));
}

String hashPin(String pin, String salt, {int rounds = kPinRounds}) {
  final key = utf8.encode(salt);
  List<int> digest = utf8.encode(pin);
  for (var i = 0; i < rounds; i++) {
    digest = Hmac(sha256, key).convert(digest).bytes;
  }
  return base64UrlEncode(digest);
}

/// Constant-time comparison.
bool constantTimeEquals(String a, String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}

bool isAcceptablePin(String pin) {
  if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) return false;
  // Reject trivially guessable PINs.
  if (RegExp(r'^(\d)\1+$').hasMatch(pin)) return false;
  const seq = '0123456789';
  const rev = '9876543210';
  if (seq.contains(pin) || rev.contains(pin)) return false;
  return true;
}

String sha256Hex(String s) => sha256.convert(utf8.encode(s)).toString();

const String kAuditGenesisHash = 'GENESIS';

String auditHash({
  required String prevHash,
  required String timestamp,
  required int actorUserId,
  required String actorRole,
  required String action,
  required String entity,
  required int? entityId,
  required int? patientId,
  required String details,
}) =>
    sha256Hex([
      prevHash,
      timestamp,
      actorUserId,
      actorRole,
      action,
      entity,
      entityId ?? '',
      patientId ?? '',
      details,
    ].join('|'));
