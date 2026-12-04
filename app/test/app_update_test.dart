import 'package:coach212/core/app_update.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/services/app_update.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs;
import 'fake_backend.dart';

const _release = {
  'enabled': true,
  'version': '0.1.98',
  'build': 98,
  'notes': 'APK Android de Coach212.',
  'size': 96546769,
  'url': 'http://api/app/android/apk?build=98',
};

void main() {
  group('logique', () {
    final r = AppRelease.fromJson(_release)!;
    final now = DateTime(2026, 12, 4, 15);

    test('lit la réponse de l\'API, coupée = rien', () {
      expect(r.build, 98);
      expect(r.sizeLabel, '92 Mo');
      expect(AppRelease.fromJson({'enabled': false}), isNull);
      expect(AppRelease.fromJson({..._release, 'url': ''}), isNull);
    });

    test('propose seulement une version plus récente, pas sur un build local', () {
      expect(shouldOfferUpdate(r, installed: 97, now: now), isTrue);
      expect(shouldOfferUpdate(r, installed: 98, now: now), isFalse);
      expect(shouldOfferUpdate(r, installed: 99, now: now), isFalse);
      expect(shouldOfferUpdate(r, installed: 0, now: now), isFalse);
    });

    test('« Plus tard » : reproposée après 24 h, ou tout de suite pour une version encore plus récente', () {
      final snoozed = now.subtract(const Duration(hours: 2));
      expect(shouldOfferUpdate(r, installed: 97, snoozedBuild: 98, snoozedAt: snoozed, now: now), isFalse);
      expect(shouldOfferUpdate(r, installed: 97, snoozedBuild: 98, snoozedAt: now.subtract(const Duration(hours: 25)), now: now), isTrue);
      expect(shouldOfferUpdate(r, installed: 97, snoozedBuild: 97, snoozedAt: snoozed, now: now), isTrue);
    });
  });

  group('dans l\'app', () {
    late List<String> installed;
    setUp(() {
      installed = [];
      AppUpdates.debugSupported = true;
      AppUpdates.debugInstalledBuild = 97;
      AppUpdates.debugDownload = (r, onProgress) async {
        onProgress(0.5);
        onProgress(1);
        return '/cache/updates/Coach212-${r.build}.apk';
      };
      AppUpdates.debugInstall = (path) async {
        installed.add(path);
        return 'started';
      };
    });
    tearDown(() {
      AppUpdates.debugSupported = null;
      AppUpdates.debugInstalledBuild = null;
      AppUpdates.debugDownload = null;
      AppUpdates.debugInstall = null;
      AppUpdates.instance.debugReset();
    });

    FakeBackend backend() {
      final fake = FakeBackend()..addUser('coach1', 'coach');
      fake.addUser('client1', 'client', coachId: 'coach1');
      fake.profiles['client1'] = Profile().toJson();
      fake.appRelease = Map.of(_release);
      return fake;
    }

    testWidgets('à l\'ouverture : « Mettre à jour » télécharge et lance l\'installation', (tester) async {
      final fake = backend();
      await startAs(tester, fake, 'client1');
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.text('Nouvelle version disponible'), findsOneWidget);
      await tester.tap(find.byKey(const Key('update-now')));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(installed, ['/cache/updates/Coach212-98.apk']);
      expect(find.text('Mise à jour de Coach212'), findsNothing);
    });

    testWidgets('« Plus tard » : plus proposée à l\'ouverture suivante, toujours dans Mon compte', (tester) async {
      final fake = backend();
      await startAs(tester, fake, 'client1');
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('update-later')));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.text('Nouvelle version disponible'), findsNothing);
      expect(installed, isEmpty);

      // Même version, juste après : pas de nouveau pop-up.
      expect(await tester.runAsync(() => AppUpdates.instance.shouldOffer(AppRelease.fromJson(_release)!)), isFalse);

      // Mon compte : la carte propose la version et installe.
      await tester.tap(find.byTooltip('Mon compte').first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('app-version')), 300,
          scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
      expect(find.text('Mettre à jour vers la version 0.1.98'), findsOneWidget);
      await tester.tap(find.byKey(const Key('app-version')));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(installed, ['/cache/updates/Coach212-98.apk']);
    });

    testWidgets('installation refusée par Android : bouton « Installer » après l\'autorisation', (tester) async {
      final fake = backend();
      var asks = 0;
      AppUpdates.debugInstall = (path) async => ++asks == 1 ? 'permission' : 'started';
      await startAs(tester, fake, 'client1');
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('update-now')));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Autoriser depuis cette source'), findsOneWidget);
      await tester.tap(find.byKey(const Key('update-install')));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(asks, 2);
      expect(find.text('Mise à jour de Coach212'), findsNothing);
    });

    testWidgets('à jour ou mécanisme coupé : rien n\'apparaît', (tester) async {
      final fake = backend()..appRelease = {'enabled': false};
      await startAs(tester, fake, 'client1');
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(fake.appReleaseChecks, 1);
      expect(find.text('Nouvelle version disponible'), findsNothing);
    });
  });
}
