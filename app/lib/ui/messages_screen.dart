// Messagerie coach ↔ client (actualisation toutes les 5 secondes).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'common.dart';

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key, required this.otherId, required this.otherName, this.embedded = false});
  final String otherId;
  final String otherName;
  final bool embedded;
  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  final messages = <Map<String, dynamic>>[];
  final input = TextEditingController();
  final scroll = ScrollController();
  Timer? timer;
  bool sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _poll());
    timer = Timer.periodic(const Duration(seconds: 5), (_) => _poll());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (!mounted) return;
    try {
      final after = messages.isEmpty ? 0 : (messages.last['id'] as num).toInt();
      final fresh = await AppScope.of(context).api.messages(widget.otherId, after: after);
      if (fresh.isNotEmpty && mounted) {
        setState(() => messages.addAll(fresh));
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
        });
      }
    } catch (_) {}
  }

  Future<void> _send() async {
    final text = input.text.trim();
    if (text.isEmpty) return;
    setState(() => sending = true);
    await guard(context, () async {
      await AppScope.of(context).api.sendMessage(widget.otherId, text);
      input.clear();
      await _poll();
    });
    if (mounted) setState(() => sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final me = AppScope.of(context).user!.id;
    final scheme = Theme.of(context).colorScheme;
    final body = Column(children: [
      Expanded(
        child: messages.isEmpty
            ? Center(child: Text('Écris ton premier message à ${widget.otherName}.'))
            : ListView.builder(
                controller: scroll,
                padding: const EdgeInsets.all(12),
                itemCount: messages.length,
                itemBuilder: (_, i) {
                  final m = messages[i];
                  final mine = m['from'] == me;
                  final at = DateTime.tryParse(m['createdAt'] as String? ?? '')?.toLocal();
                  return Align(
                    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 420),
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: mine ? scheme.primaryContainer : scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(m['body'] as String),
                        if (at != null) Text('${frDate(at, weekday: false)} ${hhmm(at)}', style: const TextStyle(fontSize: 10)),
                      ]),
                    ),
                  );
                },
              ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Expanded(child: TextField(controller: input, minLines: 1, maxLines: 4, decoration: const InputDecoration(hintText: 'Message…'), onSubmitted: (_) => _send())),
            const SizedBox(width: 8),
            IconButton.filled(onPressed: sending ? null : _send, icon: const Icon(Icons.send)),
          ]),
        ),
      ),
    ]);
    if (widget.embedded) return body;
    return Scaffold(appBar: AppBar(title: Text(widget.otherName)), body: body);
  }
}
