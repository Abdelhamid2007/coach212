// Lecteur de musique de l'onglet Séance et de la séance en direct (morceaux du téléphone).
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../services/music.dart';
import 'common.dart';

String _clock(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// Carte « Ma musique » : morceau en cours, précédent / lecture / suivant, liste des morceaux.
class MusicCard extends StatefulWidget {
  const MusicCard({super.key, this.player});

  /// Lecteur (fourni par les tests ; sinon le lecteur de l'app).
  final MusicPlayer? player;

  @override
  State<MusicCard> createState() => _MusicCardState();
}

class _MusicCardState extends State<MusicCard> {
  MusicPlayer get music => widget.player ?? MusicPlayer.instance;

  @override
  void initState() {
    super.initState();
    if (MusicPlayer.supported) music.load();
  }

  @override
  Widget build(BuildContext context) {
    if (!MusicPlayer.supported) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: music,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final t = Theme.of(context).textTheme;
        if (music.tracks.isEmpty) {
          return Card(
            key: const ValueKey('music_card'),
            child: ListTile(
              leading: Icon(Icons.music_note, color: scheme.primary),
              title: Text(tr('Ma musique')),
              subtitle: Text(tr('Ajoute des morceaux de ton téléphone : ils jouent sans coupure pendant la séance.')),
              trailing: FilledButton.tonal(
                key: const ValueKey('music_add'),
                onPressed: () => addMusic(context, music),
                child: Text(tr('Ajouter')),
              ),
            ),
          );
        }
        final track = music.track;
        final total = music.duration.inMilliseconds;
        return Card(
          key: const ValueKey('music_card'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Icon(music.playing ? Icons.graphic_eq : Icons.music_note, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: () => openMusicList(context, music),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(track?.title ?? tr('Ma musique'),
                          key: const ValueKey('music_title'), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall),
                      Text(
                        track == null
                            ? music.tracks.length > 1 ? tr('${music.tracks.length} morceaux prêts') : tr('1 morceau prêt')
                            : total > 0
                                ? '${_clock(music.position)} / ${_clock(music.duration)}'
                                : tr('Morceau ${music.current! + 1}/${music.tracks.length}'),
                        style: t.bodySmall,
                      ),
                    ]),
                  ),
                ),
                IconButton(
                  key: const ValueKey('music_prev'),
                  tooltip: tr('Morceau précédent'),
                  icon: const Icon(Icons.skip_previous),
                  onPressed: music.previous,
                ),
                IconButton.filled(
                  key: const ValueKey('music_play'),
                  tooltip: music.playing ? tr('Pause') : tr('Lecture'),
                  icon: Icon(music.playing ? Icons.pause : Icons.play_arrow),
                  onPressed: music.toggle,
                ),
                IconButton(
                  key: const ValueKey('music_next'),
                  tooltip: tr('Morceau suivant'),
                  icon: const Icon(Icons.skip_next),
                  onPressed: music.next,
                ),
                IconButton(
                  key: const ValueKey('music_list'),
                  tooltip: tr('Mes morceaux'),
                  icon: const Icon(Icons.queue_music),
                  onPressed: () => openMusicList(context, music),
                ),
              ]),
              if (track != null && total > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: 8),
                  child: LinearProgressIndicator(
                    value: (music.position.inMilliseconds / total).clamp(0.0, 1.0),
                    minHeight: 3,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ]),
          ),
        );
      },
    );
  }
}

/// Ouvre le sélecteur du téléphone et ajoute les morceaux choisis.
Future<void> addMusic(BuildContext context, MusicPlayer music) async {
  try {
    final n = await music.pickAndAdd();
    if (n > 0 && context.mounted) toast(context, n > 1 ? tr('$n morceaux ajoutés') : tr('1 morceau ajouté'));
  } catch (_) {
    if (context.mounted) toast(context, tr('Impossible d\'ouvrir tes fichiers audio'));
  }
}

/// Liste des morceaux : lecture, aléatoire, ajout et retrait.
Future<void> openMusicList(BuildContext context, MusicPlayer music) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ListenableBuilder(
        listenable: music,
        builder: (context, _) {
          final scheme = Theme.of(context).colorScheme;
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
                  child: Row(children: [
                    Expanded(child: Text(tr('Mes morceaux'), style: Theme.of(context).textTheme.titleLarge)),
                    IconButton(
                      key: const ValueKey('music_shuffle'),
                      tooltip: music.shuffle ? tr('Lecture aléatoire activée') : tr('Lecture dans l\'ordre'),
                      isSelected: music.shuffle,
                      icon: const Icon(Icons.shuffle),
                      onPressed: () => music.setShuffle(!music.shuffle),
                    ),
                    FilledButton.tonalIcon(
                      key: const ValueKey('music_list_add'),
                      onPressed: () => addMusic(context, music),
                      icon: const Icon(Icons.add),
                      label: Text(tr('Ajouter')),
                    ),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(tr('La musique continue quand tu changes d\'écran ou que le téléphone se verrouille.'),
                      style: Theme.of(context).textTheme.bodySmall),
                ),
                const SizedBox(height: 4),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: music.tracks.length,
                    itemBuilder: (context, i) {
                      final on = music.current == i;
                      return ListTile(
                        key: ValueKey('music_track_$i'),
                        leading: Icon(on && music.playing ? Icons.graphic_eq : Icons.music_note,
                            color: on ? scheme.primary : null),
                        title: Text(music.tracks[i].title,
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: on ? TextStyle(color: scheme.primary, fontWeight: FontWeight.w600) : null),
                        onTap: () => on ? music.toggle() : music.playAt(i),
                        trailing: IconButton(
                          key: ValueKey('music_remove_$i'),
                          tooltip: tr('Retirer'),
                          icon: const Icon(Icons.close),
                          onPressed: () => music.remove(i),
                        ),
                      );
                    },
                  ),
                ),
              ]),
            ),
          );
        },
      ),
    );
