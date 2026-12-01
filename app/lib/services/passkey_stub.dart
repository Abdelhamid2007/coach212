import 'package:coach212/l10n/l10n.dart';
class Passkeys {
  bool get supported => false;
  Future<Map<String, dynamic>> create(Map<String, dynamic> options) => throw UnsupportedError(tr('Passkeys indisponibles'));
  Future<Map<String, dynamic>> get(Map<String, dynamic> options) => throw UnsupportedError(tr('Passkeys indisponibles'));
}
