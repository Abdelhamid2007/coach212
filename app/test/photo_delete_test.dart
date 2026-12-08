import 'package:coach212/core/models.dart';
import 'package:coach212/ui/client/scan.dart';
import 'package:coach212/ui/exercise_animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

void main() {
  ScannerPage.cameraEnabled = false;
  ExerciseAnimation.play = false;

  testWidgets('client : supprimer une photo de progression, avec confirmation', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    fake.records['client1/photo'] = {
      'p1': {'date': '2026-10-01', 'data': {'pose': 'face', 'key': 'k1', 'url': 'http://api/photos/k1'}},
      'p2': {'date': '2026-11-01', 'data': {'pose': 'face', 'key': 'k2', 'url': 'http://api/photos/k2'}},
    };
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Progrès');
    await tapText(tester, 'Gérer mes photos (2)');
    expect(find.text('Mes photos'), findsOneWidget);

    // Annuler ne supprime rien.
    await tester.tap(find.byTooltip('Supprimer la photo').first);
    await tester.pumpAndSettle();
    expect(find.text('Supprimer cette photo ?'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(fake.records['client1/photo']!.length, 2);

    // Confirmer : la photo la plus récente (en haut) est effacée sur le serveur et à l'écran.
    await tester.tap(find.byTooltip('Supprimer la photo').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('photo-delete-confirm')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    expect(fake.records['client1/photo']!.keys, ['p1']);
    expect(find.byTooltip('Supprimer la photo'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Gérer mes photos (1)'), findsOneWidget);
  });

  testWidgets('coach : pas de suppression des photos du client', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    fake.records['client1/photo'] = {
      'p1': {'date': '2026-10-01', 'data': {'pose': 'face', 'key': 'k1', 'url': 'http://api/photos/k1'}},
    };
    await startAs(tester, fake, 'coach1', size: const Size(1280, 900));
    await tapText(tester, 'Client Test');
    await tapText(tester, 'Progrès');
    expect(find.byTooltip('Supprimer la photo'), findsNothing);
    expect(find.textContaining('Gérer mes photos'), findsNothing);
  });
}
