import 'package:cloud_firestore/cloud_firestore.dart';

import 'subscription_constants.dart';

bool _entitlementActive(
  Map<String, dynamic>? entitlements,
  String id,
  DateTime now,
) {
  final entitlement = entitlements?[id] as Map<String, dynamic>?;
  if (entitlement == null || entitlement['active'] != true) return false;
  final expiresAt = entitlement['expiresAt'] as Timestamp?;
  return expiresAt == null || expiresAt.toDate().isAfter(now);
}

class SubscriptionStatus {
  final bool scanForecastActive;
  final bool groupPoolActive;
  final int scanCountThisPeriod;
  final int forecastCountThisPeriod;
  final int groupScanCountThisPeriod;

  SubscriptionStatus({
    required this.scanForecastActive,
    required this.groupPoolActive,
    required this.scanCountThisPeriod,
    required this.forecastCountThisPeriod,
    required this.groupScanCountThisPeriod,
  });

  factory SubscriptionStatus.fromFirestore(
    Map<String, dynamic>? data,
    DateTime now,
  ) {
    if (data == null) return SubscriptionStatus.free();
    final entitlements = data['entitlements'] as Map<String, dynamic>?;

    // Mirrors the backend's calendar-month reset (entitlement.py,
    // _apply_reset_if_elapsed): the stored counts only apply to the
    // current calendar month. If usagePeriodStart predates this month,
    // the backend will reset them on the next scan/forecast/group-scan
    // call, so the client must treat them as already zero rather than
    // blocking on stale, pre-reset counts.
    final utcNow = now.toUtc();
    final currentMonthStart = DateTime.utc(utcNow.year, utcNow.month, 1);
    final usagePeriodStart = (data['usagePeriodStart'] as Timestamp?)
        ?.toDate()
        .toUtc();
    final periodElapsed =
        usagePeriodStart == null ||
        usagePeriodStart.isBefore(currentMonthStart);

    return SubscriptionStatus(
      scanForecastActive: _entitlementActive(
        entitlements,
        'scan_forecast',
        now,
      ),
      groupPoolActive: _entitlementActive(entitlements, 'group_pool', now),
      scanCountThisPeriod: periodElapsed
          ? 0
          : (data['scanCountThisPeriod'] as num?)?.toInt() ?? 0,
      forecastCountThisPeriod: periodElapsed
          ? 0
          : (data['forecastCountThisPeriod'] as num?)?.toInt() ?? 0,
      groupScanCountThisPeriod: periodElapsed
          ? 0
          : (data['groupScanCountThisPeriod'] as num?)?.toInt() ?? 0,
    );
  }

  factory SubscriptionStatus.free() => SubscriptionStatus(
    scanForecastActive: false,
    groupPoolActive: false,
    scanCountThisPeriod: 0,
    forecastCountThisPeriod: 0,
    groupScanCountThisPeriod: 0,
  );

  int get scansRemaining => scanForecastActive
      ? -1
      : (freeScanLimit - scanCountThisPeriod).clamp(0, freeScanLimit);

  int get forecastsRemaining => scanForecastActive
      ? -1
      : (freeForecastLimit - forecastCountThisPeriod).clamp(
          0,
          freeForecastLimit,
        );

  int get groupScansRemaining => groupPoolActive
      ? -1
      : (freeGroupScanLimit - groupScanCountThisPeriod).clamp(
          0,
          freeGroupScanLimit,
        );

  bool get canScan => scanForecastActive || scansRemaining > 0;

  bool get canForecast => scanForecastActive || forecastsRemaining > 0;

  bool get canGroupScan => groupPoolActive || groupScansRemaining > 0;
}
