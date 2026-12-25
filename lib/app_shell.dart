import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/app_colors.dart';

class _Destination {
  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const _Destination(this.path, this.label, this.icon, this.selectedIcon);
}

const _destinations = [
  _Destination('/dashboard', 'Tableau', Icons.dashboard_outlined, Icons.dashboard),
  _Destination('/pos', 'Caisse', Icons.point_of_sale_outlined, Icons.point_of_sale),
  _Destination('/products', 'Produits', Icons.inventory_2_outlined, Icons.inventory_2),
  _Destination('/stock', 'Stock', Icons.warehouse_outlined, Icons.warehouse),
  _Destination('/more', 'Menu', Icons.grid_view_outlined, Icons.grid_view),
];

int _indexForLocation(String location) {
  if (location.startsWith('/dashboard')) return 0;
  if (location.startsWith('/pos')) return 1;
  if (location.startsWith('/products') || location.startsWith('/categories')) {
    return 2;
  }
  if (location.startsWith('/stock')) return 3;
  return 4;
}

/// Coque principale de navigation : barre inférieure sur téléphone,
/// rail latéral sur tablette / écran large.
class AppShell extends StatelessWidget {
  final Widget child;
  final String location;

  const AppShell({super.key, required this.child, required this.location});

  @override
  Widget build(BuildContext context) {
    final index = _indexForLocation(location);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        if (wide) {
          final extended = constraints.maxWidth >= 1180;
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: index,
                  extended: extended,
                  minWidth: 72,
                  labelType: extended
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.all,
                  onDestinationSelected: (i) =>
                      context.go(_destinations[i].path),
                  leading: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: extended ? 16 : 8,
                      vertical: 16,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.storefront,
                              color: Colors.white, size: 22),
                        ),
                        if (extended) ...[
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Caisse & Stock',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  destinations: [
                    for (final d in _destinations)
                      NavigationRailDestination(
                        icon: Icon(d.icon),
                        selectedIcon: Icon(d.selectedIcon),
                        label: Text(d.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: child),
              ],
            ),
          );
        }
        return Scaffold(
          body: child,
          bottomNavigationBar: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: (i) => context.go(_destinations[i].path),
            destinations: [
              for (final d in _destinations)
                NavigationDestination(
                  icon: Icon(d.icon),
                  selectedIcon: Icon(d.selectedIcon),
                  label: d.label,
                ),
            ],
          ),
        );
      },
    );
  }
}
