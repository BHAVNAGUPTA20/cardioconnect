// End-to-end flow on a real device or emulator:
//   flutter test integration_test/app_flow_test.dart -d <device-id>
// Uninstall the app first (or clear its data) so the run starts from first-run setup.

import 'package:cardioconnect/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('demo setup -> patient login -> add INR -> result shown', (tester) async {
    app.main();
    await tester.pumpAndSettle(const Duration(seconds: 3));

    // First-run setup
    if (find.text('Load demo data').evaluate().isNotEmpty) {
      await tester.tap(find.text('Load demo data'));
      await tester.pumpAndSettle(const Duration(seconds: 20));
    }

    // Onboarding (English is default)
    if (find.text('Choose your language').evaluate().isNotEmpty) {
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next').last);
      await tester.pumpAndSettle();
    }

    // Login as demo patient 6 (Deepa Rana, plan 2.0-3.0)
    await tester.enterText(find.byType(TextField).at(0), '9000000006');
    await tester.enterText(find.byType(TextField).at(1), '4826');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle(const Duration(seconds: 3));
    expect(find.textContaining('Namaste'), findsOneWidget);

    // One tap to My INR
    await tester.tap(find.text('My INR').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add new INR result'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '2.6');
    await tester.tap(find.text('Check my result'));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(find.text('Within your range'), findsWidgets);
    expect(find.text('Awaiting clinic verification'), findsOneWidget);
  });
}
