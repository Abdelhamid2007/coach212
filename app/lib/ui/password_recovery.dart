// Identifiants : mot de passe oublié, changement du nom / de l'email / du mot de passe, code de secours,
// codes envoyés par le coach (ou le propriétaire) et proposition de l'empreinte après une connexion par mot de passe.
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData, TextInput;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import 'coach/coach_home.dart' show whatsappDigits, whatsappUrl;
import 'common.dart';

String _message(Object e) => e is ApiException ? e.message : e.toString().replaceFirst(tr('Exception: '), '');

// ---------------------------------------------------------------------------
// Écran « Mot de passe oublié » (avant connexion)
// ---------------------------------------------------------------------------

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});
  final String email;
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final email = TextEditingController(text: widget.email);
  final code = TextEditingController();
  final password = TextEditingController();
  /// false : demander un code ; true : entrer le code reçu.
  bool haveCode = false;
  bool requested = false;
  bool busy = false;
  bool hide = true;
  String? error;

  Future<void> _go(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => error = _message(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> request() => _go(() async {
        final e = email.text.trim();
        if (!e.contains('@')) throw Exception(tr('Entre l\'email de ton compte.'));
        await AppScope.of(context).api.forgotPassword(e);
        setState(() {
          requested = true;
          haveCode = true;
        });
      });

  Future<void> reset() => _go(() async {
        final s = AppScope.of(context);
        if (password.text.length < 8) throw Exception(tr('Nouveau mot de passe : 8 caractères minimum.'));
        final nav = Navigator.of(context);
        await s.resetPassword(email: email.text.trim(), code: code.text, password: password.text);
        // Le gestionnaire de mots de passe propose d'enregistrer le nouveau.
        TextInput.finishAutofillContext();
        nav.popUntil((r) => r.isFirst);
      });

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Mot de passe oublié'))),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: AutofillGroup(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (!haveCode) ...[
                  const IconBadge(Icons.lock_reset, size: 56),
                  const SizedBox(height: 16),
                  Text(tr('Pas de souci.'), style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 6),
                  Text(
                    tr('Entre l\'email de ton compte : ton coach est prévenu et t\'envoie un code par WhatsApp. '
                    'Pour un compte coach, c\'est l\'équipe Coach212 qui l\'envoie.'),
                    style: TextStyle(color: muted),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.username, AutofillHints.email],
                    decoration: InputDecoration(labelText: tr('Email'), prefixIcon: Icon(Icons.alternate_email), border: OutlineInputBorder()),
                    onSubmitted: (_) => request(),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: busy ? null : request, child: Text(tr('Prévenir mon coach'))),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: busy ? null : () => setState(() => haveCode = true), child: Text(tr('J\'ai déjà un code'))),
                ] else ...[
                  if (requested)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.mark_chat_read_outlined),
                        title: Text(tr('C\'est envoyé')),
                        subtitle: Text(tr('Dès que tu reçois le code par WhatsApp, entre-le ici. Il est valable 24 h.')),
                      ),
                    )
                  else
                    Text(tr('Entre le code reçu (ou ton code de secours) et choisis un nouveau mot de passe.'), style: TextStyle(color: muted)),
                  const SizedBox(height: 16),
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.username, AutofillHints.email],
                    decoration: InputDecoration(labelText: tr('Email'), prefixIcon: Icon(Icons.alternate_email), border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: code,
                    autocorrect: false,
                    textCapitalization: TextCapitalization.characters,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    decoration: InputDecoration(labelText: tr('Code reçu ou code de secours'), prefixIcon: Icon(Icons.pin_outlined), border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: password,
                    obscureText: hide,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.newPassword],
                    onSubmitted: (_) => reset(),
                    decoration: InputDecoration(
                      labelText: tr('Nouveau mot de passe (8 caractères min.)'),
                      prefixIcon: const Icon(Icons.lock_outline),
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: hide ? tr('Afficher') : tr('Masquer'),
                        icon: Icon(hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => hide = !hide),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: busy ? null : reset, child: Text(tr('Changer mon mot de passe'))),
                  if (!requested) ...[
                    const SizedBox(height: 8),
                    TextButton(onPressed: busy ? null : () => setState(() => haveCode = false), child: Text(tr('Je n\'ai pas encore de code'))),
                  ],
                ],
                if (busy) const Padding(padding: EdgeInsets.only(top: 16), child: Center(child: CircularProgressIndicator())),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(error!, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Mon compte : nom, email, mot de passe, code de secours
// ---------------------------------------------------------------------------

class CredentialsCard extends StatelessWidget {
  const CredentialsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final u = s.user!;
    return Card(
      child: Column(children: [
        ListTile(
          leading: const IconBadge(Icons.badge_outlined),
          title: Text(tr('Nom')),
          subtitle: Text(u.name),
          trailing: const Icon(Icons.edit_outlined),
          onTap: () async {
            final v = await showFieldsDialog(context, title: tr('Mon nom'), fields: [FieldSpec(tr('Nom complet'), initial: u.name, hints: const [AutofillHints.name])],
                action: (v) => s.updateName(v[0]));
            if (v != null && context.mounted) toast(context, tr('Nom mis à jour'));
          },
        ),
        ListTile(
          leading: const IconBadge(Icons.alternate_email),
          title: Text(tr('Email')),
          subtitle: Text(u.email),
          trailing: const Icon(Icons.edit_outlined),
          onTap: () async {
            var ownerKept = false;
            final v = await showFieldsDialog(
              context,
              title: tr('Changer d\'email'),
              note: u.isAdmin
                  ? tr('Tu te connecteras avec la nouvelle adresse. Tu restes propriétaire de Coach212 et gardes ton tableau de bord.')
                  : tr('Tu te connecteras avec la nouvelle adresse.'),
              fields: [
                FieldSpec(tr('Nouvel email'), email: true, hints: [AutofillHints.email]),
                FieldSpec(tr('Mot de passe actuel'), secret: true, hints: [AutofillHints.password]),
              ],
              action: (v) async => ownerKept = await s.updateEmail(v[0], v[1]),
            );
            if (v != null && context.mounted) toast(context, ownerKept ? tr('Email changé. Tu restes propriétaire de Coach212.') : tr('Email changé'));
          },
        ),
        ListTile(
          leading: const IconBadge(Icons.password),
          title: Text(tr('Mot de passe')),
          subtitle: const Text('••••••••'),
          trailing: const Icon(Icons.edit_outlined),
          onTap: () async {
            final v = await showFieldsDialog(
              context,
              title: tr('Changer de mot de passe'),
              note: tr('Tes autres appareils seront déconnectés. Celui-ci reste connecté.'),
              fields: [
                FieldSpec(tr('Mot de passe actuel'), secret: true, hints: [AutofillHints.password]),
                FieldSpec(tr('Nouveau mot de passe (8 caractères min.)'), secret: true, hints: [AutofillHints.newPassword]),
              ],
              action: (v) async {
                if (v[1].length < 8) throw Exception(tr('Nouveau mot de passe : 8 caractères minimum.'));
                await s.changePassword(v[0], v[1]);
                TextInput.finishAutofillContext();
              },
            );
            if (v != null && context.mounted) toast(context, tr('Mot de passe changé'));
          },
        ),
        ListTile(
          leading: const IconBadge(Icons.key_outlined),
          title: Text(tr('Code de secours')),
          subtitle: Text(u.hasRecoveryCode
              ? tr('Créé. Tu peux en créer un nouveau : l\'ancien ne marchera plus.')
              : tr('Pour changer ton mot de passe si tu l\'oublies, sans l\'aide de personne.')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            String? code;
            final v = await showFieldsDialog(
              context,
              title: tr('Code de secours'),
              note: tr('Il remplace ton mot de passe si tu l\'oublies (« Mot de passe oublié ? » puis « J\'ai déjà un code »). Il ne sert qu\'une fois.'),
              fields: [FieldSpec(tr('Mot de passe actuel'), secret: true, hints: [AutofillHints.password])],
              confirm: tr('Créer le code'),
              action: (v) async => code = await s.createRecoveryCode(v[0]),
            );
            if (v == null || code == null || !context.mounted) return;
            await showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(tr('Ton code de secours')),
                content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SelectableText(code!, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 2)),
                  const SizedBox(height: 12),
                  Text(tr('Garde-le en lieu sûr (notes du téléphone, gestionnaire de mots de passe). Il ne sera plus affiché.')),
                ]),
                actions: [
                  TextButton(onPressed: () => Clipboard.setData(ClipboardData(text: code!)), child: Text(tr('Copier'))),
                  FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('C\'est noté'))),
                ],
              ),
            );
          },
        ),
      ]),
    );
  }
}

class FieldSpec {
  const FieldSpec(this.label, {this.initial = '', this.secret = false, this.email = false, this.hints});
  final String label;
  final String initial;
  final bool secret;
  final bool email;
  final Iterable<String>? hints;
}

/// Petit formulaire en dialogue : [action] reçoit les valeurs ; une erreur s'affiche dans le dialogue.
/// Renvoie les valeurs si l'action a réussi, null si annulé.
Future<List<String>?> showFieldsDialog(
  BuildContext context, {
  required String title,
  required List<FieldSpec> fields,
  required Future<void> Function(List<String> values) action,
  String? note,
  String confirm = 'Enregistrer',
}) =>
    showDialog<List<String>>(context: context, builder: (_) => _FieldsDialog(title: title, fields: fields, action: action, note: note, confirm: confirm));

class _FieldsDialog extends StatefulWidget {
  const _FieldsDialog({required this.title, required this.fields, required this.action, this.note, required this.confirm});
  final String title;
  final List<FieldSpec> fields;
  final Future<void> Function(List<String>) action;
  final String? note;
  final String confirm;
  @override
  State<_FieldsDialog> createState() => _FieldsDialogState();
}

class _FieldsDialogState extends State<_FieldsDialog> {
  late final ctrls = [for (final f in widget.fields) TextEditingController(text: f.initial)];
  bool busy = false;
  String? error;

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    final values = [for (final c in ctrls) c.text.trim()];
    try {
      await widget.action(values);
      if (mounted) Navigator.pop(context, values);
    } catch (e) {
      if (mounted) setState(() => error = _message(e));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: AutofillGroup(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (widget.note != null) ...[Text(widget.note!, style: Theme.of(context).textTheme.bodySmall), const SizedBox(height: 12)],
            for (final (i, f) in widget.fields.indexed) ...[
              TextField(
                controller: ctrls[i],
                autofocus: i == 0,
                obscureText: f.secret,
                autocorrect: !f.secret && !f.email,
                keyboardType: f.email ? TextInputType.emailAddress : null,
                autofillHints: f.hints,
                decoration: InputDecoration(labelText: f.label, border: const OutlineInputBorder()),
                onSubmitted: i == widget.fields.length - 1 ? (_) => submit() : null,
              ),
              const SizedBox(height: 10),
            ],
            if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ]),
        ),
        actions: [
          TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: Text(tr('Annuler'))),
          FilledButton(
            onPressed: busy ? null : submit,
            child: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(tr(widget.confirm)),
          ),
        ],
      );
}

// ---------------------------------------------------------------------------
// Coach / propriétaire : demandes « mot de passe oublié » et envoi d'un code
// ---------------------------------------------------------------------------

String resetCodeMessage({required String name, required String code}) {
  final first = name.trim().split(RegExp(r'\s+')).first;
  return tr('Salut${first.isEmpty ? '' : ' $first'} 👋\n'
      'Voici ton code pour choisir un nouveau mot de passe sur Coach212 : *$code*\n\n'
      'Dans l\'app : « Mot de passe oublié ? » puis « J\'ai déjà un code ». Il est valable 24 h et ne sert qu\'une fois.');
}

/// Crée un code à usage unique pour [uid] et l'envoie par WhatsApp. Renvoie vrai si un code a été créé.
Future<bool> sendResetCode(BuildContext context, {required String uid, required String name}) async {
  final api = AppScope.of(context).api;
  Map<String, dynamic> r;
  try {
    r = await api.issueResetCode(uid);
  } catch (e) {
    if (context.mounted) toast(context, _message(e));
    return false;
  }
  if (!context.mounted) return true;
  final code = r['code'] as String;
  final msg = resetCodeMessage(name: name, code: code);
  final digits = whatsappDigits(r['phone'] as String? ?? '');
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Code pour un nouveau mot de passe')),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Center(child: SelectableText(code, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, letterSpacing: 4))),
        const SizedBox(height: 8),
        Text(tr('Envoie-le à ${name.isEmpty ? 'la personne' : name}. Valable 24 h, une seule fois. Envoie-le seulement à la bonne personne.')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Fermer'))),
        TextButton(onPressed: () => Clipboard.setData(ClipboardData(text: msg)), child: Text(tr('Copier le message'))),
        FilledButton.icon(
          icon: const Icon(Icons.chat),
          label: Text(tr('Envoyer sur WhatsApp')),
          onPressed: () => launchUrl(whatsappUrl(digits, msg), mode: LaunchMode.externalApplication),
        ),
      ],
    ),
  );
  return true;
}

/// Liste des demandes « mot de passe oublié » à traiter (rien si aucune).
class PasswordRequestsCard extends StatefulWidget {
  const PasswordRequestsCard({super.key});
  @override
  State<PasswordRequestsCard> createState() => _PasswordRequestsCardState();
}

class _PasswordRequestsCardState extends State<PasswordRequestsCard> {
  List<Map<String, dynamic>> requests = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    load();
  }

  Future<void> load() async {
    try {
      final r = await AppScope.of(context).api.passwordRequests();
      if (mounted) setState(() => requests = r);
    } catch (_) {
      // API pas encore à jour, ou hors ligne : rien à afficher.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (requests.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(tr('Mot de passe oublié')),
      for (final r in requests)
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const IconBadge(Icons.lock_reset),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('${r['name']} a oublié son mot de passe'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${r['role'] == 'coach' ? 'Coach · ' : ''}${r['email']}', style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
              ]),
              OverflowBar(alignment: MainAxisAlignment.end, spacing: 8, children: [
                TextButton(
                  onPressed: () => guard(context, () async {
                    await AppScope.of(context).api.dismissPasswordRequest(r['userId'] as String);
                    await load();
                  }),
                  child: Text(tr('Ignorer')),
                ),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.send),
                  label: Text(tr('Envoyer un code')),
                  onPressed: () async {
                    await sendResetCode(context, uid: r['userId'] as String, name: r['name'] as String? ?? '');
                    await load();
                  },
                ),
              ]),
            ]),
          ),
        ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Après une connexion par mot de passe : proposer l'empreinte / le visage (une seule fois)
// ---------------------------------------------------------------------------

Future<void> offerQuickLogin(BuildContext context) async {
  final s = AppScope.of(context);
  final kind = s.quickLoginOffer;
  if (kind == null) return;
  await s.quickLoginOfferSeen();
  if (!context.mounted) return;
  final android = kind == 'biometric';
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.fingerprint, size: 40),
      title: Text(tr('Ne plus taper ton mot de passe ?')),
      content: Text(android
          ? tr('Connecte-toi d\'une touche avec ton empreinte ou ton visage. L\'app te le demandera aussi à l\'ouverture, comme une app bancaire.')
          : tr('Connecte-toi sur cet appareil avec Windows Hello, Touch ID, Face ID ou ton empreinte. Ton empreinte reste sur l\'appareil.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Plus tard'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Activer'))),
      ],
    ),
  );
  if (yes != true || !context.mounted) return;
  await guard(context, () async {
    if (android) {
      if (!await s.setBiometricLock(true)) throw Exception(tr('Vérification annulée. Tu peux l\'activer dans Mon compte.'));
    } else {
      await s.addPasskey(tr('Navigateur'));
    }
  }, success: tr('C\'est prêt : la prochaine fois, plus besoin de mot de passe.'));
}
