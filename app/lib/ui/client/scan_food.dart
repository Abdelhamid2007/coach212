// « Scanner un aliment » : un seul écran avec deux onglets, Photo (l'IA estime le plat)
// ou Code-barres (fiche du produit emballé).
import 'package:camera/camera.dart';
import 'package:coach212/l10n/l10n.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/session.dart';
import '../../services/sounds.dart';
import '../common.dart';
import 'food_photo.dart';
import 'scan.dart';

enum ScanMode { photo, barcode }

/// Ce que le client a scanné : une photo ou un code-barres.
class ScanResult {
  const ScanResult.photo(XFile this.file) : code = null;
  const ScanResult.code(String this.code) : file = null;
  final XFile? file;
  final String? code;
}

/// Ouvre l'écran, puis l'analyse de la photo ou la fiche du produit.
Future<void> scanFood(BuildContext context, ClientData client, DateTime date, {ScanMode? mode}) async {
  var m = mode;
  while (true) {
    if (!context.mounted) return;
    final r = await Navigator.of(context).push<ScanResult>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => ScanFoodPage(initial: m)));
    if (r == null || !context.mounted) return;
    if (r.code != null) {
      await showModalBottomSheet(context: context, isScrollControlled: true, builder: (_) => ProductSheet(client: client, code: r.code!, date: date));
      return;
    }
    // « Reprendre une photo » : on revient sur l'onglet Photo.
    if (await analyzePhoto(context, client, date, r.file!) != true) return;
    m = ScanMode.photo;
  }
}

class ScanFoodPage extends StatefulWidget {
  const ScanFoodPage({super.key, this.initial});
  final ScanMode? initial;

  /// Dernier onglet utilisé (gardé pendant la session).
  static ScanMode lastMode = ScanMode.photo;

  @override
  State<ScanFoodPage> createState() => _ScanFoodPageState();
}

class _ScanFoodPageState extends State<ScanFoodPage> {
  late ScanMode mode = widget.initial ?? ScanFoodPage.lastMode;
  bool picking = false;

  void _setMode(ScanMode m) {
    if (m == mode) return;
    Sounds.play(Sfx.tab);
    setState(() => mode = ScanFoodPage.lastMode = m);
  }

  Future<void> _pick(ImageSource source) async {
    if (picking) return;
    setState(() => picking = true);
    try {
      final file = await ImagePicker().pickImage(source: source, maxWidth: 1280, maxHeight: 1280, imageQuality: 80);
      if (file != null && mounted) {
        Sounds.play(Sfx.tap);
        Navigator.pop(context, ScanResult.photo(file));
      }
    } catch (e) {
      if (mounted) toast(context, tr('Impossible d\'ouvrir l\'appareil photo.'));
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  void _tips() => showModalBottomSheet(
        context: context,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Pour une bonne estimation'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 12),
              for (final t in [
                tr('Photographie de haut, l\'assiette ou le verre en entier.'),
                tr('Une bonne lumière, sans flash si possible.'),
                tr('Un plat partagé (tajine, couscous) : utilise plutôt « Plat partagé ou dehors ».'),
                tr('Un produit emballé : passe sur l\'onglet Code-barres, c\'est plus précis.'),
              ])
                Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.check_circle, size: 18, color: lime)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(t)),
                ])),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Column(children: [
          Text(tr('Scanner un aliment'), style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(tr('Photo ou code-barres'), style: t.bodySmall),
        ]),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(children: [
            _Tabs(mode: mode, onChanged: _setMode),
            const SizedBox(height: 14),
            Expanded(
              child: mode == ScanMode.barcode
                  ? BarcodeView(onCode: (code) => Navigator.pop(context, ScanResult.code(code)))
                  : _PhotoPane(picking: picking, onShoot: () => _pick(ImageSource.camera), onGallery: () => _pick(ImageSource.gallery), onTips: _tips, onPhoto: (f) {
                      Sounds.play(Sfx.tap);
                      Navigator.pop(context, ScanResult.photo(f));
                    }),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.mode, required this.onChanged});
  final ScanMode mode;
  final ValueChanged<ScanMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget tab(ScanMode m, IconData icon, String label) {
      final on = m == mode;
      return Expanded(
        child: Material(
          color: on ? lime : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            key: Key(m == ScanMode.photo ? 'scan-tab-photo' : 'scan-tab-code'),
            borderRadius: BorderRadius.circular(14),
            onTap: () => onChanged(m),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 20, color: on ? ink : null),
                const SizedBox(width: 8),
                Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: on ? ink : null)),
              ]),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: dark ? const Color(0xFF1C1C1C) : const Color(0xFFECEAE4), borderRadius: BorderRadius.circular(18)),
      child: Row(children: [
        tab(ScanMode.photo, Icons.photo_camera, tr('Photo')),
        tab(ScanMode.barcode, Icons.qr_code_scanner, tr('Code-barres')),
      ]),
    );
  }
}

class _PhotoPane extends StatefulWidget {
  const _PhotoPane({required this.picking, required this.onShoot, required this.onGallery, required this.onTips, required this.onPhoto});
  final bool picking;
  /// Repli si la caméra intégrée n'est pas disponible : appareil photo du téléphone.
  final VoidCallback onShoot;
  final VoidCallback onGallery;
  final VoidCallback onTips;
  /// Photo prise avec la caméra intégrée.
  final ValueChanged<XFile> onPhoto;

  @override
  State<_PhotoPane> createState() => _PhotoPaneState();
}

class _PhotoPaneState extends State<_PhotoPane> with WidgetsBindingObserver {
  CameraController? _cam;
  bool _starting = false;
  bool _failed = false;
  bool _shooting = false;
  bool _flash = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cam?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // La caméra est rendue au système quand l'app passe en arrière-plan.
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      final c = _cam;
      _cam = null;
      c?.dispose();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed && _cam == null && !_failed) {
      _start();
    }
  }

  Future<void> _start() async {
    if (!ScannerPage.cameraEnabled || _starting) {
      if (!ScannerPage.cameraEnabled) setState(() => _failed = true);
      return;
    }
    _starting = true;
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw Exception('no camera');
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      final c = CameraController(back, ResolutionPreset.high, enableAudio: false);
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _cam = c);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      _starting = false;
    }
  }

  Future<void> _shoot() async {
    final c = _cam;
    if (c == null || !c.value.isInitialized) return widget.onShoot();
    if (_shooting) return;
    setState(() => _shooting = true);
    try {
      final f = await c.takePicture();
      widget.onPhoto(f);
    } catch (_) {
      widget.onShoot();
    } finally {
      if (mounted) setState(() => _shooting = false);
    }
  }

  Future<void> _toggleFlash() async {
    final c = _cam;
    if (c == null) return;
    try {
      await c.setFlashMode(_flash ? FlashMode.off : FlashMode.torch);
      setState(() => _flash = !_flash);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cam = _cam;
    final live = cam != null && cam.value.isInitialized;
    final busy = widget.picking || _shooting;
    return Column(children: [
      // Viseur : l'image de la caméra (ou une assiette dessinée si la caméra manque), avec les coins du cadre.
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: ColoredBox(
            color: inkDeep,
            child: Stack(alignment: Alignment.center, children: [
              if (live)
                Positioned.fill(
                  child: FittedBox(
                    fit: BoxFit.cover,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(
                      // previewSize est en paysage : on l'inverse pour le portrait.
                      width: cam.value.previewSize?.height ?? 720,
                      height: cam.value.previewSize?.width ?? 1280,
                      child: CameraPreview(cam),
                    ),
                  ),
                )
              else if (!_failed)
                const CircularProgressIndicator(color: lime)
              else
                LayoutBuilder(builder: (_, c) {
                  final size = (c.biggest.shortestSide * 0.62).clamp(120.0, 300.0);
                  return Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF161616),
                      border: Border.all(color: const Color(0xFF2A2A2A), width: 10),
                    ),
                    child: Icon(Icons.restaurant, size: size * 0.34, color: lime.withValues(alpha: 0.85)),
                  );
                }),
              for (final a in [Alignment.topLeft, Alignment.topRight, Alignment.bottomLeft, Alignment.bottomRight])
                Align(alignment: a, child: Padding(padding: const EdgeInsets.all(18), child: _Corner(a))),
              if (live)
                Positioned(
                  top: 12,
                  child: IconButton.filled(
                    key: const Key('scan-flash'),
                    tooltip: tr('Lampe'),
                    style: IconButton.styleFrom(backgroundColor: _flash ? lime : Colors.black54, foregroundColor: _flash ? ink : Colors.white),
                    onPressed: _toggleFlash,
                    icon: Icon(_flash ? Icons.flash_on : Icons.flash_off),
                  ),
                ),
              Positioned(
                bottom: 64,
                left: 24,
                right: 24,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(color: lime, borderRadius: BorderRadius.circular(14)),
                    child: Text(tr('Cadre ton assiette de haut, puis touche le déclencheur'), textAlign: TextAlign.center, style: const TextStyle(color: ink, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        IconButton.filledTonal(key: const Key('scan-gallery'), tooltip: tr('Choisir dans la galerie'), iconSize: 26, padding: const EdgeInsets.all(14), onPressed: busy ? null : widget.onGallery, icon: const Icon(Icons.photo_library_outlined)),
        SizedBox(
          width: 84,
          height: 84,
          child: FilledButton(
            key: const Key('scan-shutter'),
            style: FilledButton.styleFrom(backgroundColor: lime, foregroundColor: ink, padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26))),
            onPressed: busy ? null : _shoot,
            child: busy ? const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: ink)) : const Icon(Icons.photo_camera, size: 36),
          ),
        ),
        IconButton.filledTonal(key: const Key('scan-tips'), tooltip: tr('Conseils'), iconSize: 26, padding: const EdgeInsets.all(14), onPressed: widget.onTips, icon: const Icon(Icons.lightbulb_outline)),
      ]),
      const SizedBox(height: 10),
      Text(tr('Vérifie et ajuste avant d\'ajouter à ton journal'), style: t.bodySmall, textAlign: TextAlign.center),
    ]);
  }
}

class _Corner extends StatelessWidget {
  const _Corner(this.a);
  final Alignment a;
  @override
  Widget build(BuildContext context) {
    const side = BorderSide(color: lime, width: 4);
    return SizedBox(
      width: 34,
      height: 34,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: a.y < 0 ? side : BorderSide.none,
            bottom: a.y > 0 ? side : BorderSide.none,
            left: a.x < 0 ? side : BorderSide.none,
            right: a.x > 0 ? side : BorderSide.none,
          ),
        ),
      ),
    );
  }
}
