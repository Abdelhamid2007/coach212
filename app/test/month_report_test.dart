import 'dart:typed_data';

import 'package:coach212/core/models.dart';
import 'package:coach212/core/month_report.dart';
import 'package:coach212/ui/client/month_report_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

Map<String, dynamic> sess(String date, {bool pr = false, int min = 60}) => {
      'id': date,
      'date': date,
      'data': {
        'durationMin': min,
        'sets': [
          {'exerciseId': 'squat_barre', 'weight': 60, 'reps': 8, if (pr) 'pr': true},
          {'exerciseId': 'squat_barre', 'weight': 60, 'reps': 8},
        ],
      },
    };

Map<String, dynamic> photo(String date, String pose) => {'id': '$date-$pose', 'date': date, 'data': {'pose': pose, 'url': 'http://api/photos/$date-$pose'}};

void main() {
  final measurements = [
    {'date': '2026-09-01', 'data': {'weight': 95}},
    {'date': '2026-10-28', 'data': {'weight': 84.0, 'waist': 96}},
    {'date': '2026-11-05', 'data': {'weight': 83.1}},
    {'date': '2026-11-29', 'data': {'weight': 81.6, 'waist': 93, 'bodyFatNavy': 22.4}},
  ];

  test('bilan d\'un mois calendaire : mesures, séances, pas, jours suivis', () {
    final r = buildMonthReport(
      month: DateTime(2026, 11, 15),
      measurements: measurements,
      sessions: [sess('2026-10-31'), sess('2026-11-03', pr: true), sess('2026-11-20', min: 45)],
      foods: [{'date': '2026-11-03'}, {'date': '2026-11-04'}, {'date': '2026-11-04'}, {'date': '2026-12-01'}],
      dayLogs: {'2026-11-02': {'steps': 8000}, '2026-11-03': {'steps': 10000}, '2026-11-04': {'waterMl': 500}, '2026-12-01': {'steps': 99999}},
    );
    expect(r.month, DateTime(2026, 11));
    // Référence : la pesée du 28 octobre (moins de 31 jours avant le mois).
    expect(r.kgChange, -2.4);
    expect(r.waistChange, -3.0);
    // Une seule mesure de masse grasse : pas de variation.
    expect(r.bodyFatChange, isNull);
    expect(r.sessions, 2);
    expect(r.minutes, 105);
    expect(r.volumeKg, 4 * 480);
    expect(r.records, 1);
    expect(r.activeDays, 3); // 3, 4 et 20 novembre
    expect(r.stepsAvg, 9000);
  });

  test('sans mesure récente avant le mois, la référence est la première du mois', () {
    // Octobre : la pesée du 1er septembre (30 jours avant) sert de référence.
    expect(buildMonthReport(month: DateTime(2026, 10), measurements: measurements, sessions: const []).kgChange, -11.0);
    // Un mois plus tard, elle est trop loin : une seule mesure en octobre, pas de variation.
    final old = [measurements.first, {'date': '2026-10-28', 'data': {'weight': 84.0}}];
    expect(buildMonthReport(month: DateTime(2026, 10), measurements: [{'date': '2026-08-15', 'data': {'weight': 95}}, old.last], sessions: const []).kgChange, isNull);
    final nov = buildMonthReport(month: DateTime(2026, 11), measurements: measurements.where((m) => m['date'] != '2026-10-28').toList(), sessions: const []);
    expect(nov.kgChange, -1.5);
  });

  test('photos avant / après par vue', () {
    final r = buildMonthReport(
      month: DateTime(2026, 11),
      measurements: const [],
      sessions: const [],
      photos: [
        photo('2026-10-20', 'face'),
        photo('2026-11-02', 'face'),
        photo('2026-11-27', 'face'),
        photo('2026-11-10', 'dos'), // une seule photo de dos : rien à comparer
        photo('2026-11-03', 'profil'),
        photo('2026-11-24', 'droite'),
        photo('2026-12-02', 'gauche'),
      ],
    );
    expect(r.photos.keys.toSet(), {'face', 'droite'});
    expect(r.photos['face']!.before.date, '2026-10-20');
    expect(r.photos['face']!.after.date, '2026-11-27');
    expect(r.photos['droite']!.before.date, '2026-11-03');
    expect(r.defaultPose, 'face');
    expect(r.isEmpty, isFalse);
  });

  test('mois proposés et mois par défaut', () {
    final months = reportMonths(
      now: DateTime(2026, 12, 4),
      measurements: measurements,
      sessions: [sess('2026-12-02')],
      photos: [photo('2027-01-01', 'face')],
    );
    expect(months, [DateTime(2026, 12), DateTime(2026, 11), DateTime(2026, 10), DateTime(2026, 9)]);
    // Première semaine du mois : le mois dernier, complet.
    expect(defaultReportMonth(DateTime(2026, 12, 4), months), DateTime(2026, 11));
    expect(defaultReportMonth(DateTime(2026, 12, 15), months), DateTime(2026, 12));
    expect(defaultReportMonth(DateTime(2027, 2, 15), months), DateTime(2026, 12));
  });

  test('message de partage avec le code', () {
    final r = buildMonthReport(month: DateTime(2026, 11), measurements: measurements, sessions: [sess('2026-11-03', pr: true)]);
    final msg = monthShareMessage(r, code: 'AMI777', days: 7);
    expect(msg, contains('Mon bilan de novembre 2026 avec Coach212 : -2,4 kg, -3,0 cm de tour de taille, 1 séances, 1 records'));
    expect(msg, contains('mon code AMI777 (7 jours offerts)'));
    expect(monthShareMessage(r), contains('Essaie : https://coach212.pages.dev'));
  });

  testWidgets('le client crée son bilan du mois et partage l\'image', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = Profile().toJson();
    final today = DateTime.now();
    String d(int n) => isoDate(today.subtract(Duration(days: n)));
    fake.records['client1/session'] = {for (var i = 0; i < 3; i++) d(i): sess(d(i))};
    fake.records['client1/measurement'] = {
      d(20): {'id': d(20), 'date': d(20), 'data': {'weight': 82.0}},
      d(0): {'id': d(0), 'date': d(0), 'data': {'weight': 80.5}},
    };
    Uint8List? png;
    String? name, text;
    MonthReportScreen.share = (p, n, t) async {
      png = p;
      name = n;
      text = t;
    };
    addTearDown(() => MonthReportScreen.share = (p, n, t) async {});

    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Progrès');
    expect(tester.takeException(), isNull, reason: 'progres');
    await tapText(tester, 'Créer mon bilan du mois à partager');
    expect(find.text('Mon bilan du mois'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'ecran');
    expect(find.byKey(const Key('month-share-card')), findsOneWidget);
    expect(find.byKey(const Key('report-card-code')), findsOneWidget);
    expect(find.text('AMI777'), findsOneWidget);

    // Format story, puis sans le code.
    await tester.tap(find.text('Story'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('month-share-card'))), const Size(360, 640));
    expect(tester.takeException(), isNull, reason: 'story');
    await tester.ensureVisible(find.byKey(const Key('report-code')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('report-code')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('report-card-code')), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('report-share')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('report-share')));
    await tester.runAsync(() async {
      for (var i = 0; i < 50 && png == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();
    expect(png, isNotNull);
    // Image PNG en haute définition (3 × 360 × 640).
    expect(png!.sublist(1, 4), 'PNG'.codeUnits);
    expect(name, startsWith('bilan-coach212-'));
    expect(text, contains('Coach212'));
    expect(text, isNot(contains('AMI777')));
    expect(tester.takeException(), isNull);
  });
}
