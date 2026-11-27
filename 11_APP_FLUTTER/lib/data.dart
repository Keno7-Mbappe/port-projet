// Données de l'application : lecture du JSON exporté depuis l'entrepôt, filtres et calcul des KPI.
// Les formules sont celles du MART (04_ETL/sql/mart_kpi.sql) : ratios en total sur total.
import 'dart:convert';

typedef Rec = Map<String, dynamic>;

const months = ['', 'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];

/// Comptes de démonstration : les mêmes rôles que l'application web Django.
class Role {
  final String id, label, password, scope;
  final bool confidential;
  const Role(this.id, this.label, this.password, this.scope, this.confidential);
}

const roles = [
  Role('direction', 'Direction des opérations', 'Direction2026', 'Tableau de bord et qualité', false),
  Role('analyste', 'Analyste', 'Analyste2026', 'Tableau de bord et qualité', false),
  Role('data', 'Équipe data', 'Data2026', 'Tout, y compris les zones confidentielles', true),
];

class Filters {
  final String? service, berth;
  final int? month;
  const Filters({this.service, this.berth, this.month});
  bool get active => service != null || berth != null || month != null;
  bool keep(Rec c) =>
      (service == null || c['service'] == service) && (berth == null || c['berth'] == berth) && (month == null || c['month'] == month);
}

/// Les indicateurs d'un ensemble d'escales.
class Kpi {
  final int calls, moves, waiting;
  final double wait, quay, turnaround, mph, mpc, pctWaiting, waitIfWaiting, cranes;
  const Kpi(this.calls, this.moves, this.waiting, this.wait, this.quay, this.turnaround, this.mph, this.mpc, this.pctWaiting,
      this.waitIfWaiting, this.cranes);

  factory Kpi.of(Iterable<Rec> rows) {
    var n = 0, moves = 0, wait = 0, quay = 0, craneHours = 0, cranes = 0, waiting = 0, waitOfWaiting = 0;
    for (final c in rows) {
      n++;
      moves += c['moves'] as int;
      wait += c['wait'] as int;
      quay += c['quay'] as int;
      cranes += c['cranes'] as int;
      craneHours += (c['cranes'] as int) * (c['quay'] as int);
      if ((c['wait'] as int) > 0) {
        waiting++;
        waitOfWaiting += c['wait'] as int;
      }
    }
    double div(num a, num b) => b == 0 ? 0 : a / b;
    return Kpi(n, moves, waiting, div(wait, n), div(quay, n), div(wait + quay, n), div(moves, quay), div(moves, craneHours),
        100 * div(waiting, n), div(waitOfWaiting, waiting), div(cranes, n));
  }
}

class AppData {
  final Rec raw;
  AppData(this.raw);
  factory AppData.parse(String json) => AppData(jsonDecode(json) as Rec);

  List<Rec> list(String key) => (raw[key] as List).cast<Rec>();
  Rec get meta => raw['meta'] as Rec;
  List<Rec> get calls => list('calls');
  List<Rec> get rules => list('rules');
  List<Rec> get checks => list('checks');
  List<Rec> get berths => list('berths');
  List<Rec> get runs => list('runs');
  List<Rec> get testLines => raw['test'] == null ? [] : ((raw['test'] as Rec)['lines'] as List).cast<Rec>();

  List<String> get services => (calls.map((c) => c['service'] as String).toSet().toList()..sort());
  List<String> get berthIds => (calls.map((c) => c['berth'] as String).toSet().toList()..sort());
  List<int> get monthNums => (calls.map((c) => c['month'] as int).toSet().toList()..sort());

  List<Rec> filtered(Filters f) => calls.where(f.keep).toList();
  Rec? call(String id) {
    for (final c in calls) {
      if (c['id'] == id) return c;
    }
    return null;
  }

  /// Regroupe des escales selon une clé et calcule les KPI de chaque groupe.
  Map<T, Kpi> groupBy<T>(List<Rec> rows, T Function(Rec) key) {
    final groups = <T, List<Rec>>{};
    for (final c in rows) {
      groups.putIfAbsent(key(c), () => []).add(c);
    }
    return groups.map((k, v) => MapEntry(k, Kpi.of(v)));
  }
}

/// Nombre à la française : virgule décimale, espace des milliers.
String fr(num v, [int d = 0]) {
  final s = v.toStringAsFixed(d).split('.');
  final b = StringBuffer();
  final digits = s[0].replaceFirst('-', '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) b.write(' ');
    b.write(digits[i]);
  }
  return (v < 0 ? '-' : '') + b.toString() + (d > 0 ? ',${s[1]}' : '');
}
