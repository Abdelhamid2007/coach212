import 'dart:async';

import 'package:coach212/core/models.dart';
import 'package:coach212/main.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/ui/client/scan.dart';
import 'package:coach212/ui/exercise_animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

Future<AppSession> startAs(WidgetTester tester, FakeBackend fake, String uid, {Size size = const Size(412, 915), Map<String, Object> prefs = const {}}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'coach212_token': 'jeton', ...prefs});
  fake.currentUser = uid;
  final session = AppSession(Api(client: fake.client, baseUrl: 'http://api'))..watchEnabled = false;
  await tester.runAsync(session.start);
  await tester.pumpWidget(Coach212App(session: session));
  await tester.pumpAndSettle();
  return session;
}

Future<void> tapText(WidgetTester tester, String text) async {
  var f = find.text(text);
  if (f.evaluate().isEmpty) {
    await tester.scrollUntilVisible(f, 300, scrollable: _vertical());
  }
  await tester.ensureVisible(f.last);
  await tester.pumpAndSettle();
  final visible = f.hitTestable();
  if (visible.evaluate().isNotEmpty) f = visible;
  await tester.tap(f.first);
  await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
  await tester.pumpAndSettle();
}

Finder _vertical() =>
    find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable().first;

Future<void> enterBarcode(WidgetTester tester, String code) async {
  await tester.enterText(find.byKey(const Key('manual-barcode')), code);
  await tester.pumpAndSettle();
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
  await tester.pumpAndSettle();
}

/// Ouvre « Scanner un aliment » puis l'onglet Code-barres.
Future<void> openBarcodeScan(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.byKey(const Key('log-scan')), 300, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('log-scan')));
  await tester.pumpAndSettle();
  expect(find.text('Scanner un aliment'), findsWidgets);
  await tester.tap(find.byKey(const Key('scan-tab-code')));
  await tester.pumpAndSettle();
}

void main() {
  ScannerPage.cameraEnabled = false;
  ExerciseAnimation.play = false;

  testWidgets('client : formulaire d\'accueil puis tous les onglets', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    await startAs(tester, fake, 'client1');

    // Questionnaire d'accueil interactif : une question par écran, puis le plan s'affiche.
    expect(find.byKey(const Key('onboarding')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sex-femme')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('welcome-next')));
    await tester.pumpAndSettle();
    // Âge : la règle se fait glisser, les boutons ajustent d'un an.
    expect(find.text('Quel âge as-tu ?'), findsOneWidget);
    await tester.drag(find.byKey(const ValueKey('ruler-age')), const Offset(-80, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add).hitTestable());
    await tester.pumpAndSettle();
    while (find.text('Voir mon plan').evaluate().isEmpty) {
      if (find.text('Ton énergie et ton stress').evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const ValueKey('fatigue-3')));
        await tester.pumpAndSettle();
      }
      if (find.text('Tes habitudes').evaluate().isNotEmpty) {
        await tester.ensureVisible(find.byKey(const ValueKey('sign-soleil')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('sign-soleil')));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const Key('welcome-next')));
      await tester.pumpAndSettle();
    }
    // Calories de maintien, de déficit et de prise, juste sous le plan.
    expect(find.byKey(const Key('calorie-levels')), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('lifestyle-score')), 200, scrollable: _vertical());
    expect(find.byKey(const Key('lifestyle-score')), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Vitamine D'), 200, scrollable: _vertical());
    expect(find.text('Vitamine D'), findsOneWidget);
    await tester.tap(find.byKey(const Key('welcome-next')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(fake.profiles['client1'], isNotNull);
    expect(fake.profiles['client1']!['detailsDone'], false);
    expect(fake.profiles['client1']!['sex'], 'femme');
    expect(fake.profiles['client1']!['age'], greaterThan(30));
    expect(fake.profiles['client1']!['lifestyle']['fatigue'], 3);
    expect(fake.profiles['client1']!['lifestyle']['signs'], ['soleil']);
    expect(fake.records['client1/measurement'], isNotEmpty);
    // Le vendredi après 10 h, la carte du bilan pousse le compteur plus bas : on le fait défiler.
    await tester.scrollUntilVisible(find.text('Il te reste à manger'), 300, scrollable: _vertical());
    expect(find.text('Il te reste à manger'), findsOneWidget);
    // Pas de « déficit » sur l'écran avant les repas : le bilan est replié dans « Ma journée en détail ».
    expect(find.textContaining('éficit'), findsNothing);
    // Le reste du profil se complète plus tard depuis l'écran Jour.
    await tester.scrollUntilVisible(find.text('Complète ton profil (2 min)'), -300, scrollable: _vertical());
    await tapText(tester, 'Complète ton profil (2 min)');
    expect(find.text('Modifier le profil'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('profile_save')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(fake.profiles['client1']!['detailsDone'], true);
    expect(find.text('Complète ton profil (2 min)'), findsNothing);
    // Le mode du jour s'ouvre depuis l'en-tête.
    await tester.scrollUntilVisible(find.byKey(const Key('day-mode')), -300, scrollable: _vertical());
    await tester.tap(find.byKey(const Key('day-mode')));
    await tester.pumpAndSettle();
    expect(find.text('Mode du jour'), findsOneWidget);
    await tapText(tester, 'OK');
    expect(find.text('Mode du jour'), findsNothing);

    // Eau +1 verre
    await tester.scrollUntilVisible(find.byTooltip('+1 verre (250 ml)'), 300, scrollable: _vertical());
    // Au milieu de l'écran : selon le jour (séance ou pas), le bouton peut finir sous la barre du bas.
    unawaited(Scrollable.ensureVisible(tester.element(find.byTooltip('+1 verre (250 ml)')), alignment: 0.5));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('+1 verre (250 ml)'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    final today = isoDate(DateTime.now());
    expect(fake.records['client1/daylog']![today]!['data']['waterMl'], 250);

    // Repas
    await tapText(tester, 'Repas');
    // L'assiette se compose avec le garde-manger, puis « J'ai mangé ça ».
    final chicken = find.byKey(const ValueKey('pantry-poulet_blanc'));
    await tester.scrollUntilVisible(chicken, 300, scrollable: _vertical());
    await tester.pumpAndSettle();
    await tester.tap(chicken);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('plate-eaten')), -300, scrollable: _vertical());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plate-eaten')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    expect(fake.records['client1/food'], hasLength(1));

    // Séance, Progrès, Coach
    await tapText(tester, 'Séance');
    // Le programme est sous la séance du jour (avec ses boutons « remplacer ») : on fait défiler.
    await tester.scrollUntilVisible(find.textContaining('Programme créé pour toi'), 300,
        scrollable: find.ancestor(of: find.byType(Card).first, matching: find.byType(Scrollable)).first);
    expect(find.textContaining('Programme'), findsWidgets);
    await tapText(tester, 'Progrès');
    expect(find.byKey(const Key('month-recap')), findsOneWidget);
    await tester.scrollUntilVisible(find.text('POIDS'), 200, scrollable: _vertical());
    expect(find.text('POIDS'), findsOneWidget);
    await tapText(tester, 'Coach');
    expect(find.text('Ton Coach IA'), findsOneWidget);
  });

  testWidgets('client : compose son assiette, règle une portion et prend un équivalent', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Repas');
    // Objectifs du jour calculés par l'app, assiette vide au départ.
    expect(find.text('TES OBJECTIFS DU JOUR'), findsOneWidget);
    expect(find.textContaining('Assiette vide'), findsOneWidget);
    final chicken = find.byKey(const ValueKey('pantry-poulet_blanc'));
    await tester.scrollUntilVisible(chicken, 300, scrollable: _vertical());
    await tester.pumpAndSettle();
    await tester.tap(chicken);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    final today = isoDate(DateTime.now());
    Map plates() => fake.records['client1/daylog']![today]!['data']['plates'] as Map;
    expect(plates().values.first, [{'f': 'poulet_blanc', 'g': 120.0}]);

    // Glisser le riz sur l'assiette.
    await tester.enterText(find.byKey(const Key('pantry-search')), 'riz');
    await tester.pumpAndSettle();
    final rice = find.byKey(const ValueKey('pantry-riz_cru'));
    await tester.ensureVisible(rice);
    await tester.pumpAndSettle();
    final plate = find.byKey(const Key('plate'));
    final g = await tester.startGesture(tester.getCenter(rice));
    await tester.pump(const Duration(milliseconds: 300));
    await g.moveBy(const Offset(0, -40));
    await tester.pump();
    expect(find.byKey(const Key('drop-bubble')), findsOneWidget);
    await g.moveTo(tester.getCenter(find.byKey(const Key('drop-bubble'))));
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey('plate-item-riz_cru')), -300, scrollable: _vertical());
    await tester.pumpAndSettle();
    expect(plate, findsOneWidget);

    // Portion : +10 g, puis un équivalent du poulet.
    await tester.ensureVisible(find.byKey(const ValueKey('plate-item-poulet_blanc')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('plate-item-poulet_blanc')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('portion-plus')));
    await tester.pumpAndSettle();
    expect(find.text('130 g'), findsWidgets);
    expect(find.text('Pas trouvé ? Même apport avec :'), findsOneWidget);
    await tester.tap(find.text('Escalope de dinde'));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    final items = (plates().values.first as List).map((e) => (e as Map)['f']).toList();
    expect(items, containsAll(['dinde', 'riz_cru']));
    expect(items, isNot(contains('poulet_blanc')));
  });

  testWidgets('client : ajoute des compléments alimentaires à son repas', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Repas');
    final search = find.byKey(const Key('pantry-search'));
    await tester.scrollUntilVisible(search, 300, scrollable: _vertical());
    await tester.pumpAndSettle();
    for (final (q, id) in [('whey', 'whey'), ('oméga 3', 'omega3')]) {
      await tester.enterText(search, q);
      await tester.pumpAndSettle();
      final tile = find.byKey(ValueKey('pantry-$id'));
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
      await tester.pumpAndSettle();
    }
    final today = isoDate(DateTime.now());
    final plate = (fake.records['client1/daylog']![today]!['data']['plates'] as Map).values.first;
    expect(plate, [{'f': 'whey', 'g': 30.0}, {'f': 'omega3', 'g': 1.0}]);
    // Gélules comptées à l'unité, alerte au-delà de la dose conseillée.
    final caps = find.byKey(const ValueKey('plate-item-omega3'));
    await tester.scrollUntilVisible(caps, -300, scrollable: _vertical());
    await tester.pumpAndSettle();
    expect(find.text('1 capsule'), findsWidgets);
    await tester.tap(caps);
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byKey(const Key('portion-plus')));
      await tester.pumpAndSettle();
    }
    expect(find.text('5 capsules'), findsWidgets);
    expect(find.byKey(const Key('supplement-warning')), findsOneWidget);
  });

  testWidgets('client : jour de jeûne', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = (Profile()..ramadanActive = true..conditions = [Condition.sii]..allergies = [Allergen.lactose]).toJson();
    await startAs(tester, fake, 'client1');
    await tester.scrollUntilVisible(find.textContaining('Ftour à'), 300, scrollable: _vertical());
    expect(find.textContaining('Ftour à'), findsOneWidget);
    await tapText(tester, 'Repas');
    expect(find.text('FTOUR'), findsOneWidget);
    expect(find.text('Shour'), findsOneWidget);
    expect(find.text('Déjeuner'), findsNothing);
  });

  testWidgets('coach : liste, fiche client et onglets', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = (Profile()..conditions = [Condition.diabete]).toJson();
    await startAs(tester, fake, 'coach1', size: const Size(1280, 900));
    expect(find.text('Mes clients'), findsOneWidget);
    expect(find.text('Client Test'), findsOneWidget);
    await tapText(tester, 'Client Test');
    expect(find.text('IDENTITÉ ET OBJECTIF'), findsOneWidget);
    for (final tab in ['Journal', 'Progrès', 'Nutrition', 'Entraînement', 'Messages']) {
      await tapText(tester, tab);
    }
    await tapText(tester, 'Entraînement');
    await tapText(tester, 'Envoyer au client');
    expect(fake.plans['client1/training'], isNotNull);
    await tapText(tester, 'Nutrition');
    await tapText(tester, 'Enregistrer pour le client');
    expect(fake.plans['client1/targets'], isNotNull);
  });

  testWidgets('coach : bibliothèque de plats', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    await startAs(tester, fake, 'coach1', size: const Size(412, 915));
    await tapText(tester, 'Plats');
    expect(find.textContaining('PLATS MAROCAINS DE DÉPART'), findsOneWidget);
    await tapText(tester, 'Nouveau plat');
    expect(find.text('CRÉNEAUX'), findsOneWidget);
  });

  testWidgets('coach : modèles de programmes et de plans repas', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = (Profile()..place = TrainingPlace.maison..equipment = [Equipment.aucun]).toJson();
    fake.plans['client1/targets'] = {'overrides': {'steps': 9000}, 'rules': {'fastingLight': false}};
    await startAs(tester, fake, 'coach1', size: const Size(1280, 900));
    await tapText(tester, 'Modèles');
    expect(find.text('Mes modèles'), findsOneWidget);
    // Appliquer un programme de départ depuis la bibliothèque.
    await tapText(tester, 'Salle · poussée / tirage / jambes 3 j');
    await tapText(tester, 'Appliquer à un client');
    await tapText(tester, 'Client Test');
    expect(find.text('Adapté à son matériel'), findsOneWidget);
    await tapText(tester, 'Appliquer');
    final program = fake.plans['client1/training']!;
    expect((program['workouts'] as List).length, 3);
    expect(program.toString(), isNot(contains('dc_barre')));
    // Plan repas : objectifs calculés, réglages du coach conservés.
    await tapText(tester, 'Plans repas');
    await tapText(tester, 'Perte de gras · 3 repas + 1 snack');
    await tapText(tester, 'Appliquer à un client');
    await tapText(tester, 'Client Test');
    await tapText(tester, 'Appliquer');
    final targets = fake.plans['client1/targets']!;
    expect((targets['overrides'] as Map)['kcal'], isNotNull);
    expect((targets['overrides'] as Map)['steps'], 9000);
    expect((targets['rules'] as Map)['fastingLight'], false);
    expect(((fake.plans['client1/nutrition']!['pinned'] as Map)['dejeuner'] as List), contains('tajine_poulet_citron'));
    // Enregistrer le programme d'un client comme modèle.
    await tapText(tester, 'Clients');
    await tapText(tester, 'Client Test');
    await tapText(tester, 'Entraînement');
    await tapText(tester, 'Enregistrer comme modèle');
    await tester.enterText(find.widgetWithText(TextField, 'Nom du modèle'), 'Mon modèle maison');
    await tapText(tester, 'Enregistrer');
    expect(fake.templates.values.single['name'], 'Mon modèle maison');
    expect(fake.templates.values.single['kind'], 'training');
    // Puis l'appliquer depuis la fiche client.
    await tapText(tester, 'Nutrition');
    await tapText(tester, 'Appliquer un modèle');
    await tapText(tester, 'Ramadan · ftour, snack, shour');
    await tapText(tester, 'Appliquer');
    expect((fake.plans['client1/nutrition']!['pinned'] as Map).containsKey('ftour'), isTrue);
  });

  testWidgets('multi-coachs : le client voit la marque et la couleur de son coach', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.brands['coach1'] = {'name': 'Fit by Sara', 'color': '#E91E63', 'logoUrl': null};
    fake.profiles['client1'] = Profile().toJson();
    final session = await startAs(tester, fake, 'client1');
    expect(session.user!.brand!.name, 'Fit by Sara');
    expect(find.byTooltip('Fit by Sara'), findsOneWidget);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.title, 'Fit by Sara');
    expect(app.theme!.colorScheme.secondary, const Color(0xFFE91E63));
  });

  testWidgets('multi-coachs : le coach règle sa marque et voit son essai', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.subscriptions['coach1'] = {'plan': 'essai', 'status': 'essai', 'access': 'essai', 'canInvite': true, 'trialEndsAt': '2026-12-03', 'daysLeft': 3};
    await startAs(tester, fake, 'coach1');
    expect(find.textContaining('Ton essai gratuit se termine dans 3 jours'), findsOneWidget);
    expect(find.byTooltip('Tableau de bord Coach212'), findsNothing);
    await tester.tap(find.byTooltip('Mon compte'));
    await tester.pumpAndSettle();
    expect(find.text('MA MARQUE'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Nom de ton activité'), 'Team Coach');
    await tapText(tester, 'Enregistrer ma marque');
    expect(fake.brands['coach1']!['name'], 'Team Coach');
    expect(find.text('Formule Essai gratuit'), findsOneWidget);
  });

  testWidgets('propriétaire : tableau de bord des coachs et abonnements', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.admins.add('coach1');
    fake.addUser('coach2', 'coach');
    fake.users['coach2']!['name'] = 'Sara';
    fake.brands['coach2'] = {'name': 'Fit by Sara', 'color': null, 'logoUrl': null};
    fake.subscriptions['coach2'] = {'plan': 'essai', 'status': 'essai', 'access': 'essai', 'canInvite': true, 'trialEndsAt': '2026-12-14', 'daysLeft': 14};
    await startAs(tester, fake, 'coach1', size: const Size(1280, 900));
    await tester.tap(find.byTooltip('Tableau de bord Coach212'));
    await tester.pumpAndSettle();
    expect(find.text('Coach212 : tous les coachs'), findsOneWidget);
    expect(find.text('Revenu mensuel estimé'), findsOneWidget);
    expect(find.text('Fit by Sara'), findsOneWidget);
    await tapText(tester, 'Fit by Sara');
    expect(find.text('Abonnement de Fit by Sara'), findsOneWidget);
    await tapText(tester, 'Activer 1 mois');
    expect(fake.subscriptions['coach2']!['status'], 'actif');
    expect(fake.subscriptions['coach2']!['plan'], 'solo');
    expect(fake.subscriptions['coach2']!['paidUntil'], isNotNull);
  });

  testWidgets('propriétaire : réglages de la plateforme (prix, CMI, Stripe)', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.admins.add('coach1');
    await startAs(tester, fake, 'coach1', size: const Size(1280, 900));
    await tester.tap(find.byTooltip('Tableau de bord Coach212'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Réglages de la plateforme'));
    await tester.pumpAndSettle();
    expect(find.text('Réglages de la plateforme'), findsWidgets);
    expect(find.text('299 MAD'), findsWidgets);
    expect(find.textContaining('Clé Stripe présente (mode production)'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Solo'), '249');
    await tapText(tester, 'Enregistrer les prix');
    expect((fake.platform['prices'] as Map)['solo'], 249);
    await tester.enterText(find.widgetWithText(TextField, 'Identifiant marchand (Client ID)'), '600001');
    await tester.enterText(find.widgetWithText(TextField, 'Clé de hachage (store key)'), 'STOREKEY123');
    await tapText(tester, 'Enregistrer');
    expect((fake.platform['cmi'] as Map)['status'], 'test');
    expect(find.textContaining('en mode test'), findsOneWidget);
  });

  testWidgets('coach : payer son abonnement Coach212 par carte', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.subscriptions['coach1'] = {'plan': 'essai', 'status': 'essai', 'access': 'essai', 'canInvite': true, 'trialEndsAt': '2026-12-14', 'daysLeft': 14};
    await startAs(tester, fake, 'coach1');
    await tester.tap(find.byTooltip('Mon compte'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Pro · 599 MAD');
    await tapText(tester, '12 mois');
    expect(find.text('Carte marocaine · 7188 MAD'), findsOneWidget);
    await tapText(tester, 'Carte marocaine · 7188 MAD');
    expect(fake.lastPlanCheckout, {'plan': 'pro', 'months': 12, 'provider': 'cmi'});
  });

  testWidgets('mon compte : photo, mode sombre, empreinte', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    final session = await startAs(tester, fake, 'coach1');
    await tester.tap(find.byTooltip('Mon compte'));
    await tester.pumpAndSettle();
    expect(find.text('Mon compte'), findsWidgets);
    expect(find.textContaining('Déverrouiller avec'), findsOneWidget);
    await tapText(tester, 'Sombre');
    expect(session.themeMode, ThemeMode.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('coach212_theme'), 'dark');
  });

  Finder dialogField(int i) => find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)).at(i);

  testWidgets('mon compte : nom, email et mot de passe modifiables', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    final session = await startAs(tester, fake, 'coach1');
    await tester.tap(find.byTooltip('Mon compte'));
    await tester.pumpAndSettle();

    await tapText(tester, 'Nom');
    await tester.enterText(dialogField(0), 'Karim Benali');
    await tapText(tester, 'Enregistrer');
    expect(session.user!.name, 'Karim Benali');
    expect(fake.users['coach1']!['name'], 'Karim Benali');

    // Email : confirmé par le mot de passe actuel.
    await tapText(tester, 'Email');
    await tester.enterText(dialogField(0), 'karim@test.ma');
    await tester.enterText(dialogField(1), 'mauvais');
    await tapText(tester, 'Enregistrer');
    expect(find.text('Mot de passe incorrect'), findsOneWidget);
    await tester.enterText(dialogField(1), 'motdepasse1');
    await tapText(tester, 'Enregistrer');
    expect(session.user!.email, 'karim@test.ma');
    expect(session.remembered!.email, 'karim@test.ma');

    // Mot de passe : nouveau jeton gardé pour cet appareil.
    await tapText(tester, 'Mot de passe');
    await tester.enterText(dialogField(0), 'motdepasse1');
    await tester.enterText(dialogField(1), 'court');
    await tapText(tester, 'Enregistrer');
    expect(find.textContaining('8 caractères minimum'), findsOneWidget);
    await tester.enterText(dialogField(1), 'nouveau123');
    await tapText(tester, 'Enregistrer');
    expect(fake.passwords['coach1'], 'nouveau123');
    expect(session.api.token, 'jeton-nouveau');

    // Code de secours : montré une fois.
    await tapText(tester, 'Code de secours');
    await tester.enterText(dialogField(0), 'nouveau123');
    await tapText(tester, 'Créer le code');
    expect(find.text('ABCD-EFGH-JKLM-NPQR'), findsOneWidget);
    expect(session.user!.hasRecoveryCode, isTrue);
  });

  testWidgets('mot de passe oublié : demande au coach, puis nouveau mot de passe avec le code', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final session = AppSession(Api(client: fake.client, baseUrl: 'http://api'))..watchEnabled = false;
    await tester.runAsync(session.start);
    await tester.pumpWidget(Coach212App(session: session));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Email'), 'client1@test.ma');
    await tapText(tester, 'Mot de passe oublié ?');
    await tapText(tester, 'Prévenir mon coach');
    expect(fake.forgotRequests, ['client1']);
    expect(find.text('C\'est envoyé'), findsOneWidget);

    // Le coach a envoyé le code par WhatsApp.
    fake.resetCode = 'K7M2P9QX';
    await tester.enterText(find.widgetWithText(TextField, 'Code reçu ou code de secours'), 'zzzz0000');
    await tester.enterText(find.widgetWithText(TextField, 'Nouveau mot de passe (8 caractères min.)'), 'nouveau123');
    await tapText(tester, 'Changer mon mot de passe');
    expect(find.text('Code incorrect ou expiré'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Code reçu ou code de secours'), 'k7m2-p9qx');
    await tapText(tester, 'Changer mon mot de passe');
    expect(session.user?.id, 'client1');
    expect(fake.passwords['client1'], 'nouveau123');
    expect(find.text('Mot de passe oublié'), findsNothing);
  });

  testWidgets('mot de passe oublié : le coach voit la demande et envoie un code', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.forgotRequests.add('client1');
    await startAs(tester, fake, 'coach1');
    expect(find.text('Client Test a oublié son mot de passe'), findsOneWidget);
    await tapText(tester, 'Envoyer un code');
    expect(find.text('K7M2P9QX'), findsOneWidget);
    expect(find.text('Envoyer sur WhatsApp'), findsOneWidget);
    await tapText(tester, 'Fermer');
    expect(find.text('Client Test a oublié son mot de passe'), findsNothing);
  });

  testWidgets('mon compte : supprimer son compte avec son mot de passe', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    final session = await startAs(tester, fake, 'coach1');
    await tester.tap(find.byTooltip('Mon compte'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Supprimer mon compte');
    expect(find.textContaining('Tes clients sont prévenus et passent au Coach IA'), findsOneWidget);
    final button = find.widgetWithText(FilledButton, 'Supprimer définitivement');
    final field = find.byKey(const Key('delete-password'));
    await tester.scrollUntilVisible(field, 300, scrollable: _vertical());
    await tester.enterText(field, 'mauvais');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(button).onPressed, isNull); // case « Je comprends » pas cochée
    await tapText(tester, 'Je comprends que mon compte et mes données seront supprimés définitivement.');
    await tapText(tester, 'Supprimer définitivement');
    expect(find.text('Mot de passe incorrect'), findsOneWidget);
    expect(session.user, isNotNull);
    await tester.enterText(field, 'motdepasse1');
    await tester.pumpAndSettle();
    await tapText(tester, 'Supprimer définitivement');
    expect(fake.deleted, contains('coach1'));
    expect(session.user, isNull);
    expect(session.remembered, isNull);
    expect(find.textContaining('Ton compte et tes données ont été supprimés'), findsOneWidget);
  });

  testWidgets('mon compte : recommencer à zéro efface tout, profil compris, puis rouvre l\'accueil', (tester) async {
    final fake = FakeBackend()..addUser('c1', 'client');
    fake.users['c1']!['coachMode'] = 'ia';
    fake.profiles['c1'] = Profile().toJson();
    fake.records['c1/food'] = {'f1': {'date': '2026-11-20', 'data': {'name': 'Msemen', 'kcal': 300}}};
    fake.records['c1/session'] = {'s1': {'date': '2026-11-20', 'data': {'workout': 'Jambes'}}};
    fake.records['c1/measurement'] = {'2026-11-20': {'date': '2026-11-20', 'data': {'weight': 80}}};
    fake.records['c1/daylog'] = {'2026-11-20': {'date': '2026-11-20', 'data': {'mealsEaten': ['breakfast'], 'waterMl': 1500}}};
    final session = await startAs(tester, fake, 'c1');
    expect(session.client!.sessions, hasLength(1));
    await tester.tap(find.byTooltip('Mon compte'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Recommencer à zéro');
    expect(find.textContaining('Ton dossier personnel'), findsOneWidget);
    final button = find.widgetWithText(FilledButton, 'Tout effacer et recommencer');
    await tester.scrollUntilVisible(button, 300, scrollable: _vertical());
    expect(tester.widget<FilledButton>(button).onPressed, isNull); // case « Je comprends » pas cochée
    await tapText(tester, 'Je comprends que tout sera effacé définitivement, profil compris.');
    // Annuler dans la dernière confirmation : rien n'est effacé.
    await tapText(tester, 'Tout effacer et recommencer');
    await tapText(tester, 'Annuler');
    expect(fake.fullResets, 0);
    await tapText(tester, 'Tout effacer et recommencer');
    await tester.tap(find.byKey(const Key('sport-reset-confirm')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(fake.fullResets, 1);
    final c = session.client!;
    expect(c.profile, isNull);
    expect(c.sessions, isEmpty);
    expect(c.foodEntries, isEmpty);
    expect(c.measurements, isEmpty);
    expect(c.dayLog('2026-11-20'), isEmpty);
    expect(session.user, isNotNull);
    // Le questionnaire d'accueil s'ouvre comme pour un nouvel inscrit.
    expect(find.byKey(const Key('onboarding')), findsOneWidget);
  });

  testWidgets('le propriétaire ne voit pas « Supprimer mon compte »', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.admins.add('coach1');
    await startAs(tester, fake, 'coach1');
    await tester.tap(find.byTooltip('Mon compte'));
    await tester.pumpAndSettle();
    expect(find.text('Supprimer mon compte'), findsNothing);
  });

  testWidgets('client : avis « ton coach a fermé son compte », puis fermé', (tester) async {
    final fake = FakeBackend()..addUser('c1', 'client');
    fake.users['c1']!['coachMode'] = 'ia';
    fake.profiles['c1'] = Profile().toJson();
    fake.notices['c1'] = [
      {'id': 7, 'kind': 'coach_deleted', 'body': 'Karim a fermé son compte Coach212. Le Coach IA te suit maintenant.'},
    ];
    await startAs(tester, fake, 'c1');
    expect(find.textContaining('Karim a fermé son compte'), findsOneWidget);
    await tester.tap(find.byTooltip('Fermer'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Karim a fermé son compte'), findsNothing);
    expect(fake.notices['c1'], isEmpty);
  });

  testWidgets('verrouillage biométrique : écran de déverrouillage au démarrage', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    await startAs(tester, fake, 'coach1', prefs: {'coach212_biometric_lock': true});
    expect(find.text('Bonjour Coach'), findsOneWidget);
    expect(find.text('Mes clients'), findsNothing);
    // Déconnexion douce : le compte reste mémorisé (écran « Bon retour »).
    await tester.tap(find.text('Utiliser mon mot de passe'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Bon retour,'), findsOneWidget);
    expect(find.text('Coach'), findsOneWidget);
    if (find.text('Mot de passe').evaluate().isEmpty) {
      await tester.tap(find.text('Utiliser mon mot de passe'));
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Mot de passe'), findsOneWidget);
    // « Changer de compte » oublie le compte et ramène au formulaire complet.
    final change = find.textContaining('Changer de compte', findRichText: true);
    await tester.ensureVisible(change);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(change);
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Email'), findsOneWidget);
  });

  FakeBackend watchFake() {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    final today = isoDate(DateTime.now());
    fake.records['client1/daylog'] = {
      today: {
        'date': today,
        'data': {
          'steps': 8200, 'restingHr': 58, 'maxHr': 171, 'device': 'Galaxy Watch6', 'source': 'samsung',
          'watchWorkouts': [
            {'type': 'STRENGTH_TRAINING', 'start': DateTime.now().toIso8601String(), 'minutes': 52, 'kcal': 410, 'avgHr': 132, 'maxHr': 171},
          ],
        },
      },
    };
    return fake;
  }

  testWidgets('montre : cœur et séances visibles par le client', (tester) async {
    await startAs(tester, watchFake(), 'client1');
    await _openDayDetails(tester);
    await tester.scrollUntilVisible(find.text('Cœur et séances'), 300, scrollable: _vertical());
    expect(find.text('Repos 58 bpm'), findsOneWidget);
    expect(find.textContaining('Musculation'), findsOneWidget);
    expect(find.textContaining('410 kcal'), findsOneWidget);
  });

  testWidgets('montre : cœur et séances visibles par le coach', (tester) async {
    await startAs(tester, watchFake(), 'coach1');
    await tapText(tester, 'Client Test');
    await tapText(tester, 'Journal');
    expect(find.text('Samsung Galaxy Watch'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('410 kcal'), 300, scrollable: _vertical());
    expect(find.textContaining('moy. 132 bpm'), findsOneWidget);
  });

  testWidgets('guides et photos de la semaine (4 vues)', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Progrès');
    await tapText(tester, 'Guides illustrés');
    expect(find.text('Bien se peser'), findsOneWidget);
    await tapText(tester, 'Mensurations');
    expect(find.text('Prendre ses mensurations'), findsOneWidget);
    await tapText(tester, 'Matériel');
    expect(find.text('Mètre ruban souple'), findsOneWidget);
    await tester.tap(find.byTooltip('Retour').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Semaine 0/4'), 300, scrollable: _vertical());
    await tapText(tester, 'Semaine 0/4');
    expect(find.text('Côté gauche'), findsOneWidget);
    expect(find.text('Côté droit'), findsOneWidget);
    expect(find.text('Dos'), findsOneWidget);
  });

  testWidgets('Coach IA seul : le client arrive dans son espace et discute avec le Coach IA', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = Profile().toJson();
    await startAs(tester, fake, 'client1');
    // Plus d'annuaire ni de code coach : l'espace s'ouvre tout de suite.
    expect(find.text('Choisis ton coach'), findsNothing);
    expect(find.text('Il te reste à manger'), findsOneWidget);
    await tapText(tester, 'Coach');
    expect(find.text('Ton Coach IA'), findsOneWidget);
    // Une question proposée part en un geste, puis un message écrit.
    await tapText(tester, 'Je suis invité à un mariage ce soir, je fais comment ?');
    expect(fake.aiChat.first['text'], 'Je suis invité à un mariage ce soir, je fais comment ?');
    expect(find.text(fake.aiChatReply), findsOneWidget);
    await tester.enterText(find.byKey(const Key('ai-chat-input')), 'Et demain ?');
    await tester.tap(find.byKey(const Key('ai-chat-send')));
    await tester.pumpAndSettle();
    expect(fake.aiChat.where((m) => m['role'] == 'user').map((m) => m['text']), ['Je suis invité à un mariage ce soir, je fais comment ?', 'Et demain ?']);
    expect(find.text(fake.aiChatReply), findsNWidgets(2));
  });

  testWidgets('marketplace : le coach règle son profil annuaire et accepte une demande de l\'annuaire', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client9', 'client');
    fake.coachPage = {'slug': 'coach-test', 'published': true, 'data': {}};
    fake.leads.add({
      'id': 'l1', 'name': 'Sara Alaoui', 'phone': '+212612345678', 'status': 'new', 'source': 'annuaire', 'clientId': 'client9',
      'createdAt': DateTime.now().toUtc().toIso8601String(), 'goal': 'Perte de gras', 'offer': 'Premium', 'answers': [],
    });
    await startAs(tester, fake, 'coach1');
    await tapText(tester, 'Ma page');
    expect(find.text('Annuaire Coach212'), findsOneWidget);
    await tapText(tester, 'Mon profil annuaire');
    await tapText(tester, 'Apparaître dans l\'annuaire');
    await tapText(tester, 'Ramadan');
    await tapText(tester, 'Enregistrer');
    expect(fake.listing['listed'], true);
    expect(fake.listing['specialties'], ['Ramadan']);
    expect(find.text('Visible'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Sara Alaoui'), 200, scrollable: _vertical());
    expect(find.text('Via l\'annuaire'), findsOneWidget);
    await tapText(tester, 'Sara Alaoui');
    await tapText(tester, 'Accepter');
    expect(fake.users['client9']!['coachId'], 'coach1');
    expect(find.textContaining('est maintenant ton client'), findsOneWidget);
  });

  testWidgets('en-tête : raccourcis thème et langue', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = Profile().toJson();
    final session = await startAs(tester, fake, 'client1');
    expect(find.byTooltip('Actualiser'), findsNothing);
    final before = Theme.of(tester.element(find.byKey(const ValueKey('theme_shortcut')))).brightness;
    await tester.tap(find.byKey(const ValueKey('theme_shortcut')));
    await tester.pumpAndSettle();
    expect(session.themeMode, before == Brightness.dark ? ThemeMode.light : ThemeMode.dark);
    await tester.tap(find.byKey(const ValueKey('lang_shortcut')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('lang_menu_en')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('EN'), findsOneWidget);
    expect(find.text('Today'), findsWidgets);
  });

  testWidgets('pas : cible personnelle et progression', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    final today = isoDate(DateTime.now());
    fake.records['client1/daylog'] = {today: {'date': today, 'data': {'steps': 6000}}};
    await startAs(tester, fake, 'client1');
    expect(find.byTooltip('Saisir les pas'), findsNothing);
    await _openDayDetails(tester);
    await tester.scrollUntilVisible(find.textContaining('pas (environ'), 300, scrollable: _vertical());
    await tapText(tester, 'Ma cible');
    await tapText(tester, '12 000');
    await tapText(tester, 'Enregistrer ma cible');
    expect(fake.profiles['client1']!['stepsGoal'], 12000);
    expect(find.text('6 000 / 12 000 pas'), findsOneWidget);
    expect(find.text('50 %'), findsOneWidget);
  });

  testWidgets('coach : invitation avec numéro WhatsApp', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    await startAs(tester, fake, 'coach1');
    await tapText(tester, 'Inviter');
    await tester.enterText(find.widgetWithText(TextField, 'Nom du client'), 'Sara Alaoui');
    await tester.enterText(find.widgetWithText(TextField, 'Numéro WhatsApp'), '06 12 34 56 78');
    await tapText(tester, 'Générer le code');
    expect(fake.lastInvite, {'name': 'Sara Alaoui', 'phone': '+212612345678'});
    expect(find.text('ABCD2345'), findsOneWidget);
    expect(find.text('Envoyer sur WhatsApp'), findsOneWidget);
  });

  testWidgets('coach : page de vente, puis demande acceptée avec code WhatsApp', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.leads.add({
      'id': 'lead1', 'name': 'Sara Alaoui', 'phone': '+212612345678', 'status': 'new', 'createdAt': '2026-11-29T10:00:00.000Z',
      'age': 29, 'sex': 'Femme', 'weight': 72.5, 'goal': 'Perte de gras', 'offer': 'Premium', 'health': 'Asthme léger',
      'answers': [{'question': 'Ton plus grand frein ?', 'answer': 'Le temps'}],
    });
    await startAs(tester, fake, 'coach1');
    expect(find.text('1'), findsWidgets); // pastille de l'onglet
    await tapText(tester, 'Ma page');
    expect(find.text('DEMANDES À TRAITER (1)'), findsOneWidget);

    // Création de la page : adresse, titre, formule d'exemple, témoignage.
    await tapText(tester, 'Créer ma page');
    await tester.enterText(find.widgetWithText(TextField, 'Adresse de ta page'), 'coach-test');
    await tester.enterText(find.widgetWithText(TextField, 'Titre accrocheur'), 'Perds 8 kg en 12 semaines');
    await tapText(tester, 'Ajouter un témoignage');
    await tester.enterText(find.widgetWithText(TextField, 'Ce qu\'il dit'), 'Top coach');
    await tapText(tester, 'Ajouter une question');
    await tester.enterText(find.widgetWithText(TextField, 'Question 1'), 'Ton plus grand frein ?');
    await tapText(tester, 'Enregistrer et publier');
    expect(fake.coachPage!['slug'], 'coach-test');
    expect(fake.coachPage!['published'], true);
    final data = fake.coachPage!['data'] as Map;
    expect(data['headline'], 'Perds 8 kg en 12 semaines');
    expect((data['offers'] as List).single['price'], 600);
    expect((data['testimonials'] as List).single['text'], 'Top coach');
    expect(data['questions'], ['Ton plus grand frein ?']);
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('En ligne'), findsOneWidget);
    expect(find.text('http://api/p/coach-test'), findsOneWidget);

    // La demande : réponses visibles, puis acceptation -> code d'activation à envoyer.
    await tapText(tester, 'Sara Alaoui');
    expect(find.textContaining('Le temps', findRichText: true), findsOneWidget);
    await tapText(tester, 'Accepter et envoyer le code');
    expect(find.text('LEAD2345'), findsOneWidget);
    expect(find.text('Envoyer sur WhatsApp'), findsOneWidget);
    expect(fake.leads.single['status'], 'accepted');
  });

  testWidgets('état de forme : fièvre -> conseils, repos et coach prévenu', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    await startAs(tester, fake, 'client1');
    await tester.scrollUntilVisible(find.text('Comment te sens-tu aujourd\'hui ?'), 300, scrollable: _vertical());
    expect(find.text('Comment te sens-tu aujourd\'hui ?'), findsOneWidget);
    await tapText(tester, '🤒  Pas en forme');
    await tapText(tester, '🤒 Fièvre');
    await tapText(tester, '🥱 Fatigue');
    await tester.enterText(find.widgetWithText(TextField, 'Précisions pour ton Coach IA (facultatif)'), '38,5 depuis hier');
    await tapText(tester, 'Envoyer et voir mes conseils');
    expect(fake.lastWellbeing!['symptoms'], ['fievre', 'fatigue']);
    expect(fake.lastWellbeing!['urgent'], true);
    expect(fake.lastWellbeing!['note'], '38,5 depuis hier');
    // Si une séance était prévue, on propose de la remplacer par du repos.
    if (find.text('Oui, repos').evaluate().isNotEmpty) await tapText(tester, 'Oui, repos');
    expect(find.text('Pas d\'entraînement aujourd\'hui'), findsOneWidget);
    expect(find.text('Quand consulter un médecin'), findsOneWidget);
    expect(find.text('Ton Coach IA en tient compte et adapte ton programme.'), findsOneWidget);
    await tapText(tester, 'Ça va mieux');
    expect(fake.lastWellbeing!['symptoms'], isEmpty);
    await tester.scrollUntilVisible(find.text('En forme aujourd\'hui 💪'), -300, scrollable: _vertical());
    expect(find.text('En forme aujourd\'hui 💪'), findsOneWidget);
  });

  testWidgets('coach : alerte santé, réponse rapide et alerte traitée', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    fake.alert = {'id': 7, 'date': isoDate(DateTime.now()), 'symptoms': ['fievre'], 'intensity': 'forte', 'note': '39 °C', 'summary': 'Fièvre (fort)', 'urgent': true};
    await startAs(tester, fake, 'coach1');
    expect(find.text('ALERTES SANTÉ'), findsOneWidget);
    expect(find.text('« 39 °C »'), findsOneWidget);
    expect(find.text('🚨 Fièvre (fort)'), findsOneWidget);
    await tapText(tester, 'Répondre');
    await tester.tap(find.byType(ActionChip).first);
    await tester.pumpAndSettle();
    await tapText(tester, 'Envoyer et marquer traité');
    expect(fake.handled!['id'], '7');
    expect(fake.handled!['reply'], contains('on met la séance en pause'));
    expect(fake.alert, isNull);
  });

  testWidgets('scan : fiche produit, alerte rouge, ajout au journal avec confirmation', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = (Profile()..allergies = [Allergen.lactose]..conditions = [Condition.sopk]).toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Repas');
    await openBarcodeScan(tester);
    await enterBarcode(tester, '6111242100206');
    expect(find.text('Yaourt nature'), findsOneWidget);
    expect(find.text('À éviter'), findsOneWidget);
    expect(find.textContaining('Contient un allergène'), findsOneWidget);
    expect(find.text('Nutri-Score A'), findsOneWidget);
    expect(find.textContaining('approximation'), findsOneWidget);
    await tapText(tester, 'Ajouter au journal');
    expect(find.text('Produit à éviter pour toi'), findsOneWidget);
    await tapText(tester, 'Ajouter quand même');
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    final entry = fake.records['client1/food']!.values.single['data'] as Map;
    expect(entry['name'], 'Yaourt nature · Jaouda');
    expect(entry['grams'], 100);
    expect(entry['kcal'], 60);
    expect(entry['sodiumMg'], 40);
    expect(entry['scan'], containsPair('alert', 'rouge'));
    expect(entry['scan'], containsPair('code', '6111242100206'));

    // Produit inconnu (l'écran rouvre sur le dernier onglet utilisé)
    await tester.ensureVisible(find.byKey(const Key('log-scan')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('log-scan')));
    await tester.pumpAndSettle();
    await enterBarcode(tester, '6111111111111');
    expect(find.text('Produit inconnu des bases Open Food Facts.'), findsOneWidget);
  });

  testWidgets('journal : ajouter un aliment à la main et écran scanner à deux onglets', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = Profile().toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Repas');
    await tester.scrollUntilVisible(find.byKey(const Key('log-add-food')), 300, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('log-add-food')));
    await tester.pumpAndSettle();
    expect(find.text('Chercher un aliment'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('log-scan')));
    await tester.pumpAndSettle();
    // Onglet Photo : déclencheur, galerie, conseils.
    await tester.tap(find.byKey(const Key('scan-tab-photo')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('scan-shutter')), findsOneWidget);
    expect(find.byKey(const Key('scan-gallery')), findsOneWidget);
    await tester.tap(find.byKey(const Key('scan-tips')));
    await tester.pumpAndSettle();
    expect(find.text('Pour une bonne estimation'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    // Onglet Code-barres : saisie à la main.
    await tester.tap(find.byKey(const Key('scan-tab-code')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('manual-barcode')), findsOneWidget);
    expect(find.byKey(const Key('scan-shutter')), findsNothing);
  });

  testWidgets('scan : vérification du panier depuis la liste de courses', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Repas');
    await tester.tap(find.byTooltip('Liste de courses'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Vérifier mon panier'));
    await tester.pumpAndSettle();
    for (final c in ['6111242100206', '6111021013222', '6111111111111']) {
      await tapText(tester, 'Scanner');
      await enterBarcode(tester, c);
    }
    await tapText(tester, 'Analyser le panier (3/20)');
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('51'), findsOneWidget);
    expect(find.text('1 à éviter pour toi'), findsOneWidget);
    expect(find.textContaining('Ultra-transformés (NOVA 4) : Confiture de fraises'), findsOneWidget);
    expect(find.text('Produit introuvable'), findsOneWidget);
    final basket = fake.records['client1/basket']!.values.single['data'] as Map;
    expect((basket['summary'] as Map)['averageScore'], 51);
    expect(basket['products'], hasLength(3));
  });

  testWidgets('coach : produits scannés et paniers dans le journal du client', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    final today = isoDate(DateTime.now());
    fake.records['client1/food'] = {
      '${today}_1': {'date': today, 'data': {'name': 'Yaourt nature · Jaouda', 'grams': 110, 'kcal': 66, 'protein': 4, 'carbs': 6, 'fat': 3, 'sodiumMg': 44,
        'scan': {'code': '6111242100206', 'score': 72, 'alert': 'rouge', 'reasons': ['Contient un allergène à éviter : milk.']}}},
    };
    fake.records['client1/basket'] = {
      '${today}_2': {'date': today, 'data': {'summary': {'averageScore': 51, 'analysed': 2, 'avoid': [{'code': '1'}], 'notHalal': []}, 'products': []}},
    };
    await startAs(tester, fake, 'coach1');
    await tapText(tester, 'Client Test');
    await tapText(tester, 'Journal');
    expect(find.text('Produits scannés (14 j)'), findsOneWidget);
    expect(find.text('Yaourt nature · Jaouda'), findsOneWidget);
    expect(find.textContaining(': 51/100'), findsOneWidget);
    expect(find.textContaining('1 à éviter'), findsOneWidget);
  });

  testWidgets('coach : clients à risque et relance rapide', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    fake.risk = [{'id': 'client1', 'logDays7': 0, 'sessions14': 0, 'lastWeighIn': null, 'weights': []}];
    await startAs(tester, fake, 'coach1', size: const Size(1280, 900));
    expect(find.text('CLIENTS À RISQUE (1)'), findsOneWidget);
    expect(find.text('Risque élevé'), findsOneWidget);
    expect(find.text('N\'a jamais rempli son journal'), findsOneWidget);
    await tapText(tester, 'Relancer');
    expect(find.text('Relancer Client'), findsOneWidget);
    await tapText(tester, 'Envoyer');
    expect(fake.messages.last['to'], 'client1');
    expect(fake.messages.last['body'] as String, contains('journal'));
    await tapText(tester, 'Adapter le programme');
    expect(find.text('Envoyer au client'), findsOneWidget);
  });
}

/// Ouvre « Ma journée en détail » sur l'écran Jour (pas, sommeil, montre, rappels…).
Future<void> _openDayDetails(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.text('Ma journée en détail'), 300, scrollable: _vertical());
  // Le défilement peut s'arrêter avec la ligne sous la barre d'onglets : on la centre avant de toucher.
  await tester.ensureVisible(find.text('Ma journée en détail'));
  await tester.pumpAndSettle();
  await tester.drag(_vertical(), const Offset(0, -120));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Ma journée en détail'));
  await tester.pumpAndSettle();
}
