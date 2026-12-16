// Lecteur de musique de la séance : les morceaux du téléphone, joués en continu.
//
// Le lecteur vit en dehors des écrans : changer d'onglet, ouvrir une fiche ou lancer la séance
// ne coupe pas la musique. Les sons de l'app (Sounds) se mélangent à la musique sans la mettre
// en pause (voir Sounds : pas de prise du focus audio).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Un morceau ajouté depuis le téléphone (copié dans les fichiers de l'app).
class MusicTrack {
  const MusicTrack(this.title, this.path);
  final String title;
  final String path;

  Map<String, dynamic> toJson() => {'title': title, 'path': path};
  static MusicTrack fromJson(Map<String, dynamic> j) => MusicTrack(j['title'] as String, j['path'] as String);

  /// « 01 - Mon titre.mp3 » → « 01 - Mon titre ».
  static String titleOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    return (dot > 0 ? fileName.substring(0, dot) : fileName).replaceAll('_', ' ').trim();
  }
}

class MusicPlayer extends ChangeNotifier {
  MusicPlayer._();

  static final MusicPlayer instance = MusicPlayer._();

  /// Lecteur proposé sur cette plateforme (fichiers du téléphone : Android et iPhone).
  static bool get supported => forceSupported ?? (!kIsWeb && (Platform.isAndroid || Platform.isIOS));

  /// Force l'affichage du lecteur (tests).
  @visibleForTesting
  static bool? forceSupported;

  static const _kTracks = 'coach212_music_tracks';
  static const _kShuffle = 'coach212_music_shuffle';

  final List<MusicTrack> tracks = [];
  int? current;
  bool playing = false;
  bool shuffle = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  bool _loaded = false;

  AudioPlayer? _player;
  final _random = Random();
  final List<int> _history = [];

  MusicTrack? get track => current == null || current! >= tracks.length ? null : tracks[current!];

  /// Son réellement joué (pas dans les tests).
  static bool get _canPlay {
    try {
      return !WidgetsBinding.instance.runtimeType.toString().contains('Test');
    } catch (_) {
      return false;
    }
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final prefs = await SharedPreferences.getInstance();
    shuffle = prefs.getBool(_kShuffle) ?? false;
    final raw = prefs.getString(_kTracks);
    if (raw != null) {
      try {
        tracks
          ..clear()
          ..addAll((jsonDecode(raw) as List).map((j) => MusicTrack.fromJson(Map<String, dynamic>.from(j as Map))));
      } catch (_) {
        tracks.clear();
      }
    }
    if (!kIsWeb && _canPlay) tracks.removeWhere((t) => !File(t.path).existsSync());
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTracks, jsonEncode(tracks.map((t) => t.toJson()).toList()));
  }

  /// Ouvre le sélecteur de fichiers du téléphone et ajoute les morceaux choisis.
  /// Renvoie le nombre de morceaux ajoutés.
  Future<int> pickAndAdd() async {
    final files = await FilePicker.pickFiles(type: FileType.audio);
    if (files.isEmpty) return 0;
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/music');
    await dir.create(recursive: true);
    final added = <MusicTrack>[];
    for (final f in files) {
      final src = f.path;
      if (src == null) continue;
      // Copie dans l'app : le fichier reste lisible même si le cache du sélecteur est vidé.
      final safe = f.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      var dest = File('${dir.path}/$safe');
      var n = 1;
      while (await dest.exists()) {
        dest = File('${dir.path}/${n++}_$safe');
      }
      try {
        await File(src).copy(dest.path);
        added.add(MusicTrack(MusicTrack.titleOf(f.name), dest.path));
      } catch (_) {
        // Fichier illisible : ignoré.
      }
    }
    await addTracks(added);
    return added.length;
  }

  Future<void> addTracks(List<MusicTrack> list) async {
    if (list.isEmpty) return;
    tracks.addAll(list);
    await _save();
    notifyListeners();
  }

  Future<void> remove(int i) async {
    if (i < 0 || i >= tracks.length) return;
    final t = tracks.removeAt(i);
    _history.clear();
    if (current == i) {
      await stop();
    } else if (current != null && current! > i) {
      current = current! - 1;
    }
    await _save();
    notifyListeners();
    if (!kIsWeb && _canPlay) {
      try {
        await File(t.path).delete();
      } catch (_) {}
    }
  }

  Future<void> setShuffle(bool on) async {
    shuffle = on;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_kShuffle, on);
  }

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final p = _player = AudioPlayer(playerId: 'coach212_music');
    // Musique : l'app est la source audio principale ; l'appareil reste éveillé écran éteint.
    p.setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.gain, stayAwake: true).build());
    p.setReleaseMode(ReleaseMode.stop);
    p.onPlayerComplete.listen((_) => next(auto: true));
    p.onPositionChanged.listen((d) {
      position = d;
      notifyListeners();
    });
    p.onDurationChanged.listen((d) {
      duration = d;
      notifyListeners();
    });
    p.onPlayerStateChanged.listen((s) {
      // Pause venue d'ailleurs (appel, autre app de musique, casque débranché).
      final now = s == PlayerState.playing;
      if (now != playing) {
        playing = now;
        notifyListeners();
      }
    });
    return p;
  }

  Future<void> playAt(int i) async {
    if (i < 0 || i >= tracks.length) return;
    if (current != null && current != i) _history.add(current!);
    current = i;
    playing = true;
    position = Duration.zero;
    duration = Duration.zero;
    notifyListeners();
    if (!_canPlay) return;
    try {
      final p = _ensurePlayer();
      await p.stop();
      await p.play(DeviceFileSource(tracks[i].path));
    } catch (_) {
      playing = false;
      notifyListeners();
    }
  }

  Future<void> toggle() async {
    if (tracks.isEmpty) return;
    if (current == null) return playAt(shuffle ? _random.nextInt(tracks.length) : 0);
    if (playing) {
      playing = false;
      notifyListeners();
      if (_canPlay) await _player?.pause();
    } else {
      playing = true;
      notifyListeners();
      if (!_canPlay) return;
      final p = _player;
      if (p == null || p.source == null) return playAt(current!);
      await p.resume();
    }
  }

  /// Morceau suivant (aléatoire si activé). La liste repart au début à la fin.
  Future<void> next({bool auto = false}) async {
    if (tracks.isEmpty) return;
    final c = current;
    int i;
    if (shuffle && tracks.length > 1) {
      do {
        i = _random.nextInt(tracks.length);
      } while (i == c);
    } else {
      i = c == null ? 0 : (c + 1) % tracks.length;
    }
    await playAt(i);
  }

  /// Revient au début du morceau s'il a déjà joué plus de 3 s, sinon au morceau précédent.
  Future<void> previous() async {
    if (tracks.isEmpty) return;
    if (position > const Duration(seconds: 3) && current != null) {
      position = Duration.zero;
      notifyListeners();
      if (_canPlay) await _player?.seek(Duration.zero);
      return;
    }
    final c = current ?? 0;
    final i = _history.isNotEmpty ? _history.removeLast() : (c - 1 + tracks.length) % tracks.length;
    await playAt(i);
    if (_history.isNotEmpty && _history.last == c) _history.removeLast();
  }

  Future<void> seek(Duration d) async {
    position = d;
    notifyListeners();
    if (_canPlay) await _player?.seek(d);
  }

  Future<void> stop() async {
    current = null;
    playing = false;
    position = Duration.zero;
    duration = Duration.zero;
    notifyListeners();
    if (_canPlay) await _player?.stop();
  }

  /// Remet le lecteur à zéro (tests).
  @visibleForTesting
  void reset() {
    tracks.clear();
    current = null;
    playing = false;
    shuffle = false;
    position = Duration.zero;
    duration = Duration.zero;
    _history.clear();
    _loaded = false;
  }
}
