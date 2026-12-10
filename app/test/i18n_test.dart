import 'package:coach212/core/foods.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/training.dart';
import 'package:coach212/l10n/l10n.dart';
import 'package:coach212/ui/client/scan.dart';
import 'package:coach212/ui/exercise_animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

void main() {
  ScannerPage.cameraEnabled = false;
  ExerciseAnimation.play = false;
  tearDown(() => appLang = AppLang.fr);

  test('tr : texte exact, modèle avec valeurs, repli en français', () {
    appLang = AppLang.en;
    expect(tr('Repas'), 'Meals');
    expect(tr('Texte jamais traduit'), 'Texte jamais traduit');
    appLang = AppLang.ar;
    expect(tr('Repas'), 'الوجبات');
    appLang = AppLang.fr;
    expect(tr('Repas'), 'Repas');
  });

  test('aliments et exercices traduits, valeur française gardée pour les données', () {
    appLang = AppLang.en;
    final food = foods.first;
    expect(food.name, isNot(food.nameFr));
    final ex = exercises.first;
    expect(ex.name, isNot(ex.nameFr));
    expect(Goal.values.first.label, isNot(Goal.values.first.labelFr));
  });

  for (final lang in [AppLang.ar, AppLang.en]) {
    testWidgets('client en ${lang.name} : tous les onglets s\'affichent', (tester) async {
      final fake = FakeBackend()..addUser('coach1', 'coach');
      fake.addUser('client1', 'client', coachId: 'coach1');
      fake.profiles['client1'] = Profile().toJson();
      await startAs(tester, fake, 'client1', prefs: {'coach212_lang': lang.name});
      expect(appLang, lang);
      final dir = tester.widget<Directionality>(find.byType(Directionality).first);
      expect(dir.textDirection, lang.rtl ? TextDirection.rtl : TextDirection.ltr);
      for (final tab in ['Repas', 'Séance', 'Progrès', 'Coach', 'Jour']) {
        await tapText(tester, tr(tab));
        expect(tester.takeException(), isNull);
      }
    });
  }

  for (final lang in [AppLang.ar, AppLang.en]) {
    testWidgets('questionnaire d\'accueil en ${lang.name} : tous les écrans s\'affichent', (tester) async {
      final fake = FakeBackend()..addUser('client1', 'client');
      await startAs(tester, fake, 'client1', prefs: {'coach212_lang': lang.name});
      while (find.text(tr('Voir mon plan')).evaluate().isEmpty) {
        await tester.tap(find.byKey(const Key('welcome-next')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byKey(const Key('welcome-next')));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(fake.profiles['client1']?['lifestyle'], isNotNull);
    });
  }

  for (final lang in [AppLang.ar, AppLang.en]) {
    testWidgets('coach en ${lang.name} : fiche client et onglets', (tester) async {
      final fake = FakeBackend()..addUser('coach1', 'coach');
      fake.addUser('client1', 'client', coachId: 'coach1');
      fake.profiles['client1'] = (Profile()..conditions = [Condition.diabete]).toJson();
      await startAs(tester, fake, 'coach1', size: const Size(1280, 900), prefs: {'coach212_lang': lang.name});
      expect(find.text(tr('Mes clients')), findsOneWidget);
      await tapText(tester, 'Client Test');
      expect(find.text(tr('Identité et objectif').toUpperCase()), findsOneWidget);
      for (final tab in ['Journal', 'Progrès', 'Nutrition', 'Entraînement', 'Messages']) {
        await tapText(tester, tr(tab));
        expect(tester.takeException(), isNull);
      }
      // Le programme envoyé reste en français dans les données.
      await tapText(tester, tr('Entraînement'));
      await tapText(tester, tr('Envoyer au client'));
      final name = fake.plans['client1/training']!['name'] as String;
      expect(name, isNot(matches(RegExp(r'[\u0600-\u06FF]'))));
    });
  }

  testWidgets('téléphone en arabe : l\'app démarre en arabe', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('ar', 'MA');
    addTearDown(() => tester.platformDispatcher.localeTestValue = const Locale('fr', 'MA'));
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    await startAs(tester, fake, 'client1');
    expect(appLang, AppLang.ar);
    expect(find.text('الوجبات'), findsWidgets);
  });

  testWidgets('changer de langue dans l\'app met à jour l\'écran', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    final s = await startAs(tester, fake, 'client1');
    expect(find.text('Repas'), findsWidgets);
    await tester.runAsync(() => s.setLang(AppLang.en));
    await tester.pumpAndSettle();
    expect(find.text('Meals'), findsWidgets);
    expect(find.text('Repas'), findsNothing);
    expect(fake.users['client1']!['lang'], 'en');
  });
}
