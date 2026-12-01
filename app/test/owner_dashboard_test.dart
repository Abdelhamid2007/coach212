import 'dart:convert';

import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/ui/admin/owner_dashboard.dart';
import 'package:coach212/ui/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

List<Map<String, dynamic>> _series(int n) => [
      for (var i = 0; i < n; i++)
        {'day': '2026-11-${(i + 1).toString().padLeft(2, '0')}', 'signups': i % 3, 'active': 4 + i % 5, 'revenueDh': i == n - 1 ? 79 : 0, 'aiChatDh': 0.12, 'aiPhotoDh': 0.3, 'aiCoachDh': i % 7 == 0 ? 0.8 : 0},
    ];

void main() {
  testWidgets('tableau de bord : indicateurs, coût IA, fiche et blocage', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var blocked = false;
    final calls = <String>[];
    final mock = MockClient((req) async {
      final path = req.url.path;
      calls.add('${req.method} $path');
      Object body;
      if (path == '/admin/owner/summary') {
        body = {
          'today': '2026-11-30', 'days': 30, 'month': '2026-11',
          'budget': {'capDh': 25, 'usdMad': 10, 'defaultCapDh': 25},
          'models': {'choices': ['claude-opus-5-5', 'claude-sonnet-5-5', 'claude-haiku-5-5'], 'chat': 'claude-sonnet-5-5', 'photo': 'claude-sonnet-5-5', 'coach': 'claude-opus-5-5'}, 'prices': {'month': 79, 'year': 699},
          'kpis': {'clients': 42, 'newClients': 12, 'dau': 9, 'wau': 21, 'mau': 30, 'trial': 15, 'paid': 18, 'expired': 8, 'blocked': 1, 'coaches': 0,
            'mrrDh': 1422, 'revenuePeriodDh': 1580, 'revenueTotalDh': 4100, 'aiCostPeriodDh': 140.5, 'aiCostMonthDh': 132.2, 'aiCostPerPaidDh': 7.34,
            'conversionPct': 42.9, 'usersOverCap': 1, 'usersNearCap': 2, 'passwordRequests': 0},
          'funnel': [{'step': 'signup', 'n': 42}, {'step': 'onboarded', 'n': 38}, {'step': 'active30', 'n': 30}, {'step': 'paid', 'n': 18}],
          'aiByKind': {'chat': {'calls': 300, 'costDh': 40, 'inputTokens': 900000, 'outputTokens': 80000}, 'photo': {'calls': 120, 'costDh': 60, 'inputTokens': 500000, 'outputTokens': 90000}, 'coach': {'calls': 20, 'costDh': 40.5, 'inputTokens': 300000, 'outputTokens': 100000}},
          'topAiUsers': [{'id': 'u1', 'name': 'Salma', 'email': 's@t.ma', 'calls': 80, 'costDh': 26, 'capPct': 104}],
          'statusSplit': {'trial': 15, 'paid': 18, 'expired': 8, 'blocked': 1}, 'langs': {'fr': 30, 'dar': 12},
          'series': _series(30),
        };
      } else if (path == '/admin/owner/users') {
        body = {'total': 1, 'page': 0, 'pageSize': 50, 'capDh': 25, 'users': [
          {'id': 'u1', 'name': 'Salma', 'email': 's@t.ma', 'role': 'client', 'createdAt': '2026-11-02 10:00:00', 'lastActive': null, 'status': blocked ? 'blocked' : 'paid', 'lang': 'fr', 'accessUntil': '2026-12-02', 'aiCostMonthDh': 26, 'blockedReason': null},
        ]};
      } else if (path == '/admin/owner/users/u1') {
        body = {'id': 'u1', 'name': 'Salma', 'email': 's@t.ma', 'role': 'client', 'createdAt': '2026-11-02 10:00:00', 'lang': 'fr', 'status': blocked ? 'blocked' : 'paid', 'isAdmin': false,
          'blockedAt': blocked ? '2026-11-30 10:00:00' : null, 'blockedReason': blocked ? 'Abus' : null,
          'plan': {'trialUntil': '2026-11-08', 'paidUntil': '2026-12-02', 'accessUntil': '2026-12-02', 'active': true, 'paid': true},
          'ai': {'monthCostDh': 26, 'capDh': 25, 'byKind': {'chat': 60, 'photo': 18, 'coach': 2}, 'series': [for (final s in _series(30)) {'day': s['day'], 'costDh': 0.8}]},
          'activity': {'food': 40, 'session': 8},
          'orders': [{'id': 'o1', 'provider': 'cmi', 'months': 1, 'amountDh': 79, 'status': 'paid', 'test': false, 'createdAt': '2026-11-02 10:00:00', 'completedAt': null, 'paidUntil': '2026-12-02'}]};
      } else if (path == '/admin/owner/users/u1/block') {
        blocked = true;
        body = {'ok': true};
      } else if (path == '/admin/owner/payments') {
        body = {'page': 0, 'more': false, 'payments': []};
      } else {
        return http.Response('{"error":"inconnu"}', 404);
      }
      return http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: {'content-type': 'application/json'});
    });
    final session = AppSession(Api(client: mock, baseUrl: 'http://api'));
    await tester.pumpWidget(AppScope(session: session, child: const MaterialApp(home: OwnerDashboard())));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.text('42'), findsOneWidget);
    expect(find.text('1422 DH'), findsOneWidget);
    expect(find.text('1 client(s) au plafond IA'), findsOneWidget);
    expect(find.text('Utilisateurs actifs et inscriptions'), findsOneWidget);

    // Onglet IA : coût par fonction et plus gros consommateur.
    await tester.tap(find.text('IA et coûts'));
    await tester.pumpAndSettle();
    expect(find.text('132,20 DH'), findsNothing); // ≥ 10 DH : arrondi
    expect(find.text('132 DH'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('104 % du plafond'), 300, scrollable: find.descendant(of: find.byKey(const Key('owner-ai-list')), matching: find.byType(Scrollable)).first);
    expect(find.text('Salma'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('owner-models-save')), 300, scrollable: find.descendant(of: find.byKey(const Key('owner-ai-list')), matching: find.byType(Scrollable)).first);
    expect(find.text('Le plus puissant (Opus)'), findsOneWidget);

    // Onglet Utilisateurs : fiche puis blocage.
    await tester.tap(find.text('Utilisateurs'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('owner-user-u1')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('Abonné jusqu\'au 2026-12-02'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('owner-block')), 300, scrollable: find.descendant(of: find.byKey(const Key('owner-user-detail')), matching: find.byType(Scrollable)).first);
    await tester.ensureVisible(find.byKey(const Key('owner-block')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('owner-block')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('owner-block-reason')), 'Abus');
    await tester.tap(find.byKey(const Key('owner-block-confirm')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /admin/owner/users/u1/block'));
    expect(find.text('Bloqué depuis le 2026-11-30'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('owner-unblock')), 300, scrollable: find.descendant(of: find.byKey(const Key('owner-user-detail')), matching: find.byType(Scrollable)).first);
    expect(find.byKey(const Key('owner-unblock')), findsOneWidget);
  });
}
