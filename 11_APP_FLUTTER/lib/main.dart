// Projet 05 - Suivi des escales : application mobile (Flutter), jumelle de l'application web Django.
// Mêmes rôles, mêmes pages, mêmes chiffres ; les données sont embarquées (assets/dashboard_data.json).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'data.dart';
import 'pages.dart';
import 'sea.dart';

void main() {
  final q = Uri.base.queryParameters; // version web : ?role=data&tab=2&still=1&theme=dark (captures d'écran)
  still = q['still'] == '1';
  runApp(PortApp(startRole: q['role'], startTab: int.tryParse(q['tab'] ?? '') ?? 0, dark: q['theme'] == 'dark'));
}

class PortApp extends StatefulWidget {
  final String? startRole;
  final int startTab;
  final bool dark;
  const PortApp({super.key, this.startRole, this.startTab = 0, this.dark = false});
  @override
  State<PortApp> createState() => PortAppState();
}

class PortAppState extends State<PortApp> {
  late bool dark = widget.dark;
  late final Future<AppData> data = rootBundle.loadString('assets/dashboard_data.json').then(AppData.parse);

  void toggleTheme() => setState(() => dark = !dark);

  ThemeData _theme(Brightness b) {
    final isDark = b == Brightness.dark;
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF0B7F86), brightness: b).copyWith(
        surface: isDark ? const Color(0xFF0A2135) : Colors.white, primary: isDark ? tealBright : const Color(0xFF0B7F86), secondary: orange);
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Archivo', // police embarquée (la même que le tableau de bord web) : l'application s'affiche sans internet
      colorScheme: scheme,
      scaffoldBackgroundColor: isDark ? sea1 : const Color(0xFFE9F0F2),
      dividerColor: isDark ? const Color(0x24FFFFFF) : const Color(0x1F071D2B),
      cardTheme: CardThemeData(
          elevation: 0,
          color: scheme.surface,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: isDark ? const Color(0x24FFFFFF) : const Color(0x1F071D2B)))),
      navigationBarTheme: NavigationBarThemeData(
          backgroundColor: const Color(0xFF04111D),
          indicatorColor: const Color(0x4D35D3CF),
          labelTextStyle: WidgetStateProperty.all(const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
          iconTheme: WidgetStateProperty.all(const IconThemeData(color: Colors.white))),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Suivi des escales',
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        home: FutureBuilder<AppData>(
          future: data,
          builder: (context, snap) {
            if (snap.hasError) return Scaffold(body: Center(child: Text('Données introuvables : ${snap.error}')));
            if (!snap.hasData) {
              return const Scaffold(backgroundColor: sea1, body: Center(child: ContainerMark(size: 64)));
            }
            Role? role;
            for (final r in roles) {
              if (r.id == widget.startRole) role = r;
            }
            return role == null ? LoginPage(data: snap.data!) : Shell(data: snap.data!, role: role, startTab: widget.startTab);
          },
        ),
      );
}
