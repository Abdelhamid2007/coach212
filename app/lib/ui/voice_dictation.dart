// Dictée vocale (bilan vocal) : le client parle, le texte s'ajoute au champ.
// Reconnaissance du téléphone (Android) ou du navigateur (Chrome) ; darija = arabe du Maroc.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'common.dart';

/// Langues proposées pour la dictée.
enum DictationLang {
  fr('Français', 'fr_FR'),
  darija('Darija', 'ar_MA'),
  ar('العربية', 'ar_SA'),
  en('English', 'en_US');

  const DictationLang(this.label, this.locale);
  final String label;
  final String locale;
}

class VoiceDictation extends StatefulWidget {
  const VoiceDictation({super.key, required this.controller});
  final TextEditingController controller;
  /// Remplacé dans les tests (pas de micro).
  static SpeechToText Function() speechFactory = SpeechToText.new;
  @override
  State<VoiceDictation> createState() => _VoiceDictationState();
}

class _VoiceDictationState extends State<VoiceDictation> {
  SpeechToText? speech;
  bool listening = false;
  late DictationLang lang = switch (appLang) { AppLang.ar => DictationLang.darija, AppLang.en => DictationLang.en, _ => DictationLang.fr };
  String before = '';

  Future<void> _toggle() async {
    if (listening) {
      await speech?.stop();
      if (mounted) setState(() => listening = false);
      return;
    }
    try {
      final s = speech ??= VoiceDictation.speechFactory();
      final ok = await s.initialize(onStatus: (st) {
        if ((st == 'done' || st == 'notListening') && mounted) setState(() => listening = false);
      }, onError: (_) {
        if (mounted) setState(() => listening = false);
      });
      if (!ok) throw Exception();
      before = widget.controller.text.trim();
      setState(() => listening = true);
      await s.listen(
        listenOptions: SpeechListenOptions(localeId: lang.locale, partialResults: true, listenMode: ListenMode.dictation, listenFor: const Duration(minutes: 2), pauseFor: const Duration(seconds: 6)),
        onResult: (r) {
          final t = r.recognizedWords.trim();
          widget.controller.text = [if (before.isNotEmpty) before, if (t.isNotEmpty) t].join(' ');
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() => listening = false);
        toast(context, tr('Dictée indisponible ici : utilise le micro de ton clavier pour dicter.'));
      }
    }
  }

  @override
  void dispose() {
    speech?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
      FilledButton.tonalIcon(
        key: const Key('dictation'),
        onPressed: _toggle,
        icon: Icon(listening ? Icons.stop_circle : Icons.mic, color: listening ? cs.error : null),
        label: Text(listening ? tr('J\'écoute… touche pour arrêter') : tr('Raconter en vocal')),
      ),
      if (!listening)
        DropdownButton<DictationLang>(
          value: lang,
          underline: const SizedBox.shrink(),
          items: [for (final l in DictationLang.values) DropdownMenuItem(value: l, child: Text(l.label))],
          onChanged: (l) => setState(() => lang = l ?? lang),
        ),
    ]);
  }
}
