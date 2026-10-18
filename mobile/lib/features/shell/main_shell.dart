import 'package:flutter/material.dart';

import '../../core/hero_icon_avatar.dart';
import '../finance/add_transaction_screen.dart';
import '../finance/dashboard_screen.dart';
import '../finance/finance_repository.dart';
import '../finance/history_screen.dart';
import '../forecast/forecast_chat_screen.dart';
import '../group_pool/groups_list_screen.dart';

const kAddTransactionNavHeroTag = 'add-transaction-nav-hero';

/// Persistent bottom navigation (Home / History / + / Ask AI / Groups) per
/// the CP1 prototype.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FinanceRepository().resolvePendingConversions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      FinanceRepository().resolvePendingConversions();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          DashboardScreen(
            onSeeAllTransactions: () => setState(() => _index = 1),
            onOpenForecast: () => setState(() => _index = 3),
            onOpenGroups: () => setState(() => _index = 4),
          ),
          const TransactionHistoryScreen(),
          const SizedBox.shrink(), // "+" has no page of its own
          const ForecastChatScreen(),
          const GroupsListScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          if (i == 2) {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const AddTransactionScreen(
                  heroTag: kAddTransactionNavHeroTag,
                ),
              ),
            );
            return;
          }
          setState(() => _index = i);
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          const NavigationDestination(
            icon: Icon(Icons.receipt_long_rounded),
            label: 'History',
          ),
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
          const NavigationDestination(
            icon: Icon(Icons.psychology_alt_rounded),
            label: 'Ask AI',
          ),
          const NavigationDestination(
            icon: Icon(Icons.groups_rounded),
            label: 'Groups',
          ),
        ],
      ),
    );
  }
}
