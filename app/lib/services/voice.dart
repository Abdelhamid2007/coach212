// Enregistrement des messages vocaux (micro du téléphone ou du navigateur).
import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Un message vocal prêt à envoyer.
class VoiceClip {
  const VoiceClip(this.bytes, this.mimeType, this.duration);
  final Uint8List bytes;
  final String mimeType;
  final Duration duration;
}

/// Limites alignées sur l'API : 3 minutes, 1 Mo (32 kbit/s ≈ 4 Ko par seconde).
const voiceMaxDuration = Duration(minutes: 3);
const voiceMaxBytes = 1024 * 1024;

class VoiceRecorder {
  AudioRecorder? _rec;
  String _mime = 'audio/mp4';
  DateTime? _startedAt;

  bool get recording => _startedAt != null;

  /// Démarre l'enregistrement. Renvoie false si le micro est refusé.
  Future<bool> start() async {
    final rec = _rec ??= AudioRecorder();
    if (!await rec.hasPermission()) return false;
    // AAC (m4a) se lit partout ; Opus (webm) sinon, sur les navigateurs sans AAC.
    final aac = await rec.isEncoderSupported(AudioEncoder.aacLc);
    final encoder = aac ? AudioEncoder.aacLc : AudioEncoder.opus;
    _mime = aac ? 'audio/mp4' : 'audio/webm';
    final path = kIsWeb ? '' : '${(await getTemporaryDirectory()).path}/coach212-vocal.${aac ? 'm4a' : 'opus'}';
    await rec.start(RecordConfig(encoder: encoder, bitRate: 32000, sampleRate: 22050, numChannels: 1), path: path);
    _startedAt = DateTime.now();
    return true;
  }

  Duration get elapsed => _startedAt == null ? Duration.zero : DateTime.now().difference(_startedAt!);

  /// Arrête et renvoie le son enregistré (null si rien n'a été enregistré).
  Future<VoiceClip?> stop() async {
    final duration = elapsed;
    _startedAt = null;
    final path = await _rec?.stop();
    if (path == null || path.isEmpty) return null;
    final bytes = await XFile(path).readAsBytes();
    if (bytes.isEmpty) return null;
    return VoiceClip(bytes, _mime, duration);
  }

  Future<void> cancel() async {
    _startedAt = null;
    await _rec?.cancel();
  }

  Future<void> dispose() async {
    _startedAt = null;
    await _rec?.dispose();
    _rec = null;
  }
}
