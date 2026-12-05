// Formulaire d'accueil du client (aussi utilisé pour modifier le profil).
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../core/daily.dart';
import '../core/models.dart';
import '../core/training.dart';
import '../core/nutrition.dart';
import '../services/session.dart';
import 'common.dart';
import 'guides.dart';
import 'client/food_budget.dart';
import 'settings_screen.dart' show pickFacePhoto;

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.client, this.editing = false, this.initialStep = 0});
  final ClientData client;
  final bool editing;
  /// Étape ouverte au départ (4 = Sport, pour changer de système d'entraînement).
  final int initialStep;
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

Map<Goal, String> get goalDescriptions => {
  Goal.perteGras: tr('Déficit de 15 à 25 %, protéines hautes, musculation pour garder le muscle.'),
  Goal.priseMuscle: tr('Surplus de 5 à 10 %, musculation en hypertrophie, charges progressives.'),
  Goal.recomposition: tr('Perdre du gras et gagner du muscle : calories proches du maintien, protéines très hautes.'),
  Goal.maintien: tr('Garder son poids et son niveau.'),
  Goal.force: tr('Charges lourdes, peu de répétitions, léger surplus.'),
  Goal.endurance: tr('Course, cardio : plus de glucides, volume progressif.'),
  Goal.sante: tr('Équilibre alimentaire, activité modérée, sommeil et stress.'),
  Goal.seche: tr('Déficit progressif suivi de près, plan sur plusieurs semaines.'),
  Goal.reprise: tr('Après une grossesse, une blessure ou un arrêt : intensité basse et progressive.'),
  Goal.prisePoids: tr('Pour les personnes trop maigres : surplus et repas plus denses.'),
};

class _OnboardingScreenState extends State<OnboardingScreen> {
  late Profile p;
  late int step = widget.initialStep;
  bool saving = false;
  final waist = TextEditingController();
  final neck = TextEditingController();
  final hips = TextEditingController();
  late final refused = TextEditingController(text: p.refusedFoods.join(', '));

  @override
  void initState() {
    super.initState();
    p = widget.client.profile != null ? Profile.fromJson(widget.client.profile!.toJson()) : Profile();
  }

  Widget _num(String label, num value, void Function(double) onChanged, {String? suffix}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: TextFormField(
          initialValue: value == value.roundToDouble() ? value.toInt().toString() : value.toString(),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: label, suffixText: suffix),
          onChanged: (v) {
            final d = double.tryParse(v.replaceAll(',', '.'));
            if (d != null) setState(() => onChanged(d));
          },
        ),
      );

  Widget _time(String label, String value, void Function(String) onChanged) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        trailing: OutlinedButton(
          child: Text(value),
          onPressed: () async {
            final parts = value.split(':');
            final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])));
            if (t != null) setState(() => onChanged(formatMinutes(t.hour * 60 + t.minute)));
          },
        ),
      );

  Widget _splitTile(TrainingSplit s) {
    final selected = TrainingSplit.parse(p.trainingSplit) == s;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: ValueKey('profile_split_${s.name}'),
      margin: const EdgeInsets.only(bottom: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? scheme.primary : scheme.outlineVariant, width: selected ? 2 : 1),
      ),
      child: ListTile(
        dense: true,
        onTap: () => setState(() => p.trainingSplit = s.name),
        leading: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, color: selected ? scheme.primary : null),
        title: Text(s.label, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${s.timeLabel}\n${s.description}'),
        isThreeLine: true,
      ),
    );
  }

  Widget _cardioTile(CardioChoice c) {
    final selected = CardioChoice.parse(p.cardio) == c;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: ValueKey('profile_cardio_${c.name}'),
      margin: const EdgeInsets.only(bottom: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? scheme.primary : scheme.outlineVariant, width: selected ? 2 : 1),
      ),
      child: ListTile(
        dense: true,
        onTap: () => setState(() => p.cardio = c.name),
        leading: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, color: selected ? scheme.primary : null),
        title: Text(c.label, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(c.description),
      ),
    );
  }

  Widget _chips<T extends Enum>(List<T> values, List<T> selected, String Function(T) label) => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final v in values)
            FilterChip(
              label: Text(label(v)),
              selected: selected.contains(v),
              onSelected: (on) => setState(() => on ? selected.add(v) : selected.remove(v)),
            ),
        ],
      );

  /// Budget repas par jour : l'ancien interrupteur « Petit budget » est remplacé par le montant.
  Widget _budgetPicker() => FoodBudgetPicker(
        key: ValueKey('budget-${p.city}'),
        value: p.foodBudgetDh,
        city: p.city,
        onChanged: (v) => setState(() => p
          ..foodBudgetDh = v
          ..budget = false),
      );

  /// Nombre de séances par semaine : le planning de la semaine (s'il existe) suit.
  void setTrainingDays(int n) {
    p.trainingDaysPerWeek = n;
    final plan = p.weekPlan;
    if (plan == null || plan.trainingDays.length == n) return;
    final possible = daysWithSlot(p, plan);
    plan.trainingDays = suggestTrainingDays(possible.isEmpty ? {1, 2, 3, 4, 5, 6, 7} : possible, n, keep: plan.trainingDays);
  }

  Future<void> save() async {
    p.refusedFoods = refused.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    // Questionnaire express : le reste du profil sera complété plus tard (carte sur l'écran Jour).
    p.detailsDone = widget.editing;
    setState(() => saving = true);
    await guard(context, () async {
      await widget.client.saveProfile(p);
      final w = double.tryParse(waist.text.replaceAll(',', '.'));
      final n = double.tryParse(neck.text.replaceAll(',', '.'));
      final h = double.tryParse(hips.text.replaceAll(',', '.'));
      if (!widget.editing) {
        await widget.client.saveMeasurement(DateTime.now(), {'weight': p.weightKg, 'waist': ?w, 'neck': ?n, 'hips': ?h});
      }
    }, success: widget.editing ? tr('Profil enregistré') : tr('Bienvenue ! Ton plan est prêt.'));
    if (mounted) {
      setState(() => saving = false);
      if (widget.editing) Navigator.of(context).pop();
    }
  }

  List<Step> get steps {
    final t = Theme.of(context).textTheme;
    final targets = computeTargets(p);
    final advice = suggestMealStructure(p, null);
    return [
      Step(
        title: Text(tr('Toi')),
        isActive: step >= 0,
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _FacePhotoCard(),
          const SizedBox(height: 16),
          SegmentedButton<Sex>(
            segments: [ButtonSegment(value: Sex.homme, label: Text(tr('Homme'))), ButtonSegment(value: Sex.femme, label: Text(tr('Femme')))],
            selected: {p.sex},
            onSelectionChanged: (v) => setState(() => p.sex = v.first),
          ),
          _num(tr('Âge'), p.age, (v) => p.age = v.round(), suffix: 'ans'),
          _num(tr('Taille'), p.heightCm, (v) => p.heightCm = v, suffix: 'cm'),
          _num(tr('Poids actuel'), p.weightKg, (v) => p.weightKg = v, suffix: 'kg'),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: cities.containsKey(p.city) ? p.city : 'Casablanca',
            decoration: InputDecoration(labelText: tr('Ville (heure locale, prières et jeûne)')),
            items: [
              for (final e in cities.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value.country == 'Maroc' ? e.key : '${e.key} (${tr(e.value.country)})')),
            ],
            onChanged: (v) => setState(() => p.city = v!),
          ),
          if (!widget.editing) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: Text(tr('Mensurations de départ (facultatif, pour le % de masse grasse)'), style: t.bodySmall)),
              TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GuidesScreen(initialTab: 1))),
                child: Text(tr('Comment mesurer ?')),
              ),
            ]),
            Row(children: [
              Expanded(child: TextField(controller: waist, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('Tour de taille'), suffixText: 'cm'))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: neck, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('Tour de cou'), suffixText: 'cm'))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: hips, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('Hanches'), suffixText: 'cm'))),
            ]),
          ],
        ]),
      ),
      Step(
        title: Text(tr('Objectif')),
        isActive: step >= 1,
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          RadioGroup<Goal>(
            groupValue: p.goal,
            onChanged: (v) => setState(() => p.goal = v!),
            child: Column(children: [
              for (final g in Goal.values)
                RadioListTile<Goal>(value: g, title: Text(g.label), subtitle: Text(goalDescriptions[g]!), contentPadding: EdgeInsets.zero, dense: true),
            ]),
          ),
          DropdownButtonFormField<Goal?>(
            isExpanded: true,
            initialValue: p.secondaryGoal,
            decoration: InputDecoration(labelText: tr('Objectif secondaire (facultatif)')),
            items: [
              DropdownMenuItem(value: null, child: Text(tr('Aucun'))),
              for (final g in Goal.values.where((g) => g != p.goal)) DropdownMenuItem(value: g, child: Text(g.label)),
            ],
            onChanged: (v) => setState(() => p.secondaryGoal = v),
          ),
          _num(tr('Poids cible (facultatif)'), p.targetWeightKg ?? 0, (v) => p.targetWeightKg = v > 0 ? v : null, suffix: 'kg'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Date cible (facultatif)')),
            trailing: OutlinedButton(
              child: Text(p.targetDate ?? tr('Choisir')),
              onPressed: () async {
                final d = await showDatePicker(context: context, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 730)));
                if (d != null) setState(() => p.targetDate = isoDate(d));
              },
            ),
          ),
        ]),
      ),
      Step(
        title: Text(tr('Santé')),
        isActive: step >= 2,
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Maladies et syndromes'), style: t.titleSmall),
          const SizedBox(height: 6),
          _chips(Condition.values, p.conditions, (c) => c.label),
          const SizedBox(height: 12),
          Text(tr('Allergies et intolérances'), style: t.titleSmall),
          const SizedBox(height: 6),
          _chips(Allergen.values, p.allergies, (a) => a.label),
          const SizedBox(height: 12),
          TextFormField(initialValue: p.otherConditions, decoration: InputDecoration(labelText: tr('Autres problèmes de santé')), onChanged: (v) => p.otherConditions = v),
          const SizedBox(height: 8),
          TextFormField(initialValue: p.injuries, decoration: InputDecoration(labelText: tr('Blessures ou douleurs')), onChanged: (v) => p.injuries = v),
          const SizedBox(height: 8),
          TextFormField(initialValue: p.medications, decoration: InputDecoration(labelText: tr('Médicaments')), onChanged: (v) => p.medications = v),
          const SizedBox(height: 8),
          Text(tr('Ces adaptations ne remplacent pas l\'avis d\'un médecin.'), style: t.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
        ]),
      ),
      Step(
        title: Text(tr('Quotidien')),
        isActive: step >= 3,
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          DropdownButtonFormField<ActivityLevel>(
            isExpanded: true,
            initialValue: p.activity,
            decoration: InputDecoration(labelText: tr('Niveau d\'activité')),
            items: [for (final a in ActivityLevel.values) DropdownMenuItem(value: a, child: Text(a.label, overflow: TextOverflow.ellipsis))],
            onChanged: (v) => setState(() => p.activity = v!),
          ),
          _time(tr('Début du travail'), p.workStart, (v) => p.workStart = v),
          _time(tr('Fin du travail'), p.workEnd, (v) => p.workEnd = v),
          Text(tr('Jours au bureau (les autres jours ouvrés = télétravail)'), style: t.bodySmall),
          Wrap(spacing: 6, children: [
            for (var d = 1; d <= 7; d++)
              FilterChip(
                label: Text(weekdaysFr[d - 1].substring(0, 3)),
                selected: p.officeDays.contains(d),
                onSelected: (on) => setState(() => on ? p.officeDays.add(d) : p.officeDays.remove(d)),
              ),
          ]),
          _time(tr('Heure de réveil'), p.wakeTime, (v) => p.wakeTime = v),
          Row(children: [
            Text(tr('Sommeil visé')),
            Expanded(child: Slider(value: p.sleepHours, min: 6, max: 9.5, divisions: 7, label: '${p.sleepHours} h', onChanged: (v) => setState(() => p.sleepHours = v))),
            Text('${p.sleepHours} h'),
          ]),
          Text(tr('Coucher conseillé : ${bedtime(p.wakeTime, p.sleepHours)}'), style: t.bodySmall),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(tr('Je jeûne pendant le Ramadan')), value: p.fastsRamadan, onChanged: (v) => setState(() => p.fastsRamadan = v)),
          if (p.fastsRamadan)
            SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(tr('Le Ramadan est en cours')), subtitle: Text(tr('Chaque jour passe en mode jeûne')), value: p.ramadanActive, onChanged: (v) => setState(() => p.ramadanActive = v)),
        ]),
      ),
      Step(
        title: Text(tr('Sport')),
        isActive: step >= 4,
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SegmentedButton<Level>(
            segments: [for (final l in Level.values) ButtonSegment(value: l, label: Text(l.label))],
            selected: {p.level},
            onSelectionChanged: (v) => setState(() => p.level = v.first),
          ),
          const SizedBox(height: 12),
          SegmentedButton<TrainingPlace>(
            segments: [ButtonSegment(value: TrainingPlace.salle, label: Text(tr('Salle'))), ButtonSegment(value: TrainingPlace.maison, label: Text(tr('Maison')))],
            selected: {p.place == TrainingPlace.aucun ? TrainingPlace.maison : p.place},
            onSelectionChanged: (v) => setState(() => p.place = v.first),
          ),
          const SizedBox(height: 12),
          Text(tr('Matériel à la maison'), style: t.titleSmall),
          _chips(Equipment.values.where((e) => e != Equipment.salleComplete).toList(), p.equipment, (e) => e.label),
          Row(children: [
            const Text('Séances par semaine'),
            Expanded(child: Slider(value: p.trainingDaysPerWeek.toDouble(), min: 1, max: 6, divisions: 5, label: '${p.trainingDaysPerWeek}', onChanged: (v) => setState(() => setTrainingDays(v.round())))),
            Text('${p.trainingDaysPerWeek}'),
          ]),
          const SizedBox(height: 8),
          Text(tr('Système d\'entraînement'), style: t.titleSmall),
          Text(tr('Choisis selon le temps que tu as. Tu pourras le changer plus tard dans ton profil.'), style: TextStyle(fontSize: 13)),
          const SizedBox(height: 6),
          for (final s in TrainingSplit.values) _splitTile(s),
          if (TrainingSplit.parse(p.trainingSplit) case final sp when sp.cycle > p.trainingDaysPerWeek)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(tr('Avec ${p.trainingDaysPerWeek} séance${p.trainingDaysPerWeek > 1 ? 's' : ''} par semaine, le cycle de ${sp.cycle} séances s\'étale sur plus d\'une semaine. Conseillé : ${sp.days}'),
                  style: TextStyle(fontSize: 13, color: Colors.orange.shade800)),
            ),
          const SizedBox(height: 8),
          Text(tr('Cardio pendant la séance'), style: t.titleSmall),
          Text(tr('Le cardio s\'ajoute à chaque séance : échauffement au début, cardio à la fin.'), style: TextStyle(fontSize: 13)),
          const SizedBox(height: 6),
          for (final c in CardioChoice.values) _cardioTile(c),
          if (CardioChoice.parse(p.cardio) == CardioChoice.intense && plannedCardio(p) != CardioChoice.intense)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(tr('Grossesse ou reprise : le fractionné est remplacé par du cardio modéré.'),
                  style: TextStyle(fontSize: 13, color: Colors.orange.shade800)),
            ),
          _time(tr('Heure préférée pour s\'entraîner'), p.preferredTrainingTime, (v) => p.preferredTrainingTime = v),
        ]),
      ),
      Step(
        title: Text(tr('Alimentation')),
        isActive: step >= 5,
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Combien de repas par jour ?'), style: t.titleSmall),
          RadioGroup<MealStructure?>(
            groupValue: p.mealStructure,
            onChanged: (v) => setState(() => p.mealStructure = v),
            child: Column(children: [
              RadioListTile<MealStructure?>(
                value: null, dense: true, contentPadding: EdgeInsets.zero,
                title: Text(tr('Laisser l\'app choisir selon ma journée')),
                subtitle: Text(tr('Conseil actuel : ${advice.structure.label}. ${advice.reason}')),
              ),
              for (final s in MealStructure.values)
                RadioListTile<MealStructure?>(value: s, title: Text(s.label), dense: true, contentPadding: EdgeInsets.zero),
            ]),
          ),
          const SizedBox(height: 8),
          TextField(controller: refused, decoration: InputDecoration(labelText: tr('Aliments que tu ne manges pas (séparés par des virgules)'), hintText: tr('ex. sardine, foie, aubergine'))),
          const SizedBox(height: 16),
          _budgetPicker(),
          const SizedBox(height: 6),
          Text(tr('Toute la nutrition est halal et basée sur des produits vendus au Maroc.'), style: t.bodySmall),
        ]),
      ),
      Step(
        title: Text(tr('Résumé')),
        isActive: step >= 6,
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Première estimation (ton coach peut l\'ajuster) :'), style: t.bodyMedium),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            InfoChip(Icons.local_fire_department, '${targets.kcal} kcal/jour'),
            InfoChip(Icons.egg_alt, tr('${targets.proteinG} g protéines')),
            InfoChip(Icons.rice_bowl, tr('${targets.carbsG} g glucides')),
            InfoChip(Icons.water_drop, tr('${(targets.waterMl / 1000).toStringAsFixed(1)} L d\'eau')),
            InfoChip(Icons.directions_walk, '${targets.steps} pas'),
            InfoChip(Icons.grain, tr('${targets.saltG} g de sel max.')),
          ]),
          const SizedBox(height: 8),
          Text(tr('Dépense estimée : ${targets.tdee} kcal/jour (métabolisme de base ${bmr(p).round()} kcal).'), style: t.bodySmall),
          for (final n in targets.notes) Text('• $n', style: t.bodySmall),
        ]),
      ),
    ];
  }

  /// Questionnaire express (3 écrans) : le plan s'affiche tout de suite, le reste se complète plus tard.
  List<Step> get expressSteps {
    final t = Theme.of(context).textTheme;
    return [
      Step(
        title: Text(tr('Toi')),
        isActive: step >= 0,
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SegmentedButton<Sex>(
            segments: [ButtonSegment(value: Sex.homme, label: Text(tr('Homme'))), ButtonSegment(value: Sex.femme, label: Text(tr('Femme')))],
            selected: {p.sex},
            onSelectionChanged: (v) => setState(() => p.sex = v.first),
          ),
          _num(tr('Âge'), p.age, (v) => p.age = v.round(), suffix: 'ans'),
          _num(tr('Taille'), p.heightCm, (v) => p.heightCm = v, suffix: 'cm'),
          _num(tr('Poids actuel'), p.weightKg, (v) => p.weightKg = v, suffix: 'kg'),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: cities.containsKey(p.city) ? p.city : 'Casablanca',
            decoration: InputDecoration(labelText: tr('Ville (heure locale, prières et jeûne)')),
            items: [
              for (final e in cities.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value.country == 'Maroc' ? e.key : '${e.key} (${tr(e.value.country)})')),
            ],
            onChanged: (v) => setState(() => p.city = v!),
          ),
        ]),
      ),
      Step(
        title: Text(tr('Objectif')),
        isActive: step >= 1,
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          RadioGroup<Goal>(
            groupValue: p.goal,
            onChanged: (v) => setState(() => p.goal = v!),
            child: Column(children: [
              for (final g in Goal.values)
                RadioListTile<Goal>(value: g, title: Text(g.label), subtitle: Text(goalDescriptions[g]!), contentPadding: EdgeInsets.zero, dense: true),
            ]),
          ),
          _num(tr('Poids cible (facultatif)'), p.targetWeightKg ?? 0, (v) => p.targetWeightKg = v > 0 ? v : null, suffix: 'kg'),
        ]),
      ),
      Step(
        title: Text(tr('Santé et sport')),
        isActive: step >= 2,
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Où t\'entraînes-tu ?'), style: t.titleSmall),
          const SizedBox(height: 6),
          SegmentedButton<TrainingPlace>(
            segments: [ButtonSegment(value: TrainingPlace.salle, label: Text(tr('Salle'))), ButtonSegment(value: TrainingPlace.maison, label: Text(tr('Maison')))],
            selected: {p.place == TrainingPlace.aucun ? TrainingPlace.maison : p.place},
            onSelectionChanged: (v) => setState(() => p.place = v.first),
          ),
          const SizedBox(height: 12),
          Text(tr('Ton niveau'), style: t.titleSmall),
          const SizedBox(height: 6),
          SegmentedButton<Level>(
            segments: [for (final l in Level.values) ButtonSegment(value: l, label: Text(l.label))],
            selected: {p.level},
            onSelectionChanged: (v) => setState(() => p.level = v.first),
          ),
          const SizedBox(height: 16),
          Text(tr('Un problème de santé ou une allergie ? (facultatif)'), style: t.titleSmall),
          const SizedBox(height: 6),
          _chips(Condition.values, p.conditions, (c) => c.label),
          const SizedBox(height: 8),
          _chips(Allergen.values, p.allergies, (a) => a.label),
          const SizedBox(height: 12),
          const SizedBox(height: 16),
          _budgetPicker(),
          const SizedBox(height: 12),
          Text(tr('Horaires, matériel, repas, blessures : tu compléteras ton profil plus tard, en 2 minutes.'), style: t.bodySmall),
          Text(tr('Ces adaptations ne remplacent pas l\'avis d\'un médecin.'), style: t.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
        ]),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.editing ? steps : expressSteps;
    final last = step == all.length - 1;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.editing ? tr('Modifier le profil') : tr('Bienvenue sur Coach212')),
        actions: [
          if (!widget.editing) TextButton(onPressed: AppScope.of(context).logout, child: Text(tr('Déconnexion'))),
          // En modification, on peut enregistrer depuis n'importe quelle étape (ex. changer de système d'entraînement).
          if (widget.editing) TextButton(key: const ValueKey('profile_save'), onPressed: saving ? null : save, child: Text(tr('Enregistrer'))),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Stepper(
            currentStep: step,
            onStepTapped: (i) => setState(() => step = i),
            onStepContinue: last ? (saving ? null : save) : () => setState(() => step++),
            onStepCancel: step == 0 ? null : () => setState(() => step--),
            controlsBuilder: (context, d) => Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(spacing: 8, runSpacing: 4, children: [
                FilledButton(onPressed: d.onStepContinue, child: Text(last ? (widget.editing ? tr('Enregistrer') : tr('Voir mon plan')) : tr('Continuer'))),
                if (d.onStepCancel != null) TextButton(onPressed: d.onStepCancel, child: Text(tr('Retour'))),
              ]),
            ),
            steps: all,
          ),
        ),
      ),
    );
  }
}

/// Photo de visage du client, pour que le coach le reconnaisse (liste, messages, écran de déverrouillage).
class _FacePhotoCard extends StatelessWidget {
  const _FacePhotoCard();
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final u = s.user;
    if (u == null) return const SizedBox.shrink();
    return Row(children: [
      UserAvatar(name: u.name, url: u.avatarUrl, size: 64, ring: true),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(u.avatarUrl == null ? tr('Ajoute ta photo de visage') : tr('Photo de visage ajoutée'), style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(tr('Ton coach te reconnaîtra tout de suite.'), style: TextStyle(fontSize: 12)),
          TextButton.icon(
            style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
            icon: const Icon(Icons.photo_camera, size: 18),
            label: Text(u.avatarUrl == null ? tr('Prendre un selfie') : tr('Changer')),
            onPressed: () => guard(context, () async {
              final bytes = await pickFacePhoto(context);
              if (bytes != null) await s.setMyAvatar(bytes);
            }),
          ),
        ]),
      ),
    ]);
  }
}
