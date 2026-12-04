import 'package:coach212/core/models.dart';
import 'package:coach212/core/dishes.dart';
import 'package:coach212/main.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/offline.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/ui/client/scan.dart';
import 'package:coach212/ui/exercise_animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_flow_test.dart' show startAs;
import 'fake_backend.dart';

void main() {
  ScannerPage.cameraEnabled = false;
  ExerciseAnimation.play = false;

  testWidgets('hors ligne : l\'app s\'ouvre sans réseau avec ses données, les saisies partent au retour du réseau', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = Profile().toJson();
    final today = DateTime.now();
    final day = isoDate(today);

    // 1. En ligne : un repas noté, la copie est gardée sur le téléphone.
    final online = await startAs(tester, fake, 'client1');
    await tester.runAsync(() => online.client!.logFood(today, name: 'Harira', macros: const Macros(200, 10, 25, 5, 0, 600)));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    expect(fake.records['client1/food']!.values, hasLength(1));
    expect(find.byKey(const Key('offline-banner')), findsNothing);

    // 2. L'app est fermée puis rouverte sans réseau : pas de déconnexion, les données sont là.
    await tester.pumpWidget(const SizedBox());
    fake.offline = true;
    final session = AppSession(Api(client: fake.client, baseUrl: 'http://api'))..watchEnabled = false;
    await tester.runAsync(session.start);
    await tester.pumpWidget(Coach212App(session: session));
    await tester.pumpAndSettle();
    expect(session.user?.id, 'client1');
    expect(session.startedOffline, isTrue);
    final c = session.client!;
    expect(c.offline, isTrue);
    expect(c.error, isNull);
    expect(c.profile, isNotNull);
    expect(c.foodsOn(day).single['data']['name'], 'Harira');
    expect(find.byKey(const Key('offline-banner')), findsOneWidget);
    expect(find.text('Hors ligne'), findsOneWidget);
    // La séance du jour se calcule sans réseau.
    expect(() => c.activeProgram, returnsNormally);

    // 3. Saisies hors ligne : eau, repas, poids, suppression du premier repas. Rien ne part, tout est gardé.
    await tester.runAsync(() async {
      await c.updateDayLog(today, {'waterMl': 750});
      await c.logFood(today, name: 'Msemen', macros: const Macros(300, 6, 40, 12, 0, 300));
      await c.saveMeasurement(today, {'weight': 81.5});
      await c.deleteFood(c.foodsOn(day).firstWhere((f) => f['data']['name'] == 'Harira')['id'] as String);
    });
    await tester.pumpAndSettle();
    expect(c.pendingWrites, 4);
    expect(find.textContaining('4 saisies en attente d\'envoi'), findsOneWidget);
    expect(fake.records['client1/daylog']?[day], isNull);

    // 4. Rouverte encore hors ligne : les saisies sont toujours là.
    final again = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1')..offlineCache = true;
    await tester.runAsync(again.load);
    expect(again.offline, isTrue);
    expect(again.dayLog(day)['waterMl'], 750);
    expect([for (final f in again.foodsOn(day)) f['data']['name']], ['Msemen']);
    expect(again.currentWeight, 81.5);

    // 5. Le réseau revient : tout part dans l'ordre et le bandeau disparaît.
    fake.offline = false;
    late bool back;
    await tester.runAsync(() async => back = await c.sync());
    await tester.pumpAndSettle();
    expect(back, isTrue);
    expect(c.offline, isFalse);
    expect(c.pendingWrites, 0);
    expect((fake.records['client1/daylog']![day]!['data'] as Map)['waterMl'], 750);
    expect([for (final f in fake.records['client1/food']!.values) (f['data'] as Map)['name']], ['Msemen']);
    expect((fake.records['client1/measurement']![day]!['data'] as Map)['weight'], 81.5);
    expect(await tester.runAsync(OfflineStore.queue), isEmpty);
    expect(find.byKey(const Key('offline-banner')), findsNothing);
  });

  testWidgets('hors ligne : sans copie sur le téléphone, message d\'erreur comme avant', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = Profile().toJson();
    SharedPreferences.setMockInitialValues({});
    fake.offline = true;
    final c = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1')..offlineCache = true;
    await tester.runAsync(c.load);
    expect(c.error, isNotNull);
    expect(c.offline, isFalse);
  });

  testWidgets('file d\'attente : seule la dernière saisie d\'un élément compte, une saisie refusée ne bloque pas', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.currentUser = 'client1';
    await tester.runAsync(() async {
      await OfflineStore.enqueue(PendingWrite(uid: 'client1', op: 'put', kind: 'daylog', id: '2026-12-01', date: '2026-12-01', data: {'waterMl': 250}));
      await OfflineStore.enqueue(PendingWrite(uid: 'client1', op: 'put', kind: 'daylog', id: '2026-12-01', date: '2026-12-01', data: {'waterMl': 500}));
      await OfflineStore.enqueue(PendingWrite(uid: 'autre', op: 'put', kind: 'daylog', id: '2026-12-01', date: '2026-12-01', data: {'waterMl': 1}));
    });
    expect(await tester.runAsync(() => OfflineStore.count('client1')), 1);
    final sent = await tester.runAsync(() => OfflineStore.flush(Api(client: fake.client, baseUrl: 'http://api'), 'client1'));
    expect(sent, 1);
    expect((fake.records['client1/daylog']!['2026-12-01']!['data'] as Map)['waterMl'], 500);
    // Les saisies d'un autre compte attendent leur propriétaire.
    expect(await tester.runAsync(() => OfflineStore.count('autre')), 1);
  });
}
