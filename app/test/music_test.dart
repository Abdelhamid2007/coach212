import 'package:audio_service/audio_service.dart';
import 'package:coach212/services/music.dart';
import 'package:coach212/ui/music_player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final music = MusicPlayer.instance;
  const songs = [MusicTrack('Un', '/m/un.mp3'), MusicTrack('Deux', '/m/deux.mp3'), MusicTrack('Trois', '/m/trois.mp3')];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    music.reset();
  });
  tearDown(() => MusicPlayer.forceSupported = null);

  test('titre du morceau tiré du nom de fichier', () {
    expect(MusicTrack.titleOf('01 - Mon_titre.mp3'), '01 - Mon titre');
    expect(MusicTrack.titleOf('sans-extension'), 'sans-extension');
  });

  test('suivant, précédent et fin de liste', () async {
    await music.addTracks(songs);
    await music.toggle();
    expect(music.current, 0);
    expect(music.playing, isTrue);
    await music.next();
    await music.next();
    expect(music.track?.title, 'Trois');
    await music.next(auto: true); // fin du dernier morceau : la liste repart au début
    expect(music.current, 0);
    await music.previous();
    expect(music.current, 2);
    await music.toggle();
    expect(music.playing, isFalse);
    expect(music.current, 2, reason: 'la pause garde le morceau');
  });

  test('aléatoire : jamais deux fois le même morceau de suite', () async {
    await music.addTracks(songs);
    await music.setShuffle(true);
    await music.playAt(1);
    for (var i = 0; i < 20; i++) {
      final before = music.current;
      await music.next();
      expect(music.current, isNot(before));
    }
  });

  test('retirer un morceau garde le morceau en cours', () async {
    await music.addTracks(songs);
    await music.playAt(2);
    await music.remove(0);
    expect(music.track?.title, 'Trois');
    await music.remove(1);
    expect(music.track, isNull);
    expect(music.playing, isFalse);
  });

  test('la liste et l\'aléatoire sont gardés', () async {
    await music.addTracks(songs);
    await music.setShuffle(true);
    music.reset();
    await music.load();
    expect(music.tracks.map((t) => t.title), ['Un', 'Deux', 'Trois']);
    expect(music.shuffle, isTrue);
  });

  testWidgets('carte Ma musique : vide puis lecteur', (tester) async {
    MusicPlayer.forceSupported = true;
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: MusicCard())));
    await tester.pumpAndSettle();
    expect(find.text('Ma musique'), findsOneWidget);
    expect(find.byKey(const ValueKey('music_add')), findsOneWidget);

    await music.addTracks(songs);
    await tester.pump();
    expect(find.text('3 morceaux prêts'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music_play')));
    await tester.pump();
    expect(find.text('Un'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music_next')));
    await tester.pump();
    expect(find.text('Deux'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('music_list')));
    await tester.pumpAndSettle();
    expect(find.text('Mes morceaux'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('music_track_2')));
    await tester.pump();
    expect(music.track?.title, 'Trois');
  });

  test('notification et écran verrouillé suivent le lecteur', () async {
    await music.addTracks(songs);
    final h = MusicSessionHandler(music);
    expect(h.playbackState.value.processingState, AudioProcessingState.idle);
    await h.play();
    expect(h.mediaItem.value?.title, 'Un');
    expect(h.playbackState.value.playing, isTrue);
    expect(h.playbackState.value.controls[1], MediaControl.pause);
    await h.skipToNext();
    expect(h.mediaItem.value?.title, 'Deux');
    await h.pause();
    expect(music.playing, isFalse);
    expect(h.playbackState.value.controls[1], MediaControl.play);
    await h.seek(const Duration(seconds: 30));
    expect(h.playbackState.value.updatePosition, const Duration(seconds: 30));
    // Pause et précédent depuis la notification, même au milieu d'un morceau.
    await h.play();
    music.position = const Duration(minutes: 1);
    await h.skipToPrevious();
    expect(h.mediaItem.value?.title, 'Un');
    await h.pause();
    expect(music.playing, isFalse);
    await h.pause(); // déjà en pause : sans effet
    expect(music.playing, isFalse);
    expect(h.playbackState.value.controls, contains(MediaControl.stop));
    await h.stop();
    expect(music.track, isNull);
    expect(h.playbackState.value.processingState, AudioProcessingState.idle);
    music.removeListener(h.sync);
  });

  testWidgets('pas de lecteur hors téléphone', (tester) async {
    MusicPlayer.forceSupported = false;
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: MusicCard())));
    expect(find.byKey(const ValueKey('music_card')), findsNothing);
  });
}
