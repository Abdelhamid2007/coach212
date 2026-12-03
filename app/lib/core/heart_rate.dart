// Cardio en direct pendant la séance : lecture du profil Bluetooth standard « Heart Rate »
// (service 0x180D, mesure 0x2A37) et statistiques de la séance. Sans dépendance Bluetooth : testé.

/// Service Bluetooth standard de fréquence cardiaque.
const kHeartRateService = '180d';

/// Caractéristique « Heart Rate Measurement » (notifications).
const kHeartRateMeasurement = '2a37';

/// Identifiant court (« 180d ») d'un UUID Bluetooth, court ou complet
/// (« 0000180D-0000-1000-8000-00805F9B34FB »). Les UUID propriétaires restent entiers.
String shortUuid(String uuid) {
  final u = uuid.toLowerCase().trim();
  final full = RegExp(r'^0000([0-9a-f]{4})-0000-1000-8000-00805f9b34fb$').firstMatch(u);
  if (full != null) return full.group(1)!;
  if (RegExp(r'^[0-9a-f]{4}$').hasMatch(u)) return u;
  if (RegExp(r'^0000[0-9a-f]{4}$').hasMatch(u)) return u.substring(4);
  return u;
}

/// Vrai si l'UUID est celui du service cardio standard.
bool isHeartRateService(String uuid) => shortUuid(uuid) == kHeartRateService;

/// Nom lisible des services Bluetooth courants (diagnostic), null si inconnu.
String? serviceName(String uuid) => const {
      '1800': 'Generic Access',
      '1801': 'Generic Attribute',
      '180a': 'Device Information',
      '180d': 'Heart Rate',
      '180f': 'Battery',
      '1814': 'Running Speed and Cadence',
      '1816': 'Cycling Speed and Cadence',
      '1818': 'Cycling Power',
      '181c': 'User Data',
      '1826': 'Fitness Machine',
      'fe59': 'Nordic DFU',
      'fee7': 'Tencent / WeChat',
      'fee0': 'Xiaomi / Mi Band',
      'fee1': 'Xiaomi / Mi Band',
    }[shortUuid(uuid)];

/// Décode une mesure 0x2A37 : renvoie les battements par minute, null si la trame est invalide.
/// Octet 0 = drapeaux ; bit 0 : valeur sur 16 bits (little endian) au lieu de 8.
int? parseHeartRate(List<int> data) {
  if (data.isEmpty) return null;
  final wide = data[0] & 0x01 == 1;
  if (wide) {
    if (data.length < 3) return null;
    return data[1] | (data[2] << 8);
  }
  if (data.length < 2) return null;
  return data[1];
}

/// Une valeur plausible pour un humain à l'effort ou au repos.
bool plausibleBpm(int bpm) => bpm >= 30 && bpm <= 230;

/// Moyenne, minimum et maximum du cardio pendant la séance.
class HeartRateStats {
  int _sum = 0;
  int count = 0;
  int? min;
  int? max;
  int? last;

  void add(int bpm) {
    if (!plausibleBpm(bpm)) return;
    last = bpm;
    _sum += bpm;
    count++;
    if (min == null || bpm < min!) min = bpm;
    if (max == null || bpm > max!) max = bpm;
  }

  int? get average => count == 0 ? null : (_sum / count).round();

  /// Gardé avec la séance (null si aucune mesure).
  Map<String, dynamic>? toJson() =>
      count == 0 ? null : {'avg': average, 'min': min, 'max': max, 'samples': count};

  /// Reprise d'une séance laissée en cours.
  void restore(Map? j) {
    if (j == null) return;
    final n = (j['samples'] as num?)?.toInt() ?? 0;
    final avg = (j['avg'] as num?)?.toInt();
    if (n <= 0 || avg == null) return;
    count = n;
    _sum = avg * n;
    min = (j['min'] as num?)?.toInt();
    max = (j['max'] as num?)?.toInt();
  }
}

/// Zone d'effort (en % de la fréquence max estimée : 220 − âge), de 1 à 5 ; null sans âge.
int? heartRateZone(int bpm, int? age) {
  if (age == null || age <= 0) return null;
  final pct = bpm / (220 - age);
  if (pct < 0.6) return 1;
  if (pct < 0.7) return 2;
  if (pct < 0.8) return 3;
  if (pct < 0.9) return 4;
  return 5;
}

/// Octets en hexadécimal : « 0A FF 48 ».
String hexBytes(List<int> data) => data.map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase()).join(' ');

/// « 0a ff 48 », « 0AFF48 » ou « 0x0A,0xFF » → octets ; null si le texte n'est pas de l'hexadécimal.
List<int>? parseHex(String text) {
  final clean = text.replaceAll(RegExp(r'0x', caseSensitive: false), '').replaceAll(RegExp(r'[\s,;:-]'), '');
  if (clean.isEmpty || clean.length.isOdd || !RegExp(r'^[0-9a-fA-F]+$').hasMatch(clean)) return null;
  return [for (var i = 0; i < clean.length; i += 2) int.parse(clean.substring(i, i + 2), radix: 16)];
}

/// Positions des octets égaux au cardio affiché sur la montre (±[tolerance]) : la piste pour décoder la trame.
List<int> bpmPositions(List<int> data, int bpm, {int tolerance = 1}) =>
    [for (var i = 0; i < data.length; i++) if ((data[i] - bpm).abs() <= tolerance) i];
