// Les écrans : connexion, tableau de bord, qualité, règles métier, traçabilité.
// Les deux derniers sont des zones confidentielles : seule l'équipe data les voit (matrice d'accès du chapitre 7).
import 'package:flutter/material.dart';
import 'charts.dart';
import 'data.dart';
import 'main.dart';
import 'sea.dart';

// ----------------------------------------------------------------------------- briques communes
class Panel extends StatelessWidget {
  final String title;
  final String? note;
  final Widget child;
  const Panel({super.key, required this.title, this.note, required this.child});
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontFamily: wide, fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
            if (note != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text(note!, style: Theme.of(context).textTheme.bodySmall)),
            const SizedBox(height: 14),
            child,
          ]),
        ),
      );
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  const Pill(this.text, this.color, {super.key});
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(7)),
      child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)));
}

const okGreen = Color(0xFF15803D);

Widget banner(BuildContext context, IconData icon, Color color, String strong, String text) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withValues(alpha: 0.35))),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: color),
      const SizedBox(width: 10),
      Expanded(child: Text.rich(TextSpan(children: [TextSpan(text: '$strong ', style: TextStyle(fontWeight: FontWeight.w800, color: color)), TextSpan(text: text)]))),
    ]));

List<Widget> revealed(List<Widget> children) =>
    [for (var i = 0; i < children.length; i++) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: Reveal(index: i, child: children[i]))];

// ----------------------------------------------------------------------------- connexion
class LoginPage extends StatefulWidget {
  final AppData data;
  const LoginPage({super.key, required this.data});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final user = TextEditingController(), pass = TextEditingController();
  String? error;

  void submit() {
    for (final r in roles) {
      final login = r.id == 'data' ? 'data' : r.id;
      if (user.text.trim().toLowerCase() == login && pass.text == r.password) {
        Navigator.of(context).pushReplacement(FadeRoute(Shell(data: widget.data, role: r)));
        return;
      }
    }
    setState(() => error = 'Identifiant ou mot de passe incorrect.');
  }

  @override
  Widget build(BuildContext context) {
    final k = Kpi.of(widget.data.calls);
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        SeaHeader(
            height: 250,
            title: 'Suivi des escales',
            subtitle: 'Mesurer, contrôler, décider.\n${k.calls} escales · ${fr(k.moves)} mouvements de grue · ${widget.data.rules.length} contrôles de qualité',
            trailing: const Padding(padding: EdgeInsets.only(right: 8, top: 4), child: ContainerMark(size: 38))),
        ...revealed([
          Panel(
              title: 'Connexion',
              note: "L'accès dépend de votre rôle : la matrice d'accès du projet est appliquée dans l'application.",
              child: Column(children: [
                TextField(controller: user, decoration: const InputDecoration(labelText: 'Identifiant', border: OutlineInputBorder()), textInputAction: TextInputAction.next),
                const SizedBox(height: 12),
                TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Mot de passe', border: OutlineInputBorder()), onSubmitted: (_) => submit()),
                if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, style: const TextStyle(color: Color(0xFFB42318), fontWeight: FontWeight.w600))),
                const SizedBox(height: 14),
                SizedBox(width: double.infinity, height: 48, child: FilledButton(onPressed: submit, child: const Text('Se connecter'))),
              ])),
          Panel(
              title: 'Comptes de démonstration',
              note: 'Laboratoire seulement. Un appui remplit le formulaire.',
              child: Column(children: [
                for (final r in roles)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Theme.of(context).dividerColor)),
                        leading: Icon(r.confidential ? Icons.lock_outline : (r.id == 'direction' ? Icons.speed : Icons.show_chart), color: Theme.of(context).colorScheme.primary),
                        title: Text(r.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(r.scope),
                        onTap: () => setState(() {
                              user.text = r.id;
                              pass.text = r.password;
                              error = null;
                            })),
                  ),
              ])),
        ]),
      ]),
    );
  }
}

// ----------------------------------------------------------------------------- coquille : barre de navigation, marée entre les écrans
class Shell extends StatefulWidget {
  final AppData data;
  final Role role;
  final int startTab;
  const Shell({super.key, required this.data, required this.role, this.startTab = 0});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  late int tab = widget.startTab.clamp(0, widget.role.confidential ? 3 : 1);
  String traceId = 'CALL00001';

  void openTrace(String id) {
    if (!widget.role.confidential) return;
    setState(() {
      traceId = id;
      tab = 3;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.findAncestorStateOfType<PortAppState>();
    final actions = Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(tooltip: 'Thème clair ou sombre', icon: const Icon(Icons.brightness_6_outlined, color: Colors.white), onPressed: app?.toggleTheme),
      IconButton(
          tooltip: 'Se déconnecter (${widget.role.label})',
          icon: const Icon(Icons.logout, color: Colors.white),
          onPressed: () => Navigator.of(context).pushReplacement(FadeRoute(LoginPage(data: widget.data)))),
    ]);
    final pages = [
      DashboardPage(data: widget.data, role: widget.role, actions: actions, onCall: openTrace),
      QualityPage(data: widget.data, actions: actions),
      if (widget.role.confidential) RejectsPage(data: widget.data, actions: actions),
      if (widget.role.confidential) TracePage(key: ValueKey(traceId), data: widget.data, callId: traceId, actions: actions),
    ];
    return Scaffold(
      body: AnimatedSwitcher(
          duration: Duration(milliseconds: still ? 0 : 700),
          transitionBuilder: (child, a) => softTransition(child, a),
          layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
          child: KeyedSubtree(key: ValueKey(tab), child: ColoredBox(color: Theme.of(context).scaffoldBackgroundColor, child: pages[tab]))),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Tableau'),
          const NavigationDestination(icon: Icon(Icons.verified_user_outlined), label: 'Qualité'),
          if (widget.role.confidential) const NavigationDestination(icon: Icon(Icons.warning_amber_outlined), label: 'Règles'),
          if (widget.role.confidential) const NavigationDestination(icon: Icon(Icons.route_outlined), label: 'Traçabilité'),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------------- tableau de bord
class DashboardPage extends StatefulWidget {
  final AppData data;
  final Role role;
  final Widget actions;
  final void Function(String) onCall;
  const DashboardPage({super.key, required this.data, required this.role, required this.actions, required this.onCall});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  Filters f = const Filters();

  Widget _filter<T>(String label, T? value, List<T> items, String Function(T) text, void Function(T?) set) => Expanded(
        child: DropdownButtonFormField<T?>(
            initialValue: value,
            isExpanded: true,
            decoration: InputDecoration(labelText: label, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
            items: [DropdownMenuItem<T?>(value: null, child: const Text('Tous')), for (final i in items) DropdownMenuItem<T?>(value: i, child: Text(text(i)))],
            onChanged: set),
      );

  Widget _tile(BuildContext context, IconData icon, String label, double value, int dec, String unit, String hint, {bool alt = false, double? ref, bool? lowerIsBetter}) {
    final t = Theme.of(context), color = alt ? orange : t.colorScheme.primary;
    Widget? delta;
    if (ref != null && f.active) {
      final d = value - ref;
      final good = lowerIsBetter == null ? null : (d < 0) == lowerIsBetter;
      final c = d.abs() < 0.005 || good == null ? t.colorScheme.onSurface.withValues(alpha: 0.6) : (good ? okGreen : const Color(0xFFB42318));
      delta = Text('${d > 0 ? '▲ +' : '▼ −'}${fr(d.abs(), dec)} vs ensemble', style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w700));
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        Positioned(left: -20, right: -20, bottom: -22, height: 34, child: DecoratedBox(decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(40)))),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(9)), child: Icon(icon, size: 17, color: color)),
              const SizedBox(width: 8),
              Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5), overflow: TextOverflow.ellipsis)),
            ]),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              CountUp(value, (v) => fr(v, dec), style: const TextStyle(fontFamily: wide, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
              if (unit.isNotEmpty) Text(' $unit', style: t.textTheme.bodySmall),
            ]),
            if (delta != null) delta,
            Text(hint, style: t.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data, rows = d.filtered(f), k = Kpi.of(rows), all = Kpi.of(d.calls);
    final primary = Theme.of(context).colorScheme.primary;
    final byCranes = d.groupBy(rows, (c) => c['cranes'] as int), cr = byCranes.keys.toList()..sort();
    final byService = d.groupBy(rows, (c) => c['service'] as String);
    final sv = byService.keys.toList()..sort((a, b) => byService[b]!.mph.compareTo(byService[a]!.mph));
    final byMonth = d.groupBy(rows, (c) => c['month'] as int), mo = byMonth.keys.toList()..sort();
    final waits = List<double>.generate(8, (h) => rows.where((c) => c['wait'] == h).length.toDouble());
    final top = [...rows]..sort((a, b) => (b['wait'] as int) != (a['wait'] as int) ? (b['wait'] as int).compareTo(a['wait'] as int) : (b['quay'] as int).compareTo(a['quay'] as int));

    final tiles = [
      _tile(context, Icons.anchor, 'Escales analysées', k.calls.toDouble(), 0, '', '${fr(k.moves)} mouvements de grue'),
      _tile(context, Icons.timer_outlined, 'Waiting hours', k.wait, 2, 'h', 'attente moyenne avant accostage', ref: all.wait, lowerIsBetter: true),
      _tile(context, Icons.schedule, 'Berth hours', k.quay, 2, 'h', 'temps moyen passé à quai', ref: all.quay),
      _tile(context, Icons.route_outlined, 'Turnaround vessel', k.turnaround, 2, 'h', 'attente + quai', ref: all.turnaround, lowerIsBetter: true),
      _tile(context, Icons.speed, 'Moves per hour', k.mph, 2, '', 'mouvements par heure à quai', ref: all.mph, lowerIsBetter: false),
      _tile(context, Icons.precision_manufacturing_outlined, 'Moves per crane', k.mpc, 2, '', 'par grue et par heure', ref: all.mpc, lowerIsBetter: false),
      _tile(context, Icons.hourglass_bottom, 'Escales qui attendent', k.pctWaiting, 0, '%', 'poste occupé à leur arrivée', alt: true, ref: all.pctWaiting, lowerIsBetter: true),
      _tile(context, Icons.construction, 'Grues par escale', k.cranes, 2, '', 'le levier de la productivité', alt: true, ref: all.cranes),
    ];

    return ListView(key: ValueKey('${f.service}-${f.berth}-${f.month}'), padding: EdgeInsets.zero, children: [
      SeaHeader(title: 'Tableau de bord', subtitle: 'Attente, occupation des postes et productivité des grues.\n${widget.role.label} · MART en lecture seule', trailing: widget.actions),
      ...revealed([
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              _filter<String>('Service', f.service, d.services, (s) => s, (v) => setState(() => f = Filters(service: v, berth: f.berth, month: f.month))),
              const SizedBox(width: 8),
              _filter<String>('Poste', f.berth, d.berthIds, (s) => s, (v) => setState(() => f = Filters(service: f.service, berth: v, month: f.month))),
              const SizedBox(width: 8),
              _filter<int>('Mois', f.month, d.monthNums, (m) => months[m], (v) => setState(() => f = Filters(service: f.service, berth: f.berth, month: v))),
            ]),
          ),
        ),
        if (rows.isEmpty) banner(context, Icons.info_outline, primary, 'Aucune escale', 'ne correspond à ces filtres.'),
        if (rows.isNotEmpty) ...[
          GridView.count(crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.32, children: tiles),
          banner(context, Icons.speed, primary, 'Le nombre de grues fait la productivité.',
              cr.length > 1 ? 'Avec ${cr.first} grue : ${fr(byCranes[cr.first]!.mph, 1)} mouvements par heure ; avec ${cr.last} : ${fr(byCranes[cr.last]!.mph, 1)}. Par grue, la cadence reste voisine de ${fr(k.mpc, 1)}.' : 'Cadence par grue : ${fr(k.mpc, 1)} mouvements par heure.'),
          banner(context, Icons.hourglass_bottom, orange, "L'attente touche peu d'escales, mais longtemps.",
              '${fr(k.pctWaiting)} % des escales attendent ; quand elles attendent, c\'est ${fr(k.waitIfWaiting, 1)} h en moyenne.'),
          Panel(
              title: 'Productivité selon le nombre de grues',
              note: 'Mouvements par heure à quai. Entre parenthèses : nombre d\'escales.',
              child: VBars(labels: [for (final n in cr) '$n grue${n > 1 ? 's' : ''} (${byCranes[n]!.calls})'], series: [Series('', [for (final n in cr) byCranes[n]!.mph], primary)], format: (v) => fr(v, 1))),
          Panel(
              title: 'Productivité par mois',
              note: 'Mouvements par heure à quai, selon le mois d\'arrivée.',
              child: VBars(labels: [for (final m in mo) months[m]], series: [Series('', [for (final m in mo) byMonth[m]!.mph], sea3)], format: (v) => fr(v, 0), height: 170)),
          Panel(
              title: 'Productivité par service',
              note: 'Mouvements par heure à quai ; à droite, par grue et par heure.',
              child: HBars(labels: sv, values: [for (final s in sv) byService[s]!.mph], notes: [for (final s in sv) '${fr(byService[s]!.mpc, 1)} /grue'], color: primary, format: (v) => fr(v, 1))),
          Panel(
              title: 'Occupation des postes et attente',
              note: 'Sur toute la période, sans filtre.',
              child: VBars(labels: [for (final b in d.berths) b['id'] as String], series: [
                Series('Poste occupé (% du temps)', [for (final b in d.berths) (b['occupancy'] as num).toDouble()], primary),
                Series('Escales qui attendent (%)', [for (final b in d.berths) (b['waiting'] as num).toDouble()], orange),
              ], format: (v) => fr(v, 1))),
          Panel(
              title: 'Distribution de l\'attente',
              note: 'Nombre d\'escales selon les heures d\'attente avant accostage.',
              child: VBars(labels: [for (var h = 0; h < 8; h++) '$h h'], series: [Series('', waits, orange)], format: (v) => fr(v), height: 170)),
          Panel(
              title: 'Les escales qui ont le plus attendu',
              note: widget.role.confidential ? 'Appuyer sur une escale pour remonter sa traçabilité.' : 'Chaque attente s\'explique : le poste était occupé à l\'arrivée (règle WAITING_EXPLAINED).',
              child: Column(children: [
                for (final c in top.take(8))
                  ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      onTap: widget.role.confidential ? () => widget.onCall(c['id'] as String) : null,
                      leading: CircleAvatar(radius: 17, backgroundColor: orange.withValues(alpha: 0.15), child: Text('${c['wait']}h', style: const TextStyle(color: orange, fontWeight: FontWeight.w800, fontSize: 12))),
                      title: Text('${c['id']} · ${c['service']} · ${c['berth']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${c['quay']} h à quai · ${fr(c['moves'] as int)} mouvements · ${c['cranes']} grue(s)'),
                      trailing: widget.role.confidential ? const Icon(Icons.chevron_right) : null),
              ])),
          Text('Source : MART du chargement ${d.meta['run_id']}, empreinte ${d.meta['hash']}. Données synthétiques fournies pour l\'enseignement.',
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ]),
    ]);
  }
}

// ----------------------------------------------------------------------------- qualité et fraîcheur
class QualityPage extends StatelessWidget {
  final AppData data;
  final Widget actions;
  const QualityPage({super.key, required this.data, required this.actions});
  @override
  Widget build(BuildContext context) {
    final m = data.meta, checks = data.checks, ok = checks.where((c) => c['status'] == 'OK').length;
    final published = m['status'] == 'OK';
    final rate = 100.0 * (m['rows_rejected'] as int) / (m['rows_raw'] as int);
    final sla = [
      ['Durée du pipeline', '≤ 5 min', '${fr(m['duration_s'] as num, 1)} s', (m['duration_s'] as num) <= 300],
      ['Taux de rejet', '≤ 1 %', '${fr(rate, 2)} %', rate <= 1],
      ['Écarts de réconciliation', '0', '${checks.length - ok} sur ${checks.length}', ok == checks.length],
      ['Règles en défaut', '0', '${data.rules.where((r) => r['failed'] != 0).length} sur ${data.rules.length}', data.rules.every((r) => r['failed'] == 0)],
    ];
    return ListView(padding: EdgeInsets.zero, children: [
      SeaHeader(title: 'Qualité et fraîcheur', subtitle: 'Peut-on faire confiance aux chiffres ?\nRègles, réconciliation et journal du pipeline.', trailing: actions),
      ...revealed([
        published
            ? banner(context, Icons.check_circle_outline, okGreen, 'MART publié.', 'Le chargement ${m['run_id']} a le statut OK : tous les contrôles passent.')
            : banner(context, Icons.warning_amber, const Color(0xFFB42318), 'Attention.', 'Le dernier chargement a le statut ${m['status']}.'),
        Panel(
            title: 'La réconciliation',
            note: 'Ce qui entre doit être égal à ce qui sort, du fichier source au MART.',
            child: Row(children: [
              Ring(ratio: checks.isEmpty ? 0 : ok / checks.length, label: '$ok/${checks.length}', color: okGreen),
              const SizedBox(width: 16),
              Expanded(
                  child: Text('$ok contrôles OK sur ${checks.length}\n${fr(m['rows_raw'] as int)} lignes lues, ${m['rows_rejected']} rejetée(s)\nEmpreinte ${m['hash']}',
                      style: const TextStyle(height: 1.5))),
            ])),
        Panel(
            title: 'Engagements de service',
            note: 'Cibles proposées par le groupe, mesurées dans le journal.',
            child: Column(children: [
              for (final s in sla)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    Expanded(child: Text('${s[0]}  (${s[1]})')),
                    Text('${s[2]}  ', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Pill(s[3] as bool ? 'OK' : 'DÉPASSÉ', s[3] as bool ? okGreen : const Color(0xFFB42318)),
                  ]),
                ),
            ])),
        Panel(
            title: 'Les ${data.rules.length} contrôles du pipeline',
            note: 'C1 à C12 vérifient que ce qui entre égale ce qui sort. C13 à C19 sont les 7 règles métier de l\'enseignant.',
            child: Column(children: [
              for (final r in data.rules)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 104, child: Text(r['id'] as String, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                    Expanded(child: Text('${r['name']}\nGravité ${r['action']}', style: const TextStyle(fontSize: 12.5, height: 1.35))),
                    Pill(r['failed'] == 0 ? 'OK' : 'ALERTE', r['failed'] == 0 ? okGreen : orange),
                  ]),
                ),
            ])),
        Panel(
            title: 'Journal des exécutions',
            note: 'Relance complète et reprise depuis RAW : CORE reste identique, signature comprise.',
            child: Column(children: [
              for (final r in data.runs)
                ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(r['id'] as String, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    subtitle: Text('${r['started_at']} · ${fr(r['duration_s'] as num, 1)} s · ${r['hash']}'),
                    trailing: Pill(r['status'] as String, r['status'] == 'OK' ? okGreen : orange)),
            ])),
      ]),
    ]);
  }
}

// ----------------------------------------------------------------------------- règles métier (confidentiel)
class RejectsPage extends StatefulWidget {
  final AppData data;
  final Widget actions;
  const RejectsPage({super.key, required this.data, required this.actions});
  @override
  State<RejectsPage> createState() => _RejectsPageState();
}

class _RejectsPageState extends State<RejectsPage> {
  bool test = false;
  @override
  Widget build(BuildContext context) {
    final lines = test ? widget.data.testLines : const <Rec>[];
    return ListView(padding: EdgeInsets.zero, children: [
      SeaHeader(title: 'Règles métier', subtitle: 'Les 7 règles de l\'enseignant qui comparent\nles lignes entre elles (contrôles C13 à C19).', trailing: widget.actions),
      ...revealed([
        banner(context, Icons.lock_outline, orange, 'Zone confidentielle.', "Une violation peut citer un numéro de conteneur : cet écran n'est visible que par l'équipe data."),
        SegmentedButton<bool>(
            segments: const [ButtonSegment(value: false, label: Text('Production')), ButtonSegment(value: true, label: Text('Copie abîmée'))],
            selected: {test},
            onSelectionChanged: (s) => setState(() => test = s.first)),
        if (lines.isEmpty)
          banner(context, Icons.check_circle_outline, okGreen, 'Rien à signaler.',
              test ? 'La copie abîmée est absente : relancer export_app_data.py.' : 'Le dernier chargement ne viole aucune des 7 règles métier (navire le plus long : ${fr(widget.data.meta['margin_loa_m'] as num)} m de marge ; plus court transfert de grue : ${fr(widget.data.meta['margin_crane_min'] as num)} min pour 15 exigées). Ouvrir la copie abîmée pour voir les règles réagir.'),
        if (lines.isNotEmpty)
          Panel(
              title: '${lines.length} violations détectées',
              note: 'Une donnée abîmée par règle, sur une copie en mémoire de STAGING : les 7 règles se déclenchent. Le vrai entrepôt n\'est pas touché.',
              child: Column(children: [
                for (final l in lines)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l['rule'] as String, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                        Text('${l['tbl']} · ${l['item']}${(l['other'] as String).isEmpty ? '' : ' ↔ ${l['other']}'}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        Text(l['detail'] as String, style: Theme.of(context).textTheme.bodySmall),
                      ])),
                      Pill(l['kind'] as String, l['kind'] == 'Rejet' ? Theme.of(context).colorScheme.primary : orange),
                    ]),
                  ),
              ])),
      ]),
    ]);
  }
}

// ----------------------------------------------------------------------------- traçabilité (confidentiel)
class TracePage extends StatefulWidget {
  final AppData data;
  final String callId;
  final Widget actions;
  const TracePage({super.key, required this.data, required this.callId, required this.actions});
  @override
  State<TracePage> createState() => _TracePageState();
}

class _TracePageState extends State<TracePage> {
  late final input = TextEditingController(text: widget.callId);
  late String id = widget.callId;

  Widget _step(BuildContext context, int n, String title, bool conf, List<List<String>> rows) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(radius: 13, backgroundColor: conf ? orange : Theme.of(context).colorScheme.primary, child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13))),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
              Pill(conf ? 'confidentiel' : 'interne', conf ? orange : Theme.of(context).colorScheme.primary),
            ]),
            const SizedBox(height: 8),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 118, child: Text(r[0], style: Theme.of(context).textTheme.bodySmall)),
                  Expanded(child: Text(r[1], style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                ]),
              ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = widget.data.call(id);
    return ListView(padding: EdgeInsets.zero, children: [
      SeaHeader(title: 'Traçabilité', subtitle: "D'où vient ce chiffre ? Du MART jusqu'à la ligne\ndu fichier d'origine et à l'archive HDFS.", trailing: widget.actions),
      ...revealed([
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(child: TextField(controller: input, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: "Numéro d'escale", isDense: true, border: OutlineInputBorder()), onSubmitted: (v) => setState(() => id = v.trim().toUpperCase()))),
              const SizedBox(width: 8),
              FilledButton.icon(onPressed: () => setState(() => id = input.text.trim().toUpperCase()), icon: const Icon(Icons.route), label: const Text('Remonter')),
            ]),
          ),
        ),
        if (c == null) banner(context, Icons.error_outline, const Color(0xFFB42318), 'Escale « $id » introuvable.', 'Format attendu : CALL suivi de 5 chiffres (CALL00001 à CALL00260).'),
        if (c != null) ...[
          _step(context, 1, 'MART', false, [
            ['Escale', '${c['id']} · ${c['vessel']} (${c['type']}, ${c['loa']} m)'],
            ['Service · poste', '${c['service']} · ${c['berth']}'],
            ['Attente · à quai', '${c['wait']} h · ${c['quay']} h'],
            ['Mouvements', '${fr(c['moves'] as int)}, soit ${fr((c['moves'] as int) / (c['quay'] as int), 2)} par heure'],
          ]),
          _step(context, 2, 'CORE', true, [
            ['Grues', '${(c['qc'] as List).join(', ')} (${(c['cranes'] as int) * (c['quay'] as int)} grue-heures)'],
            ['Cadence', '${fr((c['moves'] as int) / ((c['cranes'] as int) * (c['quay'] as int)), 2)} mouvements par grue et par heure'],
          ]),
          _step(context, 3, 'STAGING et RAW', true, [
            ['Arrivée', '${c['ata']}'],
            ['Accostage', '${c['bs']}'],
            ['Départ', '${c['atd']}'],
            ['Chargement', '${widget.data.meta['run_id']}'],
          ]),
          _step(context, 4, "Fichiers d'origine", true, [
            ['Escale', 'vessel_calls.csv, ligne ${c['row']}'],
            ['Mouvements', 'crane_moves.csv, lignes ${(c['mrow'] as List)[0]} à ${(c['mrow'] as List)[1]}'],
            ['Dépôt HDFS', '/port_exam/project_05/input/vessel_calls.csv'],
            ['Archive HDFS', (c['parts'] as List).map((p) => '/port_exam/project_05/archive/$p/ (copie datée, lecture seule)').join('\n')],
          ]),
          banner(context, Icons.check_circle_outline, okGreen, 'Chaîne complète.', 'On peut expliquer ce chiffre, du tableau de bord jusqu\'au fichier source.'),
        ],
      ]),
    ]);
  }
}
