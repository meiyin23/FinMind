import 'package:flutter/material.dart';

import 'subscription_constants.dart';
import 'subscription_repository.dart';
import 'subscription_status.dart';

enum UsageIndicatorKind { scan, forecast, groupScan }

class UsageIndicator extends StatefulWidget {
  final UsageIndicatorKind kind;
  const UsageIndicator({super.key, required this.kind});

  @override
  State<UsageIndicator> createState() => _UsageIndicatorState();
}

class _UsageIndicatorState extends State<UsageIndicator> {
  late final Stream<SubscriptionStatus> _status = SubscriptionRepository()
      .watchStatus();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return StreamBuilder<SubscriptionStatus>(
      stream: _status,
      builder: (context, snapshot) {
        final status = snapshot.data;
        if (status == null) return const SizedBox.shrink();

        final bool isPremium;
        final String label;
        switch (widget.kind) {
          case UsageIndicatorKind.scan:
            isPremium = status.scanForecastActive;
            label = isPremium
                ? 'Premium'
                : '${status.scansRemaining}/$freeScanLimit scans left';
          case UsageIndicatorKind.forecast:
            isPremium = status.scanForecastActive;
            label = isPremium
                ? 'Premium'
                : '${status.forecastsRemaining}/$freeForecastLimit left';
          case UsageIndicatorKind.groupScan:
            isPremium = status.groupPoolActive;
            label = isPremium
                ? 'Premium'
                : '${status.groupScansRemaining}/$freeGroupScanLimit scans left';
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: isPremium
                ? scheme.primary.withValues(alpha: 0.16)
                : scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isPremium ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        );
      },
    );
  }
}
