import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/app_state.dart';
import 'core/i18n.dart';
import 'data/db_open.dart';
import 'data/repository.dart';
import 'data/seed.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await I18n.load();
  final db = await openAppDatabase();
  final repo = Repository(db);
  final state = AppState(repo);
  await state.init(dbEmpty: await isDatabaseEmpty(repo));
  try {
    await NotificationService.instance.init();
  } catch (_) {
    // Reminders are optional; the app must still work without them.
  }
  runApp(CardioConnectApp(state: state));
}
