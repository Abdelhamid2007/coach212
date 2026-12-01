// Bibliothèque de modèles du coach : programmes et plans repas réutilisables, appliqués en un clic.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dishes.dart';
import '../../core/models.dart';
import '../../core/templates.dart';
import '../../core/training.dart';
import '../../services/api.dart';
import '../common.dart';

/// Modèles du coach (enregistrés) puis modèles de départ Coach212.
class TemplateLibrary {
  TemplateLibrary(this.programs, this.meals, this.dishes);
  final List<ProgramTemplate> programs;
  final List<NutritionTemplate> meals;
  /// Plats du coach et plats de départ (pour afficher les noms et vérifier la compatibilité).
  final List<Dish> dishes;

  static Future<TemplateLibrary> load(Api api) async {
    final results = await Future.wait([
      api.templates().catchError((_) => <Map<String, dynamic>>[]),
      api.dishes().catchError((_) => <Map<String, dynamic>>[]),
    ]);
    final own = results[0];
    final programs = <ProgramTemplate>[];
    final meals = <NutritionTemplate>[];
    for (final j in own) {
      try {
        if (j['kind'] == 'training') programs.add(ProgramTemplate.fromJson(j));
        if (j['kind'] == 'nutrition') meals.add(NutritionTemplate.fromJson(j));
      } catch (_) {
        // Modèle illisible : ignoré.
      }
    }
    return TemplateLibrary(
      [...programs, ...starterProgramTemplates],
      [...meals, ...starterNutritionTemplates],
      [...results[1].map(Dish.fromJson), ...starterDishes],
    );
  }

  String dishName(String id) => dishes.where((d) => d.id == id).firstOrNull?.name ?? id;
}

String newTemplateId() => 'tpl_${DateTime.now().microsecondsSinceEpoch}';

Future<String?> askTemplateName(BuildContext context, {String initial = '', String title = 'Enregistrer comme modèle'}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr(title)),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: InputDecoration(labelText: tr('Nom du modèle'), hintText: tr('ex. Perte de gras femme 3 j')),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Annuler'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(tr('Enregistrer'))),
      ],
    ),
  );
}

/// Enregistre le programme affiché comme modèle réutilisable.
Future<void> saveProgramAsTemplate(BuildContext context, Program program) async {
  final api = AppScope.of(context).api;
  final name = await askTemplateName(context, initial: program.name);
  if (name == null || name.isEmpty || !context.mounted) return;
  final t = ProgramTemplate(id: newTemplateId(), program: Program.fromJson(program.toJson())..name = name);
  await guard(context, () => api.saveTemplate(t.id, t.toJson()), success: tr('Modèle « $name » enregistré'));
}

/// Enregistre le plan repas affiché comme modèle (calories et macros converties en règles).
Future<void> saveNutritionAsTemplate(BuildContext context, NutritionTemplate Function(String id, String name) build, {String initial = ''}) async {
  final api = AppScope.of(context).api;
  final name = await askTemplateName(context, initial: initial);
  if (name == null || name.isEmpty || !context.mounted) return;
  final t = build(newTemplateId(), name);
  await guard(context, () => api.saveTemplate(t.id, t.toJson()), success: tr('Modèle « $name » enregistré'));
}

/// Choisir un modèle dans la bibliothèque (depuis la fiche client).
Future<T?> pickTemplate<T>(BuildContext context, {required bool training}) async {
  final lib = await TemplateLibrary.load(AppScope.of(context).api);
  if (!context.mounted) return null;
  final items = training ? lib.programs : lib.meals;
  return showDialog<T>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(training ? tr('Appliquer un modèle de programme') : tr('Appliquer un modèle de plan repas')),
      children: [
        for (final t in items)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, t as T),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(_builtIn(t) ? Icons.auto_awesome : Icons.bookmark, color: _builtIn(t) ? accent : null),
              title: Text(tr(t is ProgramTemplate ? t.name : (t as NutritionTemplate).name)),
              subtitle: Text(t is ProgramTemplate ? tr('${t.program.workouts.length} séances · ${tr(t.description)}') : (t as NutritionTemplate).ruleLabel,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ),
      ],
    ),
  );
}

bool _builtIn(Object t) => t is ProgramTemplate ? t.builtIn : (t as NutritionTemplate).builtIn;

Future<bool> _confirm(BuildContext context, String title, List<Widget> body) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(width: 480, child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: body))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Appliquer'))),
        ],
      ),
    ) ??
    false;

Widget _bullets(String title, List<String> lines, {Color? color}) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        for (final l in lines) Text('• $l', style: TextStyle(fontSize: 13, color: color)),
      ]),
    );

/// Applique un programme au client : remplace son programme actuel. Retourne true si enregistré.
Future<bool> applyProgramToClient(BuildContext context, {required String uid, required String clientName, required ProgramTemplate template}) async {
  final api = AppScope.of(context).api;
  try {
    final raw = await api.profile(uid);
    if (!context.mounted) return false;
    if (raw == null) {
      toast(context, tr('$clientName n\'a pas encore rempli son formulaire d\'accueil.'));
      return false;
    }
    final app = applyProgramTemplate(template, Profile.fromJson(raw));
    final ok = await _confirm(context, tr('Appliquer à $clientName ?'), [
      Text(tr('« ${app.program.name} » remplace le programme actuel du client (${app.program.workouts.length} séances).')),
      if (app.changes.isNotEmpty) _bullets(tr('Adapté à son matériel'), app.changes),
      if (app.warnings.isNotEmpty) _bullets(tr('À vérifier'), app.warnings, color: Colors.orange.shade800),
    ]);
    if (!ok || !context.mounted) return false;
    await api.savePlan(uid, 'training', app.program.toJson());
    if (context.mounted) toast(context, tr('Programme envoyé à $clientName'));
    return true;
  } catch (e) {
    if (context.mounted) toast(context, e is ApiException ? e.message : tr('Erreur : $e'));
    return false;
  }
}

/// Applique un plan repas au client : objectifs recalculés pour lui, plats et note remplacés.
Future<bool> applyNutritionToClient(BuildContext context, {required String uid, required String clientName, required NutritionTemplate template}) async {
  final api = AppScope.of(context).api;
  try {
    final raw = await api.profile(uid);
    if (!context.mounted) return false;
    if (raw == null) {
      toast(context, tr('$clientName n\'a pas encore rempli son formulaire d\'accueil.'));
      return false;
    }
    final targetsPlan = await api.plan(uid, 'targets') ?? {};
    final nutritionPlan = await api.plan(uid, 'nutrition') ?? {};
    final dishes = [...(await api.dishes()).map(Dish.fromJson), ...starterDishes];
    if (!context.mounted) return false;
    final current = TargetOverrides.fromJson(targetsPlan['overrides'] as Map<String, dynamic>?);
    final app = applyNutritionTemplate(template, Profile.fromJson(raw), current: current, dishes: dishes);
    final t = app.targets;
    final names = {for (final d in dishes) d.id: d.name};
    final ok = await _confirm(context, tr('Appliquer à $clientName ?'), [
      Text(tr('« ${template.name} » remplace ses objectifs, ses plats imposés et la note nutrition.')),
      _bullets(tr('Objectifs calculés pour $clientName'), [
        '${t.kcal} kcal par jour (dépense ~${t.tdee} kcal)',
        tr('Protéines ${t.proteinG} g · glucides ${t.carbsG} g · lipides ${t.fatG} g'),
        tr('Repas : ${template.mealStructure?.label ?? 'structure automatique selon le jour'}'),
      ]),
      if (app.pinned.isNotEmpty)
        _bullets(tr('Plats proposés (grammages ajustés à ses calories)'), [
          for (final e in app.pinned.entries)
            if (e.value.isNotEmpty) '${e.key.label} : ${e.value.map((id) => names[id] ?? id).join(', ')}',
        ]),
      if (app.warnings.isNotEmpty) _bullets(tr('À vérifier'), app.warnings, color: Colors.orange.shade800),
    ]);
    if (!ok || !context.mounted) return false;
    await api.savePlan(uid, 'targets', {...targetsPlan, 'overrides': app.overrides.toJson()});
    await api.savePlan(uid, 'nutrition', {
      ...nutritionPlan,
      'pinned': {for (final e in app.pinned.entries) e.key.name: e.value},
      'notes': app.notes,
    });
    if (context.mounted) toast(context, tr('Plan repas envoyé à $clientName'));
    return true;
  } catch (e) {
    if (context.mounted) toast(context, e is ApiException ? e.message : tr('Erreur : $e'));
    return false;
  }
}

// ---------------------------------------------------------------- Écran « Modèles »

class TemplatesScreen extends StatefulWidget {
  const TemplatesScreen({super.key});
  @override
  State<TemplatesScreen> createState() => _TemplatesScreenState();
}

class _TemplatesScreenState extends State<TemplatesScreen> {
  TemplateLibrary? lib;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  Future<void> _load() async {
    final l = await TemplateLibrary.load(AppScope.of(context).api);
    if (mounted) setState(() => lib = l);
  }

  Future<void> _delete(String id, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Supprimer « $name » ?')),
        content: Text(tr('Les clients qui ont déjà reçu ce modèle le gardent.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Supprimer'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await guard(context, () => AppScope.of(context).api.deleteTemplate(id), success: tr('Modèle supprimé'));
    _load();
  }

  Future<void> _duplicate(Object t) async {
    final api = AppScope.of(context).api;
    final name = await askTemplateName(context, initial: tr('${t is ProgramTemplate ? t.name : (t as NutritionTemplate).name} (copie)'), title: tr('Dupliquer le modèle'));
    if (name == null || name.isEmpty || !mounted) return;
    final id = newTemplateId();
    final json = t is ProgramTemplate ? t.toJson() : (t as NutritionTemplate).toJson();
    await guard(context, () => api.saveTemplate(id, {...json, 'name': name}), success: tr('Copie enregistrée dans tes modèles'));
    _load();
  }

  /// Choisir le client puis appliquer.
  Future<void> _applyTo(Object t) async {
    final api = AppScope.of(context).api;
    List<Map<String, dynamic>> clients;
    try {
      clients = (await api.clients()).where((c) => c['profile'] != null).toList();
    } catch (e) {
      if (mounted) toast(context, tr('Erreur : $e'));
      return;
    }
    if (!mounted) return;
    if (clients.isEmpty) {
      toast(context, tr('Aucun client avec un formulaire d\'accueil rempli.'));
      return;
    }
    final c = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(tr('Appliquer à quel client ?')),
        children: [
          for (final c in clients)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, c),
              child: Row(children: [
                UserAvatar(name: c['name'] as String, url: c['avatarUrl'] as String?, size: 32),
                const SizedBox(width: 12),
                Expanded(child: Text(c['name'] as String)),
              ]),
            ),
        ],
      ),
    );
    if (c == null || !mounted) return;
    final uid = c['id'] as String, name = c['name'] as String;
    if (t is ProgramTemplate) {
      await applyProgramToClient(context, uid: uid, clientName: name, template: t);
    } else {
      await applyNutritionToClient(context, uid: uid, clientName: name, template: t as NutritionTemplate);
    }
  }

  Widget _actions(Object t, String id, String name, bool builtIn) => Wrap(spacing: 8, runSpacing: 4, children: [
        FilledButton.icon(onPressed: () => _applyTo(t), icon: const Icon(Icons.person_add_alt_1, size: 18), label: Text(tr('Appliquer à un client'))),
        OutlinedButton.icon(onPressed: () => _duplicate(t), icon: const Icon(Icons.copy, size: 18), label: Text(tr('Dupliquer'))),
        if (!builtIn) TextButton.icon(onPressed: () => _delete(id, name), icon: const Icon(Icons.delete_outline, size: 18), label: Text(tr('Supprimer'))),
      ]);

  Widget _programCard(ProgramTemplate t) => Card(
        child: ExpansionTile(
          leading: IconBadge(t.builtIn ? Icons.auto_awesome : Icons.fitness_center, color: accent, size: 38),
          title: Text(tr(t.name), style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text([
            '${t.program.workouts.length} séances',
            if (t.program.split case final sp? when sp != TrainingSplit.auto) sp.label,
            if (t.builtIn) tr('Modèle Coach212'),
            if (t.description.isNotEmpty) tr(t.description),
          ].join(' · ')),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final w in t.program.workouts) ...[
              Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr(w.name), style: const TextStyle(fontWeight: FontWeight.w700))),
              Text(w.exercises.map((e) => tr('${e.exercise.name} ${e.sets}×${e.reps}')).join(' · '), style: const TextStyle(fontSize: 13)),
            ],
            if (t.program.notes.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(trLines(t.program.notes), style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic))),
            const SizedBox(height: 10),
            _actions(t, t.id, t.name, t.builtIn),
          ],
        ),
      );

  Widget _mealCard(NutritionTemplate t) => Card(
        child: ExpansionTile(
          leading: IconBadge(t.builtIn ? Icons.auto_awesome : Icons.restaurant_menu, color: accent, size: 38),
          title: Text(tr(t.name), style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text([
            t.ruleLabel,
            if (t.builtIn) tr('Modèle Coach212'),
            if (t.description.isNotEmpty) tr(t.description),
          ].join(' · ')),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Repas : ${t.mealStructure?.label ?? 'automatique selon le jour'}'), style: const TextStyle(fontSize: 13)),
            for (final e in t.pinned.entries)
              if (e.value.isNotEmpty) Text('${e.key.label} : ${e.value.map(lib!.dishName).join(', ')}', style: const TextStyle(fontSize: 13)),
            if (t.notes.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(trLines(t.notes), style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic))),
            Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(tr('Les grammages sont ajustés aux calories de chaque client, et les plats incompatibles avec sa santé sont écartés.'), style: TextStyle(fontSize: 12)),
            ),
            const SizedBox(height: 10),
            _actions(t, t.id, t.name, t.builtIn),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l = lib;
    if (l == null) return const Center(child: CircularProgressIndicator());
    final ownP = l.programs.where((t) => !t.builtIn).length, ownM = l.meals.where((t) => !t.builtIn).length;
    Widget list(List<Widget> cards, int own, String hint) => RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            if (own == 0) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(hint, style: Theme.of(context).textTheme.bodySmall)),
            ...cards,
          ]),
        );
    return DefaultTabController(
      length: 2,
      child: Column(children: [
        TabBar(tabs: [Tab(text: tr('Programmes')), Tab(text: tr('Plans repas'))]),
        Expanded(
          child: TabBarView(children: [
            list([for (final t in l.programs) _programCard(t)], ownP,
                tr('Pour créer ton modèle : ouvre un client > Entraînement > « Enregistrer comme modèle », ou duplique un modèle Coach212.')),
            list([for (final t in l.meals) _mealCard(t)], ownM,
                tr('Pour créer ton modèle : ouvre un client > Nutrition > « Enregistrer comme modèle », ou duplique un modèle Coach212.')),
          ]),
        ),
      ]),
    );
  }
}
