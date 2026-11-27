// Tests de l'application : les KPI recalculés par l'application sont ceux de l'entrepôt,
// et les zones confidentielles ne s'ouvrent qu'à l'équipe data.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:port_performance/data.dart';
import 'package:port_performance/pages.dart';
import 'package:port_performance/sea.dart';

void main() {
  final data = AppData.parse(File('assets/dashboard_data.json').readAsStringSync());

  test('KPI identiques au MART', () {
    final k = Kpi.of(data.calls);
    expect(k.calls, 260);
    expect(k.moves, 122884);
    expect(k.wait, closeTo(0.89, 0.005));
    expect(k.quay, closeTo(23.42, 0.005));
    expect(k.turnaround, closeTo(24.32, 0.005));
    expect(k.mph, closeTo(20.18, 0.005)); // total sur total
    expect(k.mpc, closeTo(10.45, 0.005)); // mouvements par grue et par heure
    expect(k.pctWaiting, closeTo(20.0, 0.05));
  });

  test('filtres', () {
    expect(Kpi.of(data.filtered(const Filters(berth: 'B4'))).calls, 78);
    final gulf = Kpi.of(data.filtered(const Filters(service: 'GULF')));
    expect(gulf.calls, 62);
    expect(gulf.mph, closeTo(17.91, 0.005));
    final cranes = data.groupBy(data.calls, (c) => c['cranes'] as int);
    expect([cranes[1]!.calls, cranes[2]!.calls, cranes[3]!.calls], [103, 129, 28]);
  });

  test('qualité : 29 contrôles OK, 9 violations dans la copie abîmée', () {
    expect(data.rules.length, 29);
    expect(data.rules.every((r) => r['failed'] == 0), true);
    expect(data.checks.every((c) => c['status'] == 'OK'), true);
    expect(data.testLines.length, 9);
    expect(data.testLines.map((l) => l['rule']).toSet().length, 7); // les 7 règles se déclenchent
  });

  testWidgets('les zones confidentielles sont réservées à l\'équipe data', (tester) async {
    still = true;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    for (final role in roles) {
      await tester.pumpWidget(MaterialApp(home: Shell(data: data, role: role)));
      await tester.pump();
      expect(find.text('Tableau de bord'), findsOneWidget);
      expect(find.text('Règles'), role.confidential ? findsOneWidget : findsNothing, reason: role.id);
      expect(find.text('Traçabilité'), role.confidential ? findsOneWidget : findsNothing, reason: role.id);
    }
  });
}
