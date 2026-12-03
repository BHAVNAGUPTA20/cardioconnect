// Local, deterministic string tables. No machine translation at runtime.
//
// Every language is a JSON file in assets/i18n/. Missing keys fall back to
// English (tests fail if any key is missing). For Garhwali and Kumaoni,
// which are not yet validated, safety-critical messages are ALSO shown in
// Hindi underneath (see [Strings.safetyCompanion]).

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../domain/models.dart';

class Strings {
  Strings(this.language, this._map, this._en, this._hi);

  final AppLanguage language;
  final Map<String, String> _map;
  final Map<String, String> _en;
  final Map<String, String> _hi;

  /// Keys whose meaning is safety-critical.
  static bool isSafetyKey(String key) =>
      key.startsWith('inr.msg.') ||
      key.startsWith('sym.level.') ||
      key.startsWith('sym.rule.') ||
      key == 'sym.callAmbulance' ||
      key == 'sym.doNotWaitForApp' ||
      key == 'sym.ifCannotReach' ||
      key.startsWith('help.sign') ||
      key == 'home.emergencyBody';

  bool get isValidated => _map['_validated'] == 'true';

  bool get isDraftDialect =>
      (language == AppLanguage.gbm || language == AppLanguage.kfy) && !isValidated;

  String get(String key, [Map<String, String>? params]) {
    var s = _map[key] ?? _en[key] ?? key;
    if (params != null) {
      params.forEach((k, v) => s = s.replaceAll('{$k}', v));
    }
    return s;
  }

  /// For draft dialects: the Hindi text of a safety-critical message, so the
  /// patient always gets a reviewed-language version as well. Returns null
  /// when not needed or when identical.
  String? safetyCompanion(String key, [Map<String, String>? params]) {
    if (!isDraftDialect || !isSafetyKey(key)) return null;
    var h = _hi[key];
    if (h == null) return null;
    if (params != null) {
      params.forEach((k, v) => h = h!.replaceAll('{$k}', v));
    }
    return h == get(key, params) ? null : h;
  }

  String month(int m) => get('month.$m');

  String date(DateTime? d) =>
      d == null ? get('common.notSet') : '${d.day} ${month(d.month)} ${d.year}';

  String inr(double v) => v.toStringAsFixed(1);
}

class I18n {
  I18n._();
  static final Map<AppLanguage, Map<String, String>> _tables = {};

  static Map<String, String> parse(String jsonText) {
    final raw = jsonDecode(jsonText) as Map<String, dynamic>;
    final out = <String, String>{};
    raw.forEach((k, v) {
      if (k == '_meta') {
        final meta = v as Map<String, dynamic>;
        out['_validated'] = (meta['validated'] == true).toString();
      } else {
        out[k] = v as String;
      }
    });
    return out;
  }

  static Future<void> load() async {
    for (final l in AppLanguage.values) {
      final text = await rootBundle.loadString('assets/i18n/${l.code}.json');
      _tables[l] = parse(text);
    }
  }

  /// For tests: load from raw JSON strings.
  static void loadFromStrings(Map<AppLanguage, String> json) {
    json.forEach((l, t) => _tables[l] = parse(t));
  }

  static Strings of(AppLanguage l) => Strings(
        l,
        _tables[l] ?? const {},
        _tables[AppLanguage.en] ?? const {},
        _tables[AppLanguage.hi] ?? const {},
      );
}
