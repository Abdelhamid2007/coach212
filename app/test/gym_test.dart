import 'package:coach212/core/gym.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/schedule.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:coach212/ui/client/gym_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

Gym gymWith(String osm) => Gym(name: 'Salle', week: parseOsmHours(osm));

void main() {
  group('horaires OpenStreetMap', () {
    test('cas courants', () {
      final w = parseOsmHours('Mo-Fr 06:00-23:00; Sa 08:00-20:00; Su off')!;
      expect(w[0], [const TimeRange(360, 1380)]);
      expect(w[4], [const TimeRange(360, 1380)]);
      expect(w[5], [const TimeRange(480, 1200)]);
      expect(w[6], isEmpty);
      expect(parseOsmHours('24/7')!.every((d) => d.single == const TimeRange(0, 1440)), isTrue);
      // Plusieurs plages, liste de jours, jours fériés ignorés.
      final m = parseOsmHours('Mo,We,Fr 07:00-12:00,15:00-22:00; PH off')!;
      expect(m[2], [const TimeRange(420, 720), const TimeRange(900, 1320)]);
      expect(m[1], isEmpty);
      // Passe minuit : la fin va sur le jour suivant (dimanche → lundi).
      final n = parseOsmHours('Su 18:00-02:00')!;
      expect(n[6], [const TimeRange(1080, 1440)]);
      expect(n[0], [const TimeRange(0, 120)]);
      // Une règle plus loin remplace les jours précédents.
      expect(parseOsmHours('Mo-Su 06:00-22:00; Fr 14:00-22:00')![4], [const TimeRange(840, 1320)]);
    });

    test('illisible : null (saisie à la main)', () {
      expect(parseOsmHours(null), isNull);
      expect(parseOsmHours(''), isNull);
      expect(parseOsmHours('Jan-Mar Mo-Fr 08:00-18:00'), isNull);
      expect(parseOsmHours('sunrise-sunset'), isNull);
      expect(parseOsmHours('Mo-Fr 08:00+'), isNull);
    });
  });

  group('ouverte maintenant ?', () {
    final gym = gymWith('Mo-Fr 06:00-23:00; Sa 08:00-20:00; Su off');
    // 14/12/2026 est un lundi.
    test('ouverte, ferme bientôt, fermée et prochaine ouverture', () {
      final open = gymStatus(gym, DateTime(2026, 12, 14, 10));
      expect(open.state, GymState.open);
      expect(open.until, DateTime(2026, 12, 14, 23));
      expect(gymStatusLabel(open, DateTime(2026, 12, 14, 10)), 'Ouverte · ferme à 23:00');

      final soon = gymStatus(gym, DateTime(2026, 12, 14, 22, 30));
      expect(soon.state, GymState.closingSoon);
      expect(gymStatusLabel(soon, DateTime(2026, 12, 14, 22, 30)), 'Ferme bientôt · dans 30 min (23:00)');

      final night = gymStatus(gym, DateTime(2026, 12, 14, 23, 30));
      expect(night.state, GymState.closed);
      expect(gymStatusLabel(night, DateTime(2026, 12, 14, 23, 30)), 'Fermée · ouvre demain à 06:00');

      // Samedi soir : rien le dimanche, ouvre lundi.
      final sat = gymStatus(gym, DateTime(2026, 12, 19, 21));
      expect(sat.nextOpen, DateTime(2026, 12, 21, 6));
      expect(gymStatusLabel(sat, DateTime(2026, 12, 19, 21)), 'Fermée · ouvre Lun. à 06:00');
    });

    test('plage qui passe minuit et 24 h/24', () {
      final late = gymWith('Mo-Su 06:00-02:00');
      final s = gymStatus(late, DateTime(2026, 12, 14, 23, 30));
      expect(s.isOpen, isTrue);
      expect(s.until, DateTime(2026, 12, 15, 2));
      expect(gymStatus(late, DateTime(2026, 12, 15, 1)).isOpen, isTrue);
      expect(gymStatus(late, DateTime(2026, 12, 15, 3)).state, GymState.closed);
      final always = gymStatus(gymWith('24/7'), DateTime(2026, 12, 14, 3));
      expect(gymStatusLabel(always, DateTime(2026, 12, 14, 3)), 'Ouverte 24 h/24');
      expect(gymStatus(Gym(name: 'X'), DateTime(2026, 12, 14)).state, GymState.unknown);
    });

    test('séance prévue en dehors des horaires', () {
      final mon = DateTime(2026, 12, 14);
      expect(sessionHoursWarning(gym, mon, 18 * 60 + 30, 19 * 60 + 30), isNull);
      expect(sessionHoursWarning(gym, mon, 22 * 60 + 30, 23 * 60 + 30), contains('ferme à 23:00'));
      expect(sessionHoursWarning(gym, mon, 5 * 60, 6 * 60), contains('fermée à 05:00'));
      expect(sessionHoursWarning(gym, DateTime(2026, 12, 20), 10 * 60, 11 * 60), contains('fermée ce jour-là'));
    });
  });

  test('salle Google : semaine de la fiche, gardée dans le profil, relue après 7 jours', () {
    final g = gymFromSearch({
      'id': 'google:ChIJabcdefghijk', 'source': 'google', 'name': 'Fitness Park', 'address': 'Maarif',
      'week': [[[360, 1380]], [[360, 1380]], [[360, 1380]], [[360, 1380]], [[360, 1380]], [[480, 1200]], []],
    }, '2026-12-14');
    expect(g.source, 'google');
    expect(g.on(DateTime.saturday), [const TimeRange(480, 1200)]);
    final p = Profile.fromJson((Profile()..gym = g).toJson());
    expect(p.gym!.name, 'Fitness Park');
    expect(p.gym!.on(DateTime.monday), [const TimeRange(360, 1380)]);
    expect(gymNeedsRefresh(p.gym!, DateTime(2026, 12, 20)), isFalse);
    expect(gymNeedsRefresh(p.gym!, DateTime(2026, 12, 21)), isTrue);
    expect(gymNeedsRefresh(p.gym!..source = 'manuel', DateTime(2026, 12, 30)), isFalse);
    // Sans horaires : saisie à la main.
    expect(gymFromSearch({'id': 'google:x', 'source': 'google', 'name': 'Y'}, '2026-12-14').source, 'manuel');
  });

  testWidgets('client : ajoute sa salle trouvée sur Google Maps, l\'onglet Séance dit si elle est ouverte', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = Profile().toJson();
    fake.gyms = [
      {
        'id': 'google:ChIJabcdefghijk', 'source': 'google', 'name': 'Fitness Park Maarif', 'address': 'Bd Zerktouni, Casablanca',
        'week': [for (var i = 0; i < 7; i++) [[0, 1440]]],
      },
    ];
    // Ouverte 24 h/24 : le résultat ne dépend pas de l'heure du test.
    {
      await startAs(tester, fake, 'client1');
      await tapText(tester, 'Séance');
      expect(find.text('Ajouter ma salle de sport'), findsOneWidget);
      await tapText(tester, 'Ajouter ma salle de sport');
      await tester.enterText(find.byKey(const ValueKey('gym_search_field')), 'Fitness Park');
      await tester.tap(find.byKey(const ValueKey('gym_search')));
      await tester.pumpAndSettle();
      expect(fake.gymQueries, ['Fitness Park|Casablanca']);
      await tester.tap(find.byKey(const ValueKey('gym_result_google:ChIJabcdefghijk')));
      await tester.pumpAndSettle();
      expect(find.textContaining('fiche Google Maps'), findsWidgets);
      await tester.scrollUntilVisible(find.byKey(const ValueKey('gym_save')), 300, scrollable: find.descendant(of: find.byType(GymScreen), matching: find.byType(Scrollable)).first);
      await tester.tap(find.byKey(const ValueKey('gym_save')));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.text('Fitness Park Maarif'), findsOneWidget);
      expect(find.text('Ouverte 24 h/24'), findsOneWidget);
      expect((fake.profiles['client1']!['gym'] as Map)['name'], 'Fitness Park Maarif');
    }
  });

  testWidgets('questionnaire d\'accueil : la salle exacte est demandée et gardée dans le profil', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.gyms = [
      {
        'id': 'google:ChIJabcdefghijk', 'source': 'google', 'name': 'Fitness Park Maarif', 'address': 'Bd Zerktouni, Casablanca',
        'week': [for (var i = 0; i < 7; i++) [[360, 1380]]],
      },
    ];
    await startAs(tester, fake, 'client1');
    while (find.text('Ta salle de sport').evaluate().isEmpty) {
      await tester.tap(find.byKey(const Key('welcome-next')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('welcome-gym-search')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('gym_search_field')), 'Fitness Park');
    await tester.tap(find.byKey(const ValueKey('gym_search')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('gym_result_google:ChIJabcdefghijk')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey('gym_save')), 300, scrollable: find.descendant(of: find.byType(GymScreen), matching: find.byType(Scrollable)).first);
    await tester.tap(find.byKey(const ValueKey('gym_save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('welcome-gym')), findsOneWidget);
    expect(find.text('Fitness Park Maarif'), findsOneWidget);
    while (find.text('Voir mon plan').evaluate().isEmpty) {
      await tester.tap(find.byKey(const Key('welcome-next')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('welcome-next')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(fake.gymQueries, ['Fitness Park|Casablanca']);
    final gym = fake.profiles['client1']!['gym'] as Map;
    expect(gym['name'], 'Fitness Park Maarif');
    expect(gym['source'], 'google');
  });
}
