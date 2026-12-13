// « Ma salle de sport » : carte de l'onglet Séance (ouverte ou fermée maintenant, jusqu'à quand, séance
// prévue pendant les horaires ?) et écran pour choisir sa salle (recherche OpenStreetMap ou saisie à la main)
// et corriger ses horaires. Les horaires viennent de la fiche Google Maps de la salle (relus une fois par
// semaine), sinon d'OpenStreetMap ou de la saisie. Tout est gardé dans le profil : la carte marche sans réseau.
import 'package:clock/clock.dart';
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/daily.dart';
import '../../core/gym.dart';
import '../../core/models.dart';
import '../../core/schedule.dart';
import '../../services/session.dart';
import '../common.dart';

Future<void> openGym(BuildContext context, ClientData client) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => GymScreen(client: client)));

Color gymStateColor(GymState s) => switch (s) {
      GymState.open => Colors.green.shade600,
      GymState.closingSoon => Colors.orange.shade700,
      GymState.closed => Colors.red.shade600,
      GymState.unknown => Colors.grey,
    };

/// Carte de l'onglet Séance. [sessionStart]/[sessionEnd] : séance à la salle prévue ce jour (minutes), pour
/// prévenir si elle tombe en dehors des horaires.
class GymCard extends StatefulWidget {
  const GymCard({super.key, required this.client, required this.date, this.sessionStart, this.sessionEnd});
  final ClientData client;
  final DateTime date;
  final int? sessionStart;
  final int? sessionEnd;

  @override
  State<GymCard> createState() => _GymCardState();
}

/// Relit les horaires de la fiche Google Maps une fois par semaine (sans bruit si pas de réseau).
Future<void> refreshGymHours(ClientData client) async {
  final p = client.profile;
  final gym = p?.gym;
  if (p == null || gym == null) return;
  final today = cityWallClock(clock.now(), p.city);
  if (!gymNeedsRefresh(gym, today)) return;
  try {
    final r = await client.api.gymDetails(gym.placeId!);
    final week = weekFromJson(r['week']);
    final g = gym.copy()..updated = isoDate(today);
    if (week != null) g.week = week;
    if ((r['address'] as String? ?? '').isNotEmpty) g.address = r['address'] as String;
    await client.saveProfile(p..gym = g);
  } catch (_) {
    // Hors ligne ou fiche indisponible : on garde les horaires enregistrés.
  }
}

class _GymCardState extends State<GymCard> {
  @override
  void initState() {
    super.initState();
    refreshGymHours(widget.client);
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.client, date = widget.date, sessionStart = widget.sessionStart, sessionEnd = widget.sessionEnd;
    final p = client.profile!;
    final gym = p.gym;
    if (gym == null) {
      return Card(
        child: ListTile(
          key: const ValueKey('gym_add'),
          leading: const Icon(Icons.fitness_center),
          title: Text(tr('Ajouter ma salle de sport')),
          subtitle: Text(tr('Pour savoir si elle est ouverte avant de partir')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openGym(context, client),
        ),
      );
    }
    final now = cityWallClock(clock.now(), p.city);
    final today = DateTime(now.year, now.month, now.day);
    final isToday = DateTime(date.year, date.month, date.day) == today;
    final status = gymStatus(gym, now);
    final color = gymStateColor(status.state);
    final warning = sessionStart != null && sessionEnd != null ? sessionHoursWarning(gym, date, sessionStart, sessionEnd) : null;
    final t = Theme.of(context).textTheme;
    return Card(
      child: InkWell(
        key: const ValueKey('gym_open'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => openGym(context, client),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 12),
              child: Icon(Icons.fitness_center, color: color),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(gym.name, style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                if (isToday)
                  Row(children: [
                    Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(gymStatusLabel(status, now),
                          key: const ValueKey('gym_status'), style: t.bodyMedium?.copyWith(color: color, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                if (gym.hoursKnown)
                  Text(tr('${isToday ? 'Aujourd\'hui' : weekdayShort[date.weekday - 1]} : ${dayHoursLabel(gym.on(date.weekday))}'), style: t.bodySmall)
                else
                  Text(tr('Touche pour ajouter ses horaires d\'ouverture'), style: t.bodySmall),
                if (warning != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.warning_amber_rounded, size: 16, color: Colors.orange.shade700),
                      const SizedBox(width: 4),
                      Expanded(child: Text(warning, key: const ValueKey('gym_warning'), style: t.bodySmall)),
                    ]),
                  ),
              ]),
            ),
            const Icon(Icons.chevron_right),
          ]),
        ),
      ),
    );
  }
}

class GymScreen extends StatefulWidget {
  const GymScreen({super.key, required this.client, this.city, this.initial, this.pickOnly = false});
  final ClientData client;
  /// Ville de la recherche (questionnaire d'accueil, avant que le profil soit enregistré).
  final String? city;
  final Gym? initial;
  /// Questionnaire d'accueil : rend la salle choisie (Navigator.pop) sans enregistrer le profil.
  final bool pickOnly;

  @override
  State<GymScreen> createState() => _GymScreenState();
}

class _GymScreenState extends State<GymScreen> {
  late Gym? _gym = (widget.pickOnly ? widget.initial : widget.client.profile?.gym)?.copy();
  late final _search = TextEditingController(text: _gym?.name ?? '');
  late final _name = TextEditingController(text: _gym?.name ?? '');
  List<Map<String, dynamic>>? _results;
  bool _searching = false;
  String? _searchError;
  /// Horaires trouvés en ligne mais illisibles : on les montre tels quels pour aider la saisie.
  String? _unreadHours;

  Profile? get _p => widget.client.profile;
  String get _city => widget.city ?? _p?.city ?? 'Casablanca';

  @override
  void dispose() {
    _search.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _doSearch() async {
    final q = _search.text.trim();
    if (q.length < 2) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final r = await widget.client.api.searchGyms(q, _city);
      if (mounted) setState(() => _results = r);
    } catch (_) {
      if (mounted) {
        setState(() {
          _results = null;
          _searchError = tr('Recherche impossible (pas de réseau ?). Saisis ta salle et ses horaires à la main.');
        });
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _pick(Map<String, dynamic> r) {
    setState(() {
      _gym = gymFromSearch(r, isoDate(cityWallClock(clock.now(), _city)));
      _name.text = _gym!.name;
      _unreadHours = _gym!.week == null ? r['openingHours'] as String? : null;
      _results = null;
    });
  }

  void _manual() => setState(() {
        _gym = Gym(name: _search.text.trim(), week: null, updated: isoDate(clock.now()));
        _name.text = _gym!.name;
        _unreadHours = null;
        _results = null;
      });

  void _edit(void Function(List<List<TimeRange>> w) change) => setState(() {
        final w = _gym!.week ?? emptyWeek();
        change(w);
        for (var i = 0; i < 7; i++) {
          w[i] = mergeRanges(w[i]);
        }
        _gym!
          ..week = w
          ..source = 'manuel'
          ..updated = isoDate(clock.now());
      });

  Future<int?> _pickTime(int minutes, String help) async {
    final t = await showTimePicker(
      context: context,
      helpText: help,
      initialTime: TimeOfDay(hour: (minutes ~/ 60) % 24, minute: minutes % 60),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    return t == null ? null : t.hour * 60 + t.minute;
  }

  /// Change une plage (ou en ajoute une si [index] est null) : heure d'ouverture puis de fermeture.
  Future<void> _editRange(int day, int? index) async {
    final old = index == null ? const TimeRange(6 * 60, 22 * 60) : _gym!.week![day][index];
    final a = await _pickTime(old.start, tr('Ouvre à'));
    if (a == null || !mounted) return;
    var b = await _pickTime(old.end >= 1440 ? 0 : old.end, tr('Ferme à'));
    if (b == null) return;
    if (b == 0) b = 1440;
    _edit((w) {
      if (index != null) w[day].removeAt(index);
      if (b! > a) {
        w[day].add(TimeRange(a, b));
      } else {
        // Ferme après minuit : la fin passe sur le jour suivant.
        w[day].add(TimeRange(a, 1440));
        w[(day + 1) % 7].add(TimeRange(0, b));
      }
    });
  }

  Future<void> _save() async {
    final g = _gym!;
    g.name = _name.text.trim();
    if (g.name.isEmpty) return toast(context, tr('Donne un nom à ta salle'));
    if (widget.pickOnly) return Navigator.of(context).pop(g);
    final p = _p!..gym = g;
    await guard(context, () => widget.client.saveProfile(p), success: tr('Salle enregistrée'));
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _remove() async {
    final p = _p!..gym = null;
    await guard(context, () => widget.client.saveProfile(p), success: tr('Salle retirée'));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final g = _gym;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Ma salle de sport'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(tr('Cherche ta salle par son nom : l\'app récupère les horaires de sa fiche Google Maps et te dit dans l\'onglet Séance si elle est ouverte.'),
            style: t.bodyMedium),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TextField(
              key: const ValueKey('gym_search_field'),
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _doSearch(),
              decoration: InputDecoration(
                labelText: tr('Nom de la salle'),
                helperText: tr('Ville : $_city'),
                prefixIcon: const Icon(Icons.search),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: const ValueKey('gym_search'),
            onPressed: _searching ? null : _doSearch,
            child: _searching ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(tr('Chercher')),
          ),
        ]),
        if (_searchError != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_searchError!, style: t.bodySmall)),
        if (_results != null) ...[
          const SizedBox(height: 8),
          if (_results!.isEmpty) Text(tr('Aucune salle trouvée. Essaie un autre nom, ou saisis-la à la main.'), style: t.bodySmall),
          for (final r in _results!)
            Card(
              child: ListTile(
                key: ValueKey('gym_result_${r['id']}'),
                leading: const Icon(Icons.place_outlined),
                title: Text(r['name'] as String? ?? ''),
                subtitle: Text([
                  if ((r['address'] as String? ?? '').isNotEmpty) r['address'] as String,
                  r['openingHours'] != null ? tr('Horaires trouvés') : tr('Horaires non renseignés'),
                ].join('\n')),
                isThreeLine: (r['address'] as String? ?? '').isNotEmpty,
                onTap: () => _pick(r),
              ),
            ),
        ],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('gym_manual'),
            onPressed: _manual,
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(tr('Saisir ma salle à la main')),
          ),
        ),
        if (g != null) ...[
          SectionTitle(tr('Ma salle')),
          TextField(
            key: const ValueKey('gym_name'),
            controller: _name,
            decoration: InputDecoration(labelText: tr('Nom'), helperText: g.address.isEmpty ? null : g.address),
          ),
          SectionTitle(tr('Horaires d\'ouverture')),
          Text(
            g.source == 'google'
                ? tr('Horaires de la fiche Google Maps, relus chaque semaine. Pendant le Ramadan ou les fêtes, vérifie-les à l\'accueil.')
                : g.source == 'osm'
                ? tr('Trouvés sur OpenStreetMap : vérifie-les (horaires du Ramadan ou des fêtes) et corrige si besoin.')
                : g.hoursKnown
                    ? tr('Saisis par toi. Touche une plage pour la changer.')
                    : tr('Horaires pas trouvés : ajoute-les jour par jour (regarde sur la porte ou demande à l\'accueil).'),
            style: t.bodySmall,
          ),
          if (_unreadHours != null)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text(tr('Texte trouvé : $_unreadHours'), style: t.bodySmall)),
          SwitchListTile(
            key: const ValueKey('gym_24h'),
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Ouverte 24 h/24, 7 j/7')),
            value: g.alwaysOpen,
            onChanged: (on) => _edit((w) {
              for (var i = 0; i < 7; i++) {
                w[i] = on ? [const TimeRange(0, 1440)] : [const TimeRange(6 * 60, 22 * 60)];
              }
            }),
          ),
          if (!g.alwaysOpen)
            for (var d = 0; d < 7; d++) _dayRow(d, g),
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const ValueKey('gym_save'),
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: Text(widget.pickOnly ? tr('C\'est ma salle') : tr('Enregistrer ma salle')),
          ),
        ],
        if (!widget.pickOnly && _p?.gym != null)
          TextButton.icon(
            key: const ValueKey('gym_remove'),
            onPressed: _remove,
            icon: const Icon(Icons.delete_outline),
            label: Text(tr('Retirer ma salle')),
          ),
      ]),
    );
  }

  Widget _dayRow(int d, Gym g) {
    final ranges = g.week?[d] ?? const <TimeRange>[];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        SizedBox(width: 44, child: Text(weekdayShort[d], style: const TextStyle(fontWeight: FontWeight.w700))),
        Expanded(
          child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (ranges.isEmpty) Text(tr('Fermé')),
            for (var i = 0; i < ranges.length; i++)
              InputChip(
                key: ValueKey('gym_range_${d}_$i'),
                label: Text(ranges[i].label),
                onPressed: () => _editRange(d, i),
                onDeleted: () => _edit((w) => w[d].removeAt(i)),
              ),
            IconButton(
              key: ValueKey('gym_add_range_$d'),
              tooltip: tr('Ajouter une plage'),
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () => _editRange(d, null),
            ),
          ]),
        ),
        PopupMenuButton<String>(
          key: ValueKey('gym_copy_$d'),
          tooltip: tr('Copier ces horaires'),
          icon: const Icon(Icons.copy_all_outlined),
          onSelected: (v) => _edit((w) {
            final src = [...w[d]];
            for (var i = 0; i < 7; i++) {
              if (v == 'all' || (v == 'week' && i < 5)) w[i] = [...src];
            }
          }),
          itemBuilder: (_) => [
            PopupMenuItem(value: 'week', child: Text(tr('Copier sur lundi – vendredi'))),
            PopupMenuItem(value: 'all', child: Text(tr('Copier sur tous les jours'))),
          ],
        ),
      ]),
    );
  }
}
