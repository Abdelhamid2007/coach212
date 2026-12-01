// Écran de déverrouillage : empreinte ou reconnaissance faciale du téléphone.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import 'common.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String label = tr('Empreinte ou visage');
  bool busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final s = AppScope.of(context);
      final l = await s.biometric.label();
      if (!mounted) return;
      setState(() => label = l);
      _unlock();
    });
  }

  Future<void> _unlock() async {
    if (busy || !mounted) return;
    setState(() => busy = true);
    final ok = await AppScope.of(context).unlock();
    if (!ok && mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final u = s.user!;
    final first = u.name.split(' ').first;
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: brandGradient),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white70, width: 3)),
                  child: UserAvatar(name: u.name, url: u.avatarUrl, size: 120),
                ),
                const SizedBox(height: 20),
                Text(tr('Bonjour $first'), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(u.isCoach ? tr('Espace coach') : tr('Ton espace Coach212'), style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 40),
                InkResponse(
                  onTap: _unlock,
                  radius: 52,
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.18)),
                    child: Icon(label == tr('Reconnaissance faciale') ? Icons.face_retouching_natural : Icons.fingerprint, color: Colors.white, size: 48),
                  ),
                ),
                const SizedBox(height: 12),
                Text(tr('Déverrouiller avec : $label'), style: const TextStyle(color: Colors.white)),
                const SizedBox(height: 40),
                TextButton(
                  onPressed: s.logout,
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  child: Text(tr('Utiliser mon mot de passe')),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
