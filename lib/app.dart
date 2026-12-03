import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_state.dart';
import 'core/theme.dart';
import 'domain/models.dart';
import 'ui/clinician/clinician_shell.dart';
import 'ui/onboarding/onboarding.dart';
import 'ui/patient/patient_shell.dart';

class CardioConnectApp extends StatelessWidget {
  const CardioConnectApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: Builder(builder: (context) {
        final s = AppScope.of(context);
        // Material widgets (date picker etc.) use Hindi for all Devanagari
        // languages because Flutter has no Garhwali/Kumaoni localisation.
        final materialLocale =
            s.language.usesDevanagari ? const Locale('hi') : const Locale('en');
        return MaterialApp(
          title: 'CardioConnect',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          locale: materialLocale,
          supportedLocales: const [Locale('en'), Locale('hi')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => s.touch(),
              child: MediaQuery(
                data: mq.copyWith(textScaler: TextScaler.linear(s.textScale)),
                child: child!,
              ),
            );
          },
          home: const RootGate(),
        );
      }),
    );
  }
}

class RootGate extends StatelessWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (s.dbEmpty) return const FirstRunSetupScreen();
    if (!s.onboarded) return const OnboardingFlow();
    final session = s.session;
    if (session == null) return const LoginScreen();
    if (session.role == UserRole.clinician) {
      return ClinicianShell(key: ValueKey('c${session.userId}'));
    }
    return PatientShell(key: ValueKey('p${session.userId}'));
  }
}
