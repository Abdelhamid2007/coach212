// Fiche client côté coach : profil, suivi, nutrition, entraînement, messages.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/alternatives.dart';
import '../../core/daily.dart';
import '../../core/models.dart';
import '../../core/nutrition.dart';
import '../../core/planner.dart';
import '../../core/recovery.dart';
import '../../core/ramadan.dart';
import '../../core/templates.dart';
import '../../core/training.dart';
import '../../services/session.dart';
import '../client/progress_tab.dart';
import '../client/scan.dart';
import '../ai_coach_card.dart';
import '../challenges.dart';
import '../common.dart';
import '../exercise_swap.dart';
import '../exercise_video.dart';
import '../messages_screen.dart';
import '../strength_widgets.dart';
import '../onboarding.dart';
import '../password_recovery.dart' show sendResetCode;
import '../settings_screen.dart' show pickFacePhoto;
import '../watch_widgets.dart';
import 'templates_screen.dart';

class ClientDetail extends StatefulWidget {
  const ClientDetail({super.key, required this.clientId, required this.name, this.avatarUrl, this.initialTab = 0});
  final String clientId;
  final String name;
  final String? avatarUrl;
  /// 0 Profil, 1 Journal, 2 Progrès, 3 Nutrition, 4 Entraînement, 5 Messages.
  final int initialTab;
  @override
  State<ClientDetail> createState() => _ClientDetailState();
}

class _ClientDetailState extends State<ClientDetail> {
  late final ClientData client;
  late String? avatar = widget.avatarUrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    client = ClientData(AppScope.of(context).api, widget.clientId)..load();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 6,
      initialIndex: widget.initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: Row(children: [
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => guard(context, () async {
                final bytes = await pickFacePhoto(context);
                if (bytes == null || !context.mounted) return;
                final url = await AppScope.of(context).api.uploadAvatar(widget.clientId, bytes, 'visage.jpg');
                setState(() => avatar = url);
              }, success: tr('Photo du client mise à jour')),
              child: Tooltip(message: tr('Photo du client'), child: UserAvatar(name: widget.name, url: avatar, size: 38)),
            ),
            const SizedBox(width: 12),
            Flexible(child: Text(widget.name, overflow: TextOverflow.ellipsis)),
          ]),
          actions: [
            // Le client a oublié son mot de passe : code à usage unique envoyé par WhatsApp.
            IconButton(
              tooltip: tr('Mot de passe oublié : envoyer un code'),
              icon: const Icon(Icons.lock_reset),
              onPressed: () => sendResetCode(context, uid: widget.clientId, name: widget.name),
            ),
            IconButton(icon: const Icon(Icons.refresh), onPressed: client.load),
          ],
          bottom: TabBar(isScrollable: true, tabs: [
            Tab(text: tr('Profil')),
            Tab(text: tr('Journal')),
            Tab(text: tr('Progrès')),
            Tab(text: tr('Nutrition')),
            Tab(text: tr('Entraînement')),
            Tab(text: tr('Messages')),
          ]),
        ),
        body: ListenableBuilder(
          listenable: client,
          builder: (context, _) {
            if (client.loading && client.profile == null) return const Center(child: CircularProgressIndicator());
            if (client.profile == null) {
              return TabBarView(children: [
                for (var i = 0; i < 5; i++) Center(child: Text(tr('Le client n\'a pas encore rempli son formulaire d\'accueil.'))),
                MessagesScreen(otherId: widget.clientId, otherName: widget.name, embedded: true),
              ]);
            }
            return TabBarView(children: [
              _ProfileTab(client: client),
              _JournalTab(client: client),
              ProgressTab(client: client, coachView: true, clientName: widget.name),
              _NutritionTab(client: client, name: widget.name),
              _TrainingEditor(client: client, name: widget.name),
              MessagesScreen(otherId: widget.clientId, otherName: widget.name, embedded: true),
            ]);
          },
        ),
      ),
    );
  }
}

// ---------------- Profil ----------------
class _ProfileTab extends StatelessWidget {
  const _ProfileTab({required this.client});
  final ClientData client;

  @override
  Widget build(BuildContext context) {
    final p = client.profile!;
    final t = computeTargets(p, overrides: client.overrides);
    Widget row(String k, String v) => ListTile(dense: true, title: Text(k), trailing: ConstrainedBox(constraints: BoxConstraints(maxWidth: (MediaQuery.sizeOf(context).width * 0.5).clamp(120, 360)), child: Text(v, textAlign: TextAlign.right)));
    return ListView(padding: const EdgeInsets.all(16), children: [
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton.tonalIcon(
          icon: const Icon(Icons.edit),
          label: Text(tr('Modifier le profil')),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => OnboardingScreen(client: client, editing: true))),
        ),
      ),
      SectionTitle(tr('Identité et objectif')),
      Card(child: Column(children: [
        row('Sexe, âge', '${p.sex.name}, ${p.age} ans'),
        row('Taille, poids de départ', '${p.heightCm} cm, ${p.weightKg} kg (IMC ${bmi(p).toStringAsFixed(1)})'),
        row('Objectif', p.goal.label + (p.secondaryGoal != null ? ' + ${p.secondaryGoal!.label}' : '')),
        if (p.targetWeightKg != null) row('Poids cible', '${p.targetWeightKg} kg${p.targetDate != null ? ' pour le ${p.targetDate}' : ''}'),
        row('Ville', p.city),
        if (weekPlanSummary(p) case final w?) row(tr('Planning'), w),
      ])),
      SectionTitle(tr('Santé')),
      Card(child: Column(children: [
        row(tr('Maladies'), p.conditions.isEmpty ? tr('Aucune') : p.conditions.map((c) => c.label).join(', ')),
        row(tr('Allergies'), p.allergies.isEmpty ? tr('Aucune') : p.allergies.map((c) => c.label).join(', ')),
        if (p.otherConditions.isNotEmpty) row(tr('Autres'), p.otherConditions),
        if (p.injuries.isNotEmpty) row(tr('Blessures'), p.injuries),
        if (p.medications.isNotEmpty) row(tr('Médicaments'), p.medications),
        if (p.refusedFoods.isNotEmpty) row(tr('Aliments refusés'), p.refusedFoods.join(', ')),
      ])),
      SectionTitle(tr('Quotidien et sport')),
      Card(child: Column(children: [
        row(tr('Activité'), p.activity.label),
        row(tr('Travail'), tr('${p.workStart}–${p.workEnd}, bureau : ${p.officeDays.map((d) => weekdaysFr[d - 1].substring(0, 3)).join(', ')}')),
        row(tr('Sommeil'), tr('réveil ${p.wakeTime}, ${p.sleepHours} h → coucher ${bedtime(p.wakeTime, p.sleepHours)}')),
        row(tr('Ramadan'), p.fastsRamadan ? (p.ramadanActive ? tr('Jeûne, en cours · séance ${RamadanTraining.parse(p.ramadanTraining).label.toLowerCase()}') : tr('Jeûne')) : tr('Ne jeûne pas')),
        row(tr('Niveau'), tr('${p.level.label}, ${p.trainingDaysPerWeek} séances/sem., ${p.place.label}')),
        row(tr('Matériel'), p.equipment.map((e) => e.label).join(', ')),
        row(tr('Cardio'), CardioChoice.parse(p.cardio).label),
        row(tr('Repas'), p.mealStructure?.label ?? tr('Choix automatique')),
      ])),
      SectionTitle(tr('Objectifs actuels')),
      Card(child: Column(children: [
        row(tr('Calories'), tr('${t.kcal} kcal (dépense ~${t.tdee})')),
        row(tr('Macros'), tr('P ${t.proteinG} g · G ${t.carbsG} g · L ${t.fatG} g')),
        row(tr('Eau, sel, pas'), tr('${t.waterMl} ml · ${t.saltG} g · ${t.steps}')),
      ])),
    ]);
  }
}

// ---------------- Journal (14 derniers jours) ----------------
class _JournalTab extends StatelessWidget {
  const _JournalTab({required this.client});
  final ClientData client;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final days = [for (var i = 0; i < 14; i++) today.subtract(Duration(days: i))];
    final rows = [
      for (final d in days)
        () {
          final key = isoDate(d);
          final log = client.dayLog(key);
          final ctx = client.dayContext(d);
          final t = client.targets(d);
          final eaten = client.eatenOn(key);
          return DataRow(cells: [
            DataCell(Text(frDate(d))),
            DataCell(Text(ctx.mode.label + (ctx.training ? ' · ${ctx.place.label}' : ''))),
            DataCell(Text('${eaten.kcal.round()} / ${t.kcal}')),
            DataCell(Text('${eaten.protein.round()} / ${t.proteinG}')),
            DataCell(Text('${eaten.saltG.toStringAsFixed(1)} / ${t.saltG}', style: TextStyle(color: eaten.saltG > t.saltG ? Colors.red : null))),
            DataCell(Text('${(((log['waterMl'] as num?) ?? 0) / 1000).toStringAsFixed(1)} / ${(t.waterMl / 1000).toStringAsFixed(1)} L')),
            DataCell(Text('${log['steps'] ?? '–'} / ${t.steps}')),
            DataCell(Text(log['sleepHours'] == null
                ? '–'
                : '${log['sleepHours']} h${switch (SleepNight.fromLog(log)?.effectiveQuality) { final q? => ' ${sleepQualityEmoji(q)}', null => '' }}')),
            DataCell(Text(log['totalKcal'] != null ? '${log['totalKcal']}' : (log['activeKcal'] != null ? '${log['activeKcal']} actif' : '–'))),
            DataCell(ctx.training ? Icon(log['workoutDone'] == true ? Icons.check_circle : Icons.cancel, color: log['workoutDone'] == true ? Colors.green : Colors.red, size: 18) : const Text('repos')),
          ]);
        }(),
    ];
    final last7 = days.take(7);
    int count(bool Function(String) f) => last7.where((d) => f(isoDate(d))).length;
    final score = adherenceScore(
      daysLogged: count((k) => client.foodsOn(k).isNotEmpty),
      sessionsDone: count((k) => client.dayLog(k)['workoutDone'] == true),
      sessionsPlanned: last7.where((d) => client.dayContext(d).training).length,
      waterDaysOk: last7.where((d) => ((client.dayLog(isoDate(d))['waterMl'] as num?) ?? 0) >= client.targets(d).waterMl * 0.8).length,
      stepsDaysOk: last7.where((d) => ((client.dayLog(isoDate(d))['steps'] as num?) ?? 0) >= client.targets(d).steps * 0.8).length,
    );
    final watchDays = [for (final d in days) if (WatchActivityCard.hasData(client.dayLog(isoDate(d)))) d];
    final source = days.map((d) => client.dayLog(isoDate(d))['source'] as String?).whereType<String>().firstOrNull;
    final since = isoDate(today.subtract(const Duration(days: 13)));
    // Produits scannés : d'abord ceux à éviter, puis à modérer (les autres ne demandent rien au coach).
    final scanned = [
      for (final f in client.foodEntries)
        if (f['data']['scan'] is Map && (f['date'] as String).compareTo(since) >= 0 && ((f['data']['scan'] as Map)['alert'] != null)) f,
    ]..sort((a, b) {
        final r = ((a['data']['scan'] as Map)['alert'] == 'rouge' ? 0 : 1).compareTo((b['data']['scan'] as Map)['alert'] == 'rouge' ? 0 : 1);
        return r != 0 ? r : (b['date'] as String).compareTo(a['date'] as String);
      });
    final baskets = [for (final b in client.baskets) if ((b['date'] as String).compareTo(since) >= 0) b]..sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    final feelings = [
      for (final d in days)
        if (client.wellbeing(d) case final w?) (d, w),
    ];
    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 8, children: [
        if (source != null) InfoChip(source == 'telephone' ? Icons.smartphone : Icons.watch, sourceById(source).label),
        InfoChip(Icons.verified, tr('Régularité 7 j : $score/100')),
        InfoChip(Icons.local_fire_department, tr('${client.currentStreak} j d\'affilée')),
        InfoChip(Icons.fitness_center, tr('${client.sessions.length} séances au total')),
      ]),
      CoachChallenges(client: client, clientName: tr('ce client')),
      const SizedBox(height: 12),
      if (feelings.isNotEmpty) ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                IconBadge(Icons.healing, color: accent, size: 34),
                SizedBox(width: 10),
                Text(tr('État de forme signalé'), style: TextStyle(fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 10),
              for (final (d, w) in feelings)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 92, child: Text(frDate(d), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                    Expanded(
                      child: Text(
                        w.feelsFine ? tr('😀 En forme') : '${w.urgent ? '🚨 ' : ''}${w.summary}${w.note.isEmpty ? '' : ' · « ${w.note} »'}',
                        style: TextStyle(fontSize: 13, color: w.feelsFine ? stepsColor : (w.urgent ? Colors.redAccent : null)),
                      ),
                    ),
                  ]),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (scanned.isNotEmpty || baskets.isNotEmpty) ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                IconBadge(Icons.qr_code_scanner, color: accent, size: 34),
                SizedBox(width: 10),
                Expanded(child: Text(tr('Produits scannés (14 j)'), style: TextStyle(fontWeight: FontWeight.w800))),
              ]),
              const SizedBox(height: 6),
              for (final f in scanned)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: ScanBadge(scan: f['data']['scan'] as Map),
                  title: Text(tr(f['data']['name'] as String)),
                  subtitle: Text([
                    frDate(DateTime.parse(f['date'] as String)),
                    if (f['data']['grams'] != null) '${(f['data']['grams'] as num).round()} g',
                    ...(((f['data']['scan'] as Map)['reasons'] as List?) ?? []).take(1).cast<String>(),
                  ].join(' · ')),
                ),
              for (final b in baskets)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.shopping_basket),
                  title: Text(tr('Panier du ${frDate(DateTime.parse(b['date'] as String))} : ${(b['data']['summary'] as Map?)?['averageScore'] ?? '–'}/100')),
                  subtitle: Text(tr('${(b['data']['summary'] as Map?)?['analysed'] ?? 0} produits · ${(((b['data']['summary'] as Map?)?['avoid'] as List?) ?? []).length} à éviter'
                      '${(((b['data']['summary'] as Map?)?['notHalal'] as List?) ?? []).isNotEmpty ? ' · non halal présent' : ''}')),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
      ],
      Card(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(columnSpacing: 18, columns: [
            DataColumn(label: Text(tr('Jour'))),
            DataColumn(label: Text(tr('Mode'))),
            DataColumn(label: Text('kcal')),
            DataColumn(label: Text(tr('Prot. g'))),
            DataColumn(label: Text(tr('Sel g'))),
            DataColumn(label: Text(tr('Eau'))),
            DataColumn(label: Text(tr('Pas'))),
            DataColumn(label: Text(tr('Sommeil'))),
            DataColumn(label: Text(tr('Dépense'))),
            DataColumn(label: Text(tr('Séance'))),
          ], rows: rows),
        ),
      ),
      if (watchDays.isNotEmpty) ...[
        SectionTitle(tr('Montre : cœur et séances')),
        for (final d in watchDays) ...[
          Padding(padding: const EdgeInsets.only(left: 4, top: 6), child: Text(frDate(d), style: const TextStyle(fontWeight: FontWeight.w700))),
          WatchActivityCard(log: client.dayLog(isoDate(d))),
        ],
      ],
    ]);
  }
}

// ---------------- Nutrition ----------------
class _NutritionTab extends StatefulWidget {
  const _NutritionTab({required this.client, required this.name});
  final ClientData client;
  final String name;
  @override
  State<_NutritionTab> createState() => _NutritionTabState();
}

class _NutritionTabState extends State<_NutritionTab> {
  late TargetOverrides o = TargetOverrides.fromJson(widget.client.overrides.toJson());
  late Map<Slot, List<String>> pinned = {for (final e in widget.client.pinned.entries) e.key: [...e.value]};
  late final notes = TextEditingController(text: widget.client.nutritionNotes);
  late bool fastingLight = (widget.client.coachRules['fastingLight'] ?? true) == true;
  late bool sleepLight = (widget.client.coachRules['sleepLight'] ?? true) == true;
  bool saving = false;
  /// Change après l'application d'un modèle pour recréer les champs.
  int rev = 0;

  Future<void> applyTemplate() async {
    final t = await pickTemplate<NutritionTemplate>(context, training: false);
    if (t == null || !mounted) return;
    final c = widget.client;
    if (!await applyNutritionToClient(context, uid: c.uid, clientName: widget.name, template: t)) return;
    await c.load();
    if (!mounted) return;
    setState(() {
      o = TargetOverrides.fromJson(c.overrides.toJson());
      pinned = {for (final e in c.pinned.entries) e.key: [...e.value]};
      notes.text = c.nutritionNotes;
      rev++;
    });
  }

  Future<void> saveAsTemplate() => saveNutritionAsTemplate(
        context,
        (id, name) => NutritionTemplate.fromClient(id: id, name: name, profile: widget.client.profile!, overrides: o, pinned: pinned, notes: notes.text),
      );

  Future<void> save() async {
    final c = widget.client;
    setState(() => saving = true);
    await guard(context, () async {
      await c.api.savePlan(c.uid, 'targets', {'overrides': o.toJson(), 'rules': {...widget.client.coachRules, 'fastingLight': fastingLight, 'sleepLight': sleepLight}});
      await c.api.savePlan(c.uid, 'nutrition', {'pinned': {for (final e in pinned.entries) e.key.name: e.value}, 'notes': notes.text});
      await c.load();
    }, success: tr('Plan nutrition enregistré'));
    if (mounted) setState(() => saving = false);
  }

  Widget _override(String label, num? value, num computed, void Function(num?) set, {String suffix = ''}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: TextFormField(
          key: ValueKey('$label$rev'),
          initialValue: value?.toString() ?? '',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: label, hintText: tr('Auto : $computed'), suffixText: suffix, helperText: value == null ? tr('Calcul automatique ($computed)') : null),
          onChanged: (v) => setState(() => set(num.tryParse(v.replaceAll(',', '.')))),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = widget.client;
    final p = c.profile!;
    final auto = computeTargets(p);
    final now = computeTargets(p, overrides: o);
    final adj = adaptiveAdjustment(p.goal, c.weightPoints, now.kcal);
    final preview = buildDayPlan(profile: p, targets: now, day: c.dayContext(DateTime.now()), dishes: c.allDishes, forcedStructure: forcedMealStructure(o, p, legacyAi: c.aiWroteTargets)?.$1, pinned: pinned);
    final compatibleCount = c.allDishes.where((d) => isCompatible(d, p)).length;

    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.tonalIcon(onPressed: applyTemplate, icon: const Icon(Icons.library_books), label: Text(tr('Appliquer un modèle'))),
        OutlinedButton.icon(onPressed: saveAsTemplate, icon: const Icon(Icons.bookmark_add_outlined), label: Text(tr('Enregistrer comme modèle'))),
      ]),
      const SizedBox(height: 8),
      AiCoachCard(
        client: c,
        coachView: true,
        onPlanChanged: () {
          if (mounted) setState(() => (o = TargetOverrides.fromJson(c.overrides.toJson()), rev++));
        },
      ),
      if (adj != null)
        Card(
          color: Colors.amber.withValues(alpha: 0.15),
          child: ListTile(
            leading: const Icon(Icons.auto_graph),
            title: Text(tr('Ajustement suggéré : ${adj.deltaKcal > 0 ? '+' : ''}${adj.deltaKcal} kcal')),
            subtitle: Text(adj.reason),
            trailing: FilledButton(onPressed: () => setState(() => o.kcal = now.kcal + adj.deltaKcal), child: Text(tr('Appliquer'))),
          ),
        ),
      SectionTitle(tr('Objectifs (laisser vide = calcul automatique)')),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            _override(tr('Calories'), o.kcal, auto.kcal, (v) => o.kcal = v?.round(), suffix: 'kcal'),
            _override(tr('Protéines'), o.proteinG, auto.proteinG, (v) => o.proteinG = v?.round(), suffix: 'g'),
            _override(tr('Lipides'), o.fatG, auto.fatG, (v) => o.fatG = v?.round(), suffix: 'g'),
            _override(tr('Glucides'), o.carbsG, auto.carbsG, (v) => o.carbsG = v?.round(), suffix: 'g'),
            _override(tr('Eau'), o.waterMl, auto.waterMl, (v) => o.waterMl = v?.round(), suffix: 'ml'),
            _override(tr('Sel max.'), o.saltG, auto.saltG, (v) => o.saltG = v?.toDouble(), suffix: 'g'),
            _override(tr('Pas'), o.steps, auto.steps, (v) => o.steps = v?.round()),
            DropdownButtonFormField<MealStructure?>(
              key: ValueKey('structure$rev'),
              isExpanded: true,
              initialValue: o.mealStructure,
              decoration: InputDecoration(labelText: tr('Structure des repas')),
              items: [
                DropdownMenuItem(value: null, child: Text(tr('Automatique (selon le jour)'))),
                for (final s in MealStructure.values) DropdownMenuItem(value: s, child: Text(s.label)),
              ],
              onChanged: (v) => setState(() => o
                ..mealStructure = v
                ..mealStructureBy = v == null ? null : 'coach'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Règle : jour de jeûne = séance allégée')),
              subtitle: Text(tr('Une série de moins, pas de charges très lourdes')),
              value: fastingLight,
              onChanged: (v) => setState(() => fastingLight = v),
            ),
            SwitchListTile(
              key: const ValueKey('rule_sleep_light'),
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Règle : mauvaise nuit = séance allégée')),
              subtitle: Text(tr('Charges -10 à -20 % et une série de moins selon la nuit ; le client peut garder sa séance normale')),
              value: sleepLight,
              onChanged: (v) => setState(() => sleepLight = v),
            ),
          ]),
        ),
      ),
      SectionTitle(tr('Plats imposés par créneau ($compatibleCount plats compatibles)')),
      Card(
        child: Column(children: [
          for (final slot in Slot.values)
            ListTile(
              title: Text(slot.label),
              subtitle: Text((pinned[slot] ?? []).isEmpty
                  ? tr('Rotation automatique')
                  : pinned[slot]!.map((id) => c.allDishes.where((d) => d.id == id).firstOrNull?.name ?? id).join(' · ')),
              trailing: const Icon(Icons.edit),
              onTap: () => _pickDishes(slot),
            ),
        ]),
      ),
      SectionTitle(tr('Note pour le client')),
      TextField(controller: notes, maxLines: 3, decoration: InputDecoration(hintText: tr('ex. Évite la friture, privilégie le poisson 2 fois par semaine'))),
      SectionTitle(tr('Aperçu du jour (${preview.structure.label})')),
      for (final m in preview.meals)
        Card(
          child: ListTile(
            leading: DishPhoto(dish: m.dish, size: 44),
            title: Text('${m.slot.label} : ${m.dish.name}'),
            subtitle: Text(m.ingredients.map((i) => '${i.grams.round()} g ${i.food.name}').join(', ')),
            trailing: Text('${m.macros.kcal.round()} kcal'),
          ),
        ),
      for (final n in preview.notes) Text('• $n', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 16),
      FilledButton.icon(onPressed: saving ? null : save, icon: const Icon(Icons.save), label: Text(tr('Enregistrer pour le client'))),
      const SizedBox(height: 24),
    ]);
  }

  Future<void> _pickDishes(Slot slot) async {
    final p = widget.client.profile!;
    final selected = {...?pinned[slot]};
    final dishes = widget.client.allDishes.where((d) => d.slots.contains(slot) || (slot == Slot.shour && d.slots.contains(Slot.petitDej))).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(tr('Plats pour : ${slot.label}')),
          content: SizedBox(
            width: 480,
            child: ListView(shrinkWrap: true, children: [
              for (final d in dishes)
                () {
                  final issues = incompatibilities(d, p);
                  return CheckboxListTile(
                    value: selected.contains(d.id),
                    onChanged: (v) => set(() => v == true ? selected.add(d.id) : selected.remove(d.id)),
                    title: Text(d.name),
                    subtitle: issues.isEmpty ? Text(tr('${d.macros.kcal.round()} kcal (portion de base)')) : Text('⚠️ ${issues.join(', ')}', style: const TextStyle(color: Colors.red)),
                  );
                }(),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => set(selected.clear), child: Text(tr('Tout retirer'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
          ],
        ),
      ),
    );
    if (ok == true) {
      final blocked = selected.where((id) => dishes.any((d) => d.id == id && !isCompatible(d, p))).length;
      setState(() => pinned[slot] = selected.toList());
      if (blocked > 0 && mounted) toast(context, tr('$blocked plat(s) incompatible(s) avec la santé du client ne seront pas proposés.'));
    }
  }
}

// ---------------- Entraînement ----------------
class _TrainingEditor extends StatefulWidget {
  const _TrainingEditor({required this.client, required this.name});
  final ClientData client;
  final String name;
  @override
  State<_TrainingEditor> createState() => _TrainingEditorState();
}

class _TrainingEditorState extends State<_TrainingEditor> {
  late Program program = widget.client.program != null
      ? Program.fromJson(widget.client.program!.toJson())
      : generateProgram(widget.client.profile!, split: widget.client.activeSplit);
  late bool assigned = widget.client.program != null;
  late TrainingSplit split = widget.client.split;
  bool savingSplit = false;
  /// Programme regénéré avec un autre système alors que le client en a déjà un : à envoyer.
  bool pendingSend = false;

  /// Le coach choisit le système d'entraînement du client : enregistré tout de suite (le programme
  /// généré automatiquement du client le suit), et un nouveau programme est proposé à envoyer.
  Future<void> chooseSplit(TrainingSplit s) async {
    if (s == split || savingSplit) return;
    final c = widget.client;
    if (assigned) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('Passer en « ${s.label} » ?')),
          content: Text(tr('Un nouveau programme ${s.label} va remplacer celui affiché ici. '
              '${widget.name} garde son programme actuel jusqu\'à ce que tu cliques sur « Envoyer au client ».')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Regénérer'))),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => savingSplit = true);
    await guard(context, () async {
      await c.api.saveTrainingSplit(c.uid, s);
      c.split = s;
      if (!mounted) return;
      setState(() {
        split = s;
        program = generateProgram(c.profile!, split: effectiveSplit(s, c.profile!));
        pendingSend = assigned;
      });
    }, success: assigned ? tr('Système enregistré : vérifie le programme puis envoie-le au client') : tr('Système enregistré : le client suit maintenant ce programme'));
    if (mounted) setState(() => savingSplit = false);
  }

  Widget splitPicker(BuildContext context) {
    final days = widget.client.profile!.trainingDaysPerWeek;
    final clientChoice = TrainingSplit.parse(widget.client.profile!.trainingSplit);
    final active = effectiveSplit(split, widget.client.profile!);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(tr('Système d\'entraînement'), style: Theme.of(context).textTheme.titleMedium)),
            if (savingSplit) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in TrainingSplit.values)
              ChoiceChip(
                key: ValueKey('split_${s.name}'),
                label: Text(s == TrainingSplit.auto && clientChoice != TrainingSplit.auto ? tr('Choix du client') : s.label),
                selected: s == split,
                onSelected: savingSplit ? null : (_) => chooseSplit(s),
              ),
          ]),
          const SizedBox(height: 8),
          if (split == TrainingSplit.auto && clientChoice != TrainingSplit.auto)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(tr('${widget.name} a choisi « ${clientChoice.label} » dans son profil. Choisis un autre système pour l\'imposer.'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          Text(active.description, style: const TextStyle(fontSize: 13)),
          Text(tr('Conseillé : ${active.timeLabel}'), style: const TextStyle(fontSize: 13)),
          if (active.cycle > days)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(tr('${widget.name} prévoit $days séance${days > 1 ? 's' : ''} par semaine : le cycle de ${active.cycle} séances s\'étale sur plus d\'une semaine.'),
                  style: TextStyle(fontSize: 13, color: Colors.orange.shade800)),
            ),
        ]),
      ),
    );
  }

  Future<void> applyTemplate() async {
    final t = await pickTemplate<ProgramTemplate>(context, training: true);
    if (t == null || !mounted) return;
    final c = widget.client;
    if (!await applyProgramToClient(context, uid: c.uid, clientName: widget.name, template: t)) return;
    await c.load();
    if (!mounted || c.program == null) return;
    setState(() {
      program = Program.fromJson(c.program!.toJson());
      assigned = true;
      pendingSend = false;
    });
  }

  Future<void> save() async {
    final c = widget.client;
    await guard(context, () async {
      await c.api.savePlan(c.uid, 'training', program.toJson());
      await c.load();
      setState(() {
        assigned = true;
        pendingSend = false;
      });
    }, success: tr('Programme envoyé au client'));
  }

  Future<void> addExercise(Workout w) async {
    final ex = await showDialog<Exercise>(
      context: context,
      builder: (ctx) => SimpleDialog(title: Text(tr('Ajouter un exercice')), children: [
        for (final e in exercises) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, e), child: Text('${e.name} (${e.muscle.name})')),
      ]),
    );
    if (ex != null) setState(() => w.exercises.add(ProgramExercise(ex.id, 3, '10-12', 90)));
  }

  @override
  Widget build(BuildContext context) {
    final sessions = widget.client.sessions.reversed.take(10).toList();
    return ListView(padding: const EdgeInsets.all(16), children: [
      splitPicker(context),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (!assigned) Chip(label: Text(tr('Programme proposé automatiquement, pas encore envoyé'))),
        if (pendingSend) Chip(label: Text(tr('Nouveau programme ${effectiveSplit(split, widget.client.profile!).short} pas encore envoyé')), backgroundColor: Colors.orange.shade100),
        OutlinedButton.icon(
          icon: const Icon(Icons.auto_fix_high),
          label: Text(tr('Regénérer depuis le profil')),
          onPressed: () => setState(() => program = generateProgram(widget.client.profile!, split: effectiveSplit(split, widget.client.profile!))),
        ),
        FilledButton.icon(onPressed: save, icon: const Icon(Icons.send), label: Text(tr('Envoyer au client'))),
        FilledButton.tonalIcon(onPressed: applyTemplate, icon: const Icon(Icons.library_books), label: Text(tr('Appliquer un modèle'))),
        OutlinedButton.icon(onPressed: () => saveProgramAsTemplate(context, program), icon: const Icon(Icons.bookmark_add_outlined), label: Text(tr('Enregistrer comme modèle'))),
      ]),
      const SizedBox(height: 8),
      TextFormField(
        key: ValueKey(program.name),
        initialValue: program.name,
        decoration: InputDecoration(labelText: tr('Nom du programme')),
        onChanged: (v) => program.name = v,
      ),
      const SizedBox(height: 8),
      TextFormField(
        key: ValueKey('notes${program.notes.hashCode}${program.name}'),
        initialValue: program.notes,
        maxLines: 3,
        decoration: InputDecoration(labelText: tr('Consignes')),
        onChanged: (v) => program.notes = v,
      ),
      for (final w in program.workouts)
        Card(
          margin: const EdgeInsets.only(top: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(tr(w.name), style: Theme.of(context).textTheme.titleMedium)),
                IconButton(icon: const Icon(Icons.delete_outline), tooltip: tr('Supprimer la séance'), onPressed: () => setState(() => program.workouts.remove(w))),
              ]),
              for (final e in w.exercises)
                Row(children: [
                  Expanded(flex: 3, child: Text(e.exercise.name)),
                  SizedBox(
                    width: 50,
                    child: TextFormField(key: ValueKey('${w.name}${e.exerciseId}s${program.hashCode}'), initialValue: '${e.sets}', decoration: InputDecoration(labelText: tr('Séries')), onChanged: (v) => e.sets = int.tryParse(v) ?? e.sets),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 80,
                    child: TextFormField(key: ValueKey('${w.name}${e.exerciseId}r${program.hashCode}'), initialValue: e.reps, decoration: InputDecoration(labelText: tr('Reps')), onChanged: (v) => e.reps = v),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 60,
                    child: TextFormField(key: ValueKey('${w.name}${e.exerciseId}p${program.hashCode}'), initialValue: '${e.restSec}', decoration: InputDecoration(labelText: tr('Repos s')), onChanged: (v) => e.restSec = int.tryParse(v) ?? e.restSec),
                  ),
                  IconButton(
                    icon: Icon(e.videoUrl.isEmpty ? Icons.smart_display_outlined : Icons.smart_display, size: 20, color: e.videoUrl.isEmpty ? null : Colors.red),
                    tooltip: e.videoUrl.isEmpty ? tr('Choisir une vidéo (recherche YouTube par défaut)') : tr('Vidéo choisie : modifier'),
                    onPressed: () async {
                      final url = await pickExerciseVideo(context, e);
                      if (url != null) setState(() => e.videoUrl = url);
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.swap_horiz, size: 20),
                    tooltip: tr('Remplacer par un exercice équivalent'),
                    onPressed: () async {
                      final p = widget.client.profile;
                      final choice = await pickAlternative(context, e, p == null ? {Equipment.salleComplete} : clientEquipment(p));
                      if (choice == null) return;
                      final i = w.exercises.indexOf(e);
                      // Dans le programme du coach, le nouvel exercice devient l'exercice prévu.
                      if (i >= 0) setState(() => w.exercises[i] = ProgramExercise(choice.exerciseId, e.sets, e.reps, e.restSec, note: e.note));
                    },
                  ),
                  IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => w.exercises.remove(e))),
                ]),
              TextButton.icon(onPressed: () => addExercise(w), icon: const Icon(Icons.add), label: Text(tr('Exercice'))),
            ]),
          ),
        ),
      TextButton.icon(
        onPressed: () => setState(() => program.workouts.add(Workout(tr('Séance ${program.workouts.length + 1}'), []))),
        icon: const Icon(Icons.add),
        label: Text(tr('Ajouter une séance')),
      ),
      if (widget.client.swaps.isNotEmpty) ...[
        SectionTitle(tr('Exercices remplacés par le client')),
        Card(
          child: Column(children: [
            for (final e in widget.client.swaps.entries)
              ListTile(
                dense: true,
                leading: const Icon(Icons.swap_horiz),
                title: Text(swapLabel(e.key, e.value)),
                subtitle: Text(tr('Appareil absent dans sa salle : remplacé à chaque séance.')),
              ),
          ]),
        ),
      ],
      SectionTitle(tr('Charges et records du client')),
      StrengthOverview(sessions: widget.client.sessions, emptyText: tr('Aucune charge notée pour l\'instant. Elles apparaîtront dès sa première séance.')),
      if (sessions.isNotEmpty) ...[
        SectionTitle(tr('Dernières séances du client')),
        for (final s in sessions)
          Card(
            child: ListTile(
              dense: true,
              title: Text('${frDate(DateTime.parse(s['date'] as String))} · ${s['data']['workout']}'),
              subtitle: Text([
                '${s['data']['durationMin']} min · ${(s['data']['sets'] as List).length} séries validées',
                if (s['data']['records'] is num) tr('🏆 ${s['data']['records']} record${(s['data']['records'] as num) > 1 ? 's' : ''}'),
                for (final (from, to) in sessionSwaps(s['data'] as Map<String, dynamic>?)) tr('remplacé : ${swapLabel(from, to)}'),
              ].join(' · ')),
            ),
          ),
      ],
    ]);
  }
}
