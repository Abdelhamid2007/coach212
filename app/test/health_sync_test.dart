import 'package:coach212/services/health_sync_types.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HealthDay.toJson', () {
    test('sommeil : durée, heures, phases et source', () {
      final d = HealthDay(
        sleepHours: 7.25,
        sleepStart: DateTime(2026, 12, 3, 23, 10),
        sleepEnd: DateTime(2026, 12, 4, 6, 40),
        sleepDeepMin: 80,
        sleepRemMin: 95,
        sleepAwakeMin: 12,
        weightKg: 78.46,
      );
      final j = d.toJson();
      expect(j['sleepHours'], 7.3);
      expect(j['sleepSource'], 'health');
      expect(j['sleepStart'], '2026-12-03T23:10:00');
      expect(j['sleepEnd'], '2026-12-04T06:40:00');
      expect(j['sleepDeepMin'], 80);
      expect(j['sleepRemMin'], 95);
      expect(j.containsKey('sleepLightMin'), isFalse);
      expect(j['syncedWeightKg'], 78.5);
    });

    test('sans sommeil : aucune clé de sommeil', () {
      final j = HealthDay(steps: 4200).toJson();
      expect(j, {'steps': 4200});
      expect(HealthDay().isEmpty, isTrue);
    });
  });

  group('healthDayChanges', () {
    final fresh = HealthDay(steps: 5000, sleepHours: 6.5, sleepStart: DateTime(2026, 12, 3, 23), sleepEnd: DateTime(2026, 12, 4, 5, 30)).toJson();

    test('rien de nouveau : null', () {
      expect(healthDayChanges({...fresh, 'waterMl': 750}, fresh), isNull);
    });

    test('nouvelles données : tout est renvoyé', () {
      final c = healthDayChanges({'steps': 3000}, fresh)!;
      expect(c['steps'], 5000);
      expect(c['sleepHours'], 6.5);
    });

    test('sommeil saisi à la main : gardé, les pas sont quand même mis à jour', () {
      final c = healthDayChanges({'steps': 3000, 'sleepHours': 8.0, 'sleepSource': 'manual'}, fresh)!;
      expect(c['steps'], 5000);
      for (final k in sleepKeys) {
        expect(c.containsKey(k), isFalse, reason: k);
      }
    });

    test('sommeil manuel et pas inchangés : null', () {
      expect(healthDayChanges({'steps': 5000, 'sleepHours': 8.0, 'sleepSource': 'manual'}, fresh), isNull);
    });
  });

  group('healthWeightChange', () {
    test('pas de pesée ce jour-là : le poids de la balance est enregistré', () {
      expect(healthWeightChange(null, 81.04), {'weight': 81.0, 'weightSource': 'health'});
      expect(healthWeightChange({'waist': 90}, 81.0), {'weight': 81.0, 'weightSource': 'health'});
    });

    test('pesée à la main : jamais écrasée', () {
      expect(healthWeightChange({'weight': 80.2}, 81.0), isNull);
    });

    test('pesée venue de la balance : mise à jour si elle change', () {
      expect(healthWeightChange({'weight': 81.0, 'weightSource': 'health'}, 81.0), isNull);
      expect(healthWeightChange({'weight': 81.0, 'weightSource': 'health'}, 80.6), {'weight': 80.6, 'weightSource': 'health'});
    });

    test('valeur absente ou absurde : ignorée', () {
      expect(healthWeightChange(null, null), isNull);
      expect(healthWeightChange(null, 5), isNull);
    });
  });

  group('healthDaysToSync', () {
    final now = DateTime(2026, 12, 4, 10, 30);

    test('première synchro : les 7 derniers jours, du plus ancien à aujourd\'hui', () {
      final days = healthDaysToSync(now, null);
      expect(days.length, 7);
      expect(days.first, DateTime(2026, 11, 28));
      expect(days.last, DateTime(2026, 12, 4));
    });

    test('déjà relu aujourd\'hui : seulement aujourd\'hui', () {
      expect(healthDaysToSync(now, DateTime(2026, 12, 4, 8)), [DateTime(2026, 12, 4)]);
    });

    test('app pas ouverte depuis 3 jours : les jours manqués sont comblés', () {
      expect(healthDaysToSync(now, DateTime(2026, 12, 1, 22)), [DateTime(2026, 12, 1), DateTime(2026, 12, 2), DateTime(2026, 12, 3), DateTime(2026, 12, 4)]);
    });

    test('absent depuis un mois : 7 jours au plus', () {
      expect(healthDaysToSync(now, DateTime(2026, 11, 1)).length, 7);
    });
  });

  group('bestSourceSteps', () {
    test('aucun relevé : null', () => expect(bestSourceSteps(const []), isNull));

    test('additionne les relevés d\'une app, garde l\'app qui compte le plus', () {
      expect(
        bestSourceSteps(const [('Samsung Health', 1200), ('Samsung Health', 2070), ('Google Fit', 3000)]),
        3270,
      );
    });
  });

  test('une lecture partielle ne change pas les données écrites', () {
    expect(HealthDay(steps: 3270, partial: true).toJson(), {'steps': 3270});
  });

  test('distance du jour : en km, arrondie, gardée par la synchro', () {
    expect(HealthDay(steps: 4109, distanceKm: 2.9461).toJson(), {'steps': 4109, 'distanceKm': 2.95});
    expect(bestSourceTotal(const [('Samsung Health', 1200.5), ('Samsung Health', 800), ('Google Fit', 1500)]), 2000.5);
  });
}
