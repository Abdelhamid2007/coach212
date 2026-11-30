// Messagerie coach ↔ client (actualisation toutes les 5 secondes), avec messages vocaux.
import 'package:coach212/l10n/l10n.dart';
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';

import '../services/voice.dart';
import 'common.dart';

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key, required this.otherId, required this.otherName, this.embedded = false});
  final String otherId;
  final String otherName;
  final bool embedded;

  /// Remplaçable dans les tests (pas de micro).
  static VoiceRecorder Function() recorderFactory = VoiceRecorder.new;

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  final messages = <Map<String, dynamic>>[];
  final input = TextEditingController();
  final scroll = ScrollController();
  Timer? timer;
  bool sending = false;
  VoiceRecorder? recorder;
  Timer? recordTicker;
  bool recording = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _poll());
    timer = Timer.periodic(const Duration(seconds: 5), (_) => _poll());
  }

  @override
  void dispose() {
    timer?.cancel();
    recordTicker?.cancel();
    recorder?.dispose();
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

  // ----- Messages vocaux -----

  Future<void> _startVoice() async {
    final r = recorder ??= MessagesScreen.recorderFactory();
    var ok = false;
    await guard(context, () async => ok = await r.start());
    if (!mounted) return;
    if (!ok) {
      toast(context, tr('Micro indisponible : autorise le micro pour enregistrer un vocal.'));
      return;
    }
    setState(() => recording = true);
    recordTicker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      if (r.elapsed >= voiceMaxDuration) {
        _stopVoice(send: true);
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _stopVoice({required bool send}) async {
    recordTicker?.cancel();
    final r = recorder;
    if (r == null || !recording) return;
    setState(() => recording = false);
    if (!send) {
      await r.cancel();
      return;
    }
    setState(() => sending = true);
    final api = AppScope.of(context).api;
    await guard(context, () async {
      final clip = await r.stop();
      if (clip == null || clip.duration < const Duration(milliseconds: 600)) {
        throw tr('Vocal trop court : appuie sur le micro, parle, puis envoie.');
      }
      if (clip.bytes.length > voiceMaxBytes) throw tr('Vocal trop long (3 minutes max.)');
      await api.sendVoice(widget.otherId, clip.bytes, clip.mimeType, clip.duration);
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
            ? Center(child: Text(tr('Écris ton premier message à ${widget.otherName}.')))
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
                        if (m['kind'] == 'voice' && m['mediaUrl'] is String)
                          VoiceBubble(
                            url: m['mediaUrl'] as String,
                            duration: Duration(milliseconds: (m['durationMs'] as num?)?.toInt() ?? 0),
                            color: mine ? scheme.onPrimaryContainer : scheme.primary,
                          )
                        else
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
          child: recording
              ? Row(children: [
                  IconButton(key: const Key('voice-cancel'), tooltip: tr('Annuler le vocal'), onPressed: () => _stopVoice(send: false), icon: const Icon(Icons.delete_outline)),
                  const Icon(Icons.fiber_manual_record, color: Colors.red, size: 16),
                  const SizedBox(width: 6),
                  Expanded(child: Text(tr('Enregistrement… ${_mmss(recorder!.elapsed)} / ${_mmss(voiceMaxDuration)}'))),
                  IconButton.filled(key: const Key('voice-send'), tooltip: tr('Envoyer le vocal'), onPressed: () => _stopVoice(send: true), icon: const Icon(Icons.send)),
                ])
              : Row(children: [
                  Expanded(child: TextField(controller: input, minLines: 1, maxLines: 4, decoration: InputDecoration(hintText: tr('Message…')), onSubmitted: (_) => _send())),
                  const SizedBox(width: 4),
                  IconButton(key: const Key('voice-record'), tooltip: tr('Message vocal'), onPressed: sending ? null : _startVoice, icon: const Icon(Icons.mic_none)),
                  IconButton.filled(onPressed: sending ? null : _send, icon: const Icon(Icons.send)),
                ]),
        ),
      ),
    ]);
    if (widget.embedded) return body;
    return Scaffold(appBar: AppBar(title: Text(widget.otherName)), body: body);
  }
}

String _mmss(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// Bulle d'un message vocal : lecture, pause et avancement.
class VoiceBubble extends StatefulWidget {
  const VoiceBubble({super.key, required this.url, required this.duration, this.color});
  final String url;
  final Duration duration;
  final Color? color;
  @override
  State<VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<VoiceBubble> {
  AudioPlayer? player;
  final subs = <StreamSubscription<Object?>>[];
  Duration position = Duration.zero;
  Duration? total;
  bool playing = false;
  bool loading = false;

  Duration get length => total != null && total! > Duration.zero ? total! : widget.duration;

  Future<void> _toggle() async {
    var p = player;
    if (p == null) {
      p = player = AudioPlayer();
      subs.addAll([
        p.onPositionChanged.listen((d) => mounted ? setState(() => position = d) : null),
        p.onDurationChanged.listen((d) => mounted ? setState(() => total = d) : null),
        p.onPlayerStateChanged.listen((s) => mounted ? setState(() => playing = s == PlayerState.playing) : null),
        p.onPlayerComplete.listen((_) => mounted ? setState(() => position = Duration.zero) : null),
      ]);
    }
    if (playing) {
      await p.pause();
      return;
    }
    setState(() => loading = true);
    await guard(context, () async {
      if (position > Duration.zero) {
        await p!.resume();
      } else {
        await p!.play(UrlSource(widget.url));
      }
    });
    if (mounted) setState(() => loading = false);
  }

  @override
  void dispose() {
    for (final s in subs) {
      s.cancel();
    }
    player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color ?? Theme.of(context).colorScheme.primary;
    final ratio = length.inMilliseconds == 0 ? 0.0 : (position.inMilliseconds / length.inMilliseconds).clamp(0.0, 1.0);
    return SizedBox(
      width: 230,
      child: Row(children: [
        IconButton(
          tooltip: playing ? tr('Pause') : tr('Écouter'),
          onPressed: loading ? null : _toggle,
          icon: loading
              ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: c))
              : Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_filled, color: c, size: 34),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(value: ratio, minHeight: 4, color: c, backgroundColor: c.withValues(alpha: 0.2)),
            ),
            const SizedBox(height: 4),
            Row(children: [
              Icon(Icons.mic, size: 14, color: c),
              const SizedBox(width: 2),
              Text(_mmss(playing || position > Duration.zero ? position : length), style: const TextStyle(fontSize: 12)),
            ]),
          ]),
        ),
      ]),
    );
  }
}
