// Appels de l'API pour les abonnements et paiements des clients.
import 'package:coach212/l10n/l10n.dart';
import 'api.dart';

extension BillingApi on Api {
  // ----- Coach -----
  Future<Map<String, dynamic>> billingOverview() async => await get('/coach/billing') as Map<String, dynamic>;
  Future<void> saveBillingSettings(Map<String, dynamic> s) => put('/coach/billing/settings', s);

  Future<void> createBillingPlan({required String name, required num price, required int months, String description = ''}) =>
      post('/coach/billing/plans', {'name': name, 'price': price, 'months': months, 'description': description});
  Future<void> updateBillingPlan(String id, {required String name, required num price, required int months, String description = ''}) =>
      put('/coach/billing/plans/$id', {'name': name, 'price': price, 'months': months, 'description': description});
  Future<void> deleteBillingPlan(String id) => delete('/coach/billing/plans/$id');

  /// Crée ou modifie l'abonnement d'un client (formule, prix personnalisé, échéance, suspension).
  Future<void> setSubscription(String clientId, Map<String, dynamic> changes) => put('/coach/billing/clients/$clientId', changes);
  Future<void> removeSubscription(String clientId) => delete('/coach/billing/clients/$clientId');

  Future<List<Map<String, dynamic>>> clientPayments(String clientId) async => (await get('/coach/billing/clients/$clientId/payments') as List).cast<Map<String, dynamic>>();
  Future<Map<String, dynamic>> recordPayment(String clientId, {required String method, int? months, num? amount, String? reference, String note = ''}) async =>
      await post('/coach/billing/clients/$clientId/payments', {'method': method, 'months': ?months, 'amount': ?amount, 'reference': ?reference, 'note': note}) as Map<String, dynamic>;
  Future<void> confirmPayment(String id) => post('/coach/billing/payments/$id/confirm');
  Future<void> rejectPayment(String id, {String reason = ''}) => post('/coach/billing/payments/$id/reject', {'reason': reason});
  Future<void> cancelPayment(String id) => post('/coach/billing/payments/$id/cancel');

  /// Relance dans la messagerie ; renvoie le texte, réutilisable pour WhatsApp.
  Future<String> remindClient(String clientId) async => (await post('/coach/billing/clients/$clientId/remind'))['message'] as String;

  // ----- Paiement par carte (Stripe Connect) -----
  /// État du compte Stripe du coach : available (Stripe activé sur Coach212), status (none, incomplete, review, ready).
  Future<Map<String, dynamic>> stripeStatus() async => await get('/coach/stripe') as Map<String, dynamic>;
  /// Crée (une fois) le compte Stripe du coach et renvoie le lien d'inscription Stripe.
  Future<String> connectStripe({String? country}) async => (await post('/coach/stripe/connect', {'country': ?country}))['url'] as String;
  Future<Map<String, dynamic>> refreshStripe() async => await post('/coach/stripe/refresh') as Map<String, dynamic>;
  Future<void> disconnectStripe() => delete('/coach/stripe');
  /// Lien de connexion au tableau de bord Stripe Express du coach (virements reçus).
  Future<String> stripeDashboard() async => (await post('/coach/stripe/dashboard'))['url'] as String;

  // ----- Paiement par carte (CMI, Maroc) -----
  /// État du CMI du coach : available (CMI activé sur Coach212), status (none, test, live), clientId, lastTest…
  Future<Map<String, dynamic>> cmiStatus() async => await get('/coach/cmi') as Map<String, dynamic>;
  /// Enregistre l'identifiant marchand et la clé de hachage (vide = garder la clé déjà enregistrée).
  Future<Map<String, dynamic>> saveCmi({required String clientId, String storeKey = '', required String mode}) async =>
      await put('/coach/cmi', {'clientId': clientId, 'storeKey': storeKey, 'mode': mode}) as Map<String, dynamic>;
  /// Lien vers un paiement d'essai de 10 DH sur la plateforme de test du CMI.
  Future<String> testCmi() async => (await post('/coach/cmi/test'))['url'] as String;
  Future<void> removeCmi() => delete('/coach/cmi');

  // ----- Client -----
  /// Lien de paiement par carte (page CMI ou Stripe Checkout, selon le coach).
  Future<String> subscriptionCheckout({int? months}) async => (await post('/me/subscription/checkout', {'months': ?months}))['url'] as String;
  Future<Map<String, dynamic>> mySubscription() async => await get('/me/subscription') as Map<String, dynamic>;
  Future<void> declarePayment({required String method, String reference = '', String note = ''}) => post('/me/subscription/declare', {'method': method, 'reference': reference, 'note': note});
}

/// Libellés en français.
Map<String, String> get subStateLabels => {'none': tr('Accès libre'), 'active': tr('À jour'), 'due_soon': tr('Échéance proche'), 'grace': tr('En retard'), 'overdue': tr('Impayé'), 'suspended': tr('Suspendu')};

Map<String, String> get paymentMethodLabels => {'virement': tr('Virement'), 'especes': tr('Espèces'), 'cheque': tr('Chèque'), 'cmi': tr('Carte (CMI)'), 'stripe': tr('Carte (Stripe)'), 'autre': tr('Autre')};

String money(num v) {
  final s = v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2).replaceAll('.', ',');
  return '${s.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} DH';
}

String periodLabel(int months) => switch (months) {
  1 => 'mois',
  3 => 'trimestre',
  6 => tr('6 mois'),
  12 => 'an',
  _ => '$months mois',
};
