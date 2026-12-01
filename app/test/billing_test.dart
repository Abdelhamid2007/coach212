import 'package:coach212/core/models.dart';
import 'package:coach212/ui/client/scan.dart';
import 'package:coach212/ui/exercise_animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

Map<String, dynamic> _profile() => Profile().toJson();

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
  }
}

Future<void> seeText(WidgetTester tester, String text) async {
  final scrollable = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable().first;
  await tester.scrollUntilVisible(find.text(text), 200, scrollable: scrollable);
  expect(find.text(text), findsOneWidget);
}

void main() {
  ScannerPage.cameraEnabled = false;
  ExerciseAnimation.play = false;

  testWidgets('coach : formule, abonnement puis paiement marqué', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    await startAs(tester, fake, 'coach1');
    await tapText(tester, 'Paiements');
    await settle(tester);
    await seeText(tester, 'Crée ta première formule');

    await tapText(tester, 'Ajouter');
    await tester.enterText(find.widgetWithText(TextField, 'Nom'), 'Suivi complet');
    await tester.enterText(find.widgetWithText(TextField, 'Prix'), '400');
    await tapText(tester, 'Enregistrer');
    await settle(tester);
    expect(fake.billingPlans.single['price'], 400);
    await seeText(tester, '400 DH / mois');

    await tapText(tester, 'Client Test');
    await tapText(tester, 'Enregistrer');
    await settle(tester);
    expect(fake.subscription?['planName'], 'Suivi complet');
    // Pastille du client (la tuile « En retard » du haut peut être sortie de l'écran, sous la carte Stripe).
    expect(find.text('En retard'), findsWidgets);

    await tapText(tester, 'Client Test');
    await tapText(tester, 'Marquer un paiement reçu');
    await tapText(tester, 'Espèces');
    await tapText(tester, 'Marquer payé');
    await settle(tester);
    expect(fake.payments.single['method'], 'especes');
    expect(fake.payments.single['amount'], 400);
    expect(find.text('À jour'), findsOneWidget);
  });

  testWidgets('client : bandeau d\'échéance puis « J\'ai payé »', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = _profile();
    fake.subscription = {
      'planName': 'Suivi complet',
      'price': 400,
      'currency': 'MAD',
      'months': 1,
      'status': 'active',
      'paidUntil': '2026-12-02',
      'state': 'due_soon',
      'daysLeft': 2,
      'suspended': false,
    };
    await startAs(tester, fake, 'client1');
    await settle(tester);
    expect(find.text('Ton abonnement se termine dans 2 jours.'), findsOneWidget);
    await tapText(tester, 'Payer');
    expect(find.text('RIB 0123 4567'), findsOneWidget);
    await tapText(tester, 'J\'ai payé');
    await tapText(tester, 'Prévenir mon coach');
    await settle(tester);
    expect(fake.declared?['method'], 'virement');
    expect(find.text('Paiement en attente de confirmation'), findsOneWidget);
  });

  testWidgets('client : accès suspendu, abonnement et messagerie restent ouverts', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = _profile();
    fake.suspended = true;
    fake.subscription = {
      'planName': 'Suivi complet',
      'price': 400,
      'currency': 'MAD',
      'months': 1,
      'status': 'active',
      'paidUntil': '2026-11-20',
      'state': 'overdue',
      'daysLeft': -11,
      'suspended': true,
    };
    await startAs(tester, fake, 'client1');
    await settle(tester);
    expect(find.text('Accès suspendu'), findsOneWidget);
    expect(find.text('Paiement non reçu : ton accès est suspendu.'), findsOneWidget);
    await tapText(tester, 'Coach');
    expect(find.byType(TextField), findsWidgets);

    // Le coach confirme : au rechargement, l'espace revient.
    fake.suspended = false;
    fake.subscription = {...fake.subscription!, 'state': 'active', 'daysLeft': 29, 'suspended': false, 'paidUntil': '2026-12-30'};
    await tapText(tester, 'Abonnement');
    await tester.tap(find.byTooltip('Réessayer'));
    await settle(tester);
    expect(find.text('Accès suspendu'), findsNothing);
    expect(find.text('Jour'), findsOneWidget);
  });

  testWidgets('coach : bouton Stripe visible mais grisé tant que Stripe n\'est pas activé', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    await startAs(tester, fake, 'coach1');
    await tapText(tester, 'Paiements');
    await settle(tester);
    // Le bouton est visible mais grisé, avec une explication.
    expect(find.text('Paiement par carte (Stripe)'), findsOneWidget);
    expect(find.textContaining('Bientôt disponible'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Relier mon compte Stripe'));
    expect(button.onPressed, isNull);
  });

  testWidgets('coach : compte Stripe à relier', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.stripeStatus = 'none';
    await startAs(tester, fake, 'coach1');
    await tapText(tester, 'Paiements');
    await settle(tester);
    expect(find.text('Paiement par carte (Stripe)'), findsOneWidget);
    expect(find.text('Relier mon compte Stripe'), findsOneWidget);
  });

  testWidgets('coach : compte Stripe validé', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.stripeStatus = 'ready';
    await startAs(tester, fake, 'coach1');
    await tapText(tester, 'Paiements');
    await settle(tester);
    expect(find.text('Paiement par carte actif'), findsOneWidget);
    expect(find.text('Tableau de bord Stripe'), findsOneWidget);
  });

  testWidgets('client : payer sa formule par carte (Stripe)', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = _profile();
    fake.onlinePayment = true;
    fake.subscription = {
      'planName': 'Suivi complet',
      'price': 400,
      'currency': 'MAD',
      'months': 1,
      'status': 'active',
      'paidUntil': '2026-11-29',
      'state': 'grace',
      'daysLeft': -1,
      'suspended': false,
    };
    await startAs(tester, fake, 'client1');
    await settle(tester);
    await tapText(tester, 'Payer');
    expect(find.text('Payer 400 DH par carte'), findsOneWidget);
    expect(find.text('J\'ai payé'), findsOneWidget); // les moyens manuels restent possibles
    await tapText(tester, 'Payer 400 DH par carte');
    await settle(tester);
    expect(fake.checkouts, 1);
  });
}
