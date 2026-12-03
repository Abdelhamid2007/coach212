import 'package:coach212/core/heart_rate.dart';
import 'package:coach212/core/training.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/heart_rate_sensor.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/ui/client/training_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('mesure 0x2A37 : valeur sur 8 et 16 bits, trame invalide', () {
    expect(parseHeartRate([0x00, 72]), 72);
    expect(parseHeartRate([0x16, 128, 0x10, 0x03]), 128); // drapeaux contact + RR, valeur 8 bits
    expect(parseHeartRate([0x01, 0x2C, 0x01]), 300);
    expect(parseHeartRate([0x01, 0x2C]), isNull);
    expect(parseHeartRate([]), isNull);
  });

  test('UUID courts et complets, service cardio reconnu', () {
    expect(shortUuid('0000180D-0000-1000-8000-00805F9B34FB'), '180d');
    expect(isHeartRateService('180D'), isTrue);
    expect(isHeartRateService('0000180f-0000-1000-8000-00805f9b34fb'), isFalse);
    expect(shortUuid('6e400001-b5a3-f393-e0a9-e50e24dcca9e'), '6e400001-b5a3-f393-e0a9-e50e24dcca9e');
    expect(serviceName('0000180d-0000-1000-8000-00805f9b34fb'), 'Heart Rate');
  });

  test('statistiques : moyenne, min, max, valeurs aberrantes ignorées, reprise', () {
    final s = HeartRateStats();
    expect(s.toJson(), isNull);
    for (final v in [100, 120, 0, 140, 255]) {
      s.add(v);
    }
    expect(s.toJson(), {'avg': 120, 'min': 100, 'max': 140, 'samples': 3});
    final back = HeartRateStats()..restore(s.toJson());
    back.add(160);
    expect(back.average, 130);
    expect(back.max, 160);
    expect(heartRateZone(150, 30), 3);
    expect(heartRateZone(150, null), isNull);
  });

  test('exploration : octets en hexadécimal et repérage du cardio affiché sur la montre', () {
    expect(hexBytes([10, 255, 72]), '0A FF 48');
    expect(parseHex('0a ff 48'), [10, 255, 72]);
    expect(parseHex('0x0A,0xFF'), [10, 255]);
    expect(parseHex('ABC'), isNull);
    expect(parseHex('zz'), isNull);
    expect(bpmPositions([0xAB, 0x01, 72, 0x00, 73], 72), [2, 4]);
    expect(bpmPositions([1, 2, 3], 72), isEmpty);
  });

  testWidgets('séance : bouton de connexion, BPM en direct, cardio enregistré avec la séance', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.currentUser = 'client1';
    final client = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1');
    final hr = HeartRateMonitor();
    await tester.pumpWidget(MaterialApp(
        home: LiveSession(client: client, date: DateTime(2026, 12, 2), workout: Workout('Jambes', [ProgramExercise('squat_barre', 1, '8-10', 0)]), heartRate: hr)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('hr_connect')), findsOneWidget);
    expect(find.text('Connecter un capteur cardio'), findsOneWidget);

    hr
      ..deviceName = 'Peps 1R'
      ..onBpm(118)
      ..onBpm(132);
    await tester.pump();
    expect(find.byKey(const ValueKey('hr_connect')), findsNothing);
    expect(find.text('132 bpm'), findsOneWidget);
    expect(find.textContaining('Peps 1R'), findsOneWidget);
    expect(find.textContaining('moy. 125'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('done_0_0')));
    await tester.pump();
    await tester.tap(find.text('Terminer'));
    await tester.pumpAndSettle();
    final saved = client.sessions.last['data'] as Map;
    expect(saved['heartRate'], {'avg': 125, 'min': 118, 'max': 132, 'samples': 2});
    expect(find.byKey(const ValueKey('summary_hr')), findsOneWidget);
  });
}
