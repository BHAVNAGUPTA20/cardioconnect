// Global app state: session, language, text size, inactivity timeout.

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/db_open.dart' show secureStorage;
import '../data/repository.dart';
import '../domain/models.dart';
import 'i18n.dart';

const Duration kPatientIdleTimeout = Duration(minutes: 15);
const Duration kClinicianIdleTimeout = Duration(minutes: 5);

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState(this.repo);

  final Repository repo;

  Session? _session;
  AppLanguage _language = AppLanguage.en;
  double _textScale = 1.0;
  bool _onboarded = false;
  bool _dbEmpty = false;
  DateTime _lastActivity = DateTime.now();
  Timer? _idleTimer;
  bool _timedOut = false;

  Session? get session => _session;
  AppLanguage get language => _language;
  double get textScale => _textScale;
  bool get onboarded => _onboarded;
  bool get dbEmpty => _dbEmpty;
  bool get consumeTimedOut {
    final v = _timedOut;
    _timedOut = false;
    return v;
  }

  Strings get t => I18n.of(_language);

  Future<void> init({required bool dbEmpty}) async {
    _dbEmpty = dbEmpty;
    _language = AppLanguage.fromCode(await secureStorage.read(key: 'pref_lang'));
    _textScale = double.tryParse(await secureStorage.read(key: 'pref_scale') ?? '') ?? 1.0;
    _onboarded = (await secureStorage.read(key: 'pref_onboarded')) == 'true';
    WidgetsBinding.instance.addObserver(this);
    _idleTimer = Timer.periodic(const Duration(seconds: 20), (_) => _checkIdle());
  }

  void setDbEmpty(bool v) {
    _dbEmpty = v;
    notifyListeners();
  }

  Future<void> setLanguage(AppLanguage l, {bool persistToPatient = true}) async {
    _language = l;
    await secureStorage.write(key: 'pref_lang', value: l.code);
    final s = _session;
    if (persistToPatient && s != null && s.patientId != null) {
      await repo.setLanguage(s, s.patientId!, l);
    }
    notifyListeners();
  }

  Future<void> setTextScale(double v) async {
    _textScale = v;
    await secureStorage.write(key: 'pref_scale', value: v.toString());
    notifyListeners();
  }

  Future<void> completeOnboarding() async {
    _onboarded = true;
    await secureStorage.write(key: 'pref_onboarded', value: 'true');
    notifyListeners();
  }

  Future<void> signIn(Session s) async {
    _session = s;
    _lastActivity = DateTime.now();
    if (s.patientId != null) {
      final p = await repo.getPatient(s, s.patientId!);
      _language = p.language;
      await secureStorage.write(key: 'pref_lang', value: p.language.code);
    }
    notifyListeners();
  }

  Future<void> signOut({bool timedOut = false}) async {
    final s = _session;
    _session = null;
    _timedOut = timedOut;
    if (s != null) await repo.logout(s);
    notifyListeners();
  }

  void touch() => _lastActivity = DateTime.now();

  /// Rebuild dependants after data changes (e.g. clinician edits).
  void refresh() => notifyListeners();

  Duration get _timeout => _session?.role == UserRole.clinician
      ? kClinicianIdleTimeout
      : kPatientIdleTimeout;

  void _checkIdle() {
    if (_session == null) return;
    if (DateTime.now().difference(_lastActivity) > _timeout) {
      signOut(timedOut: true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkIdle();
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Read without subscribing to rebuilds.
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
