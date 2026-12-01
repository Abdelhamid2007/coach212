import 'package:coach212/core/models.dart';
import 'package:coach212/core/share_progress.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

void main() {
  test('message de partage avec les progrès et le lien de parrainage', () {
    final s = progressSummary(
      measurements: [
        {'date': '2026-10-01', 'data': {'weight': 88.0, 'waist': 98.0}},
        {'date': '2026-11-26', 'data': {'weight': 83.8, 'waist': 93.5}},
      ],
      sessions: [for (var i = 0; i < 18; i++) {'date': '2026-11-01', 'data': {}}],
      now: DateTime(2026, 12, 1),
    );
    expect(s.weeks, 8);
    final msg = shareMessage(s, code: 'AMI777');
    expect(msg, contains('-4,2 kg'));
    expect(msg, contains('-4,5 cm de tour de taille'));
    expect(msg, contains('18 séances'));
    expect(msg, contains('en 8 semaines'));
    expect(msg, contains('https://coach212.pages.dev/?ref=AMI777'));
    // Sans progrès ni code : un message simple.
    final first = shareMessage(progressSummary(measurements: const [], sessions: const [], now: DateTime(2026, 12, 1)));
    expect(first, contains('Je me suis lancé(e)'));
    expect(first, contains(siteUrl));
  });

  testWidgets('la carte « Invite tes amis » montre le code et le message', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = (Profile()..sex = Sex.homme..weightKg = 85..heightCm = 178..age = 32).toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Progrès');
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('share-card')), findsOneWidget);
    expect(find.text('AMI777'), findsOneWidget);
    expect(find.textContaining('2 ami(s) inscrit(s) · 14 jours'), findsOneWidget);
    final msg = tester.widget<Text>(find.byKey(const Key('share-message'))).data!;
    expect(msg, contains('?ref=AMI777'));
  });
}
