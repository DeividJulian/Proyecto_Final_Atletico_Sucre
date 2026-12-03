import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'components.dart';
import 'responsive.dart';
import 'tokens.dart';

class ShellDestination {
  const ShellDestination({required this.label, required this.icon, required this.selectedIcon});

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Main navigation of a panel: bottom NavigationBar on phones, NavigationRail on tablets and foldables (≥ 600 dp).
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell, required this.destinations});

  final StatefulNavigationShell shell;
  final List<ShellDestination> destinations;

  void _go(int index) => shell.goBranch(index, initialLocation: index == shell.currentIndex);

  @override
  Widget build(BuildContext context) {
    if (!WindowSize.of(context).usesRail) {
      return Scaffold(
        body: shell,
        // Five tabs on a narrow phone leave ~64 dp per label: cap its text scale so no word is split in two
        // (the screen content still follows the system text size).
        bottomNavigationBar: MediaQuery.withClampedTextScaling(
          maxScaleFactor: destinations.length >= 5 ? 1.0 : 1.3,
          child: NavigationBar(
            selectedIndex: shell.currentIndex,
            onDestinationSelected: _go,
            destinations: [
              for (final d in destinations)
                NavigationDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon), label: d.label),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      body: Row(
        children: [
          ColoredBox(
            color: Theme.of(context).navigationRailTheme.backgroundColor ?? Theme.of(context).colorScheme.surface,
            child: SafeArea(
            right: false,
            child: NavigationRail(
              selectedIndex: shell.currentIndex,
              onDestinationSelected: _go,
              leading: const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpace.md),
                child: ClubCrest(size: AppSizes.touch),
              ),
              destinations: [
                for (final d in destinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: Text(d.label),
                  ),
              ],
            ),
            ),
          ),
          const VerticalDivider(width: 1, thickness: 1),
          Expanded(child: shell),
        ],
      ),
    );
  }
}
