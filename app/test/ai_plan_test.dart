import 'package:coach212/core/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs;
import 'fake_backend.dart';

void main() {
  Map<String, dynamic> profile() => (Profile()..sex = Sex.homme..weightKg = 85..heightCm = 178..age = 32).toJson();

  testWidgets('essai fini : écran d\'abonnement à la place de l\'app, paiement à l\'année', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = profile();
    fake.aiPlan = {...fake.aiPlan, 'active': false, 'daysLeft': 0};
    await startAs(tester, fake, 'client1');
    expect(find.text('Ton essai gratuit est terminé'), findsOneWidget);
    expect(find.text('Repas'), findsNothing);
    expect(find.text('699 DH'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ai-plan-pay')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    expect(fake.aiCheckoutMonths, 12);

    // Paiement reçu : l'app revient.
    fake.aiPlan = {...fake.aiPlan, 'active': true, 'paid': true, 'accessUntil': '2027-12-01'};
    final refresh = find.text('J\'ai payé, actualiser');
    ScaffoldMessenger.of(tester.element(refresh)).removeCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.ensureVisible(refresh);
    await tester.pumpAndSettle();
    await tester.tap(refresh);
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('Repas'), findsWidgets);
  });

  testWidgets('fin d\'essai proche : bandeau avec « S\'abonner »', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = profile();
    fake.aiPlan = {...fake.aiPlan, 'daysLeft': 2};
    await startAs(tester, fake, 'client1');
    expect(find.byKey(const Key('ai-trial-banner')), findsOneWidget);
    expect(find.text('Essai gratuit : plus que 2 jours'), findsOneWidget);
  });
}
