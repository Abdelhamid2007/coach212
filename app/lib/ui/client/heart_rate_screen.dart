// Connexion d'un capteur cardio Bluetooth : appareils à proximité, services de l'appareil choisi
// (diagnostic : le service cardio standard 0x180D est-il présent ?) et branchement sur la séance.
import 'dart:async';

import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:universal_ble/universal_ble.dart';

import '../../core/heart_rate.dart';
import '../../services/heart_rate_sensor.dart';
import 'ble_explorer_screen.dart';

/// Ouvre la recherche ; branche l'appareil choisi sur [monitor] s'il expose le cardio standard.
Future<void> openHeartRateScan(BuildContext context, HeartRateMonitor monitor) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => HeartRateScanScreen(monitor: monitor)));

class HeartRateScanScreen extends StatefulWidget {
  const HeartRateScanScreen({super.key, required this.monitor});
  final HeartRateMonitor monitor;
  @override
  State<HeartRateScanScreen> createState() => _HeartRateScanScreenState();
}

class _HeartRateScanScreenState extends State<HeartRateScanScreen> {
  final Map<String, BleDevice> found = {};
  /// Appareils déjà reliés au téléphone (montre connectée à son app, par exemple).
  List<BleDevice> system = [];
  StreamSubscription<BleDevice>? _scan;
  bool scanning = false;
  String? error;
  bool showAll = true;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _scan?.cancel();
    UniversalBle.stopScan().catchError((_) {});
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      error = null;
      found.clear();
    });
    try {
      await UniversalBle.requestPermissions();
    } catch (_) {
      if (mounted) setState(() => error = tr('Autorise « Appareils à proximité » (Bluetooth) pour Coach212 dans les réglages du téléphone, puis réessaie.'));
      return;
    }
    final state = await UniversalBle.getBluetoothAvailabilityState();
    if (state != AvailabilityState.poweredOn) {
      if (mounted) setState(() => error = tr('Le Bluetooth est éteint. Active-le, puis réessaie.'));
      return;
    }
    try {
      system = await UniversalBle.getSystemDevices();
    } catch (_) {
      system = [];
    }
    _scan?.cancel();
    _scan = UniversalBle.scanStream.listen((d) {
      if (!mounted) return;
      setState(() => found[d.deviceId] = d);
    });
    try {
      await UniversalBle.startScan();
      if (mounted) setState(() => scanning = true);
      // Le scan s'arrête tout seul (économie de batterie).
      Future.delayed(const Duration(seconds: 20), _stop);
    } catch (e) {
      if (mounted) setState(() => error = tr('Recherche impossible : $e'));
    }
  }

  Future<void> _stop() async {
    try {
      await UniversalBle.stopScan();
    } catch (_) {}
    if (mounted) setState(() => scanning = false);
  }

  bool _advertisesHr(BleDevice d) => d.services.any(isHeartRateService);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    var list = found.values.toList()
      ..sort((a, b) {
        final h = (_advertisesHr(b) ? 1 : 0) - (_advertisesHr(a) ? 1 : 0);
        if (h != 0) return h;
        final n = ((b.name ?? '').isNotEmpty ? 1 : 0) - ((a.name ?? '').isNotEmpty ? 1 : 0);
        if (n != 0) return n;
        return (b.rssi ?? -200).compareTo(a.rssi ?? -200);
      });
    if (!showAll) list = list.where((d) => (d.name ?? '').isNotEmpty).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Capteur cardio')),
        actions: [
          if (scanning)
            const Padding(padding: EdgeInsets.all(16), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
          else
            IconButton(key: const ValueKey('hr_rescan'), tooltip: tr('Relancer la recherche'), icon: const Icon(Icons.refresh), onPressed: _start),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(tr('Mets ta montre ou ta ceinture cardio au poignet (ou sur la poitrine), allume son mode « partage du cardio » si elle en a un, et approche-la du téléphone.'),
            style: t.bodyMedium),
        const SizedBox(height: 4),
        Text(tr('Touche un appareil pour voir ses services : s\'il a le service cardio standard (0x180D), il peut être branché sur la séance.'),
            style: t.bodySmall),
        if (error != null)
          Card(
            key: const ValueKey('hr_error'),
            color: Theme.of(context).colorScheme.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.bluetooth_disabled),
              title: Text(error!),
              trailing: TextButton(onPressed: _start, child: Text(tr('Réessayer'))),
            ),
          ),
        if (system.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(tr('Déjà reliés au téléphone'), style: t.titleSmall),
          for (final d in system) _tile(d),
        ],
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Text(tr('À proximité (${list.length})'), style: t.titleSmall)),
          FilterChip(
            label: Text(tr('Sans nom aussi')),
            selected: showAll,
            onSelected: (v) => setState(() => showAll = v),
          ),
        ]),
        if (list.isEmpty && error == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(scanning ? tr('Recherche des appareils Bluetooth…') : tr('Aucun appareil trouvé. Relance la recherche.'),
                textAlign: TextAlign.center, style: t.bodySmall),
          ),
        for (final d in list) _tile(d),
      ]),
    );
  }

  Widget _tile(BleDevice d) {
    final hr = _advertisesHr(d);
    final name = (d.name ?? '').isEmpty ? tr('Appareil sans nom') : d.name!;
    return Card(
      key: ValueKey('hr_device_${d.deviceId}'),
      child: ListTile(
        leading: Icon(hr ? Icons.favorite : Icons.bluetooth, color: hr ? Colors.red : null),
        title: Text(name),
        subtitle: Text([
          d.deviceId,
          if (d.rssi != null) '${d.rssi} dBm',
          if (hr) tr('Cardio standard annoncé'),
        ].join(' · ')),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          await _stop();
          if (!mounted) return;
          final used = await Navigator.push<bool>(
              context, MaterialPageRoute(builder: (_) => HeartRateDeviceScreen(device: d, monitor: widget.monitor)));
          if (used == true && mounted) Navigator.pop(context);
        },
      ),
    );
  }
}

/// Diagnostic d'un appareil : connexion, liste de ses services et verdict sur le cardio standard.
class HeartRateDeviceScreen extends StatefulWidget {
  const HeartRateDeviceScreen({super.key, required this.device, required this.monitor});
  final BleDevice device;
  final HeartRateMonitor monitor;
  @override
  State<HeartRateDeviceScreen> createState() => _HeartRateDeviceScreenState();
}

class _HeartRateDeviceScreenState extends State<HeartRateDeviceScreen> {
  List<BleService>? services;
  String? error;
  bool used = false;

  String get id => widget.device.deviceId;
  String get name => (widget.device.name ?? '').isEmpty ? tr('Appareil sans nom') : widget.device.name!;
  bool get hasHr => services?.any((s) => isHeartRateService(s.uuid)) ?? false;

  @override
  void initState() {
    super.initState();
    _inspect();
  }

  @override
  void dispose() {
    // Appareil seulement inspecté : on libère la connexion.
    if (!used) UniversalBle.disconnect(id).catchError((_) {});
    super.dispose();
  }

  Future<void> _inspect() async {
    setState(() {
      services = null;
      error = null;
    });
    try {
      await UniversalBle.connect(id, timeout: const Duration(seconds: 20));
      final s = await UniversalBle.discoverServices(id);
      if (mounted) setState(() => services = s);
    } catch (e) {
      if (mounted) setState(() => error = tr('Connexion impossible : $e'));
    }
  }

  Future<void> _use() async {
    try {
      await widget.monitor.attach(id, widget.device.name);
      used = true;
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = tr('Le capteur n\'envoie pas son cardio : $e'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final s = services;
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(id, style: t.bodySmall),
        const SizedBox(height: 12),
        if (error != null)
          Card(
            color: scheme.errorContainer,
            child: ListTile(
              title: Text(error!),
              subtitle: Text(tr('Si la montre est reliée à son application, ferme cette application ou coupe son Bluetooth, puis réessaie.')),
              trailing: TextButton(onPressed: _inspect, child: Text(tr('Réessayer'))),
            ),
          )
        else if (s == null)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 12),
              Text(tr('Connexion et lecture des services…')),
            ]),
          )
        else ...[
          Card(
            key: const ValueKey('hr_verdict'),
            color: hasHr ? Colors.green.shade100 : scheme.tertiaryContainer,
            child: ListTile(
              leading: Icon(hasHr ? Icons.check_circle : Icons.info_outline, color: hasHr ? Colors.green.shade800 : null),
              title: Text(hasHr ? tr('Cardio standard trouvé (0x180D)') : tr('Pas de cardio standard (0x180D absent)'),
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(hasHr
                  ? tr('Cet appareil peut envoyer ton cardio en direct pendant la séance.')
                  : tr('Cet appareil parle seulement à sa propre application : il ne peut pas être branché directement. Piste : son application envoie-t-elle le cardio vers Health Connect ?')),
            ),
          ),
          if (hasHr)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: FilledButton.icon(
                key: const ValueKey('hr_use'),
                icon: const Icon(Icons.favorite),
                label: Text(tr('Utiliser ce capteur pendant la séance')),
                onPressed: _use,
              ),
            ),
          if (!hasHr)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: OutlinedButton.icon(
                key: const ValueKey('hr_explore'),
                icon: const Icon(Icons.manage_search),
                label: Text(tr('Explorer les signaux de la montre (avancé)')),
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => BleExplorerScreen(deviceId: id, name: name, services: s))),
              ),
            ),
          const SizedBox(height: 8),
          Text(tr('Services de l\'appareil (${s.length})'), style: t.titleSmall),
          for (final sv in s)
            ExpansionTile(
              key: ValueKey('hr_service_${sv.uuid}'),
              tilePadding: EdgeInsets.zero,
              leading: Icon(isHeartRateService(sv.uuid) ? Icons.favorite : Icons.settings_input_antenna,
                  color: isHeartRateService(sv.uuid) ? Colors.red : null),
              title: Text(serviceName(sv.uuid) ?? tr('Service propriétaire')),
              subtitle: Text('0x${shortUuid(sv.uuid).toUpperCase()}', style: t.bodySmall),
              children: [
                for (final c in sv.characteristics)
                  ListTile(
                    dense: true,
                    title: Text('0x${shortUuid(c.uuid).toUpperCase()}'),
                    subtitle: Text(c.properties.map((p) => p.name).join(', ')),
                  ),
              ],
            ),
        ],
      ]),
    );
  }
}
