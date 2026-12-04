import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:coach212/core/health_import.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/nutrition.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/ui/client/health_docs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_backend.dart';

LabValue lab(String key, double std, {String unit = 'g/L', String flag = ''}) =>
    LabValue(key: key, name: key, value: std, unit: unit, std: std, stdUnit: unit, flag: flag);

final analysesJson = {
  'readable': true,
  'kind': 'analyses',
  'date': '2026-11-20',
  'source': 'Laboratoire Atlas',
  'body': {'weightKg': 0, 'boneTScore': 99},
  'labs': [
    {'key': 'glucose', 'name': 'Glycémie à jeun', 'value': 1.18, 'unit': 'g/L', 'ref': '0,70 - 1,10', 'flag': 'haut', 'std': 1.18, 'stdUnit': 'g/L'},
    {'key': 'hba1c', 'name': 'HbA1c', 'value': 5.9, 'unit': '%', 'ref': '4 - 5,6', 'flag': 'haut', 'std': 5.9, 'stdUnit': '%'},
    {'key': 'vitaminD', 'name': 'Vitamine D', 'value': 14, 'unit': 'ng/mL', 'ref': '30 - 100', 'flag': 'bas', 'std': 14, 'stdUnit': 'ng/mL'},
    {'key': 'tsh', 'name': 'TSH', 'value': 2.1, 'unit': 'mUI/L', 'ref': '0,4 - 4', 'flag': '', 'std': 2.1, 'stdUnit': 'mUI/L'},
  ],
  'note': '',
};

final dexaJson = {
  'readable': true,
  'kind': 'dexa',
  'date': '2026-11-02',
  'source': 'Hologic Horizon',
  'body': {'weightKg': 82.4, 'heightCm': 178, 'bodyFatPct': 24.8, 'fatMassKg': 20.4, 'leanMassKg': 59.1, 'vatG': 640, 'boneTScore': -1.2, 'muscleKg': 0},
  'labs': [],
  'note': '',
};

Profile homme() => Profile(sex: Sex.homme, age: 30, heightCm: 176, weightKg: 85);

void main() {
  group('lecture des analyses', () {
    test('seuils fixes sur la valeur convertie', () {
      expect(labStatus(lab('glucose', 1.30), Sex.homme).level, LabLevel.alerte);
      expect(labStatus(lab('glucose', 1.12), Sex.homme).level, LabLevel.attention);
      expect(labStatus(lab('glucose', 0.92), Sex.homme).level, LabLevel.ok);
      expect(labStatus(lab('hba1c', 6.6, unit: '%'), Sex.femme).level, LabLevel.alerte);
      expect(labStatus(lab('ldl', 1.4), Sex.homme).level, LabLevel.info);
      expect(labStatus(lab('ferritin', 20, unit: 'ng/mL'), Sex.homme).level, LabLevel.attention);
      expect(labStatus(lab('ferritin', 20, unit: 'ng/mL'), Sex.femme).level, LabLevel.ok);
      expect(labStatus(lab('hemoglobin', 12.5, unit: 'g/dL'), Sex.homme).seeDoctor, isTrue);
    });

    test('unité non reconnue : on suit la marque du document', () {
      final l = LabValue(key: 'glucose', name: 'Glycémie', value: 118, unit: '?', flag: 'haut');
      expect(labStatus(l, Sex.homme).level, LabLevel.attention);
      expect(labStatus(LabValue(key: 'autre', name: 'VGM', value: 88, unit: 'fL'), Sex.homme).level, LabLevel.ok);
    });

    test('fichier de l\'API : zéros et T-score 99 retirés', () {
      final d = HealthDoc.fromJson(analysesJson);
      expect(d.body, isEmpty);
      expect(d.labs, hasLength(4));
      final x = HealthDoc.fromJson(dexaJson);
      expect(x['boneTScore'], -1.2);
      expect(x['muscleKg'], isNull);
    });
  });

  group('propositions pour le profil', () {
    test('analyses : maladies proposées mais jamais cochées d\'avance', () {
      final changes = proposeChanges(homme(), HealthDoc.fromJson(analysesJson), today: '2026-12-04');
      final diabete = changes.singleWhere((c) => c.condition == Condition.diabete);
      expect(diabete.selected, isFalse);
      expect(changes.where((c) => c.condition == Condition.thyroide), isEmpty);
      final vitD = changes.singleWhere((c) => c.kind == ChangeKind.otherNote);
      expect(vitD.note, 'Carence en vitamine D');
      expect(vitD.selected, isFalse);
      // Déjà dans le profil : pas proposé à nouveau.
      final p = homme()..conditions = [Condition.diabete]..otherConditions = 'carence en vitamine D';
      expect(proposeChanges(p, HealthDoc.fromJson(analysesJson), today: '2026-12-04'), isEmpty);
    });

    test('DEXA : poids, taille et masse grasse cochés ; appliqués seulement si acceptés', () {
      final p = homme();
      final d = HealthDoc.fromJson(dexaJson);
      final changes = proposeChanges(p, d, lastWeightDate: '2026-10-01', today: '2026-12-04');
      expect(changes.map((c) => c.kind), [ChangeKind.weight, ChangeKind.height, ChangeKind.bodyFat, ChangeKind.composition]);
      expect(changes.every((c) => c.selected), isTrue);
      changes.firstWhere((c) => c.kind == ChangeKind.height).selected = false;
      final r = applyChanges(p, d, changes, today: '2026-12-04');
      expect(r.profile.weightKg, 82.4);
      expect(r.profile.heightCm, 176);
      expect(r.profile.bodyFat!.toJson(), {'pct': 24.8, 'source': 'dexa', 'date': '2026-11-02'});
      expect(r.measurement, {'weight': 82.4, 'bodyFat_dexa': 24.8, 'leanMassKg': 59.1, 'source': 'dexa'});
      // Le profil d'origine n'est pas touché.
      expect(p.weightKg, 85);
    });

    test('document plus ancien que la dernière pesée : le poids actuel ne change pas', () {
      final changes = proposeChanges(homme(), HealthDoc.fromJson(dexaJson), lastWeightDate: '2026-11-28', today: '2026-12-04');
      expect(changes.any((c) => c.kind == ChangeKind.weight), isFalse);
      expect(changes.first.kind, ChangeKind.weighIn);
    });

    test('InBody : masse grasse proposée mais pas cochée (estimation)', () {
      final d = HealthDoc(kind: 'inbody', date: '2026-12-01', body: {'weightKg': 85, 'bodyFatPct': 22, 'muscleKg': 36.5});
      final bf = proposeChanges(homme(), d, today: '2026-12-04').singleWhere((c) => c.kind == ChangeKind.bodyFat);
      expect(bf.selected, isFalse);
      expect(bf.why, contains('tendance'));
    });

    test('nouvelle maladie ajoutée et note santé à la suite', () {
      final p = homme()..otherConditions = 'Asthme';
      final d = HealthDoc.fromJson(analysesJson);
      final changes = proposeChanges(p, d, today: '2026-12-04');
      for (final c in changes) {
        c.selected = true;
      }
      final r = applyChanges(p, d, changes, today: '2026-12-04');
      expect(r.profile.conditions, [Condition.diabete]);
      expect(r.profile.otherConditions, 'Asthme, Carence en vitamine D');
      expect(r.measurement, isEmpty);
    });
  });

  group('calories et repères', () {
    test('masse grasse mesurée récente : Katch-McArdle, sinon Mifflin-St Jeor', () {
      final p = homme()..bodyFat = const MeasuredBodyFat(pct: 20, source: 'dexa', date: '2026-11-02');
      withClock(Clock.fixed(DateTime(2026, 12, 4)), () {
        expect(bmr(p), closeTo(370 + 21.6 * 85 * 0.8, 0.01));
      });
      withClock(Clock.fixed(DateTime(2027, 8, 1)), () {
        expect(bmr(p), 10 * 85 + 6.25 * 176 - 5 * 30 + 5);
      });
      expect(Profile.fromJson(p.toJson()).bodyFat!.source, 'dexa');
    });

    test('plis cutanés : Jackson-Pollock 3 et 7 plis', () {
      expect(skinfoldSites(Sex.homme, 3), [Skinfold.pectoral, Skinfold.abdominal, Skinfold.cuisse]);
      expect(skinfoldSites(Sex.femme, 3), [Skinfold.triceps, Skinfold.suprailiaque, Skinfold.cuisse]);
      expect(skinfoldBodyFat(sex: Sex.homme, age: 30, foldsMm: [15, 20, 18]), closeTo(15.9, 0.2));
      expect(skinfoldBodyFat(sex: Sex.femme, age: 30, foldsMm: [18, 15, 25]), closeTo(23.5, 0.2));
      final seven = skinfoldBodyFat(sex: Sex.homme, age: 30, foldsMm: [10, 20, 18, 9, 15, 12, 14])!;
      expect(seven, inInclusiveRange(10, 20));
      expect(skinfoldBodyFat(sex: Sex.homme, age: 30, foldsMm: [15, 200, 18]), isNull);
      expect(medianOf([12, 14, 13]), 13);
    });

    test('rapport tour de taille / taille', () {
      expect(waistToHeightLabel(waistToHeight(85, 176)).$1, LabLevel.ok);
      expect(waistToHeightLabel(waistToHeight(100, 176)).$1, LabLevel.attention);
      expect(waistToHeightLabel(waistToHeight(110, 170)).$1, LabLevel.alerte);
    });
  });

  testWidgets('import : valeurs lues, accord champ par champ, profil mis à jour', (tester) async {
    tester.view.physicalSize = const Size(412, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.currentUser = 'client1';
    final client = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1')..profile = homme();
    await tester.pumpWidget(MaterialApp(home: HealthImportPage(client: client, initialDoc: analysesJson)));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('doctor-banner')), findsOneWidget);
    expect(find.text('Glycémie à jeun un peu haute (zone de prédiabète).'), findsOneWidget);
    expect(find.text('Enregistrer sans changer mon profil'), findsOneWidget);

    // Le client accepte le diabète / résistance à l'insuline, pas la note vitamine D.
    await tester.tap(find.byKey(const Key('change-condition-diabete')));
    await tester.pump();
    await tester.tap(find.text('Valider et mettre à jour (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('health-confirm')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(fake.profiles['client1']!['conditions'], ['diabete']);
    expect(fake.profiles['client1']!['otherConditions'], '');
    final saved = fake.records['client1/healthdoc']!.values.single;
    expect(saved['date'], '2026-11-20');
    expect((saved['data'] as Map)['labs'], hasLength(4));
    expect(client.healthDocs, hasLength(1));
  });

  testWidgets('écran Mes analyses : à surveiller, DEXA et historique', (tester) async {
    tester.view.physicalSize = const Size(412, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeBackend()..addUser('client1', 'client');
    final client = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1')
      ..profile = homme()
      ..healthDocs = [
        {'id': 'a', 'date': '2026-11-02', 'data': HealthDoc.fromJson(dexaJson).toJson()},
        {'id': 'b', 'date': '2026-11-20', 'data': HealthDoc.fromJson(analysesJson).toJson()},
      ];
    await tester.pumpWidget(MaterialApp(home: HealthScreen(client: client)));
    await tester.pumpAndSettle();
    expect(find.text('Carence en vitamine D.'), findsOneWidget);
    expect(find.textContaining('Soleil 15 min'), findsOneWidget);
    expect(find.textContaining('Référence (±1 à 2 %)'), findsOneWidget);
    expect(find.textContaining('T-score entre -1 et -2,5'), findsOneWidget);
    expect(find.text('Historique'.toUpperCase()), findsOneWidget);
  });

  testWidgets('plis cutanés : 3 plis, résultat et calories sur la masse maigre', (tester) async {
    tester.view.physicalSize = const Size(412, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.currentUser = 'client1';
    final client = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1')..profile = homme();
    await tester.pumpWidget(MaterialApp(home: SkinfoldPage(client: client)));
    await tester.enterText(find.byKey(const Key('fold-pectoral')), '15');
    await tester.enterText(find.byKey(const Key('fold-abdominal')), '20');
    await tester.enterText(find.byKey(const Key('fold-cuisse')), '18');
    await tester.pump();
    final bf = skinfoldBodyFat(sex: Sex.homme, age: 30, foldsMm: [15, 20, 18])!;
    expect(find.text('Enregistrer · ${fmtValue(bf)} % de masse grasse'), findsOneWidget);
    await tester.tap(find.byKey(const Key('skinfold-save')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect((fake.profiles['client1']!['bodyFat'] as Map)['source'], 'plis');
    final m = fake.records['client1/measurement']!.values.single['data'] as Map;
    expect(m['bodyFat_plis'], bf);
    expect(((fake.records['client1/healthdoc']!.values.single['data'] as Map)['folds'] as Map)['pectoral'], 15);
  });

  test('l\'API reçoit les pages et le type de document', () async {
    final fake = FakeBackend()
      ..addUser('client1', 'client')
      ..healthDoc = dexaJson;
    fake.currentUser = 'client1';
    final api = Api(client: fake.client, baseUrl: 'http://api');
    final r = await api.readHealthDoc('client1', [(Uint8List.fromList([0x25, 0x50, 0x44, 0x46]), 'dexa.pdf')], 'dexa');
    expect(r['kind'], 'dexa');
    expect(fake.healthDocKinds, ['dexa']);
  });
}
