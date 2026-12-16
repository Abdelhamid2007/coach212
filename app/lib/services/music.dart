// Lecteur de musique de la séance : les morceaux du téléphone, joués en continu.
//
// Le lecteur vit en dehors des écrans : changer d'onglet, ouvrir une fiche ou lancer la séance
// ne coupe pas la musique. Les sons de l'app (Sounds) se mélangent à la musique sans la mettre
// en pause (voir Sounds : pas de prise du focus audio).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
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
  bool _serviceStarted = false;
  bool _switching = false;

  /// Change à chaque saut dans le morceau (pour la notification).
  int seekCount = 0;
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
      // L'arrêt entre deux morceaux n'est pas une pause.
      if (_switching && s == PlayerState.stopped) return;
      final now = s == PlayerState.playing;
      if (now != playing) {
        playing = now;
        notifyListeners();
      }
    });
    return p;
  }

  /// Commandes du lecteur dans la notification, sur l'écran verrouillé et au casque (Android).
  void _startService() {
    if (_serviceStarted || kIsWeb || !Platform.isAndroid) return;
    _serviceStarted = true;
    () async {
      try {
        await AudioService.init(
          builder: () => MusicSessionHandler(this),
          config: const AudioServiceConfig(
            androidNotificationChannelId: 'ma.coach212.music',
            androidNotificationChannelName: 'Musique de la séance',
            androidNotificationIcon: 'drawable/ic_stat_coach212',
            androidStopForegroundOnPause: true,
          ),
        );
      } catch (_) {
        // Sans service, la musique joue quand même, sans commandes dans la notification.
      }
    }();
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
    _startService();
    _switching = true;
    try {
      final p = _ensurePlayer();
      await p.stop();
      await p.play(DeviceFileSource(tracks[i].path));
    } catch (_) {
      playing = false;
      notifyListeners();
    } finally {
      _switching = false;
    }
  }

  Future<void> toggle() => playing ? pause() : resume();

  /// Met en pause, quel que soit l'état connu (commande de la notification ou du casque).
  Future<void> pause() async {
    playing = false;
    notifyListeners();
    if (_canPlay) await _player?.pause();
  }

  /// Reprend le morceau en cours, ou lance la liste.
  Future<void> resume() async {
    if (tracks.isEmpty) return;
    if (current == null) return playAt(shuffle ? _random.nextInt(tracks.length) : 0);
    playing = true;
    notifyListeners();
    if (!_canPlay) return;
    final p = _player;
    if (p == null || p.source == null) return playAt(current!);
    await p.resume();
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

  /// Morceau précédent (celui joué juste avant en aléatoire).
  Future<void> previous() async {
    if (tracks.isEmpty) return;
    final c = current ?? 0;
    final i = _history.isNotEmpty ? _history.removeLast() : (c - 1 + tracks.length) % tracks.length;
    await playAt(i);
    if (_history.isNotEmpty && _history.last == c) _history.removeLast();
  }

  Future<void> seek(Duration d) async {
    position = d;
    seekCount++;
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

/// Relie le lecteur aux commandes système : notification, écran verrouillé, boutons du casque.
class MusicSessionHandler extends BaseAudioHandler with SeekHandler {
  MusicSessionHandler(this.music) {
    music.addListener(sync);
    sync();
  }

  final MusicPlayer music;
  String? _id;
  bool? _playing;
  Duration? _duration;
  int _seeks = -1;

  /// Publie le morceau et l'état de lecture quand ils changent (pas à chaque seconde :
  /// Android avance la barre de progression tout seul).
  void sync() {
    final t = music.track;
    if (t == null) {
      if (_id != null) {
        _id = null;
        _playing = null;
        playbackState.add(PlaybackState(processingState: AudioProcessingState.idle, playing: false));
      }
      return;
    }
    if (t.path != _id || music.duration != _duration) {
      mediaItem.add(MediaItem(
        id: t.path,
        title: t.title,
        album: 'Coach212',
        duration: music.duration > Duration.zero ? music.duration : null,
      ));
    }
    if (t.path != _id || music.playing != _playing || music.duration != _duration || music.seekCount != _seeks) {
      playbackState.add(PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          music.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: AudioProcessingState.ready,
        playing: music.playing,
        updatePosition: music.position,
      ));
    }
    _id = t.path;
    _playing = music.playing;
    _duration = music.duration;
    _seeks = music.seekCount;
  }

  @override
  Future<void> play() => music.resume();

  @override
  Future<void> pause() => music.pause();

  @override
  Future<void> skipToNext() => music.next();

  @override
  Future<void> skipToPrevious() => music.previous();

  @override
  Future<void> seek(Duration position) => music.seek(position);

  @override
  Future<void> stop() async {
    await music.stop();
    await super.stop();
  }
}
