// Estructura del panel: menú lateral con las secciones y el contenido. En el
// celular el menú va abajo (las secciones más usadas y «Más»).

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../widgets/common.dart';
import 'cash_screen.dart';
import 'dashboard_screen.dart';
import 'expenses_screen.dart';
import 'inventory_screen.dart';
import 'orders_screen.dart';
import 'production_screen.dart';
import 'products_screen.dart';
import 'recipes_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';

/// Secciones del panel, en el orden del menú.
enum Section {
  inicio('Inicio', Icons.space_dashboard_outlined, Icons.space_dashboard),
  pedidos('Pedidos', Icons.receipt_long_outlined, Icons.receipt_long),
  caja('Caja', Icons.point_of_sale_outlined, Icons.point_of_sale),
  produccion('Producción', Icons.soup_kitchen_outlined, Icons.soup_kitchen),
  productos('Productos', Icons.cake_outlined, Icons.cake),
  recetas('Recetas', Icons.menu_book_outlined, Icons.menu_book),
  inventario('Ingredientes', Icons.inventory_2_outlined, Icons.inventory_2),
  gastos('Gastos', Icons.payments_outlined, Icons.payments),
  reportes('Reportes', Icons.bar_chart_outlined, Icons.bar_chart),
  ajustes('Ajustes', Icons.settings_outlined, Icons.settings);

  const Section(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Permite que una pantalla abra otra sección (por ejemplo, el tablero
/// abre Pedidos).
class ShellNav extends InheritedWidget {
  const ShellNav({super.key, required this.go, required super.child});

  final void Function(Section section) go;

  static void goTo(BuildContext context, Section section) =>
      context.getInheritedWidgetOfExactType<ShellNav>()!.go(section);

  @override
  bool updateShouldNotify(ShellNav oldWidget) => false;
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

/// Secciones que se ven en la barra de abajo en el celular; las demás
/// están en «Más».
const List<Section> kPhoneSections = [
  Section.inicio,
  Section.pedidos,
  Section.produccion,
  Section.inventario,
];

class _ShellState extends State<Shell> {
  Section _section = Section.inicio;

  void _go(Section s) => setState(() => _section = s);

  /// Hoja con todas las secciones (celular).
  Future<void> _more(Widget Function(Section, Widget) badge) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheet) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final s in Section.values)
                  if (!kPhoneSections.contains(s))
                    ListTile(
                      leading: badge(s, Icon(s == _section ? s.selectedIcon : s.icon)),
                      title: Text(s.label),
                      selected: s == _section,
                      selectedTileColor: KekiColors.blueTint,
                      onTap: () {
                        Navigator.pop(sheet);
                        _go(s);
                      },
                    ),
              ],
            ),
          ),
        ),
      );

  Widget _page() => switch (_section) {
        Section.inicio => const DashboardScreen(),
        Section.pedidos => const OrdersScreen(),
        Section.caja => const CashScreen(),
        Section.produccion => const ProductionScreen(),
        Section.productos => const ProductsScreen(),
        Section.recetas => const RecipesScreen(),
        Section.inventario => const InventoryScreen(),
        Section.gastos => const ExpensesScreen(),
        Section.reportes => const ReportsScreen(),
        Section.ajustes => const SettingsScreen(),
      };

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final openOrders = store.orders.values.where((o) => o.status.isOpen).length;
    final low = store.lowStock.length;

    Widget badge(Section s, Widget icon) {
      final n = s == Section.pedidos
          ? openOrders
          : s == Section.inventario
              ? low
              : 0;
      return n == 0 ? icon : Badge(label: Text('$n'), child: icon);
    }

    final body = store.loaded
        ? KeyedSubtree(key: ValueKey(_section), child: _page())
        : const Center(child: CircularProgressIndicator());

    if (isCompact(context)) {
      final i = kPhoneSections.indexOf(_section);
      return ShellNav(
        go: _go,
        child: Scaffold(
          body: SafeArea(bottom: false, child: body),
          bottomNavigationBar: NavigationBar(
            height: 66,
            backgroundColor: Colors.white,
            selectedIndex: i < 0 ? kPhoneSections.length : i,
            onDestinationSelected: (n) =>
                n < kPhoneSections.length ? _go(kPhoneSections[n]) : _more(badge),
            destinations: [
              for (final s in kPhoneSections)
                NavigationDestination(
                  icon: badge(s, Icon(s.icon)),
                  selectedIcon: badge(s, Icon(s.selectedIcon)),
                  label: s.label,
                ),
              NavigationDestination(
                icon: const Icon(Icons.menu),
                label: i < 0 ? _section.label : 'Más',
              ),
            ],
          ),
        ),
      );
    }

    return ShellNav(
      go: _go,
      child: Scaffold(
        body: Row(
          children: [
            NavigationRail(
              extended: wide,
              minExtendedWidth: 220,
              backgroundColor: Colors.white,
              selectedIndex: _section.index,
              onDestinationSelected: (i) => _go(Section.values[i]),
              leading: Padding(
                padding: const EdgeInsets.fromLTRB(8, 18, 8, 18),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipOval(
                      child: Image.asset('assets/logo.png',
                          width: 44, height: 44),
                    ),
                    if (wide) ...[
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(store.businessName,
                              style: const TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w800)),
                          const Text('Administración',
                              style: TextStyle(
                                  fontSize: 11.5, color: KekiColors.text2)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              destinations: [
                for (final s in Section.values)
                  NavigationRailDestination(
                    icon: badge(s, Icon(s.icon)),
                    selectedIcon: badge(s, Icon(s.selectedIcon)),
                    label: Text(s.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1, color: KekiColors.border),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
