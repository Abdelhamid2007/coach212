import 'package:coach212/ui/voice_dictation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('bilan vocal : sans reconnaissance vocale, le client est guidé vers la dictée du clavier', (tester) async {
    final ctrl = TextEditingController(text: 'Bonne semaine');
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: VoiceDictation(controller: ctrl))));
    expect(find.text('Raconter en vocal'), findsOneWidget);
    // Langues proposées, dont la darija.
    await tester.tap(find.byType(DropdownButton<DictationLang>));
    await tester.pumpAndSettle();
    expect(find.text('Darija'), findsWidgets);
    await tester.tap(find.text('Darija').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dictation')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(find.textContaining('micro de ton clavier'), findsOneWidget);
    expect(ctrl.text, 'Bonne semaine');
  });
}
