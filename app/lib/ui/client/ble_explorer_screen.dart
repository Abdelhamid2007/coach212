// Exploration d'une montre au Bluetooth propriétaire : écoute de tous ses signaux, lecture, envoi
// d'octets, et repérage du cardio dans les trames (valeur affichée sur la montre). Outil de diagnostic.
import 'dart:async';

import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:universal_ble/universal_ble.dart';

import '../../core/heart_rate.dart';

class _Line {
  _Line(this.at, this.kind, this.char, this.data);
  final DateTime at;
  /// « ← » reçu, « → » envoyé, « R » lu, « ! » erreur.
  final String kind;
  final String char;
  final List<int> data;
  String? note;
}

class BleExplorerScreen extends StatefulWidget {
  const BleExplorerScreen({super.key, required this.deviceId, required this.name, required this.services});
  final String deviceId;
  final String name;
  final List<BleService> services;
  @override
  State<BleExplorerScreen> createState() => _BleExplorerScreenState();
}

class _BleExplorerScreenState extends State<BleExplorerScreen> {
  final lines = <_Line>[];
  final subs = <StreamSubscription>[];
  final subscribed = <String>[];
  bool listening = false;
  final bpmCtrl = TextEditingController();
  final hexCtrl = TextEditingController();
  (BleService, BleCharacteristic)? target;

  String get id => widget.deviceId;

  /// Services réservés à Android (clavier HID : permission système) ou sans intérêt : jamais écoutés.
  static const _skipped = {'1812', '1801'};

  /// Une opération en cours (lecture, abonnements) : les boutons attendent, sinon Android répond « busy ».
  bool busy = false;

  Iterable<(BleService, BleCharacteristic)> _chars(bool Function(BleCharacteristic) test) sync* {
    for (final s in widget.services) {
      if (_skipped.contains(shortUuid(s.uuid))) continue;
      for (final c in s.characteristics) {
        if (test(c)) yield (s, c);
      }
    }
  }

  List<(BleService, BleCharacteristic)> get _writable => _chars((c) =>
      c.properties.contains(CharacteristicProperty.write) || c.properties.contains(CharacteristicProperty.writeWithoutResponse)).toList();

  /// Liaison avec l'appareil (null : pas encore vérifiée).
  bool? connected;
  StreamSubscription<bool>? _link;

  @override
  void initState() {
    super.initState();
    final w = _writable;
    if (w.isNotEmpty) target = w.first;
    _link = UniversalBle.connectionStream(id).listen((on) {
      if (!mounted) return;
      if (!on && connected == true) _log('!', '-', const [], note: tr('Connexion perdue'));
      setState(() {
        connected = on;
        // Les abonnements tombent avec la connexion : il faudra réécouter.
        if (!on) {
          listening = false;
          subscribed.clear();
        }
      });
    });
    _ensureConnected();
  }

  /// Reconnecte l'appareil si la liaison est tombée (sinon : « Unknown deviceId »).
  Future<bool> _ensureConnected() async {
    try {
      if (await UniversalBle.getConnectionState(id) == BleConnectionState.connected) {
        if (mounted) setState(() => connected = true);
        return true;
      }
      _log('!', '-', const [], note: tr('Connexion à l\'appareil…'));
      await UniversalBle.connect(id, timeout: const Duration(seconds: 20));
      await UniversalBle.discoverServices(id);
      if (mounted) setState(() => connected = true);
      _log('!', '-', const [], note: tr('Connecté'));
      return true;
    } catch (e) {
      if (mounted) setState(() => connected = false);
      _log('!', '-', const [], note: tr('Connexion impossible : $e'));
      return false;
    }
  }

  @override
  void dispose() {
    for (final s in subs) {
      s.cancel();
    }
    _link?.cancel();
    bpmCtrl.dispose();
    hexCtrl.dispose();
    super.dispose();
  }

  void _log(String kind, String char, List<int> data, {String? note}) {
    if (!mounted) return;
    setState(() {
      lines.insert(0, _Line(DateTime.now(), kind, shortUuid(char), data)..note = note);
      if (lines.length > 400) lines.removeLast();
    });
  }

  /// Écoute toutes les caractéristiques qui envoient des notifications ou des indications.
  Future<void> _listen() async {
    setState(() {
      listening = true;
      busy = true;
    });
    if (!await _ensureConnected()) {
      if (mounted) setState(() => listening = busy = false);
      return;
    }
    for (final s in subs) {
      await s.cancel();
    }
    subs.clear();
    subscribed.clear();
    for (final (s, c) in _chars((c) =>
        c.properties.contains(CharacteristicProperty.notify) || c.properties.contains(CharacteristicProperty.indicate))) {
      subs.add(UniversalBle.characteristicValueStream(id, c.uuid, serviceId: s.uuid).listen((v) => _log('←', c.uuid, v)));
      try {
        if (c.properties.contains(CharacteristicProperty.notify)) {
          await UniversalBle.subscribeNotifications(id, s.uuid, c.uuid);
        } else {
          await UniversalBle.subscribeIndications(id, s.uuid, c.uuid);
        }
        subscribed.add(shortUuid(c.uuid));
      } catch (e) {
        _log('!', c.uuid, const [], note: '$e');
      }
    }
    if (mounted) setState(() => busy = false);
    _log('!', '-', const [], note: tr('À l\'écoute de ${subscribed.length} signaux : lance une mesure du cardio sur la montre.'));
  }

  /// Lit une fois toutes les caractéristiques lisibles.
  Future<void> _readAll() async {
    setState(() => busy = true);
    try {
      if (await _ensureConnected()) await _readEach();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _readEach() async {
    for (final (s, c) in _chars((c) => c.properties.contains(CharacteristicProperty.read))) {
      try {
        _log('R', c.uuid, await UniversalBle.read(id, s.uuid, c.uuid));
      } catch (e) {
        _log('!', c.uuid, const [], note: '$e');
      }
    }
  }

  Future<void> _send() async {
    final t = target;
    final bytes = parseHex(hexCtrl.text);
    if (t == null || bytes == null) {
      _log('!', t?.$2.uuid ?? '-', const [], note: tr('Octets invalides (ex. : AB 01 FF)'));
      return;
    }
    final (s, c) = t;
    if (!await _ensureConnected()) return;
    try {
      await UniversalBle.write(id, s.uuid, c.uuid, Uint8List.fromList(bytes),
          withoutResponse: !c.properties.contains(CharacteristicProperty.write));
      _log('→', c.uuid, bytes);
    } catch (e) {
      _log('!', c.uuid, bytes, note: '$e');
    }
  }

  String _text() {
    final b = StringBuffer('${widget.name} ${widget.deviceId}\n');
    for (final s in widget.services) {
      b.writeln('S ${s.uuid}');
      for (final c in s.characteristics) {
        b.writeln('  C ${c.uuid} ${c.properties.map((p) => p.name).join(',')}');
      }
    }
    for (final l in lines.reversed) {
      final t = l.at.toIso8601String().substring(11, 23);
      b.writeln('$t ${l.kind} ${l.char} ${hexBytes(l.data)}${l.note != null ? ' ${l.note}' : ''}');
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final bpm = int.tryParse(bpmCtrl.text.trim());
    final writable = _writable;
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Explorer ${widget.name}')),
          Text(
            connected == null ? '…' : (connected! ? tr('Connecté') : tr('Déconnecté')),
            key: const ValueKey('ble_link'),
            style: TextStyle(fontSize: 12, color: connected == false ? Colors.red : Colors.green),
          ),
        ]),
        actions: [
          IconButton(
            key: const ValueKey('ble_copy'),
            tooltip: tr('Copier le journal'),
            icon: const Icon(Icons.copy),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _text()));
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Journal copié : colle-le dans la discussion.'))));
            },
          ),
          IconButton(tooltip: tr('Effacer'), icon: const Icon(Icons.delete_outline), onPressed: () => setState(lines.clear)),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (connected == false)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton.icon(
                  key: const ValueKey('ble_reconnect'),
                  icon: const Icon(Icons.bluetooth_searching),
                  label: Text(tr('Reconnecter')),
                  onPressed: _ensureConnected,
                ),
              ),
            Text(tr('1. Touche « Écouter ». 2. Lance une mesure du cardio sur la montre. 3. Tape le chiffre affiché sur la montre : les trames qui le contiennent passent en vert. 4. Copie le journal et envoie-le.'),
                style: t.bodySmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              FilledButton.icon(
                key: const ValueKey('ble_listen'),
                icon: const Icon(Icons.hearing),
                label: Text(listening ? tr('À l\'écoute (${subscribed.length})') : tr('Écouter')),
                onPressed: listening || busy ? null : _listen,
              ),
              OutlinedButton(key: const ValueKey('ble_read'), onPressed: busy ? null : _readAll, child: Text(tr('Tout lire'))),
              SizedBox(
                width: 130,
                child: TextField(
                  key: const ValueKey('ble_bpm'),
                  controller: bpmCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: tr('BPM montre'), isDense: true),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ]),
            if (writable.isNotEmpty)
              Row(children: [
                Expanded(
                  child: DropdownButton<int>(
                    isExpanded: true,
                    value: target == null ? 0 : writable.indexWhere((w) => w.$2.uuid == target!.$2.uuid).clamp(0, writable.length - 1),
                    items: [
                      for (var i = 0; i < writable.length; i++)
                        DropdownMenuItem(value: i, child: Text('→ ${shortUuid(writable[i].$2.uuid)}', overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (i) => setState(() => target = writable[i ?? 0]),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(key: const ValueKey('ble_hex'), controller: hexCtrl, decoration: InputDecoration(labelText: tr('Octets (hex)'), isDense: true)),
                ),
                IconButton(key: const ValueKey('ble_send'), tooltip: tr('Envoyer'), icon: const Icon(Icons.send), onPressed: _send),
              ]),
          ]),
        ),
        const Divider(),
        Expanded(
          child: lines.isEmpty
              ? Center(child: Text(tr('Aucun signal pour l\'instant.'), style: t.bodySmall))
              : ListView.builder(
                  itemCount: lines.length,
                  itemBuilder: (context, i) {
                    final l = lines[i];
                    final hits = bpm == null ? const <int>[] : bpmPositions(l.data, bpm);
                    return Container(
                      color: hits.isNotEmpty ? Colors.green.withValues(alpha: 0.25) : null,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                      child: Text(
                        '${l.at.toIso8601String().substring(11, 19)} ${l.kind} ${l.char.length > 8 ? l.char.substring(0, 8) : l.char}  ${hexBytes(l.data)}'
                        '${hits.isNotEmpty ? '  ❤ #${hits.join(',#')}' : ''}${l.note != null ? '  ${l.note}' : ''}',
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
