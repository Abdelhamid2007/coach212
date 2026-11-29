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

  Future<void> passkeyLogin() async {
    final s = AppScope.of(context);
    setState(() => busy = true);
    await guard(context, s.loginWithPasskey);
    if (mounted) setState(() => busy = false);
  }

  Widget _brandPanel(BuildContext context, {required bool wide}) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(gradient: brandGradient),
      padding: EdgeInsets.fromLTRB(28, wide ? 48 : 64, 28, wide ? 48 : 56),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(20)),
            child: const Icon(Icons.fitness_center, size: 34, color: Colors.white),
          ),
          const SizedBox(height: 16),
          const Text('Coach212', style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
          const SizedBox(height: 6),
          Text('Coaching sportif et nutrition, à la marocaine',
              textAlign: wide ? TextAlign.start : TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 15)),
          if (wide) ...[
            const SizedBox(height: 36),
            for (final (icon, text) in const [
              (Icons.restaurant_menu, 'Repas marocains et halal, adaptés à ta santé'),
              (Icons.monitor_weight, 'Poids, mensurations, % de gras et photos'),
              (Icons.nightlight_round, 'Mode Ramadan, télétravail, salle ou maison'),
              (Icons.fingerprint, 'Connexion par empreinte ou visage'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(children: [
                  Icon(icon, color: Colors.white, size: 22),
                  const SizedBox(width: 12),
                  Flexible(child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 15))),
                ]),
              ),
          ],
        ],
      ),
    );
  }

  Widget _form(BuildContext context) {
    final s = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final canPasskey = mode == _Mode.login && s.passkeys.supported;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(
        switch (mode) { _Mode.login => 'Bon retour 👋', _Mode.client => 'Rejoins ton coach', _Mode.coach => 'Espace coach' },
        style: t.headlineSmall,
      ),
      const SizedBox(height: 4),
      Text(
        switch (mode) {
          _Mode.login => 'Connecte-toi pour retrouver ton suivi.',
          _Mode.client => 'Ton coach t\'a donné un code d\'invitation.',
          _Mode.coach => 'Crée ton compte avec le code d\'inscription coach.',
        },
        style: t.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: 20),
      SegmentedButton<_Mode>(
        showSelectedIcon: false,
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
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Nom complet', prefixIcon: Icon(Icons.person_outline))),
        const SizedBox(height: 12),
      ],
      TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.alternate_email))),
      const SizedBox(height: 12),
      TextField(
        controller: password,
        obscureText: true,
        decoration: const InputDecoration(labelText: 'Mot de passe (8 caractères min.)', prefixIcon: Icon(Icons.lock_outline)),
        onSubmitted: (_) => submit(),
      ),
      if (mode != _Mode.login) ...[
        const SizedBox(height: 12),
        TextField(
          controller: code,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            labelText: mode == _Mode.client ? 'Code d\'invitation de ton coach' : 'Code d\'inscription coach',
            prefixIcon: const Icon(Icons.key_outlined),
          ),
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
        child: busy
            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : Text(mode == _Mode.login ? 'Se connecter' : 'Créer mon compte'),
      ),
      if (canPasskey) ...[
        const SizedBox(height: 16),
        Row(children: [
          const Expanded(child: Divider()),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('ou', style: t.bodySmall)),
          const Expanded(child: Divider()),
        ]),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: busy ? null : passkeyLogin,
          icon: const Icon(Icons.fingerprint),
          label: const Text('Empreinte ou visage'),
        ),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 860;
        if (wide) {
          return Row(children: [
            Expanded(flex: 5, child: _brandPanel(context, wide: true)),
            Expanded(
              flex: 6,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: _form(context)),
                ),
              ),
            ),
          ]);
        }
        return SingleChildScrollView(
          child: Column(children: [
            _brandPanel(context, wide: false),
            Transform.translate(
              offset: const Offset(0, -28),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 480),
                margin: const EdgeInsets.symmetric(horizontal: 12),
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 24, offset: const Offset(0, 8))],
                ),
                child: _form(context),
              ),
            ),
          ]),
        );
      }),
    );
  }
}
