class WebPush {
  bool get supported => false;
  bool get isIos => false;
  bool get standalone => false;
  String get permission => 'denied';
  Future<Map<String, dynamic>?> subscribe(String vapidKey) async => null;
  Future<Map<String, dynamic>?> current() async => null;
  Future<String?> unsubscribe() async => null;
}
