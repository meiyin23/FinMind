import 'package:flutter/material.dart';

import '../../core/hero_icon_avatar.dart';
import '../finance/add_transaction_screen.dart';
import '../finance/dashboard_screen.dart';
import '../finance/history_screen.dart';

const kAddTransactionNavHeroTag = 'add-transaction-nav-hero';

/// Persistent bottom navigation (Home / History / + / Ask AI / Groups) per
/// the CP1 prototype. Only Home (Dashboard) is built so far — the other
/// tabs are placeholders until their respective agents/weeks are built.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          DashboardScreen(onSeeAllTransactions: () => setState(() => _index = 1)),
          const TransactionHistoryScreen(),
          const SizedBox.shrink(), // "+" has no page of its own
          _PlaceholderTab(title: 'Spending Forecast', scheme: scheme),
          _PlaceholderTab(title: 'Group Pool', scheme: scheme),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          if (i == 2) {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const AddTransactionScreen(heroTag: kAddTransactionNavHeroTag),
              ),
            );
            return;
          }
          setState(() => _index = i);
        },
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Home'),
          const NavigationDestination(icon: Icon(Icons.receipt_long_rounded), label: 'History'),
          NavigationDestination(
            icon: Hero(
              tag: kAddTransactionNavHeroTag,
              child: HeroIconAvatar(
                icon: Icons.add_rounded,
                background: scheme.primary,
                foreground: scheme.onPrimary,
                size: 38,
              ),
            ),
            label: '',
          ),
          const NavigationDestination(icon: Icon(Icons.psychology_alt_rounded), label: 'Ask AI'),
          const NavigationDestination(icon: Icon(Icons.groups_rounded), label: 'Groups'),
        ],
      ),
    );
  }
}

class _PlaceholderTab extends StatelessWidget {
  final String title;
  final ColorScheme scheme;
  const _PlaceholderTab({required this.title, required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.hourglass_empty_rounded, size: 40, color: scheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text('$title coming soon', style: TextStyle(color: scheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
