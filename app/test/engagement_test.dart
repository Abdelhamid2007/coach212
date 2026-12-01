// Messages vocaux et défis du coach (interface, avec le faux backend).
import 'dart:typed_data';

import 'package:coach212/core/challenges.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/main.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/services/voice.dart';
import 'package:coach212/ui/messages_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

class FakeRecorder extends VoiceRecorder {
  bool started = false;
  @override
  Future<bool> start() async => started = true;
  @override
  Duration get elapsed => started ? const Duration(seconds: 7) : Duration.zero;
  @override
  Future<VoiceClip?> stop() async {
    started = false;
    return VoiceClip(Uint8List.fromList(List.filled(300, 65)), 'audio/mp4', const Duration(seconds: 7));
  }
  @override
  Future<void> cancel() async => started = false;
  @override
  Future<void> dispose() async {}
}

Future<void> startAs(WidgetTester tester, FakeBackend fake, String uid, {Size size = const Size(412, 915)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'coach212_token': 'jeton'});
  fake.currentUser = uid;
  final session = AppSession(Api(client: fake.client, baseUrl: 'http://api'))..watchEnabled = false;
  await tester.runAsync(session.start);
  await tester.pumpWidget(Coach212App(session: session));
  await tester.pumpAndSettle();
}

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await settle(tester);
}

FakeBackend withClient() {
  final fake = FakeBackend()..addUser('coach1', 'coach');
  fake.addUser('client1', 'client', coachId: 'coach1');
  fake.addUser('client2', 'client', coachId: 'coach1');
  fake.profiles['client1'] = Profile().toJson();
  return fake;
}

void main() {
  MessagesScreen.recorderFactory = FakeRecorder.new;

  testWidgets('vocal : le coach enregistre, envoie, et voit la bulle à écouter', (tester) async {
    final fake = withClient();
    await startAs(tester, fake, 'coach1', size: const Size(1280, 900));
    await tap(tester, find.text('Client Test').first);
    await tap(tester, find.text('Messages'));
    await tap(tester, find.byKey(const Key('voice-record')));
    expect(find.textContaining('Enregistrement… 0:07'), findsOneWidget);
    // Annuler ne envoie rien.
    await tap(tester, find.byKey(const Key('voice-cancel')));
    expect(fake.messages, isEmpty);
    await tap(tester, find.byKey(const Key('voice-record')));
    await tap(tester, find.byKey(const Key('voice-send')));
    // Laisse passer une actualisation pour récupérer le message.
    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
    expect(fake.messages.single['kind'], 'voice');
    expect(fake.messages.single['durationMs'], 7000);
    expect(find.byType(VoiceBubble), findsOneWidget);
    expect(find.text('0:07'), findsOneWidget);
  });

  testWidgets('défi : le coach lance un défi pour tous, le client le voit et le coche', (tester) async {
    final fake = withClient();
    await startAs(tester, fake, 'coach1', size: const Size(1280, 900));
    await tap(tester, find.text('Client Test').first);
    await tap(tester, find.text('Journal'));
    expect(find.text('Aucun défi en cours'), findsOneWidget);
    await tap(tester, find.text('Lancer un défi'));
    await tap(tester, find.byKey(const Key('challenge-type')));
    await tap(tester, find.text('⭐ Défi libre (le client coche)').last);
    await tester.enterText(find.byKey(const Key('challenge-title')), 'Zéro soda');
    await tap(tester, find.byKey(const Key('challenge-everyone')));
    await tap(tester, find.text('Lancer le défi'));
    for (final uid in ['client1', 'client2']) {
      final list = Challenge.listFromPlan(fake.plans['$uid/challenges']);
      expect(list.single.title, 'Zéro soda');
      expect(list.single.type, ChallengeType.custom);
    }
    expect(fake.messages.where((m) => (m['body'] as String).startsWith('🏁 Nouveau défi : Zéro soda')), hasLength(2));
    expect(find.text('Zéro soda'), findsOneWidget);
    expect(find.text('0 / 7 jours'), findsOneWidget);
  });

  testWidgets('défi : le client voit le défi dans l\'onglet Jour et le coche', (tester) async {
    final fake = withClient();
    final today = isoDate(DateTime.now());
    fake.plans['client1/challenges'] = {
      'items': [Challenge(id: 'c1', title: 'Zéro soda', type: ChallengeType.custom, start: today, days: 7).toJson()],
    };
    await startAs(tester, fake, 'client1');
    await tester.scrollUntilVisible(find.text('Zéro soda'), 300, scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
    expect(find.text('Défis de ton coach'), findsOneWidget);
    await tap(tester, find.text('Fait aujourd\'hui'));
    expect((fake.records['client1/daylog']![today]!['data'] as Map)['challenges'], isA<Map>());
    expect(find.text('1 / 7 jours'), findsOneWidget);
  });
}
