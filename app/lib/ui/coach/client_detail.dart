// Fiche client côté coach : profil, suivi, nutrition, entraînement, messages.
import 'package:material_ui/material_ui.dart';

import '../../core/alternatives.dart';
import '../../core/daily.dart';
import '../../core/models.dart';
import '../../core/nutrition.dart';
import '../../core/planner.dart';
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
              }, success: 'Photo du client mise à jour'),
              child: Tooltip(message: 'Photo du client', child: UserAvatar(name: widget.name, url: avatar, size: 38)),
            ),
            const SizedBox(width: 12),
            Flexible(child: Text(widget.name, overflow: TextOverflow.ellipsis)),
          ]),
          actions: [
            // Le client a oublié son mot de passe : code à usage unique envoyé par WhatsApp.
            IconButton(
              tooltip: 'Mot de passe oublié : envoyer un code',
              icon: const Icon(Icons.lock_reset),
              onPressed: () => sendResetCode(context, uid: widget.clientId, name: widget.name),
            ),
            IconButton(icon: const Icon(Icons.refresh), onPressed: client.load),
          ],
          bottom: const TabBar(isScrollable: true, tabs: [
            Tab(text: 'Profil'),
            Tab(text: 'Journal'),
            Tab(text: 'Progrès'),
            Tab(text: 'Nutrition'),
            Tab(text: 'Entraînement'),
            Tab(text: 'Messages'),
          ]),
        ),
        body: ListenableBuilder(
          listenable: client,
          builder: (context, _) {
            if (client.loading && client.profile == null) return const Center(child: CircularProgressIndicator());
            if (client.profile == null) {
              return TabBarView(children: [
                for (var i = 0; i < 5; i++) const Center(child: Text('Le client n\'a pas encore rempli son formulaire d\'accueil.')),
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
          label: const Text('Modifier le profil'),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => OnboardingScreen(client: client, editing: true))),
        ),
      ),
      const SectionTitle('Identité et objectif'),
      Card(child: Column(children: [
        row('Sexe, âge', '${p.sex.name}, ${p.age} ans'),
        row('Taille, poids de départ', '${p.heightCm} cm, ${p.weightKg} kg (IMC ${bmi(p).toStringAsFixed(1)})'),
        row('Objectif', p.goal.label + (p.secondaryGoal != null ? ' + ${p.secondaryGoal!.label}' : '')),
        if (p.targetWeightKg != null) row('Poids cible', '${p.targetWeightKg} kg${p.targetDate != null ? ' pour le ${p.targetDate}' : ''}'),
        row('Ville', p.city),
        if (weekPlanSummary(p) case final w?) row('Planning', w),
      ])),
      const SectionTitle('Santé'),
      Card(child: Column(children: [
        row('Maladies', p.conditions.isEmpty ? 'Aucune' : p.conditions.map((c) => c.label).join(', ')),
        row('Allergies', p.allergies.isEmpty ? 'Aucune' : p.allergies.map((c) => c.label).join(', ')),
        if (p.otherConditions.isNotEmpty) row('Autres', p.otherConditions),
        if (p.injuries.isNotEmpty) row('Blessures', p.injuries),
        if (p.medications.isNotEmpty) row('Médicaments', p.medications),
        if (p.refusedFoods.isNotEmpty) row('Aliments refusés', p.refusedFoods.join(', ')),
      ])),
      const SectionTitle('Quotidien et sport'),
      Card(child: Column(children: [
        row('Activité', p.activity.label),
        row('Travail', '${p.workStart}–${p.workEnd}, bureau : ${p.officeDays.map((d) => weekdaysFr[d - 1].substring(0, 3)).join(', ')}'),
        row('Sommeil', 'réveil ${p.wakeTime}, ${p.sleepHours} h → coucher ${bedtime(p.wakeTime, p.sleepHours)}'),
        row('Ramadan', p.fastsRamadan ? (p.ramadanActive ? 'Jeûne, en cours' : 'Jeûne') : 'Ne jeûne pas'),
        row('Niveau', '${p.level.label}, ${p.trainingDaysPerWeek} séances/sem., ${p.place.label}'),
        row('Matériel', p.equipment.map((e) => e.label).join(', ')),
        row('Repas', p.mealStructure?.label ?? 'Choix automatique'),
      ])),
      const SectionTitle('Objectifs actuels'),
      Card(child: Column(children: [
        row('Calories', '${t.kcal} kcal (dépense ~${t.tdee})'),
        row('Macros', 'P ${t.proteinG} g · G ${t.carbsG} g · L ${t.fatG} g'),
        row('Eau, sel, pas', '${t.waterMl} ml · ${t.saltG} g · ${t.steps}'),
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
            DataCell(Text(log['sleepHours'] != null ? '${log['sleepHours']} h' : '–')),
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
        InfoChip(Icons.verified, 'Régularité 7 j : $score/100'),
        InfoChip(Icons.local_fire_department, '${client.currentStreak} j d\'affilée'),
        InfoChip(Icons.fitness_center, '${client.sessions.length} séances au total'),
      ]),
      CoachChallenges(client: client, clientName: 'ce client'),
      const SizedBox(height: 12),
      if (feelings.isNotEmpty) ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [
                IconBadge(Icons.healing, color: accent, size: 34),
                SizedBox(width: 10),
                Text('État de forme signalé', style: TextStyle(fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 10),
              for (final (d, w) in feelings)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 92, child: Text(frDate(d), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                    Expanded(
                      child: Text(
                        w.feelsFine ? '😀 En forme' : '${w.urgent ? '🚨 ' : ''}${w.summary}${w.note.isEmpty ? '' : ' · « ${w.note} »'}',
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
              const Row(children: [
                IconBadge(Icons.qr_code_scanner, color: accent, size: 34),
                SizedBox(width: 10),
                Expanded(child: Text('Produits scannés (14 j)', style: TextStyle(fontWeight: FontWeight.w800))),
              ]),
              const SizedBox(height: 6),
              for (final f in scanned)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: ScanBadge(scan: f['data']['scan'] as Map),
                  title: Text(f['data']['name'] as String),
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
                  title: Text('Panier du ${frDate(DateTime.parse(b['date'] as String))} : ${(b['data']['summary'] as Map?)?['averageScore'] ?? '–'}/100'),
                  subtitle: Text('${(b['data']['summary'] as Map?)?['analysed'] ?? 0} produits · ${(((b['data']['summary'] as Map?)?['avoid'] as List?) ?? []).length} à éviter'
                      '${(((b['data']['summary'] as Map?)?['notHalal'] as List?) ?? []).isNotEmpty ? ' · non halal présent' : ''}'),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
      ],
      Card(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(columnSpacing: 18, columns: const [
            DataColumn(label: Text('Jour')),
            DataColumn(label: Text('Mode')),
            DataColumn(label: Text('kcal')),
            DataColumn(label: Text('Prot. g')),
            DataColumn(label: Text('Sel g')),
            DataColumn(label: Text('Eau')),
            DataColumn(label: Text('Pas')),
            DataColumn(label: Text('Sommeil')),
            DataColumn(label: Text('Dépense')),
            DataColumn(label: Text('Séance')),
          ], rows: rows),
        ),
      ),
      if (watchDays.isNotEmpty) ...[
        const SectionTitle('Montre : cœur et séances'),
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
      await c.api.savePlan(c.uid, 'targets', {'overrides': o.toJson(), 'rules': {'fastingLight': fastingLight}});
      await c.api.savePlan(c.uid, 'nutrition', {'pinned': {for (final e in pinned.entries) e.key.name: e.value}, 'notes': notes.text});
      await c.load();
    }, success: 'Plan nutrition enregistré');
    if (mounted) setState(() => saving = false);
  }

  Widget _override(String label, num? value, num computed, void Function(num?) set, {String suffix = ''}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: TextFormField(
          key: ValueKey('$label$rev'),
          initialValue: value?.toString() ?? '',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: label, hintText: 'Auto : $computed', suffixText: suffix, helperText: value == null ? 'Calcul automatique ($computed)' : null),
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
    final preview = buildDayPlan(profile: p, targets: now, day: c.dayContext(DateTime.now()), dishes: c.allDishes, forcedStructure: o.mealStructure, pinned: pinned);
    final compatibleCount = c.allDishes.where((d) => isCompatible(d, p)).length;

    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.tonalIcon(onPressed: applyTemplate, icon: const Icon(Icons.library_books), label: const Text('Appliquer un modèle')),
        OutlinedButton.icon(onPressed: saveAsTemplate, icon: const Icon(Icons.bookmark_add_outlined), label: const Text('Enregistrer comme modèle')),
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
            title: Text('Ajustement suggéré : ${adj.deltaKcal > 0 ? '+' : ''}${adj.deltaKcal} kcal'),
            subtitle: Text(adj.reason),
            trailing: FilledButton(onPressed: () => setState(() => o.kcal = now.kcal + adj.deltaKcal), child: const Text('Appliquer')),
          ),
        ),
      const SectionTitle('Objectifs (laisser vide = calcul automatique)'),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            _override('Calories', o.kcal, auto.kcal, (v) => o.kcal = v?.round(), suffix: 'kcal'),
            _override('Protéines', o.proteinG, auto.proteinG, (v) => o.proteinG = v?.round(), suffix: 'g'),
            _override('Lipides', o.fatG, auto.fatG, (v) => o.fatG = v?.round(), suffix: 'g'),
            _override('Glucides', o.carbsG, auto.carbsG, (v) => o.carbsG = v?.round(), suffix: 'g'),
            _override('Eau', o.waterMl, auto.waterMl, (v) => o.waterMl = v?.round(), suffix: 'ml'),
            _override('Sel max.', o.saltG, auto.saltG, (v) => o.saltG = v?.toDouble(), suffix: 'g'),
            _override('Pas', o.steps, auto.steps, (v) => o.steps = v?.round()),
            DropdownButtonFormField<MealStructure?>(
              key: ValueKey('structure$rev'),
              isExpanded: true,
              initialValue: o.mealStructure,
              decoration: const InputDecoration(labelText: 'Structure des repas'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Automatique (selon le jour)')),
                for (final s in MealStructure.values) DropdownMenuItem(value: s, child: Text(s.label)),
              ],
              onChanged: (v) => setState(() => o.mealStructure = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Règle : jour de jeûne = séance allégée'),
              subtitle: const Text('Une série de moins, pas de charges très lourdes'),
              value: fastingLight,
              onChanged: (v) => setState(() => fastingLight = v),
            ),
          ]),
        ),
      ),
      SectionTitle('Plats imposés par créneau ($compatibleCount plats compatibles)'),
      Card(
        child: Column(children: [
          for (final slot in Slot.values)
            ListTile(
              title: Text(slot.label),
              subtitle: Text((pinned[slot] ?? []).isEmpty
                  ? 'Rotation automatique'
                  : pinned[slot]!.map((id) => c.allDishes.where((d) => d.id == id).firstOrNull?.name ?? id).join(' · ')),
              trailing: const Icon(Icons.edit),
              onTap: () => _pickDishes(slot),
            ),
        ]),
      ),
      const SectionTitle('Note pour le client'),
      TextField(controller: notes, maxLines: 3, decoration: const InputDecoration(hintText: 'ex. Évite la friture, privilégie le poisson 2 fois par semaine')),
      SectionTitle('Aperçu du jour (${preview.structure.label})'),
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
      FilledButton.icon(onPressed: saving ? null : save, icon: const Icon(Icons.save), label: const Text('Enregistrer pour le client')),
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
          title: Text('Plats pour : ${slot.label}'),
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
                    subtitle: issues.isEmpty ? Text('${d.macros.kcal.round()} kcal (portion de base)') : Text('⚠️ ${issues.join(', ')}', style: const TextStyle(color: Colors.red)),
                  );
                }(),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => set(selected.clear), child: const Text('Tout retirer')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
          ],
        ),
      ),
    );
    if (ok == true) {
      final blocked = selected.where((id) => dishes.any((d) => d.id == id && !isCompatible(d, p))).length;
      setState(() => pinned[slot] = selected.toList());
      if (blocked > 0 && mounted) toast(context, '$blocked plat(s) incompatible(s) avec la santé du client ne seront pas proposés.');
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
          title: Text('Passer en « ${s.label} » ?'),
          content: Text('Un nouveau programme ${s.label} va remplacer celui affiché ici. '
              '${widget.name} garde son programme actuel jusqu\'à ce que tu cliques sur « Envoyer au client ».'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Regénérer')),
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
    }, success: assigned ? 'Système enregistré : vérifie le programme puis envoie-le au client' : 'Système enregistré : le client suit maintenant ce programme');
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
            Expanded(child: Text('Système d\'entraînement', style: Theme.of(context).textTheme.titleMedium)),
            if (savingSplit) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in TrainingSplit.values)
              ChoiceChip(
                key: ValueKey('split_${s.name}'),
                label: Text(s == TrainingSplit.auto && clientChoice != TrainingSplit.auto ? 'Choix du client' : s.label),
                selected: s == split,
                onSelected: savingSplit ? null : (_) => chooseSplit(s),
              ),
          ]),
          const SizedBox(height: 8),
          if (split == TrainingSplit.auto && clientChoice != TrainingSplit.auto)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('${widget.name} a choisi « ${clientChoice.label} » dans son profil. Choisis un autre système pour l\'imposer.',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          Text(active.description, style: const TextStyle(fontSize: 13)),
          Text('Conseillé : ${active.timeLabel}', style: const TextStyle(fontSize: 13)),
          if (active.cycle > days)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('${widget.name} prévoit $days séance${days > 1 ? 's' : ''} par semaine : le cycle de ${active.cycle} séances s\'étale sur plus d\'une semaine.',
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
    }, success: 'Programme envoyé au client');
  }

  Future<void> addExercise(Workout w) async {
    final ex = await showDialog<Exercise>(
      context: context,
      builder: (ctx) => SimpleDialog(title: const Text('Ajouter un exercice'), children: [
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
        if (!assigned) const Chip(label: Text('Programme proposé automatiquement, pas encore envoyé')),
        if (pendingSend) Chip(label: Text('Nouveau programme ${effectiveSplit(split, widget.client.profile!).short} pas encore envoyé'), backgroundColor: Colors.orange.shade100),
        OutlinedButton.icon(
          icon: const Icon(Icons.auto_fix_high),
          label: const Text('Regénérer depuis le profil'),
          onPressed: () => setState(() => program = generateProgram(widget.client.profile!, split: effectiveSplit(split, widget.client.profile!))),
        ),
        FilledButton.icon(onPressed: save, icon: const Icon(Icons.send), label: const Text('Envoyer au client')),
        FilledButton.tonalIcon(onPressed: applyTemplate, icon: const Icon(Icons.library_books), label: const Text('Appliquer un modèle')),
        OutlinedButton.icon(onPressed: () => saveProgramAsTemplate(context, program), icon: const Icon(Icons.bookmark_add_outlined), label: const Text('Enregistrer comme modèle')),
      ]),
      const SizedBox(height: 8),
      TextFormField(
        key: ValueKey(program.name),
        initialValue: program.name,
        decoration: const InputDecoration(labelText: 'Nom du programme'),
        onChanged: (v) => program.name = v,
      ),
      const SizedBox(height: 8),
      TextFormField(
        key: ValueKey('notes${program.notes.hashCode}${program.name}'),
        initialValue: program.notes,
        maxLines: 3,
        decoration: const InputDecoration(labelText: 'Consignes'),
        onChanged: (v) => program.notes = v,
      ),
      for (final w in program.workouts)
        Card(
          margin: const EdgeInsets.only(top: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(w.name, style: Theme.of(context).textTheme.titleMedium)),
                IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Supprimer la séance', onPressed: () => setState(() => program.workouts.remove(w))),
              ]),
              for (final e in w.exercises)
                Row(children: [
                  Expanded(flex: 3, child: Text(e.exercise.name)),
                  SizedBox(
                    width: 50,
                    child: TextFormField(key: ValueKey('${w.name}${e.exerciseId}s${program.hashCode}'), initialValue: '${e.sets}', decoration: const InputDecoration(labelText: 'Séries'), onChanged: (v) => e.sets = int.tryParse(v) ?? e.sets),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 80,
                    child: TextFormField(key: ValueKey('${w.name}${e.exerciseId}r${program.hashCode}'), initialValue: e.reps, decoration: const InputDecoration(labelText: 'Reps'), onChanged: (v) => e.reps = v),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 60,
                    child: TextFormField(key: ValueKey('${w.name}${e.exerciseId}p${program.hashCode}'), initialValue: '${e.restSec}', decoration: const InputDecoration(labelText: 'Repos s'), onChanged: (v) => e.restSec = int.tryParse(v) ?? e.restSec),
                  ),
                  IconButton(
                    icon: Icon(e.videoUrl.isEmpty ? Icons.smart_display_outlined : Icons.smart_display, size: 20, color: e.videoUrl.isEmpty ? null : Colors.red),
                    tooltip: e.videoUrl.isEmpty ? 'Choisir une vidéo (recherche YouTube par défaut)' : 'Vidéo choisie : modifier',
                    onPressed: () async {
                      final url = await pickExerciseVideo(context, e);
                      if (url != null) setState(() => e.videoUrl = url);
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.swap_horiz, size: 20),
                    tooltip: 'Remplacer par un exercice équivalent',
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
              TextButton.icon(onPressed: () => addExercise(w), icon: const Icon(Icons.add), label: const Text('Exercice')),
            ]),
          ),
        ),
      TextButton.icon(
        onPressed: () => setState(() => program.workouts.add(Workout('Séance ${program.workouts.length + 1}', []))),
        icon: const Icon(Icons.add),
        label: const Text('Ajouter une séance'),
      ),
      if (widget.client.swaps.isNotEmpty) ...[
        const SectionTitle('Exercices remplacés par le client'),
        Card(
          child: Column(children: [
            for (final e in widget.client.swaps.entries)
              ListTile(
                dense: true,
                leading: const Icon(Icons.swap_horiz),
                title: Text(swapLabel(e.key, e.value)),
                subtitle: const Text('Appareil absent dans sa salle : remplacé à chaque séance.'),
              ),
          ]),
        ),
      ],
      const SectionTitle('Charges et records du client'),
      StrengthOverview(sessions: widget.client.sessions, emptyText: 'Aucune charge notée pour l\'instant. Elles apparaîtront dès sa première séance.'),
      if (sessions.isNotEmpty) ...[
        const SectionTitle('Dernières séances du client'),
        for (final s in sessions)
          Card(
            child: ListTile(
              dense: true,
              title: Text('${frDate(DateTime.parse(s['date'] as String))} · ${s['data']['workout']}'),
              subtitle: Text([
                '${s['data']['durationMin']} min · ${(s['data']['sets'] as List).length} séries validées',
                if (s['data']['records'] is num) '🏆 ${s['data']['records']} record${(s['data']['records'] as num) > 1 ? 's' : ''}',
                for (final (from, to) in sessionSwaps(s['data'] as Map<String, dynamic>?)) 'remplacé : ${swapLabel(from, to)}',
              ].join(' · ')),
            ),
          ),
      ],
    ]);
  }
}
