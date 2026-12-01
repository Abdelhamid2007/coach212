// Connexion, style néobanque : fond sombre, grand bouton empreinte, compte mémorisé.
import 'package:coach212/l10n/l10n.dart';
import 'dart:math' as math;

import 'package:flutter/services.dart' show TextInput;
import 'package:material_ui/material_ui.dart';

import '../services/session.dart';
import 'common.dart';
import 'password_recovery.dart';

enum _Mode { login, client, coach }

const _ink = navyDeep;
const _glass = Color(0x14FFFFFF);
const _glassBorder = Color(0x1FFFFFFF);
const _mint = brandRed; // accent de la marque
const _onMint = ink; // texte et icônes posés sur le citron

/// Code de parrainage dans le lien du site (https://coach212.pages.dev/?ref=CODE).
String referralFromLink() {
  try {
    return (Uri.base.queryParameters['ref'] ?? '').toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  } catch (_) {
    return '';
  }
}

/// Lien « Je commence » de la page de vente (?signup=1) : ouvre directement l'inscription.
bool signupFromLink() {
  try {
    return Uri.base.queryParameters['signup'] == '1';
  } catch (_) {
    return false;
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late _Mode mode = referralFromLink().isEmpty && !signupFromLink() ? _Mode.login : _Mode.client;
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final brandName = TextEditingController();
  /// Code de parrainage d'un ami (pré-rempli par le lien ?ref=CODE du site).
  final ref = TextEditingController(text: referralFromLink());
  bool consent = false;
  bool rememberMe = true;
  bool busy = false;
  bool hidePassword = true;

  /// Sur l'écran « Bon retour » : afficher le champ mot de passe.
  bool usePassword = false;
  /// Afficher le formulaire complet même si un compte est mémorisé.
  bool fullForm = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => busy = true);
    await guard(context, action);
    if (mounted) setState(() => busy = false);
  }

  Future<void> submit() async {
    final s = AppScope.of(context);
    if (mode == _Mode.client && !consent) {
      toast(context, tr('Merci d\'accepter le traitement de tes données de santé.'));
      return;
    }
    s.api.staySignedIn = rememberMe;
    await _run(() async {
      final u = switch (mode) {
        _Mode.login => await s.api.login(email.text, password.text),
        _Mode.client => await s.api.registerClient(name: name.text, email: email.text, password: password.text, ref: ref.text),
        _Mode.coach => await s.api.registerCoach(name: name.text, email: email.text, password: password.text, brandName: brandName.text),
      };
      // Le gestionnaire de mots de passe (Google, Samsung, navigateur) propose d'enregistrer l'email et le mot de passe.
      TextInput.finishAutofillContext();
      await s.signedIn(u, withPassword: true);
    });
  }

  Future<void> quickLogin() async {
    final s = AppScope.of(context);
    await _run(() => s.canBiometricLogin ? s.loginWithBiometric() : s.loginWithPasskey());
  }

  Future<void> rememberedPasswordLogin(RememberedUser r) async {
    final s = AppScope.of(context);
    await _run(() async {
      final u = await s.api.login(r.email, password.text);
      TextInput.finishAutofillContext();
      await s.signedIn(u, withPassword: true);
    });
  }

  void forgotPassword(String emailHint) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ForgotPasswordScreen(email: emailHint)));

  @override
  void initState() {
    super.initState();
    // Empreinte proposée tout de suite, comme dans une app bancaire.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = AppScope.of(context);
      if (s.remembered != null && s.canBiometricLogin) quickLogin();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final r = s.remembered;
    final welcomeBack = r != null && !fullForm;
    return Theme(
      data: buildTheme(Brightness.dark),
      child: Scaffold(
        backgroundColor: _ink,
        body: Stack(children: [
          const Positioned.fill(child: _Glow()),
          SafeArea(
            child: LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= 900;
              final panel = welcomeBack ? _welcomeBack(context, r) : _form(context);
              if (wide) {
                return Stack(children: [
                  Row(children: [
                    Expanded(child: Padding(padding: const EdgeInsets.all(56), child: _pitch(context, wide: true))),
                    SizedBox(
                      width: 480,
                      child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(32), child: _GlassCard(child: panel))),
                    ),
                    const SizedBox(width: 48),
                  ]),
                  const PositionedDirectional(top: 16, end: 24, child: LanguagePicker(compact: true)),
                ]);
              }
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _logoRow(),
                      SizedBox(height: welcomeBack ? 36 : 28),
                      if (!welcomeBack) ...[_pitch(context, wide: false), const SizedBox(height: 24)],
                      welcomeBack ? panel : _GlassCard(child: panel),
                    ]),
                  ),
                ),
              );
            }),
          ),
        ]),
      ),
    );
  }

  Widget _logoRow() => const Row(children: [
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: BrandLockup(size: 40, color: Colors.white))),
        SizedBox(width: 12),
        LanguagePicker(compact: true),
      ]);

  Widget _pitch(BuildContext context, {required bool wide}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (wide) ...[_logoRow(), const SizedBox(height: 48)],
        Text(
          tr('Ton coaching.\nTa nutrition.\nTes progrès.'),
          style: TextStyle(color: Colors.white, fontSize: wide ? 54 : 34, height: 1.08, fontWeight: FontWeight.w800, letterSpacing: -1.2),
        ),
        const SizedBox(height: 12),
        Text(tr('Au même endroit, avec ton Coach IA.'), style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: wide ? 18 : 15)),
        if (wide) ...[
          const SizedBox(height: 40),
          Wrap(spacing: 10, runSpacing: 10, children: [
            _Feature(Icons.restaurant_menu, tr('Repas marocains et halal')),
            _Feature(Icons.monitor_weight, tr('Poids et % de gras')),
            _Feature(Icons.watch, tr('Montre connectée')),
            _Feature(Icons.fingerprint, tr('Empreinte ou visage')),
          ]),
        ],
      ],
    );
  }

  // ---------------- Compte mémorisé : « Bon retour » ----------------
  Widget _welcomeBack(BuildContext context, RememberedUser r) {
    final s = AppScope.of(context);
    final quick = s.canBiometricLogin || s.canPasskeyLogin;
    final showPassword = usePassword || !quick;
    final muted = Colors.white.withValues(alpha: 0.6);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: SweepGradient(colors: [_mint, saffron, _mint])),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(shape: BoxShape.circle, color: _ink),
            child: UserAvatar(name: r.name, url: r.avatarUrl, size: 104),
          ),
        ),
      ),
      const SizedBox(height: 20),
      Text(tr('Bon retour,'), textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 16)),
      Text(r.firstName, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800, letterSpacing: -1)),
      const SizedBox(height: 8),
      Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(99), border: Border.all(color: _glassBorder)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(r.isCoach ? Icons.verified : Icons.person, size: 14, color: _mint),
            const SizedBox(width: 6),
            Text(r.maskedEmail, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13)),
          ]),
        ),
      ),
      const SizedBox(height: 40),
      if (quick && !showPassword) ...[
        Center(child: _PulseButton(onTap: busy ? null : quickLogin, busy: busy)),
        const SizedBox(height: 16),
        Text(
          s.canBiometricLogin ? tr('Touche pour te connecter avec ton empreinte ou ton visage') : tr('Connexion avec Windows Hello, Touch ID ou ton empreinte'),
          textAlign: TextAlign.center,
          style: TextStyle(color: muted),
        ),
        const SizedBox(height: 28),
        _GhostButton(label: tr('Utiliser mon mot de passe'), icon: Icons.password, onTap: () => setState(() => usePassword = true)),
      ] else ...[
        AutofillGroup(
          child: _GlassField(
            controller: password,
            label: tr('Mot de passe'),
            icon: Icons.lock_outline,
            obscure: hidePassword,
            onToggleObscure: () => setState(() => hidePassword = !hidePassword),
            onSubmitted: (_) => rememberedPasswordLogin(r),
            autofocus: usePassword,
            autofillHints: const [AutofillHints.password],
          ),
        ),
        _ForgotLink(onTap: () => forgotPassword(r.email)),
        const SizedBox(height: 4),
        _PrimaryButton(label: tr('Se connecter'), busy: busy, onTap: () => rememberedPasswordLogin(r)),
        if (quick) ...[
          const SizedBox(height: 12),
          _GhostButton(label: tr('Empreinte ou visage'), icon: Icons.fingerprint, onTap: busy ? null : () => setState(() => usePassword = false)),
        ],
      ],
      const SizedBox(height: 28),
      Center(
        child: TextButton(
          onPressed: () async {
            await s.forgetAccount();
            if (mounted) setState(() => fullForm = true);
          },
          child: Text.rich(TextSpan(children: [
            TextSpan(text: tr('Ce n\'est pas toi ? '), style: TextStyle(color: muted)),
            TextSpan(text: tr('Changer de compte'), style: TextStyle(color: _mint, fontWeight: FontWeight.w700)),
          ])),
        ),
      ),
    ]);
  }

  // ---------------- Formulaire complet ----------------
  Widget _form(BuildContext context) {
    final s = AppScope.of(context);
    final muted = Colors.white.withValues(alpha: 0.6);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Tabs(
        value: mode.index,
        labels: [tr('Connexion'), tr('Créer un compte')],
        onChanged: (i) => setState(() => mode = _Mode.values[i]),
      ),
      const SizedBox(height: 20),
      Text(
        switch (mode) { _Mode.login => tr('Content de te revoir'), _Mode.client => tr('Commence avec ton Coach IA'), _Mode.coach => tr('Espace coach') },
        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4),
      ),
      const SizedBox(height: 4),
      Text(
        switch (mode) {
          _Mode.login => tr('Connecte-toi pour retrouver ton suivi.'),
          _Mode.client => tr('Crée ton compte gratuit : ton plan repas et tes séances sont prêts en 2 minutes.'),
          _Mode.coach => tr('Crée ton espace coach : 14 jours d\'essai gratuit, sans carte bancaire.'),
        },
        style: TextStyle(color: muted),
      ),
      const SizedBox(height: 20),
      // Champs reconnus par le gestionnaire de mots de passe : il les remplit et propose de les enregistrer.
      AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (mode != _Mode.login) ...[
            _GlassField(controller: name, label: tr('Nom complet'), icon: Icons.person_outline, autofillHints: const [AutofillHints.name]),
            const SizedBox(height: 12),
          ],
          _GlassField(
            controller: email,
            label: tr('Email'),
            icon: Icons.alternate_email,
            keyboard: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.username, AutofillHints.email],
          ),
          const SizedBox(height: 12),
          _GlassField(
            controller: password,
            label: tr('Mot de passe (8 caractères min.)'),
            icon: Icons.lock_outline,
            obscure: hidePassword,
            onToggleObscure: () => setState(() => hidePassword = !hidePassword),
            onSubmitted: (_) => submit(),
            autofillHints: [mode == _Mode.login ? AutofillHints.password : AutofillHints.newPassword],
          ),
        ]),
      ),
      if (mode == _Mode.login) _ForgotLink(onTap: () => forgotPassword(email.text.trim())),
      if (mode == _Mode.coach) ...[
        const SizedBox(height: 12),
        _GlassField(controller: brandName, label: tr('Nom de ton activité (facultatif)'), icon: Icons.storefront_outlined),
      ],
      if (mode != _Mode.coach)
        // Material transparent : la carte en verre dépoli a un fond, la case dessine son effet au toucher ici.
        Material(type: MaterialType.transparency, child: CheckboxListTile(
          key: const ValueKey('auth_remember'),
          value: rememberMe,
          onChanged: (v) => setState(() => rememberMe = v ?? true),
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: _mint,
          checkColor: _onMint,
          title: Text(tr('Se souvenir de moi'), style: TextStyle(fontSize: 13.5, color: Colors.white.withValues(alpha: 0.85))),
          subtitle: Text(tr('Reste connecté sur ce téléphone. Décoche sur un téléphone partagé.'), style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.55))),
        )),
      if (mode == _Mode.client) ...[
        const SizedBox(height: 12),
        _GlassField(controller: ref, label: tr('Code de parrainage d\'un ami (facultatif)'), icon: Icons.card_giftcard),
        const SizedBox(height: 8),
        CheckboxListTile(
          value: consent,
          onChanged: (v) => setState(() => consent = v ?? false),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: _mint,
          checkColor: _onMint,
          title: Text(
            tr('J\'accepte que mes données de santé (poids, mesures, photos, maladies, allergies) soient enregistrées '
            'et analysées uniquement pour mon suivi par le Coach IA.'),
            style: TextStyle(fontSize: 12.5, color: Colors.white.withValues(alpha: 0.75)),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('auth_privacy'),
            onPressed: openPrivacyPolicy,
            style: TextButton.styleFrom(foregroundColor: _mint, padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
            child: Text(tr('Lire la politique de confidentialité (loi 09-08)'), style: const TextStyle(fontSize: 12.5, decoration: TextDecoration.underline)),
          ),
        ),
      ],
      SizedBox(height: mode == _Mode.login ? 4 : 20),
      _PrimaryButton(label: mode == _Mode.login ? tr('Se connecter') : tr('Créer mon compte'), busy: busy, onTap: submit),
      if (mode == _Mode.login && s.canPasskeyLogin) ...[
        const SizedBox(height: 12),
        _GhostButton(label: tr('Empreinte ou visage'), icon: Icons.fingerprint, onTap: busy ? null : quickLogin),
      ],
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.lock, size: 13, color: muted),
        const SizedBox(width: 6),
        Flexible(child: Text(tr('Données chiffrées, visibles par toi seul'), style: TextStyle(color: muted, fontSize: 12), textAlign: TextAlign.center)),
      ]),
    ]);
  }
}

// ---------------- Petits composants du style « néobanque » ----------------

/// Halo de couleurs flou derrière l'écran.
class _Glow extends StatelessWidget {
  const _Glow();
  @override
  Widget build(BuildContext context) {
    Widget blob(Color c, double size) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [c.withValues(alpha: 0.55), c.withValues(alpha: 0)])),
        );
    return IgnorePointer(
      child: Stack(clipBehavior: Clip.hardEdge, children: [
        Positioned(top: -160, right: -120, child: blob(const Color(0xFF4A5A00), 520)),
        Positioned(top: 160, left: -220, child: blob(const Color(0xFF262626), 420)),
        Positioned(bottom: -220, right: -100, child: blob(saffron.withValues(alpha: 0.35), 380)),
      ]),
    );
  }
}

class _GlassCard extends StatelessWidget {
  const _GlassCard({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: const Color(0xCC141414),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: _glassBorder),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 40, offset: const Offset(0, 20))],
        ),
        child: child,
      );
}

class _Feature extends StatelessWidget {
  const _Feature(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(99), border: Border.all(color: _glassBorder)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: _mint, size: 18),
          const SizedBox(width: 8),
          Text(text, style: const TextStyle(color: Colors.white)),
        ]),
      );
}

/// Onglets en pilule (Connexion / Client / Coach).
class _Tabs extends StatelessWidget {
  const _Tabs({required this.value, required this.labels, required this.onChanged});
  final int value;
  final List<String> labels;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(99)),
        child: Row(children: [
          for (final (i, l) in labels.indexed)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(color: i == value ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(99)),
                  child: Text(
                    l,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: i == value ? _ink : Colors.white70, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
              ),
            ),
        ]),
      );
}

class _GlassField extends StatelessWidget {
  const _GlassField({
    required this.controller,
    required this.label,
    required this.icon,
    this.obscure = false,
    this.onToggleObscure,
    this.onSubmitted,
    this.keyboard,
    this.autofocus = false,
    this.autofillHints,
  });
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool obscure;
  final VoidCallback? onToggleObscure;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboard;
  final bool autofocus;
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: _glassBorder));
    return TextField(
      controller: controller,
      obscureText: obscure,
      autofocus: autofocus,
      keyboardType: keyboard,
      autofillHints: autofillHints,
      autocorrect: false,
      textCapitalization: TextCapitalization.none,
      onSubmitted: onSubmitted,
      style: const TextStyle(color: Colors.white, fontSize: 16),
      cursorColor: _mint,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: Colors.white.withValues(alpha: 0.55)),
        floatingLabelStyle: const TextStyle(color: _mint),
        prefixIcon: Icon(icon, color: Colors.white.withValues(alpha: 0.6)),
        suffixIcon: onToggleObscure == null
            ? null
            : IconButton(
                tooltip: obscure ? tr('Afficher') : tr('Masquer'),
                icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: Colors.white54),
                onPressed: onToggleObscure,
              ),
        filled: true,
        fillColor: _glass,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(borderSide: const BorderSide(color: _mint, width: 1.5)),
      ),
    );
  }
}

/// « Mot de passe oublié ? », aligné à droite sous le champ.
class _ForgotLink extends StatelessWidget {
  const _ForgotLink({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(foregroundColor: Colors.white.withValues(alpha: 0.8)),
          child: Text(tr('Mot de passe oublié ?')),
        ),
      );
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.label, required this.onTap, this.busy = false});
  final String label;
  final VoidCallback onTap;
  final bool busy;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 56,
        child: FilledButton(
          onPressed: busy ? null : onTap,
          style: FilledButton.styleFrom(
            backgroundColor: _mint,
            foregroundColor: _onMint,
            disabledBackgroundColor: _mint.withValues(alpha: 0.5),
            shape: const StadiumBorder(),
            textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          child: busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: _onMint)) : Text(label),
        ),
      );
}

class _GhostButton extends StatelessWidget {
  const _GhostButton({required this.label, required this.icon, this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 52,
        child: OutlinedButton.icon(
          onPressed: onTap,
          icon: Icon(icon),
          label: Text(label),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: const BorderSide(color: _glassBorder),
            backgroundColor: _glass,
            shape: const StadiumBorder(),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      );
}

/// Grand bouton empreinte avec des ondes qui pulsent.
class _PulseButton extends StatefulWidget {
  const _PulseButton({required this.onTap, this.busy = false});
  final VoidCallback? onTap;
  final bool busy;
  @override
  State<_PulseButton> createState() => _PulseButtonState();
}

class _PulseButtonState extends State<_PulseButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tr('Empreinte ou visage'),
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox(
          width: 170,
          height: 170,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(
              painter: _WavesPainter(_c.value),
              child: Center(
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(colors: [brandRedBright, brandRedDeep], begin: Alignment.topLeft, end: Alignment.bottomRight),
                    boxShadow: [BoxShadow(color: _mint.withValues(alpha: 0.45), blurRadius: 30)],
                  ),
                  child: widget.busy
                      ? const Padding(padding: EdgeInsets.all(34), child: CircularProgressIndicator(strokeWidth: 3, color: _onMint))
                      : const Icon(Icons.fingerprint, size: 56, color: _onMint),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WavesPainter extends CustomPainter {
  _WavesPainter(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1;
      final radius = 48 + p * (size.width / 2 - 48);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = _mint.withValues(alpha: (1 - p) * 0.5);
      canvas.drawCircle(center, radius, paint);
    }
    // Petit repère décoratif.
    final dot = Paint()..color = _mint.withValues(alpha: 0.8);
    final a = t * 2 * math.pi;
    canvas.drawCircle(center + Offset(math.cos(a), math.sin(a)) * (size.width / 2 - 6), 3, dot);
  }

  @override
  bool shouldRepaint(_WavesPainter old) => old.t != t;
}
