import 'package:material_ui/material_ui.dart';

import 'common.dart';

enum _Mode { login, client, coach }

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  _Mode mode = _Mode.login;
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final code = TextEditingController();
  bool consent = false;
  bool busy = false;

  Future<void> submit() async {
    final s = AppScope.of(context);
    if (mode == _Mode.client && !consent) {
      toast(context, 'Merci d\'accepter le traitement de tes données de santé.');
      return;
    }
    setState(() => busy = true);
    await guard(context, () async {
      final u = switch (mode) {
        _Mode.login => await s.api.login(email.text, password.text),
        _Mode.client => await s.api.registerClient(name: name.text, email: email.text, password: password.text, invite: code.text),
        _Mode.coach => await s.api.registerCoach(name: name.text, email: email.text, password: password.text, code: code.text),
      };
      await s.signedIn(u);
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Icon(Icons.fitness_center, size: 56, color: brand),
              const SizedBox(height: 8),
              Text('Coach212', textAlign: TextAlign.center, style: t.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
              Text('Coaching sportif et nutrition', textAlign: TextAlign.center, style: t.bodyMedium),
              const SizedBox(height: 24),
              SegmentedButton<_Mode>(
                segments: const [
                  ButtonSegment(value: _Mode.login, label: Text('Connexion')),
                  ButtonSegment(value: _Mode.client, label: Text('Je suis client')),
                  ButtonSegment(value: _Mode.coach, label: Text('Coach')),
                ],
                selected: {mode},
                onSelectionChanged: (v) => setState(() => mode = v.first),
              ),
              const SizedBox(height: 20),
              if (mode != _Mode.login) ...[
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Nom complet')),
                const SizedBox(height: 12),
              ],
              TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
              const SizedBox(height: 12),
              TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Mot de passe (8 caractères min.)'), onSubmitted: (_) => submit()),
              if (mode != _Mode.login) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(labelText: mode == _Mode.client ? 'Code d\'invitation de ton coach' : 'Code d\'inscription coach'),
                ),
              ],
              if (mode == _Mode.client)
                CheckboxListTile(
                  value: consent,
                  onChanged: (v) => setState(() => consent = v ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'J\'accepte que mes données de santé (poids, mesures, photos, maladies, allergies) soient enregistrées '
                    'et visibles uniquement par moi et mon coach.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: busy ? null : submit,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: busy
                      ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(mode == _Mode.login ? 'Se connecter' : 'Créer mon compte'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
