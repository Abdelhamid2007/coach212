// Onglet « Coach » : discussion avec le Coach IA, à toute heure.
// Il connaît le profil, les cibles et la semaine du client (côté serveur) et ne fait pas de diagnostic.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../ai_coach_card.dart' show aiColor;
import '../common.dart';
import '../../services/sounds.dart';

/// Questions proposées quand la conversation est vide (un geste pour commencer).
List<String> get aiChatStarters => [
      tr('Je suis invité à un mariage ce soir, je fais comment ?'),
      tr('J\'ai faim le soir, que manger de léger ?'),
      tr('J\'ai mal au genou, je remplace quoi à la séance ?'),
      tr('Je n\'ai pas trouvé de poulet, je mange quoi à la place ?'),
    ];

class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key});
  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  final input = TextEditingController();
  final scroll = ScrollController();
  List<Map<String, dynamic>> messages = [];
  bool loading = true;
  bool sending = false;
  bool configured = true;
  int? left;
  String? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await AppScope.of(context).api.aiChat();
      if (!mounted) return;
      setState(() {
        messages = [for (final m in (r['messages'] as List? ?? const [])) Map<String, dynamic>.from(m as Map)];
        configured = r['configured'] != false;
        left = (r['left'] as num?)?.toInt();
        loading = false;
        error = null;
      });
      _toBottom();
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = '$e';
        });
      }
    }
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
      });

  Future<void> _send([String? preset]) async {
    final text = (preset ?? input.text).trim();
    if (text.isEmpty || sending) return;
    final s = AppScope.of(context);
    setState(() {
      sending = true;
      messages = [...messages, {'role': 'user', 'text': text, 'createdAt': DateTime.now().toIso8601String()}];
      input.clear();
    });
    Sounds.play(Sfx.send);
    _toBottom();
    try {
      final reply = await s.api.sendAiChat(text, lang: appLang.name);
      if (!mounted) return;
      Sounds.play(Sfx.receive);
      setState(() {
        messages = [...messages, reply];
        if (left != null) left = (left! - 1).clamp(0, 999);
      });
    } catch (e) {
      if (!mounted) return;
      // Le message n'est pas parti : on le rend au champ pour pouvoir réessayer.
      setState(() {
        messages = messages.sublist(0, messages.length - 1);
        input.text = text;
      });
      Sounds.play(Sfx.error);
      toast(context, '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => sending = false);
      _toBottom();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (loading) return const Center(child: CircularProgressIndicator());
    return Column(children: [
      Expanded(
        child: messages.isEmpty
            ? ListView(padding: const EdgeInsets.all(20), children: [
                const SizedBox(height: 12),
                const Center(child: IconBadge(Icons.auto_awesome, color: aiColor)),
                const SizedBox(height: 12),
                Text(tr('Ton Coach IA'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(
                  tr('Pose-lui toutes tes questions, à toute heure, en français, en darija ou en arabe. Il connaît ton profil, ton plan et ta semaine.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(tr('Conversation indisponible pour l\'instant.'), textAlign: TextAlign.center, style: TextStyle(color: scheme.error)),
                  TextButton(onPressed: _load, child: Text(tr('Réessayer'))),
                ],
                if (!configured) ...[
                  const SizedBox(height: 12),
                  Text(tr('Bientôt disponible.'), textAlign: TextAlign.center),
                ],
                const SizedBox(height: 20),
                for (final q in aiChatStarters)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton(
                      onPressed: configured && !sending ? () => _send(q) : null,
                      style: OutlinedButton.styleFrom(alignment: AlignmentDirectional.centerStart, padding: const EdgeInsets.all(14)),
                      child: Text(q),
                    ),
                  ),
              ])
            : ListView.builder(
                controller: scroll,
                padding: const EdgeInsets.all(12),
                itemCount: messages.length + (sending ? 1 : 0),
                itemBuilder: (_, i) {
                  if (i == messages.length) {
                    return Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                          const SizedBox(width: 8),
                          Text(tr('Ton coach écrit…'), style: TextStyle(color: scheme.onSurfaceVariant)),
                        ]),
                      ),
                    );
                  }
                  final m = messages[i];
                  final mine = m['role'] == 'user';
                  final at = DateTime.tryParse(m['createdAt'] as String? ?? '')?.toLocal();
                  return Align(
                    alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 460),
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: mine ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SelectableText(m['text'] as String? ?? ''),
                        if (at != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text('${frDate(at, weekday: false)} ${hhmm(at)}', style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant)),
                          ),
                      ]),
                    ),
                  );
                },
              ),
      ),
      if (left != null && left! <= 5)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(tr('Encore $left messages aujourd\'hui'), style: Theme.of(context).textTheme.bodySmall),
        ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 10),
          child: Row(children: [
            Expanded(
              child: TextField(
                key: const Key('ai-chat-input'),
                controller: input,
                minLines: 1,
                maxLines: 5,
                maxLength: 1500,
                enabled: configured,
                decoration: InputDecoration(hintText: tr('Écris à ton coach…'), counterText: ''),
                onSubmitted: (_) => _send(),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              key: const Key('ai-chat-send'),
              tooltip: tr('Envoyer'),
              onPressed: configured && !sending ? () => _send() : null,
              icon: const Icon(Icons.send),
            ),
          ]),
        ),
      ),
    ]);
  }
}
