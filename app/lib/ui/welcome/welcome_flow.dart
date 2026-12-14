// Questionnaire d'accueil d'un nouveau client (ou après « Recommencer à zéro ») : une question par
// écran, réglée du doigt (règles graduées, cartes, émojis, verres d'eau), puis le plan s'affiche.
// Le reste du profil (horaires, matériel, repas…) se complète plus tard depuis l'écran Jour.
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/lifestyle.dart';
import '../../core/models.dart';
import '../../core/nutrition.dart';
import '../../core/schedule.dart';
import '../../services/session.dart';
import '../../core/gym.dart';
import '../client/calorie_levels.dart';
import '../client/food_budget.dart';
import '../client/gym_screen.dart';
import '../common.dart';
import 'pickers.dart';

const goalEmojis = {
  Goal.perteGras: '🔥',
  Goal.priseMuscle: '💪',
  Goal.recomposition: '⚖️',
  Goal.maintien: '🎯',
  Goal.force: '🏋️',
  Goal.endurance: '🏃',
  Goal.sante: '🌿',
  Goal.seche: '✂️',
  Goal.reprise: '🌱',
  Goal.prisePoids: '🍽️',
};

/// Objectifs pour lesquels un poids cible a du sens.
const _weightGoals = {Goal.perteGras, Goal.priseMuscle, Goal.seche, Goal.prisePoids, Goal.recomposition};

enum _Step { sexe, age, taille, poids, objectif, cible, sommeil, energie, travail, eau, sport, sante, salle, resume }

class WelcomeFlow extends StatefulWidget {
  const WelcomeFlow({super.key, required this.client, this.initialProfile, this.initialLifestyle, this.initialIndex = 0});
  final ClientData client;
  /// Valeurs de départ et écran ouvert (captures d'écran et tests).
  final Profile? initialProfile;
  final Lifestyle? initialLifestyle;
  final int initialIndex;
  @override
  State<WelcomeFlow> createState() => _WelcomeFlowState();
}

class _WelcomeFlowState extends State<WelcomeFlow> {
  late final p = widget.initialProfile ?? Profile();
  late final l = widget.initialLifestyle ?? Lifestyle();
  late final page = PageController(initialPage: widget.initialIndex);
  late int index = widget.initialIndex;
  bool saving = false;
  bool wantsTarget = true;

  List<_Step> get steps => [
        for (final s in _Step.values)
          if ((s != _Step.cible || _weightGoals.contains(p.goal)) && (s != _Step.salle || p.place == TrainingPlace.salle)) s,
      ];
  _Step get step => steps[index];

  @override
  void initState() {
    super.initState();
    p.detailsDone = false;
    if (widget.initialProfile == null) p.targetWeightKg = null;
  }

  @override
  void dispose() {
    page.dispose();
    super.dispose();
  }

  void go(int i) {
    FocusScope.of(context).unfocus();
    setState(() => index = i);
    page.animateToPage(i, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  void next() {
    HapticFeedback.mediumImpact();
    if (step == _Step.objectif && _weightGoals.contains(p.goal) && p.targetWeightKg == null) {
      // Proposition de départ : -8 % pour perdre, +5 % pour prendre.
      final up = p.goal == Goal.priseMuscle || p.goal == Goal.prisePoids;
      p.targetWeightKg = ((p.weightKg * (up ? 1.05 : 0.92)) * 2).round() / 2;
    }
    if (index < steps.length - 1) go(index + 1);
  }

  Future<void> save() async {
    p
      ..lifestyle = l
      ..activity = activityFor(l, p.trainingDaysPerWeek)
      ..sleepHours = sleepGoalFor(l)
      ..detailsDone = false;
    if (!wantsTarget || !_weightGoals.contains(p.goal)) p.targetWeightKg = null;
    setState(() => saving = true);
    await guard(context, () async {
      await widget.client.saveProfile(p);
      await widget.client.saveMeasurement(DateTime.now(), {'weight': p.weightKg});
    }, success: tr('Bienvenue ! Ton plan est prêt.'));
    if (mounted) setState(() => saving = false);
  }

  double get bmi => p.weightKg / ((p.heightCm / 100) * (p.heightCm / 100));
  String get bmiLabel {
    final b = bmi;
    final what = b < 18.5 ? tr('Poids bas') : (b < 25 ? tr('Poids normal') : (b < 30 ? tr('Surpoids') : tr('Obésité')));
    return tr('IMC ${b.toStringAsFixed(1)} · $what');
  }

  String kg(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  // ---------------- Écrans ----------------

  Widget screen({required String over, required String title, String? subtitle, required List<Widget> children}) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        Text(over.toUpperCase(), style: TextStyle(letterSpacing: 1.6, fontWeight: FontWeight.w800, fontSize: 12, color: cs.onSurface.withValues(alpha: 0.55))),
        const SizedBox(height: 6),
        Text(title, style: Theme.of(context).textTheme.headlineMedium?.copyWith(height: 1.1)),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(subtitle, style: TextStyle(fontSize: 15, color: cs.onSurface.withValues(alpha: 0.7))),
        ],
        const SizedBox(height: 24),
        ...children,
      ],
    );
  }

  Widget valueWithButtons(String value, String unit, VoidCallback minus, VoidCallback plus) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          StepButton(Icons.remove, minus),
          const SizedBox(width: 16),
          Flexible(child: FittedBox(child: BigValue(value, unit))),
          const SizedBox(width: 16),
          StepButton(Icons.add, plus),
        ],
      );

  Widget build_(_Step s) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    switch (s) {
      case _Step.sexe:
        return screen(over: tr('Faisons connaissance'), title: tr('Tu es…'), subtitle: tr('Pour calculer ton métabolisme au plus juste.'), children: [
          Row(children: [
            Expanded(child: ChoiceCard(key: const ValueKey('sex-homme'), big: true, icon: Icons.male_rounded, title: tr('Homme'), selected: p.sex == Sex.homme, onTap: () => setState(() => p.sex = Sex.homme))),
            const SizedBox(width: 14),
            Expanded(child: ChoiceCard(key: const ValueKey('sex-femme'), big: true, icon: Icons.female_rounded, title: tr('Femme'), selected: p.sex == Sex.femme, onTap: () => setState(() => p.sex = Sex.femme))),
          ]),
          const SizedBox(height: 28),
          Row(children: [
            Icon(Icons.timer_outlined, size: 18, color: cs.onSurface.withValues(alpha: 0.6)),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('2 minutes, une question par écran. Tout se règle du doigt.'), style: t.bodyMedium)),
          ]),
        ]);
      case _Step.age:
        return screen(over: tr('Toi'), title: tr('Quel âge as-tu ?'), children: [
          valueWithButtons('${p.age}', tr('ans'), () => setState(() => p.age = (p.age - 1).clamp(14, 90)), () => setState(() => p.age = (p.age + 1).clamp(14, 90))),
          const SizedBox(height: 28),
          RulerPicker(key: const ValueKey('ruler-age'), value: p.age.toDouble(), min: 14, max: 90, majorEvery: 5, gap: 16, onChanged: (v) => setState(() => p.age = v.round())),
          const SizedBox(height: 20),
          Center(child: Text(tr('Fais glisser la règle'), style: t.bodySmall)),
        ]);
      case _Step.taille:
        return screen(over: tr('Toi'), title: tr('Ta taille ?'), children: [
          SizedBox(
            height: 380,
            child: Row(children: [
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  FittedBox(child: BigValue(p.heightCm.round().toString(), 'cm')),
                  const SizedBox(height: 12),
                  // Silhouette qui grandit avec la taille.
                  SizedBox(
                    height: 230,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        height: 120 + (p.heightCm - 120) * 1.1,
                        child: FittedBox(child: Icon(p.sex == Sex.femme ? Icons.woman_rounded : Icons.man_rounded, color: accentOn(context))),
                      ),
                    ),
                  ),
                ]),
              ),
              RulerPicker(
                key: const ValueKey('ruler-height'),
                axis: Axis.vertical,
                value: p.heightCm,
                min: 120,
                max: 220,
                gap: 10,
                extent: 96,
                onChanged: (v) => setState(() => p.heightCm = v),
              ),
            ]),
          ),
        ]);
      case _Step.poids:
        return screen(over: tr('Toi'), title: tr('Ton poids aujourd\'hui ?'), subtitle: tr('Pas de jugement : c\'est ton point de départ.'), children: [
          valueWithButtons(kg(p.weightKg), 'kg', () => setState(() => p.weightKg = ((p.weightKg - 0.1).clamp(30, 200) * 10).round() / 10),
              () => setState(() => p.weightKg = ((p.weightKg + 0.1).clamp(30, 200) * 10).round() / 10)),
          const SizedBox(height: 28),
          RulerPicker(key: const ValueKey('ruler-weight'), value: p.weightKg, min: 30, max: 200, step: 0.1, majorEvery: 10, gap: 10, onChanged: (v) => setState(() => p.weightKg = v)),
          const SizedBox(height: 26),
          BmiGauge(bmi: bmi, label: bmiLabel),
          const SizedBox(height: 4),
          Text(tr('L\'IMC est un repère : il ne voit pas la différence entre muscle et gras.'), textAlign: TextAlign.center, style: t.bodySmall),
        ]);
      case _Step.objectif:
        return screen(over: tr('Ton objectif'), title: tr('Qu\'est-ce que tu veux changer ?'), children: [
          // Deux cartes par ligne, à la hauteur de la plus haute (libellés longs en arabe).
          for (var i = 0; i < Goal.values.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final g in Goal.values.skip(i).take(2)) ...[
                    if (g != Goal.values[i]) const SizedBox(width: 10),
                    Expanded(
                      child: ChoiceCard(key: ValueKey('goal-${g.name}'), big: true, emoji: goalEmojis[g], title: g.label, selected: p.goal == g, onTap: () => setState(() => p.goal = g)),
                    ),
                  ],
                ]),
              ),
            ),
        ]);
      case _Step.cible:
        final delta = (p.targetWeightKg ?? p.weightKg) - p.weightKg;
        final weeks = (delta.abs() / (delta < 0 ? 0.5 : 0.25)).ceil();
        return screen(over: tr('Ton objectif'), title: tr('Ton poids cible ?'), subtitle: tr('Facultatif : on s\'en sert pour estimer la date d\'arrivée.'), children: [
          AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: wantsTarget ? 1 : 0.3,
            child: IgnorePointer(
              ignoring: !wantsTarget,
              child: Column(children: [
                FittedBox(child: BigValue(kg(p.targetWeightKg ?? p.weightKg), 'kg')),
                const SizedBox(height: 10),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 150),
                  child: Container(
                    key: ValueKey(delta.toStringAsFixed(1)),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(20)),
                    child: Text(
                      delta.abs() < 0.05
                          ? tr('Garder ton poids')
                          : tr('${delta > 0 ? '+' : '−'}${kg(delta.abs())} kg · environ $weeks semaines'),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                RulerPicker(
                  key: const ValueKey('ruler-target'),
                  value: p.targetWeightKg ?? p.weightKg,
                  min: 30,
                  max: 200,
                  step: 0.5,
                  majorEvery: 10,
                  gap: 14,
                  label: (v) => v.toStringAsFixed(0),
                  onChanged: (v) => setState(() => p.targetWeightKg = v),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Je n\'ai pas de poids cible')),
            value: !wantsTarget,
            onChanged: (v) => setState(() => wantsTarget = !v),
          ),
        ]);
      case _Step.sommeil:
        return screen(over: tr('Ta santé au quotidien'), title: tr('Combien dors-tu par nuit ?'), subtitle: tr('Une nuit habituelle, pas la meilleure.'), children: [
          Center(child: FittedBox(child: BigValue(_hours(l.sleepActual), tr('par nuit')))),
          const SizedBox(height: 22),
          RulerPicker(
            key: const ValueKey('ruler-sleep'),
            value: l.sleepActual,
            min: 3,
            max: 12,
            step: 0.5,
            majorEvery: 2,
            gap: 30,
            label: (v) => '${v.toInt()}h',
            onChanged: (v) => setState(() => l.sleepActual = v),
          ),
          const SizedBox(height: 28),
          Text(tr('Au réveil, tu te sens…'), style: t.titleMedium),
          const SizedBox(height: 14),
          EmojiScale(keyPrefix: 'sleep', emojis: sleepEmojis, labels: [for (final x in sleepLabels) tr(x)], selected: l.sleepQuality - 1, onChanged: (i) => setState(() => l.sleepQuality = i + 1)),
        ]);
      case _Step.energie:
        return screen(over: tr('Ta santé au quotidien'), title: tr('Ton énergie et ton stress'), children: [
          Text(tr('Fatigué(e) dans la journée ?'), style: t.titleMedium),
          const SizedBox(height: 14),
          EmojiScale(keyPrefix: 'fatigue', emojis: fatigueEmojis, labels: [for (final x in fatigueLabels) tr(x)], selected: l.fatigue, onChanged: (i) => setState(() => l.fatigue = i)),
          const SizedBox(height: 32),
          Text(tr('Ton niveau de stress ces temps-ci ?'), style: t.titleMedium),
          const SizedBox(height: 14),
          EmojiScale(keyPrefix: 'stress', emojis: stressEmojis, labels: [for (final x in stressLabels) tr(x)], selected: l.stress - 1, onChanged: (i) => setState(() => l.stress = i + 1)),
        ]);
      case _Step.travail:
        return screen(over: tr('Ta santé au quotidien'), title: tr('Et ton travail ?'), subtitle: tr('Il compte autant que le sport dans tes calories.'), children: [
          for (final w in WorkType.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ChoiceCard(key: ValueKey('work-${w.name}'), emoji: w.emoji, title: w.label, selected: l.workType == w, onTap: () => setState(() => l.workType = w)),
            ),
          if (l.workType != WorkType.sansEmploi) ...[
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: Text(tr('Heures par jour (trajets compris)'), style: t.titleMedium)),
              Text(_hours(l.workHours), style: const TextStyle(fontFamily: 'Anton', fontSize: 28)),
            ]),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 10,
                activeTrackColor: lime,
                thumbColor: accentOn(context),
                inactiveTrackColor: cs.onSurface.withValues(alpha: 0.1),
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 14),
              ),
              child: Slider(value: l.workHours, min: 2, max: 16, divisions: 28, onChanged: (v) => setState(() => l.workHours = v)),
            ),
            if (l.workHours >= 10) Text(tr('Grosses journées : on prévoira des séances courtes.'), style: t.bodySmall),
          ],
        ]);
      case _Step.eau:
        return screen(over: tr('Ta santé au quotidien'), title: tr('Tes habitudes'), children: [
          Row(children: [
            Expanded(child: Text(tr('Verres d\'eau par jour'), style: t.titleMedium)),
            Text('${(l.waterGlasses * 0.25).toStringAsFixed(l.waterGlasses.isEven ? 1 : 2)} L', style: const TextStyle(fontFamily: 'Anton', fontSize: 28, color: waterColor)),
          ]),
          const SizedBox(height: 12),
          WaterGlasses(count: l.waterGlasses, onChanged: (n) => setState(() => l.waterGlasses = n)),
          const SizedBox(height: 28),
          Text(tr('Ça te parle ? (facultatif)'), style: t.titleMedium),
          const SizedBox(height: 4),
          Text(tr('Coche ce qui te ressemble : on adapte tes repas et tes conseils.'), style: t.bodySmall),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in LifeSign.values)
              _Pill(
                key: ValueKey('sign-${s.name}'),
                text: '${s.emoji}  ${s.label}',
                selected: l.has(s),
                onTap: () => setState(() => l.has(s) ? l.signs.remove(s) : l.signs.add(s)),
              ),
          ]),
        ]);
      case _Step.sport:
        return screen(over: tr('Ton sport'), title: tr('Où et combien ?'), children: [
          Row(children: [
            Expanded(child: ChoiceCard(big: true, emoji: '🏋️', title: tr('Salle'), selected: p.place == TrainingPlace.salle, onTap: () => setState(() => p.place = TrainingPlace.salle))),
            const SizedBox(width: 12),
            Expanded(child: ChoiceCard(big: true, emoji: '🏠', title: tr('Maison'), selected: p.place != TrainingPlace.salle, onTap: () => setState(() => p.place = TrainingPlace.maison))),
          ]),
          const SizedBox(height: 22),
          Text(tr('Ton niveau'), style: t.titleMedium),
          const SizedBox(height: 10),
          Row(children: [
            for (final (i, lv) in Level.values.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: _Pill(text: '${['🌱', '🌿', '🌳'][i]} ${lv.label}', selected: p.level == lv, onTap: () => setState(() => p.level = lv), center: true)),
            ],
          ]),
          const SizedBox(height: 22),
          Text(tr('Séances par semaine'), style: t.titleMedium),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (var n = 1; n <= 6; n++)
              GestureDetector(
                key: ValueKey('days-$n'),
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => p.trainingDaysPerWeek = n);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: n <= p.trainingDaysPerWeek ? lime : cs.onSurface.withValues(alpha: 0.06),
                  ),
                  child: Text('$n', style: TextStyle(fontFamily: 'Anton', fontSize: 20, color: n <= p.trainingDaysPerWeek ? ink : cs.onSurface)),
                ),
              ),
          ]),
        ]);
      case _Step.sante:
        return screen(over: tr('Derniers détails'), title: tr('Ta santé et ta ville'), subtitle: tr('Facultatif, mais ton plan sera plus sûr.'), children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: cities.containsKey(p.city) ? p.city : 'Casablanca',
            decoration: InputDecoration(labelText: tr('Ville (heure locale, prières et jeûne)'), prefixIcon: const Icon(Icons.location_on_outlined)),
            items: [
              for (final e in cities.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value.country == 'Maroc' ? e.key : '${e.key} (${tr(e.value.country)})')),
            ],
            onChanged: (v) => setState(() => p.city = v!),
          ),
          const SizedBox(height: 20),
          Text(tr('Un problème de santé ?'), style: t.titleMedium),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in Condition.values)
              _Pill(text: c.label, selected: p.conditions.contains(c), onTap: () => setState(() => p.conditions.contains(c) ? p.conditions.remove(c) : p.conditions.add(c))),
          ]),
          const SizedBox(height: 20),
          Text(tr('Une allergie ?'), style: t.titleMedium),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final a in Allergen.values)
              _Pill(text: a.label, selected: p.allergies.contains(a), onTap: () => setState(() => p.allergies.contains(a) ? p.allergies.remove(a) : p.allergies.add(a))),
          ]),
          const SizedBox(height: 20),
          FoodBudgetPicker(key: ValueKey('budget-${p.city}'), value: p.foodBudgetDh, city: p.city, onChanged: (v) => setState(() => p.foodBudgetDh = v)),
          const SizedBox(height: 10),
          Text(tr('Ces adaptations ne remplacent pas l\'avis d\'un médecin.'), style: t.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
        ]);
      case _Step.salle:
        final gym = p.gym;
        return screen(
          over: tr('Ton sport'),
          title: tr('Ta salle de sport'),
          subtitle: tr('Indique ta salle exacte (nom et quartier, ex. « Fitness Park Maarif ») : l\'app récupère ses horaires sur Google Maps et te dit avant chaque séance si elle est ouverte.'),
          children: [
            if (gym != null)
              Card(
                child: ListTile(
                  key: const Key('welcome-gym'),
                  leading: const Icon(Icons.fitness_center),
                  title: Text(gym.name),
                  subtitle: Text([
                    if (gym.address.isNotEmpty) gym.address,
                    gym.hoursKnown ? tr('Horaires : ${dayHoursLabel(gym.on(DateTime.now().weekday))} aujourd\'hui') : tr('Horaires à renseigner'),
                  ].join('\n')),
                  trailing: IconButton(tooltip: tr('Retirer'), icon: const Icon(Icons.close), onPressed: () => setState(() => p.gym = null)),
                ),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('welcome-gym-search'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: Icon(gym == null ? Icons.search : Icons.edit_outlined),
              label: Text(gym == null ? tr('Chercher ma salle') : tr('Changer de salle')),
              onPressed: () async {
                final g = await Navigator.of(context).push<Gym>(
                  MaterialPageRoute(builder: (_) => GymScreen(client: widget.client, city: p.city, initial: p.gym, pickOnly: true)),
                );
                if (g != null && mounted) setState(() => p.gym = g);
              },
            ),
            const SizedBox(height: 10),
            Text(tr('Tu changes de salle ? Tu pourras la modifier dans l\'onglet Séance.'), style: t.bodySmall),
          ],
        );
      case _Step.resume:
        return _Summary(p: p..activity = activityFor(l, p.trainingDaysPerWeek)..sleepHours = sleepGoalFor(l)..lifestyle = l, l: l);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final last = index == steps.length - 1;
    final all = steps;
    return Scaffold(
      key: const Key('onboarding'),
      body: Stack(children: [
        // Halo citron en haut, comme sur l'écran de connexion.
        Positioned(
          top: -140,
          right: -120,
          child: IgnorePointer(
            child: Container(
              width: 360,
              height: 360,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [lime.withValues(alpha: dark ? 0.16 : 0.35), lime.withValues(alpha: 0)]),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                  child: Row(children: [
                    SizedBox(
                      width: 48,
                      child: index > 0
                          ? IconButton(key: const Key('welcome-back'), tooltip: tr('Retour'), icon: const Icon(Icons.arrow_back_rounded), onPressed: () => go(index - 1))
                          : const Padding(padding: EdgeInsets.all(8), child: BrandLogo(size: 30)),
                    ),
                    Expanded(
                      child: Row(children: [
                        for (var i = 0; i < all.length; i++)
                          Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 300),
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              height: 6,
                              decoration: BoxDecoration(
                                color: i <= index ? (dark ? lime : ink) : cs.onSurface.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                      ]),
                    ),
                    PopupMenuButton<String>(
                      tooltip: tr('Plus'),
                      icon: const Icon(Icons.more_vert),
                      onSelected: (_) => AppScope.of(context).logout(),
                      itemBuilder: (_) => [PopupMenuItem(value: 'logout', child: Text(tr('Déconnexion')))],
                    ),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(tr('Étape ${index + 1} sur ${all.length}'), style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: 0.55), fontWeight: FontWeight.w600)),
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: page,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [for (final s in all) build_(s)],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: FilledButton(
                      key: const Key('welcome-next'),
                      style: FilledButton.styleFrom(backgroundColor: lime, foregroundColor: ink, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                      onPressed: saving ? null : (last ? save : next),
                      child: saving
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: ink))
                          : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Text(last ? tr('Voir mon plan') : tr('Continuer'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                              const SizedBox(width: 8),
                              Icon(last ? Icons.rocket_launch_rounded : Icons.arrow_forward_rounded),
                            ]),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

String _hours(double h) => h == h.roundToDouble() ? '${h.toInt()} h' : '${h.floor()} h 30';

/// Puce à cocher arrondie (citron une fois choisie).
class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.text, required this.selected, required this.onTap, this.center = false});
  final String text;
  final bool selected;
  final VoidCallback onTap;
  final bool center;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(horizontal: center ? 6 : 14, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? lime : (dark ? const Color(0xFF151515) : Colors.white),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: selected ? lime : cs.outlineVariant.withValues(alpha: dark ? 0.3 : 0.6)),
        ),
        child: center
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(text, maxLines: 1, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: selected ? ink : cs.onSurface)),
              )
            : Text(text, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: selected ? ink : cs.onSurface)),
      ),
    );
  }
}

/// Dernier écran : calories qui défilent dans un anneau, macros, score d'hygiène de vie et conseils.
class _Summary extends StatelessWidget {
  const _Summary({required this.p, required this.l});
  final Profile p;
  final Lifestyle l;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final t = Theme.of(context).textTheme;
    final targets = computeTargets(p);
    final score = lifestyleScore(l);
    final insights = lifestyleInsights(l, p);
    final card = dark ? const Color(0xFF151515) : Colors.white;
    Widget macro(String label, int g, Color c, double share) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: share),
              duration: const Duration(milliseconds: 1100),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: v, minHeight: 8, color: c, backgroundColor: c.withValues(alpha: 0.2)),
              ),
            ),
            const SizedBox(height: 4),
            Text('$g g', style: const TextStyle(fontFamily: 'Anton', fontSize: 20)),
          ]),
        );
    final totalG = (targets.proteinG + targets.carbsG + targets.fatG).clamp(1, 100000);
    return ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), children: [
      Text(tr('Ton plan est prêt').toUpperCase(), style: TextStyle(letterSpacing: 1.6, fontWeight: FontWeight.w800, fontSize: 12, color: cs.onSurface.withValues(alpha: 0.55))),
      const SizedBox(height: 6),
      Text(tr('Voici ton point de départ'), style: t.headlineMedium),
      const SizedBox(height: 20),
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(26)),
        child: Row(children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 1400),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => SizedBox(
              width: 132,
              height: 132,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox.expand(child: CircularProgressIndicator(value: v, strokeWidth: 12, color: lime, backgroundColor: Colors.white12, strokeCap: StrokeCap.round)),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('${(targets.kcal * v).round()}', style: const TextStyle(fontFamily: 'Anton', fontSize: 34, color: Colors.white, height: 1)),
                  Text(tr('kcal / jour'), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ]),
              ]),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _stat(Icons.water_drop, tr('${(targets.waterMl / 1000).toStringAsFixed(1)} L d\'eau'), waterColor),
              _stat(Icons.directions_walk, tr('${targets.steps} pas'), mint),
              _stat(Icons.bedtime, tr('Dormir ${_hours(p.sleepHours)}'), sleepColor),
              _stat(Icons.fitness_center, tr('${p.trainingDaysPerWeek} séances / sem.'), lime),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(22)),
        child: Row(children: [
          macro(tr('Protéines'), targets.proteinG, proteinColor, targets.proteinG / totalG),
          const SizedBox(width: 14),
          macro(tr('Glucides'), targets.carbsG, carbsColor, targets.carbsG / totalG),
          const SizedBox(width: 14),
          macro(tr('Lipides'), targets.fatG, fatColor, targets.fatG / totalG),
        ]),
      ),
      const SizedBox(height: 14),
      CalorieLevelsCard(profile: p, background: card),
      const SizedBox(height: 14),
      Container(
        key: const Key('lifestyle-score'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(22)),
        child: Row(children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: score / 100),
            duration: const Duration(milliseconds: 1200),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => SizedBox(
              width: 64,
              height: 64,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: v,
                    strokeWidth: 7,
                    strokeCap: StrokeCap.round,
                    color: score >= 70 ? mint : (score >= 45 ? saffron : const Color(0xFFE5484D)),
                    backgroundColor: cs.onSurface.withValues(alpha: 0.08),
                  ),
                ),
                Text('${(v * 100).round()}', style: const TextStyle(fontFamily: 'Anton', fontSize: 22)),
              ]),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Ton hygiène de vie'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text(
                score >= 70 ? tr('Belle base : on construit dessus.') : (score >= 45 ? tr('Quelques réglages et tu vas sentir la différence.') : tr('On commence par l\'essentiel : sommeil, eau, énergie.')),
                style: t.bodySmall,
              ),
            ]),
          ),
        ]),
      ),
      if (insights.isNotEmpty) ...[
        const SizedBox(height: 18),
        Text(tr('Tes premiers conseils'), style: t.titleMedium),
        const SizedBox(height: 8),
        for (final (i, ins) in insights.take(5).indexed)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Duration(milliseconds: 450 + 120 * i),
            curve: Curves.easeOutCubic,
            builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: child)),
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: ins.kind == InsightKind.medecin ? saffron.withValues(alpha: 0.14) : card,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ins.emoji, style: const TextStyle(fontSize: 24)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(ins.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(ins.text, style: t.bodySmall?.copyWith(fontSize: 13)),
                  ]),
                ),
              ]),
            ),
          ),
      ],
      const SizedBox(height: 6),
      Text(tr('Horaires, matériel, repas : tu compléteras ton profil plus tard, en 2 minutes.'), style: t.bodySmall),
    ]);
  }

  Widget _stat(IconData icon, String text, Color color) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5))),
        ]),
      );
}
